// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CryptoKit
import Foundation
import KitchenKit
import Observation
import UndoKit

/// Owns durable scene identities independently from their current native presentations.
@MainActor
@Observable
final class OrganizationHistoryRegistry {
  private static var pendingDisposals: [String: Set<String>] = [:]
  @ObservationIgnored private var reconciliationTask: Task<Void, Never>?
  @ObservationIgnored private var draftMediaCleanupTask: Task<Void, Never>?
  private var reconciliationRequested = false
  private static var active: [String: WeakOrganizationHistoryRegistry] = [:]
  private var sceneSessions: [String: UUID] = [:]
  private let repository: any RecipeOrganizationHistoryRepository
  private let organization: RecipeOrganizationModel
  private let ownerID: KitchenOwner.ID
  private let storeID: String
  private let kitchenID: Kitchen.ID
  private let directory: URL
  private(set) var generation: UUID
  private var presentations: [UUID: OrganizationHistoryPresentation] = [:]
  private var unavailable = false {
    didSet { sessionModel?.delivery.checkHistory() }
  }
  private var retiredSceneIDs: Set<UUID> = []
  weak var plannedCooks: PlannedCooks?
  weak var smartFolders: SmartFolderCatalog?
  weak var libraryModel: RecipeLibraryModel?
  @ObservationIgnored weak var storeRefresh: AppStoreRefresh? {
    didSet { sessionModel?.delivery.checkHistory() }
  }
  private weak var sessionModel: CookingSessionPresentationModel?
  private var sessionRepository: CoreDataCookingSessionRepository?
  private var recoveringSessionHistory = false
  private var rejectedSessionScenes: Set<UUID> = []

  init(repository: any RecipeOrganizationHistoryRepository, organization: RecipeOrganizationModel,
       ownerID: KitchenOwner.ID, storeID: String, kitchenID: Kitchen.ID, directory: URL) throws {
    self.repository = repository
    self.organization = organization
    self.ownerID = ownerID
    self.storeID = storeID
    self.kitchenID = kitchenID
    self.directory = directory
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Self.retirePreviousScope(beforeOpening: directory)
    let marker = directory.appendingPathComponent("Generation.json")
    if FileManager.default.fileExists(atPath: marker.path) {
      generation = try JSONDecoder().decode(UUID.self, from: Data(contentsOf: marker))
    } else {
      generation = UUID()
      try JSONEncoder().encode(generation).write(to: marker, options: .atomic)
    }
    unavailable = FileManager.default.fileExists(atPath: directory.appendingPathComponent("Invalidating").path)
    let sessionsURL = directory.appendingPathComponent("SceneSessions.json")
    if FileManager.default.fileExists(atPath: sessionsURL.path) {
      sceneSessions = try JSONDecoder().decode([String: UUID].self, from: Data(contentsOf: sessionsURL))
    }
    let disposalRoot = directory.deletingLastPathComponent()
    let disposalStore = OrganizationHistorySceneDisposals(root: disposalRoot)
    if let pending = Self.pendingDisposals[disposalRoot.path] {
      try disposalStore.record(pending)
      Self.pendingDisposals[disposalRoot.path] = nil
    }
    for (sessionID, sceneID) in sceneSessions where disposalStore.contains(sessionID) {
      let marker = directory.appendingPathComponent(sceneID.uuidString + ".disposed")
      try Data("disposed".utf8).write(to: marker, options: .atomic)
    }
    let ownershipKey = disposalRoot.path
    if Self.active[ownershipKey]?.value == nil {
      RetiredDraftMedia.cleanup(in: directory, activeGeneration: generation)
    }
    if let previous = Self.active[ownershipKey]?.value, previous.directory != directory {
      previous.presentations.values.forEach { $0.block() }
      previous.unavailable = true
      previous.storeRefresh?.cancelHistoryAdmission(generation: previous.generation)
    }
    Self.active[ownershipKey] = WeakOrganizationHistoryRegistry(value: self)
  }

  func presentation(for sceneID: UUID) -> OrganizationHistoryPresentation {
    if let existing = presentations[sceneID] { return existing }
    let disposed = directory.appendingPathComponent(sceneID.uuidString + ".disposed")
    if FileManager.default.fileExists(atPath: disposed.path) { retiredSceneIDs.insert(sceneID) }
    let admission = ownerAdmission(for: sceneID)
    let value = OrganizationHistoryPresentation(
      history: makeSceneHistory(sceneID, ownerAdmission: admission), organization: organization,
      scope: RecipeOrganizationHistoryScope(ownerID: ownerID, storeID: storeID,
        kitchenID: kitchenID, logicalSceneID: sceneID),
      historyURL: directory.appendingPathComponent(generation.uuidString, isDirectory: true)
        .appendingPathComponent(sceneID.uuidString, isDirectory: true).appendingPathComponent("History.sqlite"),
      available: !unavailable && !retiredSceneIDs.contains(sceneID),
      dispose: { [weak self] in self?.dispose(sceneID) },
      recordSession: { [weak self] sessionID in self?.recordSession(sessionID, for: sceneID) },
      refreshSessions: { [weak self] in self?.refreshSessions() })
    value.storeRefresh = storeRefresh
    value.ownerAdmission = admission
    value.refreshSmartFolders = { [weak self] in self?.smartFolders?.refresh() }
    value.refreshRecipes = { [weak self] in self?.libraryModel?.reloadAfterRecipeCompensation() }
    value.proveRecipeSceneRetired = { [weak self] scope in
      try await self?.recipePublicationSceneIsRetired(scope) ?? false
    }
    value.deliveryInFlight = { [weak self] in self?.sessionModel?.delivery.historyInFlight == true }
    presentations[sceneID] = value
    sessionModel?.delivery.checkHistory()
    return value
  }

  /// A normal disconnect does not retire a scene. Only its durable disposal
  /// marker plus a quiesced originating presentation authorizes cleanup transfer.
  private func recipePublicationSceneIsRetired(_ scope: RecipeOrganizationHistoryScope) async throws -> Bool {
    guard !unavailable, scope.ownerID == ownerID, scope.storeID == storeID, scope.kitchenID == kitchenID else {
      return false
    }
    let marker = directory.appendingPathComponent(scope.logicalSceneID.uuidString + ".disposed")
    let bytes: Data
    do { bytes = try Data(contentsOf: marker) } catch let error as CocoaError
      where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile { return false }
    guard bytes == Data("disposed".utf8) else { throw RecipeOrganizationHistoryError.invalidEvidence }
    if let original = presentations[scope.logicalSceneID] {
      guard !original.available else { return false }
      await original.disconnect()
      guard !original.available, original.history.scope == nil else { return false }
    }
    return !unavailable
  }

  /// Invalidation intent survives a failed generation write. Reset cannot touch domain data until this succeeds.
  func prepareForReset() throws {
    let previous = Array(presentations.values)
    let retired = directory.appendingPathComponent(generation.uuidString, isDirectory: true)
    previous.forEach { $0.block() }
    unavailable = true
    storeRefresh?.cancelHistoryAdmission(generation: generation)
    let intent = directory.appendingPathComponent("Invalidating")
    try Data("reset".utf8).write(to: intent, options: .atomic)
    let next = UUID()
    try JSONEncoder().encode(next).write(to: directory.appendingPathComponent("Generation.json"), options: .atomic)
    generation = next
    scheduleDraftMediaCleanup(RetiredDraftMedia.sceneDirectories(in: retired), after: previous)
    try FileManager.default.removeItem(at: intent)
    presentations = [:]
    retiredSceneIDs.removeAll()
    unavailable = false
  }

  /// Records the system callback before consulting presentations, including during startup preparation.
  static func discardSceneSessions(_ identifiers: Set<String>, recordingAt root: URL? = nil) {
    if let durableRoot = root ?? (try? OrganizationHistorySceneDisposals.deviceLocalRoot()) {
      recordDisposals(identifiers, at: durableRoot)
    }
    for registry in active.values.compactMap(\.value) where
      root == nil || registry.directory.deletingLastPathComponent() == root {
      let registryRoot = registry.directory.deletingLastPathComponent()
      recordDisposals(identifiers, at: registryRoot)
      for identifier in identifiers {
        if let sceneID = registry.sceneSessions[identifier] { registry.dispose(sceneID) }
      }
    }
  }

  private static func recordDisposals(_ identifiers: Set<String>, at root: URL) {
    pendingDisposals[root.path, default: []].formUnion(identifiers)
    do {
      try OrganizationHistorySceneDisposals(root: root).record(pendingDisposals[root.path] ?? [])
      pendingDisposals[root.path] = nil
    } catch {
      // Retain failed writes for the next preparation; history cannot open before they are durable.
    }
  }

  /// Explicit delivery and accepted-change signals coalesce; ordinary projection refresh does not schedule work.
  func requestReconciliation() {
    reconciliationRequested = true
    guard reconciliationTask == nil else { return }
    reconciliationTask = Task { [weak self] in
      guard let self else { return }
      defer { self.reconciliationTask = nil }
      while self.nativeOwnerIsAdmitted, self.reconciliationRequested {
        self.reconciliationRequested = false
        for presentation in Array(self.presentations.values) {
          guard self.nativeOwnerIsAdmitted else { return }
          await presentation.reconcile()
        }
      }
    }
  }

  func waitForReconciliation() async { await reconciliationTask?.value }
  func waitForRetiredDraftMediaCleanup() async { await draftMediaCleanupTask?.value }

  private func recordSession(_ identifier: String, for sceneID: UUID) {
    if OrganizationHistorySceneDisposals(root: directory.deletingLastPathComponent()).contains(identifier) {
      dispose(sceneID)
      return
    }
    guard sceneSessions[identifier] != sceneID else { return }
    sceneSessions[identifier] = sceneID
    do {
      let data = try JSONEncoder().encode(sceneSessions)
      try data.write(to: directory.appendingPathComponent("SceneSessions.json"), options: .atomic)
    } catch { retireNativeScene(sceneID) }
  }

  private func retireNativeScene(_ sceneID: UUID) {
    retiredSceneIDs.insert(sceneID)
    sessionModel?.delivery.checkHistory()
    presentations[sceneID]?.block()
    storeRefresh?.cancelHistoryAdmission(generation: generation, sceneID: sceneID)
  }

  private func dispose(_ sceneID: UUID) {
    let existing = presentations[sceneID]
    retireNativeScene(sceneID)
    do {
      let marker = directory.appendingPathComponent(sceneID.uuidString + ".disposed")
      try Data("disposed".utf8).write(to: marker, options: .atomic)
      let scene = directory.appendingPathComponent(generation.uuidString, isDirectory: true)
        .appendingPathComponent(sceneID.uuidString, isDirectory: true)
      scheduleDraftMediaCleanup([scene], after: existing.map { [$0] } ?? [])
    } catch {
      // A failed disposal marker also retires the whole scope before a later restoration can expose it.
      try? prepareForReset()
    }
  }

  private static func retirePreviousScope(beforeOpening directory: URL) throws {
    let root = directory.deletingLastPathComponent()
    let pointer = root.appendingPathComponent("ActiveScope.json")
    let current = directory.lastPathComponent
    if FileManager.default.fileExists(atPath: pointer.path) {
      let previous = try JSONDecoder().decode(String.self, from: Data(contentsOf: pointer))
      guard previous.count == 64, previous.allSatisfy({ $0.isHexDigit }) else {
        throw CocoaError(.fileReadCorruptFile)
      }
      if previous != current {
        let retired = root.appendingPathComponent(previous, isDirectory: true)
        let retiredScenes = RetiredDraftMedia.sceneDirectories(in: retired).flatMap {
          RetiredDraftMedia.sceneDirectories(in: $0)
        }
        let intent = retired.appendingPathComponent("Invalidating")
        try Data("scope-change".utf8).write(to: intent, options: .atomic)
        try JSONEncoder().encode(UUID()).write(to: retired.appendingPathComponent("Generation.json"), options: .atomic)
        let active = Self.active[root.path]?.value
        if let active, active.directory == retired {
          active.scheduleDraftMediaCleanup(retiredScenes, after: Array(active.presentations.values))
        } else {
          RetiredDraftMedia.reclaim(in: retiredScenes)
        }
        try FileManager.default.removeItem(at: intent)
      }
    }
    try JSONEncoder().encode(current).write(to: pointer, options: .atomic)
  }

  static func directory(ownerID: KitchenOwner.ID, storeID: String, kitchenID: Kitchen.ID,
                        inMemory: Bool) throws -> URL {
    let base = inMemory ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      : try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
    let identity = try JSONEncoder().encode([ownerID.rawValue, storeID, kitchenID.rawValue.uuidString])
    let digest = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
    return base.appendingPathComponent("RecipeOrganizationHistory", isDirectory: true)
      .appendingPathComponent(digest, isDirectory: true)
  }

  private func scheduleDraftMediaCleanup(
    _ retiredScenes: [URL], after presentations: [OrganizationHistoryPresentation]
  ) {
    let previous = draftMediaCleanupTask
    draftMediaCleanupTask = Task {
      await previous?.value
      for presentation in presentations { await presentation.disconnect() }
      RetiredDraftMedia.reclaim(in: retiredScenes)
    }
  }
}

extension OrganizationHistoryRegistry {
  private var nativeOwnerIsAdmitted: Bool { storeRefresh?.nativeOwnerIsAdmitted != false }

  func resumeRetainedDraftWork() {
    for presentation in presentations.values { presentation.resumeDraftWork() }
  }

  private func ownerAdmission(for sceneID: UUID?) -> HistoryOwnerAdmission {
    let scope = AppStoreRefresh.HistoryAdmissionScope(generation: generation, sceneID: sceneID)
    return HistoryOwnerAdmission(isAdmitted: { [weak self] in
      guard let self else { return false }
      return isLive(scope) && nativeOwnerIsAdmitted
    }, waitForAdmission: { [weak self] in
      guard let self, isLive(scope) else { return false }
      return await storeRefresh?.waitForNativeOwnerAdmission(in: scope, whileScopeIsLive: { isLive(scope) }) ?? true
    })
  }

  private func isLive(_ scope: AppStoreRefresh.HistoryAdmissionScope) -> Bool {
    guard !unavailable, scope.generation == generation else { return false }
    guard let sceneID = scope.sceneID else { return true }
    return !retiredSceneIDs.contains(sceneID)
  }

  private func makeSceneHistory(_ sceneID: UUID, ownerAdmission: HistoryOwnerAdmission,
                                replaying: Bool = false) -> RecipeOrganizationHistory {
    RecipeOrganizationHistory(repository: repository, drafts: libraryModel?.drafts,
      plannedCooks: plannedCooks, smartFolders: smartFolders?.service,
      photoStaging: sessionModel?.delivery.photoStore, sessionAdmission: { [weak self] id in
        guard let self else { return false }
        if !replaying, let delivery = sessionModel?.delivery {
          return delivery.admitsHistory(for: id, in: sceneID)
        }
        guard let pending = try? pendingSessionHistory() else { return false }
        return !SessionHistoryEvidence.available(pending).blocks(id, excluding: sceneID)
      }, ownerAdmission: ownerAdmission)
  }

  func installSessions(_ model: CookingSessionPresentationModel, repository: CoreDataCookingSessionRepository) {
    sessionModel = model
    sessionRepository = repository
    model.delivery.otherHistoryDeliveryInFlight = { [weak self] in
      guard let self else { return true }
      return self.recoveringSessionHistory || self.presentations.values.contains {
        $0.busy || $0.history.session?.status.phase == .busy
      }
    }
    model.delivery.readPendingHistory = { [weak self] in
      guard let self else { throw RecipeOrganizationHistoryError.invalidScope }
      return try self.pendingSessionHistory()
    }
    model.delivery.checkHistory()
    model.delivery.retryRetainedHistory = { [weak self] in
      Task { await self?.recoverRetainedSessionHistory() }
    }
    model.delivery.discardRetainedHistory = { [weak self] in
      Task { await self?.recoverRetainedSessionHistory(discardRejected: true) }
    }
    model.delivery.didChange = { [weak self] in
      self?.presentations.values.forEach { $0.refreshAvailability() }
      self?.requestReconciliation()
      self?.resumeRetainedDraftWork()
    }
  }

  /// Recovery is independent of presentation availability; disposal never revives Undo.
  func recoverRetainedSessionHistory(discardRejected: Bool = false) async {
    let recovery = ownerAdmission(for: nil)
    guard recovery.isAdmitted, !recoveringSessionHistory, sessionModel?.delivery.historyInFlight != true else { return }
    recoveringSessionHistory = true
    defer {
      recoveringSessionHistory = false
      sessionModel?.delivery.checkHistory()
    }
    do {
      let pendingScenes = Set(try pendingSessionHistory().keys)
      let sceneIDs = discardRejected ? pendingScenes.intersection(rejectedSessionScenes) : pendingScenes
      for sceneID in sceneIDs {
        guard recovery.isAdmitted else { return }
        try await recoverScene(sceneID, discardRejected: discardRejected)
      }
      guard recovery.isAdmitted else { return }
      refreshSessions()
      recoveringSessionHistory = false
      if try pendingSessionHistory().isEmpty {
        sessionModel?.retryPendingCommands(preservingNavigation: true)
      }
    } catch { sessionModel?.present(.read) }
    sessionModel?.delivery.canDiscardRetainedHistory = !rejectedSessionScenes.isEmpty
  }

  private func recoverScene(_ sceneID: UUID, discardRejected: Bool) async throws {
    // Exact retained delivery can outlive its initiating native scene.
    let admission = ownerAdmission(for: nil)
    await presentations[sceneID]?.disconnect()
    guard await admission.waitUntilAdmitted() else { return }
    // The frozen record precedes the FIFO and approved photos that wait on it.
    // Recheck scope and competing scenes, without applying new-command ordering to this replay.
    let history = makeSceneHistory(sceneID, ownerAdmission: admission, replaying: true)
    let scope = RecipeOrganizationHistoryScope(ownerID: ownerID, storeID: storeID,
      kitchenID: kitchenID, logicalSceneID: sceneID)
    let url = directory.appendingPathComponent(generation.uuidString).appendingPathComponent(sceneID.uuidString)
      .appendingPathComponent("History.sqlite")
    do {
      try await history.open(scope: scope, historyURL: url)
      guard await admission.waitUntilAdmitted() else { await history.close(); return }
      _ = try pendingSessionHistory()
      var recoveryResult: HistorySubmissionResult?
      if discardRejected { try await history.discardRejectedCompensation() } else {
        recoveryResult = try await history.retryPending()
        if admission.isAdmitted { recoveryResult = await history.reconcile() ?? recoveryResult }
      }
      guard admission.isAdmitted else { await history.close(); return }
      if history.canDiscardRejectedCompensation { rejectedSessionScenes.insert(sceneID) } else {
        rejectedSessionScenes.remove(sceneID)
      }
      let disposed = directory.appendingPathComponent(sceneID.uuidString + ".disposed")
      if history.pendingSessionID == nil, FileManager.default.fileExists(atPath: disposed.path) {
        _ = try history.session?.advanced.clearHistory(adopting:
          HistoryPayload(family: "kitchenmemory.recipe-organization.baseline", data: Data("disposed".utf8)))
      }
      let settled = history.pendingSessionID == nil && !history.hasPendingCompensation
        && history.session?.status.phase == .ready && history.session?.status.issue == nil
      await history.close()
      if admission.isAdmitted, !FileManager.default.fileExists(atPath: disposed.path),
         let presentation = presentations[sceneID] {
        switch recoveryResult {
        case nil, .accepted, .noChange, .rejected:
          if settled { presentation.failed = false }
        default: break
        }
        await presentation.open()
      }
    } catch {
      if history.canDiscardRejectedCompensation { rejectedSessionScenes.insert(sceneID) }
      await history.close()
      throw error
    }
  }

  /// Read durable barriers even when their owning scene has not been opened.
  private func pendingSessionHistory() throws -> [UUID: CookingSession.ID] {
    guard !unavailable, storeRefresh == nil || storeRefresh?.validatedOwnerEpoch != nil else {
      throw RecipeOrganizationHistoryError.invalidScope
    }
    let root = directory.appendingPathComponent(generation.uuidString, isDirectory: true)
    let scenes: [URL]
    do {
      scenes = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil,
                                                           options: .skipsHiddenFiles)
    } catch let error as CocoaError where [.fileReadNoSuchFile, .fileNoSuchFile].contains(error.code) {
      return [:]
    }
    var result: [UUID: CookingSession.ID] = [:]
    for scene in scenes {
      guard let id = UUID(uuidString: scene.lastPathComponent) else { continue }
      let scope = RecipeOrganizationHistoryScope(ownerID: ownerID, storeID: storeID,
        kitchenID: kitchenID, logicalSceneID: id)
      if let sessionID = try RecipeOrganizationHistory.pendingSessionID(in: scope,
        historyURL: scene.appendingPathComponent("History.sqlite")) { result[id] = sessionID }
    }
    return result
  }

  private func refreshSessions() {
    guard let sessionModel else { return }
    let previous = sessionModel.sessions
    sessionRepository?.refreshFromPersistentStore()
    sessionModel.reload(preservingNavigation: true)
    if previous != sessionModel.sessions { requestReconciliation() }
  }
}

@MainActor
private final class WeakOrganizationHistoryRegistry {
  weak var value: OrganizationHistoryRegistry?
  init(value: OrganizationHistoryRegistry) { self.value = value }
}
