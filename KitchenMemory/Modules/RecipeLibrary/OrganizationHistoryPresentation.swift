// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import Observation
import UndoKit

/// The initiating logical scene's presentation of KitchenKit's organization history.
@MainActor
@Observable
final class OrganizationHistoryPresentation {
  let history: RecipeOrganizationHistory
  private let organization: RecipeOrganizationModel
  private let scope: RecipeOrganizationHistoryScope
  private let historyURL: URL
  private let dispose: () -> Void
  private let recordSession: (String) -> Void
  private let refreshSessions: () -> Void
  var pendingSessionID: CookingSession.ID? { history.pendingSessionID }
  private var locale = Locale.current
  private(set) var available: Bool
  private var opening = false
  @ObservationIgnored private var openingWaiters: [CheckedContinuation<Void, Never>] = []
  @ObservationIgnored weak var storeRefresh: AppStoreRefresh?
  @ObservationIgnored var ownerAdmission: HistoryOwnerAdmission?
  @ObservationIgnored private var draftTail: Task<Void, Never>?
  @ObservationIgnored private var queuedDraftWork: [@MainActor () async -> Void] = []
  @ObservationIgnored private var pendingMove: Task<Void, Never>?
  @ObservationIgnored private var attachment: HistoryAttachment?
  @ObservationIgnored private var pendingSessionEdits: [(
    outcome: RecipeOrganizationHistory.SessionEditOutcome, complete: (Bool) -> Void
  )] = []
  private(set) var planningRevision: UInt64 = 0
  @ObservationIgnored private var presentedPlanningReceiptID: UUID?
  private(set) var canUndo = false
  private(set) var canRedo = false
  private(set) var ready = false
  var busy = false
  private(set) var canDiscardRejectedCompensation = false
  var failed = false
  private(set) var failureMessage: LocalizedStringResource = .organizationUndoUnavailableMessage
  @ObservationIgnored private let sceneManager = SceneHistoryUndoManager()
  var attachedManager: UndoManager? { attachment?.undoManager }
  var nativeOwnerIsAdmitted: Bool {
    ownerAdmission?.isAdmitted ?? (storeRefresh?.nativeOwnerIsAdmitted != false)
  }
  var nativeUndoManager: UndoManager? {
    available && nativeOwnerIsAdmitted && attachment != nil ? sceneManager : nil
  }

  init(history: RecipeOrganizationHistory, organization: RecipeOrganizationModel,
       scope: RecipeOrganizationHistoryScope, historyURL: URL, available: Bool = true,
       dispose: @escaping () -> Void = {}, recordSession: @escaping (String) -> Void = { _ in },
       refreshSessions: @escaping () -> Void = {}) {
    self.history = history
    self.organization = organization
    self.scope = scope
    self.historyURL = historyURL
    self.available = available
    self.dispose = dispose
    self.recordSession = recordSession
    self.refreshSessions = refreshSessions
    sceneManager.presentation = self
  }

  func open() async {
    guard nativeOwnerIsAdmitted, available, !ready else { return }
    if opening {
      await withCheckedContinuation { openingWaiters.append($0) }
      return
    }
    opening = true
    defer {
      opening = false
      let waiters = openingWaiters
      openingWaiters.removeAll()
      for waiter in waiters { waiter.resume() }
    }
    do {
      if history.session == nil {
        try FileManager.default.createDirectory(
          at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try await history.open(scope: scope, historyURL: historyURL)
      }
      guard available else { await history.close(); return }
      guard nativeOwnerIsAdmitted, let session = history.session else { return }
      installActionNameResolver()
      attachment = try session.attach(owner: self) { owner, _ in owner.refresh() }
      refresh()
      if !ready { failed = true }
    } catch { failed = true; ready = false }
  }

  func waitForOwnerAdmission() async -> Bool {
    while available && !Task.isCancelled {
      if nativeOwnerIsAdmitted { return true }
      guard let ownerAdmission, await ownerAdmission.waitUntilAdmitted() else { return false }
    }
    return false
  }

  func openForOwnerWork() async -> Bool {
    while await waitForOwnerAdmission() {
      await open()
      if nativeOwnerIsAdmitted { return available && !Task.isCancelled }
    }
    return false
  }

  func updateLocale(_ locale: Locale) {
    self.locale = locale
    installActionNameResolver()
  }

  var editingEntrySessionID: CookingSession.ID?
  var editingEntryID: SessionEntry.ID?
  var editingPhotoSessionID: CookingSession.ID?
  var editingPhotoID: SessionPhoto.ID?
  @ObservationIgnored weak var photoCaptionDrafts: SessionPhotoCaptionDrafts?
  var deliveryInFlight: () -> Bool = { false }

  private func installActionNameResolver() {
    history.session?.setNativeActionNameResolver { [weak self] payload in
      let locale = self?.locale ?? .current
      if let name = planningHistoryActionName(payload, locale: locale) { return name }
      if let name = smartFolderHistoryActionName(payload, locale: locale) { return name }
      if let name = draftHistoryActionName(payload, locale: locale) { return name }
      guard payload.family == RecipeOrganizationHistory.actionPresentationFamily, payload.version == 1,
            let action = String(data: payload.data, encoding: .utf8)?.split(separator: "|").first else { return nil }
      return historyActionNames[String(action)]?.localized(for: locale)
    }
  }

  func submitHistoryChange(_ submit: @MainActor () async throws -> HistorySubmissionResult) async -> Bool {
    guard await openForOwnerWork() else { return false }
    guard available, ready, !busy else { failed = true; return false }
    busy = true
    defer { busy = false; refresh() }
    do {
      let result = try await submit()
      receive(result)
      if case .accepted = result { return true }
    } catch { failed = true; failureMessage = .historyUndoFailureMessage }
    return false
  }

  func refreshAvailability() {
    let allowed = available && nativeOwnerIsAdmitted && !history.sessionDeliveryIsBlocked && !deliveryInFlight()
    var withheld = history.withheldActions(editingSession: editingEntrySessionID, editingEntry: editingEntryID,
      editingPhotoSession: editingPhotoSessionID, editingPhoto: editingPhotoID)
    for edit in photoCaptionDrafts?.edits ?? [] {
      let photo = history.withheldActions(editingPhotoSession: edit.id.sessionID, editingPhoto: edit.id.photoID)
      withheld.undo = withheld.undo || photo.undo
      withheld.redo = withheld.redo || photo.redo
    }
    attachment?.isAvailable = allowed
    canUndo = ready && allowed && !withheld.undo && history.session?.status.canUndo == true
    canRedo = ready && allowed && !withheld.redo && history.session?.status.canRedo == true
  }

  func completeSessionEdit(accepted: Bool, outcome: RecipeOrganizationHistory.SessionEditOutcome?,
                           completion: @escaping (Bool) -> Void) {
    guard available else { return }
    if !accepted, let outcome {
      pendingSessionEdits.append((outcome, completion))
      settleSessionEdits()
      refreshAvailability()
    } else {
      completion(accepted)
    }
  }

  private func settleSessionEdits() {
    let pending = pendingSessionEdits
    pendingSessionEdits = []
    for edit in pending {
      if let accepted = try? edit.outcome() { edit.complete(accepted) } else { pendingSessionEdits.append(edit) }
    }
  }

  func requestMove(_ ids: Set<Recipe.ID>, to folder: Folder.ID?) {
    guard pendingMove == nil else { failed = true; return }
    pendingMove = Task {
      await move(ids, to: folder)
      pendingMove = nil
    }
  }

  func requestClassify(_ ids: Set<Recipe.ID>, tagID: Tag.ID, adding: Bool) {
    guard pendingMove == nil else { failed = true; return }
    pendingMove = Task {
      await classify(ids, tagID: tagID, adding: adding)
      pendingMove = nil
    }
  }

  func classify(_ ids: Set<Recipe.ID>, tagID: Tag.ID, adding: Bool) async {
    await open()
    guard nativeOwnerIsAdmitted else { return }
    guard available, ready, !busy else { failed = true; return }
    busy = true
    defer { busy = false; refresh() }
    do { receive(try await history.classify(ids, tagID: tagID, adding: adding)) } catch {
      failed = true
      failureMessage = .historyUndoFailureMessage
    }
  }

  func waitForPendingOperation() async { await pendingMove?.value }

  func move(_ ids: Set<Recipe.ID>, to folder: Folder.ID?) async {
    await open()
    guard nativeOwnerIsAdmitted else { return }
    guard available, ready, !busy else { failed = true; return }
    busy = true
    defer { busy = false; refresh() }
    do { receive(try await history.move(ids, to: folder)) } catch {
      failed = true
      failureMessage = .historyUndoFailureMessage
    }
  }

  func undo() async {
    guard await waitForAdmittedDraftCommands() else { return }
    refreshAvailability()
    guard available, ready, canUndo, !busy else { return }
    busy = true
    receive(await history.undo())
    busy = false
    refresh()
  }

  func redo() async {
    guard await waitForAdmittedDraftCommands() else { return }
    refreshAvailability()
    guard available, ready, canRedo, !busy else { return }
    busy = true
    receive(await history.redo())
    busy = false
    refresh()
  }

  func retry() async {
    guard nativeOwnerIsAdmitted, available, !busy else { return }
    busy = true
    defer { busy = false; refresh() }
    failed = false
    await open()
    guard nativeOwnerIsAdmitted, available, history.session != nil else { return }
    if attachment != nil { failed = false }
    do {
      if let result = try await history.retryPending() { receive(result) }
      if nativeOwnerIsAdmitted, let result = await history.reconcile() { receive(result) }
    } catch { failed = true }
  }

  func discardRejectedCompensation() async {
    guard nativeOwnerIsAdmitted, available, !busy, canDiscardRejectedCompensation else { return }
    busy = true
    do {
      try await history.discardRejectedCompensation()
      attachment?.disconnect()
      if let session = history.session {
        attachment = try session.attach(owner: self) { owner, _ in owner.refresh() }
      }
      installActionNameResolver()
      failed = false
    } catch { failed = true }
    busy = false
    refresh()
  }

  func reconcile() async {
    guard nativeOwnerIsAdmitted, available, ready, !busy, history.session?.snapshot.hasPending != true else { return }
    if let result = await history.reconcile() { receive(result) }
    refresh()
  }

  /// Presentation disconnection preserves eligible history and its stable scene identity.
  func disconnect() async {
    await waitForDraftCommands()
    attachment?.disconnect()
    attachment = nil
    ready = false
    canUndo = false
    canRedo = false
    canDiscardRejectedCompensation = false
    await history.close()
  }

  func recordSceneSession(_ identifier: String) { recordSession(identifier) }

  func disposeScene() { dispose() }

  func block() {
    available = false
    queuedDraftWork = []
    pendingSessionEdits = []
    attachment?.isAvailable = false
    canUndo = false
    canRedo = false
    canDiscardRejectedCompensation = false
    ready = false
    Task { await disconnect() }
  }

  func waitForNativeOperations() async {
    await history.session?.waitForNativeOperations()
    refresh()
  }

  @ObservationIgnored private var presentedAuthorityReceiptID: UUID?
  var refreshRecipes: () -> Void = {}
  @ObservationIgnored var refreshSmartFolders: () -> Void = {}
  @ObservationIgnored private var presentedSmartFolderReceiptID: UUID?
  @ObservationIgnored var proveRecipeSceneRetired: (RecipeOrganizationHistoryScope) async throws -> Bool = { _ in
    false
  }

  func refresh() {
    let previous = organization.snapshot
    if let accepted = history.latestAuthorityReceiptID, accepted != presentedAuthorityReceiptID {
      presentedAuthorityReceiptID = accepted
      refreshRecipes()
    }
    if let accepted = history.latestPlanningReceiptID, accepted != presentedPlanningReceiptID {
      presentedPlanningReceiptID = accepted
      planningRevision &+= 1
    }
    if let accepted = history.latestSmartFolderReceiptID, accepted != presentedSmartFolderReceiptID {
      presentedSmartFolderReceiptID = accepted
      refreshSmartFolders()
    }
    refreshSessions()
    settleSessionEdits()
    organization.refresh()
    if previous != organization.snapshot { organization.organizationDidChange() }
    ready = available && attachment != nil && history.session?.status.phase == .ready
    refreshAvailability()
    canDiscardRejectedCompensation = available && history.canDiscardRejectedCompensation
    if history.hasPendingCompensation {
      failed = true
      failureMessage = .historyUndoFailureMessage
    } else if history.session?.status.issue != nil {
      failed = true
      failureMessage = ready ? .historyUndoFailureMessage : .organizationUndoUnavailableMessage
    }
    if ready { resumeDraftWork() }
  }

}

extension OrganizationHistoryPresentation {
  func receive(_ result: HistorySubmissionResult) {
    switch result {
    case .accepted, .noChange, .rejected: break
    case .failed, .unexecuted, .unresolved:
      failed = true
      failureMessage = .historyUndoFailureMessage
    }
  }
}

extension OrganizationHistoryPresentation {
  // Reserve order synchronously, before SwiftUI dispatches the next gesture.
  func enqueueDraftEdit(_ draftID: UUID, command: RecipeDraftHistoryCommand) {
    enqueueDraftWork { [self] in _ = await editDraft(draftID, command: command) }
  }

  func enqueueDraftWork(_ deliver: @escaping @MainActor () async -> Void) {
    guard available else { return }
    queuedDraftWork.append(deliver)
    resumeDraftWork()
  }

  private var canDrainDraftWork: Bool {
    available && nativeOwnerIsAdmitted && !busy && !history.hasPendingCompensation
      && (history.session?.status.phase ?? .ready) == .ready
      && !history.sessionDeliveryIsBlocked && !deliveryInFlight()
  }

  func resumeDraftWork() {
    guard canDrainDraftWork, draftTail == nil, !queuedDraftWork.isEmpty else { return }
    draftTail = Task {
      defer { draftTail = nil }
      while canDrainDraftWork, let deliver = queuedDraftWork.first {
        await open()
        // Keep the original gesture at the head until the open and any other submission settle.
        guard canDrainDraftWork, ready else { return }
        await deliver()
        if available { queuedDraftWork.removeFirst() }
      }
    }
  }

  func waitForDraftCommands() async {
    resumeDraftWork()
    await draftTail?.value
  }

  func waitForAdmittedDraftCommands() async -> Bool {
    while await waitForOwnerAdmission() {
      await waitForDraftCommands()
      if nativeOwnerIsAdmitted { return available && !Task.isCancelled && queuedDraftWork.isEmpty }
    }
    return false
  }

  func editDraft(_ draftID: UUID, command: RecipeDraftHistoryCommand) async -> Bool {
    await submitHistoryChange { try await history.editDraft(draftID, command: command) }
  }
}

extension OrganizationHistoryPresentation {
  func confirmComponentMerge(_ preview: RecipeComponentMergePreview) async -> Bool {
    await submitHistoryChange { try await history.mergeComponent(preview) }
  }

  func progress(_ sessionID: CookingSession.ID, to progress: SessionProgress) async -> Bool {
    await submitHistoryChange { try await history.progress(sessionID, to: progress) }
  }

  func scale(_ sessionID: CookingSession.ID, to scale: SessionWorkingScale) async -> Bool {
    await submitHistoryChange { try await history.scale(sessionID, to: scale) }
  }

  func outcome(_ sessionID: CookingSession.ID, to outcome: SessionOutcome?) async -> Bool {
    await submitHistoryChange { try await history.outcome(sessionID, to: outcome) }
  }
}

private let historyActionNames: [String: LocalizedStringResource] = [
  "move-recipe": .organizationUndoMoveRecipe,
  "move-recipes": .organizationUndoMoveRecipes,
  "add-tag": .organizationAddTag,
  "remove-tag": .organizationRemoveTag,
  "session-set-outcome": .sessionUndoSetOutcome,
  "session-clear-outcome": .sessionUndoClearOutcome,
  "session-scale": .sessionUndoScale,
  "session-alternative": .ingredientChoiceHistory,
  "session-progress": .sessionUndoProgress,
  "session-delete": .sessionUndoDelete,
  "session-restore": .sessionUndoRestore,
  "session-submit-entry": .sessionUndoSubmitEntry,
  "session-withdraw-entry": .sessionUndoWithdrawEntry,
  "session-revise-entry": .sessionUndoReviseEntry,
  "session-retarget-entry": .sessionUndoRetargetEntry,
  "session-photo-attach": .sessionPhotosUndoAttach,
  "session-photo-caption": .sessionPhotosUndoCaption,
  "session-photo-target": .sessionPhotosUndoTarget,
  "session-photo-withdraw": .sessionPhotosUndoWithdraw,
  "merge-component": .recipeComponentMergeUndo,
  "save-recipe": .recipeUndoSave,
  "delete-recipe": .recipeUndoDelete,
  "restore-recipe": .recipeUndoRestore,
]
