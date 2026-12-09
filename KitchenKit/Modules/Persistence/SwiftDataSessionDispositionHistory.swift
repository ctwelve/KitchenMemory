// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftData

extension SwiftDataRecipeOrganizationRepository: SessionHistoryRepository {
  public func prepareHistoryDisposition(
    _ sessionID: CookingSession.ID, deleting: Bool, intentionID: UUID,
    observedDeletionIDs: [SessionDeletion.ID], in scope: RecipeOrganizationHistoryScope
  ) throws -> RecipeOrganizationHistoryChange? {
    let context = ModelContext(container)
    try validateHistoryScope(scope, context: context)
    let (evidence, session) = try readableHistorySession(sessionID, scope: scope, context: context)
    guard (session.disposition == .ordinary) == deleting else { return nil }
    let observed = observedDeletionIDs.sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }
    guard deleting ? observed.isEmpty : observed == unresolvedDispositionEvidence(evidence).map(\.id) else {
      throw RecipeOrganizationHistoryError.ineligible
    }
    return .init(sessionDisposition: SessionDispositionHistoryChange(id: intentionID, sessionID: sessionID,
      recipeID: evidence.roots[0].recipeID, deleting: deleting, observedDeletionIDs: observed,
      baseline: try sessionHistoryWitness(evidence), stage: .boundary))
  }

  public func historyHasAdoptedDisposition(
    _ receipt: RecipeOrganizationHistoryReceipt, generation: UUID, in scope: RecipeOrganizationHistoryScope
  ) throws -> Bool {
    guard receipt.delivery.scope == scope else { throw RecipeOrganizationHistoryError.invalidScope }
    return try historyReceipts(in: scope.kitchenID, context: ModelContext(container)).contains {
      $0.delivery.scope == scope && $0.delivery.token.generation == generation
        && $0.delivery.change.sessionDisposition?.stage == .adoption(receipt.delivery.token)
    }
  }

  func sessionDispositionRetiredGeneration(
    _ scope: RecipeOrganizationHistoryScope, generation: UUID, receipts: [RecipeOrganizationHistoryReceipt]
  ) -> Bool {
    receipts.contains {
      $0.delivery.scope == scope && $0.delivery.token.generation == generation
        && $0.delivery.change.sessionDisposition?.stage == .boundary
    }
  }

  func prepareDispositionEvidence(
    _ change: SessionDispositionHistoryChange, token: OrganizationHistoryToken, command: RecipeOrganizationCommand,
    evidence: SessionEvidence, receipts: [RecipeOrganizationHistoryReceipt]
  ) throws -> SessionDispositionHistoryEvidence {
    if case .adoption = change.stage { return .adoption }
    let factory = CookingSessionDispositionFactory(commands: CookingSessionCommandFactory(
      encoding: CanonicalCookingSessionEncoding()))
    if change.deleting {
      let marker = try factory.deletion(intention: .init(deletionID: .init(rawValue: change.evidenceID(for: token)),
        sessionID: change.sessionID, deletedAt: command.authoredAt), kitchenID: command.kitchenID, evidence: evidence)
      return .delete(sessionHeads: marker.sessionHeadsData, dispositionHeads: marker.dispositionHeadsData)
    }
    let unresolved = unresolvedDispositionEvidence(evidence)
    let consent = change.stage == .boundary ? change.observedDeletionIDs
      : compensationDeletionIDs(change, token: token, receipts: receipts)
    guard !consent.isEmpty, unresolved.map(\.id) == consent else { throw RecipeOrganizationHistoryError.ineligible }
    let intention = RestoreCookingSessionIntention(id: .init(rawValue: change.evidenceID(for: token)),
      sessionID: change.sessionID, restoredAt: command.authoredAt, observedDeletionIDs: consent)
    let markers = try factory.restorations(intention: intention, kitchenID: command.kitchenID,
      deletions: unresolved, evidence: evidence)
    guard let first = markers.first else { throw RecipeOrganizationHistoryError.ineligible }
    return .restore(deletionIDs: consent, dispositionHeads: first.dispositionHeadsData)
  }

  func applyDispositionHistory(
    _ delivery: RecipeOrganizationHistoryDelivery, evidence: inout SessionEvidence, session: CookingSessionProjection,
    receipts: [RecipeOrganizationHistoryReceipt], context: ModelContext
  ) throws {
    guard let change = delivery.change.sessionDisposition, let frozen = delivery.sessionDispositionEvidence,
          delivery.sessionFact == nil else {
      throw RecipeOrganizationHistoryError.invalidEvidence
    }
    if case let .adoption(originalToken) = change.stage {
      try validateDispositionAdoption(change, token: originalToken, delivery: delivery,
        frozen: frozen, receipts: receipts)
      return
    }
    guard (session.disposition == .ordinary) == change.deleting,
          try prepareDispositionEvidence(change, token: delivery.token, command: delivery.command,
            evidence: evidence, receipts: receipts) == frozen else {
      throw RecipeOrganizationHistoryError.ineligible
    }
    let transaction = try dispositionTransaction(frozen, id: change.evidenceID(for: delivery.token),
      delivery: delivery, evidence: &evidence)
    guard case let .session(after) = SessionEvidenceProjector.project(evidence),
          after.lifecycle == session.lifecycle, (after.disposition != .ordinary) == change.deleting else {
      throw RecipeOrganizationHistoryError.ineligible
    }
    let records = try transaction.records()
    try records.validateForPersistence()
    SwiftDataCookingSessionRepository(context: context).insert(records)
  }

  private func dispositionTransaction(
    _ frozen: SessionDispositionHistoryEvidence, id: UUID,
    delivery: RecipeOrganizationHistoryDelivery, evidence: inout SessionEvidence
  ) throws -> CookingSessionTransaction {
    let now = delivery.command.authoredAt
    switch frozen {
    case let .delete(sessionHeads, dispositionHeads):
      guard !evidence.deletions.contains(where: { $0.id.rawValue == id }) else {
        throw RecipeOrganizationHistoryError.ineligible
      }
      let marker = SessionDeletionEvidence(id: .init(rawValue: id), sessionID: evidence.sessionID,
        kitchenID: delivery.scope.kitchenID, deletedAt: now,
        sessionHeadsFormatVersion: CausalHeadsCodec.formatVersion, sessionHeadsData: sessionHeads,
        dispositionHeadsFormatVersion: 1, dispositionHeadsData: dispositionHeads)
      evidence.deletions.append(marker)
      return .delete(marker)
    case let .restore(ids, heads):
      let factory = CookingSessionDispositionFactory(commands: CookingSessionCommandFactory(
        encoding: CanonicalCookingSessionEncoding()))
      let markers = ids.map { deletionID in
        SessionDeletionResolutionEvidence(id: factory.resolutionID(commandID: .init(rawValue: id),
          deletionID: deletionID), deletionID: deletionID, sessionID: evidence.sessionID,
          kitchenID: delivery.scope.kitchenID, restoredAt: now,
          dispositionHeadsFormatVersion: CausalHeadsCodec.formatVersion, dispositionHeadsData: heads)
      }
      guard !evidence.restorations.contains(where: { existing in markers.contains { $0.id == existing.id } }) else {
        throw RecipeOrganizationHistoryError.ineligible
      }
      evidence.restorations.append(contentsOf: markers)
      return .restore(markers)
    case .adoption:
      throw RecipeOrganizationHistoryError.invalidEvidence
    }
  }

  private func validateDispositionAdoption(
    _ change: SessionDispositionHistoryChange, token: OrganizationHistoryToken,
    delivery: RecipeOrganizationHistoryDelivery, frozen: SessionDispositionHistoryEvidence,
    receipts: [RecipeOrganizationHistoryReceipt]
  ) throws {
    guard frozen == .adoption, token.generation != delivery.token.generation,
          let original = receipts.first(where: { $0.delivery.token == token && $0.delivery.scope == delivery.scope }),
          let boundary = original.delivery.change.sessionDisposition, boundary.stage == .boundary,
          boundary.adopting(original) == change,
          !receipts.contains(where: { $0.delivery.change.sessionDisposition?.stage == .adoption(token) }),
          delivery.beforeWitness == original.afterWitness else { throw RecipeOrganizationHistoryError.ineligible }
  }

  private func compensationDeletionIDs(
    _ change: SessionDispositionHistoryChange, token: OrganizationHistoryToken,
    receipts: [RecipeOrganizationHistoryReceipt]
  ) -> [SessionDeletion.ID] {
    guard let latest = receipts.filter({ $0.delivery.token.scope == token.scope
      && $0.delivery.token.generation == token.generation
      && $0.delivery.change.sessionDisposition?.id == change.id }).max(by: {
        $0.delivery.token.sequence < $1.delivery.token.sequence
      }), let disposition = latest.delivery.change.sessionDisposition, disposition.deleting else { return [] }
    if case .adoption = disposition.stage { return [.init(rawValue: disposition.id)] }
    return [.init(rawValue: disposition.evidenceID(for: latest.delivery.token))]
  }

  private func unresolvedDispositionEvidence(_ evidence: SessionEvidence) -> [SessionDeletionEvidence] {
    let resolved = Set(evidence.restorations.map(\.deletionID))
    return IdentityCollection.stableUnique(evidence.deletions, id: \.id).filter { !resolved.contains($0.id) }
      .sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }
  }
}
