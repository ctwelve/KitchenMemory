// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CryptoKit
import Foundation
import KitchenKit

/// Shared app actions. Adapters own authentication and scene activation; this
/// service owns private local reads, authoring admission, and guarded navigation.
@MainActor
final class RecipeIntegrationActions {
  private let model: RecipeLibraryModel
  private let fetch: @MainActor (URL) async throws -> [RecipeImportOption]
  private let safariPreferences: (any SafariImportDestinationStoring)?
  private let suggestedSafariFolder: String
  private let ownerEpoch: @MainActor () -> UInt64?
  private var importing: [UUID: Flight] = [:]

  private struct Flight {
    let request: RecipeURLImportRequest
    let task: Task<RecipeURLImportResult, Error>
  }

  init(model: RecipeLibraryModel, safariPreferences: (any SafariImportDestinationStoring)? = nil,
       locale: Locale = .current, ownerEpoch: @escaping @MainActor () -> UInt64? = { 0 },
       fetch: (@MainActor (URL) async throws -> [RecipeImportOption])? = nil) {
    self.model = model
    self.ownerEpoch = ownerEpoch
    self.safariPreferences = safariPreferences
    suggestedSafariFolder = LocalizedStringResource.settingsSafariDefaultFolder.localized(for: locale)
    self.fetch = fetch ?? { try await model.library.importRecipe(from: $0) }
  }

  func find(_ criteria: RecipeFindCriteria, locale: Locale = .current) throws -> [StoredRecipe] {
    let recipes = try currentRecipes()
    var filter = RecipeOrganizationFilter()
    filter.search = criteria.text
    filter.location = criteria.location
    filter.tagIDs = criteria.tags
    filter.untagged = criteria.untagged
    let usesOrganization = criteria.location != .all || !criteria.tags.isEmpty || criteria.untagged
    guard usesOrganization else { return filter.applyText(to: recipes, locale: locale) }
    guard let organization = model.organization,
          let snapshot = try? organization.readForIntegration() else {
      throw RecipeIntegrationFailure.libraryUnavailable
    }
    if case .folder(let id) = criteria.location, snapshot.folders.canonicalFolderID(for: id) == nil {
      throw RecipeIntegrationFailure.invalidFilter
    }
    guard criteria.tags.allSatisfy({ snapshot.tags.canonicalTagID(for: $0) != nil }) else {
      throw RecipeIntegrationFailure.invalidFilter
    }
    return filter.apply(to: recipes, organization: snapshot, foldersEnabled: true, tagsEnabled: true, locale: locale)
  }

  func open(_ reference: RecipeIntegrationReference) throws {
    _ = try requireOwnerEpoch()
    model.loadIfNeeded()
    guard model.startupState == .ready else { throw RecipeIntegrationFailure.needsSetup }
    guard !model.isSavingEditor else { throw RecipeIntegrationFailure.draftVeto }
    switch reference {
    case .recipe(let id):
      guard try currentRecipes().contains(where: { $0.id == id }) else {
        throw RecipeIntegrationFailure.itemUnavailable
      }
      guard model.selectRecipeForReading(id) else { throw RecipeIntegrationFailure.draftVeto }
      // External identities are not constrained by a window's current filters.
      model.organization?.showAllRecipes()
      model.organization?.resetFilters()
      model.reload()
    case .imported(let id):
      try openReview(id)
    }
  }

  private func openReview(_ id: UUID) throws {
    guard model.editingStorageIsAvailable else { throw RecipeIntegrationFailure.importUnavailable }
    guard let receipt = model.drafts.importDeliveryReference(id) else { throw RecipeIntegrationFailure.itemUnavailable }
    if let target = receipt.recipeID, try currentRecipes().contains(where: { $0.id == target }) {
      try open(.recipe(target))
      return
    }
    let candidates = model.drafts.drafts.filter { receipt.draftIDs.contains($0.id) }
    guard !candidates.isEmpty else { throw RecipeIntegrationFailure.itemUnavailable }
    let opened = candidates.count == 1
      ? model.resumeEditingDraft(candidates[0].id) : model.navigation.move(to: .drafts)
    guard opened else { throw RecipeIntegrationFailure.draftVeto }
  }

  func importURL(_ request: RecipeURLImportRequest) async throws -> RecipeURLImportResult {
    let owner = try requireOwnerEpoch()
    if let active = importing[request.id] {
      guard request == active.request else { throw RecipeIntegrationFailure.conflictingImport }
      let result = try await active.task.value
      try requireOwner(owner)
      return result
    }
    let task = Task { try await performImport(request, owner: owner) }
    importing[request.id] = Flight(request: request, task: task)
    defer { importing.removeValue(forKey: request.id) }
    let result = try await withTaskCancellationHandler {
      try await task.value
    } onCancel: { task.cancel() }
    try requireOwner(owner)
    return result
  }

  /// The platform adapter supplies one durable request ID per deliberate Safari action.
  func importSafariURL(id: UUID, url: URL) async throws -> SafariRecipeImportResult {
    let owner = try requireOwnerEpoch()
    let request = RecipeURLImportRequest(id: id, url: url, automaticSave: true, isSafariDelivery: true)
    let result = try await importURL(request)
    try requireOwner(owner)
    guard case .saved = result else { return SafariRecipeImportResult(result: result, placement: nil) }
    return SafariRecipeImportResult(result: result,
      placement: model.library.currentImportPlacement(model.drafts.importDeliveryReference(id)?.placement))
  }

  private func currentRecipes() throws -> [StoredRecipe] {
    _ = try requireOwnerEpoch()
    do { return try model.library.load().recipes } catch { throw RecipeIntegrationFailure.libraryUnavailable }
  }

  private func performImport(_ request: RecipeURLImportRequest, owner: UInt64) async throws -> RecipeURLImportResult {
    try requireOwner(owner)
    try Task.checkCancellation()
    let fingerprint = request.fingerprint
    let drafts = model.drafts
    try await admit(request, fingerprint: fingerprint, owner: owner)
    try requireOwner(owner)
    try Task.checkCancellation()
    let reference = RecipeIntegrationReference.imported(request.id)
    if request.automaticSave {
      do {
        let preference = request.isSafariDelivery ? safariPreferences?.safariImportPreference ?? .suggested : nil
        if let recipeID = try drafts.publishDeliveredImport(
          id: request.id, fingerprint: fingerprint, organization: request.organization,
          destination: preference?.destination(suggestedName: suggestedSafariFolder)
        ) {
          if preference == .suggested, let receipt = drafts.importDeliveryReference(request.id),
             receipt.usedSuggestedFolder == true, case let .folder(id)? = receipt.placement {
            safariPreferences?.safariImportPreference = .folder(id)
          }
          model.loadIfNeeded()
          model.reloadAfterRecipeCompensation()
          return .saved(.recipe(recipeID))
        }
      } catch {
        return .publicationNeedsAttention(reference)
      }
    }
    guard let retained = drafts.importDeliveryReference(request.id),
          drafts.drafts.contains(where: { retained.draftIDs.contains($0.id) }) else {
      throw RecipeIntegrationFailure.itemUnavailable
    }
    return .review(reference)
  }

  private func admit(_ request: RecipeURLImportRequest, fingerprint: String, owner: UInt64) async throws {
    let drafts = model.drafts
    let epoch = drafts.deliveryEpoch
    do {
      guard try drafts.deliveredImport(id: request.id, fingerprint: fingerprint) == nil else { return }
      let options = try await fetch(request.url)
      try requireOwner(owner)
      guard epoch == drafts.deliveryEpoch else { throw RecipeIntegrationFailure.importUnavailable }
      try Task.checkCancellation()
      _ = try drafts.retainDeliveredImport(id: request.id, fingerprint: fingerprint, options: options)
    } catch let failure as RecipeImportServiceError {
      throw RecipeIntegrationFailure(importing: failure)
    } catch let failure as RecipeImportDelivery.Failure {
      throw failure == .conflictingRequest
        ? RecipeIntegrationFailure.conflictingImport : RecipeIntegrationFailure.importUnavailable
    }
  }

  private func requireOwnerEpoch() throws -> UInt64 {
    guard let epoch = ownerEpoch() else { throw RecipeIntegrationFailure.libraryUnavailable }
    return epoch
  }

  private func requireOwner(_ epoch: UInt64) throws {
    guard ownerEpoch() == epoch else { throw RecipeIntegrationFailure.libraryUnavailable }
  }
}

private extension RecipeIntegrationFailure {
  init(importing failure: RecipeImportServiceError) {
    self = switch failure {
    case .noRecipeCandidates: .noCandidate
    case .disallowedAddress: .disallowedAddress
    case .pageTooLarge: .pageTooLarge
    case .unsupportedPage: .unsupportedPage
    case .networkFailure: .network
    }
  }
}

private extension RecipeURLImportRequest {
  var fingerprint: String {
    var fields = [url.absoluteString, String(automaticSave), organization.folderID?.rawValue.uuidString ?? ""]
      + organization.tagIDs.map { $0.rawValue.uuidString }.sorted()
    if isSafariDelivery { fields.append("safari") }
    let parts = fields.map { "\($0.utf8.count):\($0)" }.joined()
    return SHA256.hash(data: Data(parts.utf8)).map { String(format: "%02x", $0) }.joined()
  }
}
