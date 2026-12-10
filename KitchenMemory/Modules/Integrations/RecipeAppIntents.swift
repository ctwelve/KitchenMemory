// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import AppIntents
import Foundation
import KitchenKit

/// System-facing references retain an identifier, not a snapshot of private Recipe content.
/// The main action re-resolves each reference under device authentication.
struct KitchenRecipeReferenceEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(
    name: LocalizedStringResource("integration.reference.title")
  )
  static let defaultQuery = KitchenRecipeReferenceQuery()

  let id: String
  var title: String?

  var displayRepresentation: DisplayRepresentation {
    if let title { return DisplayRepresentation(title: .integrationReferenceDisplay(title: title)) }
    if case .imported = RecipeIntegrationReference(identifier: id) {
      return DisplayRepresentation(title: .integrationImportReferenceTitle)
    }
    return DisplayRepresentation(title: .integrationRecipeReferenceTitle)
  }
}

struct KitchenRecipeReferenceQuery: EntityQuery {
  func entities(for identifiers: [String]) async throws -> [KitchenRecipeReferenceEntity] {
    // Parameter resolution can happen before an authenticated perform().
    // Never reveal which references exist or expose their private contents here.
    identifiers.filter { RecipeIntegrationReference(identifier: $0) != nil }
      .map { KitchenRecipeReferenceEntity(id: $0) }
  }

  func suggestedEntities() async throws -> [KitchenRecipeReferenceEntity] { [] }
}

struct FindKitchenRecipesIntent: AppIntent {
  static let title: LocalizedStringResource = LocalizedStringResource("integration.find.title")
  static let description: IntentDescription? = IntentDescription(
    LocalizedStringResource("integration.find.description")
  )
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
  static let allowedExecutionTargets: IntentExecutionTargets = .main
  static let supportedModes: IntentModes = .background

  @Parameter(title: LocalizedStringResource("integration.text"))
  var text: String?

  @Parameter(title: LocalizedStringResource("integration.folder-id"))
  var folderID: String?

  @Parameter(title: LocalizedStringResource("integration.unfiled"), default: false)
  var unfiled: Bool

  @Parameter(title: LocalizedStringResource("integration.tag-ids"))
  var tagIDs: [String]?

  @Parameter(title: LocalizedStringResource("integration.untagged"), default: false)
  var untagged: Bool

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<[KitchenRecipeReferenceEntity]> {
    var criteria = RecipeFindCriteria(text: text ?? "", untagged: untagged)
    if let folderID {
      guard !unfiled, let id = UUID(uuidString: folderID) else {
        throw RecipeIntegrationFailure.invalidFilter
      }
      criteria.location = .folder(.init(rawValue: id))
    } else if unfiled { criteria.location = .unfiled }
    criteria.tags = Set(try (tagIDs ?? []).map {
      guard let id = UUID(uuidString: $0) else { throw RecipeIntegrationFailure.invalidFilter }
      return Tag.ID(rawValue: id)
    })
    let actions = try await RecipeIntegrationRuntime.shared.actions()
    let result = try actions.find(criteria, locale: systemContext.locale).map {
      KitchenRecipeReferenceEntity(id: RecipeIntegrationReference.recipe($0.id).identifier, title: $0.revision.title)
    }
    return .result(value: result)
  }
}

struct OpenKitchenRecipeIntent: AppIntent {
  static let title: LocalizedStringResource = LocalizedStringResource("integration.open.title")
  static let description: IntentDescription? = IntentDescription(
    LocalizedStringResource("integration.open.description")
  )
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
  static let allowedExecutionTargets: IntentExecutionTargets = .main
  static let supportedModes: IntentModes = .foreground(.immediate)

  @Parameter(title: LocalizedStringResource("integration.reference.title"))
  var reference: KitchenRecipeReferenceEntity

  @MainActor
  func perform() async throws -> some IntentResult {
    guard let reference = RecipeIntegrationReference(identifier: reference.id) else {
      throw RecipeIntegrationFailure.invalidReference
    }
    try await RecipeIntegrationRuntime.shared.open(reference)
    return .result()
  }
}

struct ImportKitchenRecipeURLIntent: AppIntent {
  static let title: LocalizedStringResource = LocalizedStringResource("integration.import.title")
  static let description: IntentDescription? = IntentDescription(
    LocalizedStringResource("integration.import.description")
  )
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
  static let allowedExecutionTargets: IntentExecutionTargets = .main
  static let supportedModes: IntentModes = .background

  @Parameter(title: LocalizedStringResource("integration.url"))
  var url: URL

  @Parameter(title: LocalizedStringResource("integration.automatic"), default: false)
  var automaticSave: Bool

  @Parameter(title: LocalizedStringResource("integration.request-id"))
  var requestID: String?

  private let invocationID = UUID()

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<KitchenRecipeReferenceEntity> & ProvidesDialog {
    let identity: UUID
    if let requestID {
      guard let parsed = UUID(uuidString: requestID) else { throw RecipeIntegrationFailure.invalidReference }
      identity = parsed
    } else { identity = invocationID }

    let actions = try await RecipeIntegrationRuntime.shared.actions()
    let result = try await actions.importURL(.init(id: identity, url: url, automaticSave: automaticSave))
    let reference: RecipeIntegrationReference
    let status: LocalizedStringResource
    switch result {
    case .saved(let returned): (reference, status) = (returned, .integrationSaved)
    case .review(let returned): (reference, status) = (returned, .integrationReview)
    case .publicationNeedsAttention(let returned): (reference, status) = (returned, .integrationPublicationFailed)
    }
    return .result(value: KitchenRecipeReferenceEntity(id: reference.identifier), dialog: IntentDialog(status))
  }
}

extension RecipeIntegrationFailure: LocalizedError {
  var errorDescription: String? { String(localized: message) }

  var message: LocalizedStringResource {
    switch self {
    case .libraryUnavailable: .integrationLibraryUnavailable
    case .needsSetup: .integrationNeedsSetup
    case .invalidReference: .integrationBadReference
    case .invalidFilter: .integrationBadFilter
    case .itemUnavailable: .integrationItemUnavailable
    case .draftVeto: .integrationDraftVeto
    case .windowUnavailable: .integrationWindowUnavailable
    case .conflictingImport: .integrationConflictingImport
    case .importUnavailable: .integrationImportUnavailable
    case .noCandidate: .integrationNoCandidate
    case .disallowedAddress: .integrationDisallowedAddress
    case .pageTooLarge: .integrationPageTooLarge
    case .unsupportedPage: .integrationUnsupportedPage
    case .network: .integrationNetwork
    }
  }
}
