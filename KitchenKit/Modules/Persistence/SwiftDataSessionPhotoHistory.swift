// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import SwiftData

extension SwiftDataRecipeOrganizationRepository: SessionPhotoHistoryRepository {
  public func prepareHistoryPhoto(_ sessionID: CookingSession.ID, operation: SessionPhotoHistoryOperation,
                                  in scope: RecipeOrganizationHistoryScope) throws -> RecipeOrganizationHistoryChange? {
    let context = ModelContext(container)
    try validateHistoryScope(scope, context: context)
    let (evidence, session) = try entryEditableHistorySession(sessionID, scope: scope, context: context)
    let baseline = try sessionHistoryWitness(evidence)
    let recipeID = evidence.roots[0].recipeID
    let change: SessionPhotoHistoryChange
    switch operation {
    case let .attach(batch):
      guard batch.sessionID == sessionID, !batch.photos.isEmpty, batch.phase != .detached,
            Set(batch.photos.map(\.id)).count == batch.photos.count else {
        throw RecipeOrganizationHistoryError.ineligible
      }
      change = .init(sessionID: sessionID, recipeID: recipeID,
        before: batch.photos.map { .init(id: $0.id, photo: nil) },
        after: batch.photos.map { .init(id: $0.id, photo: $0) },
        baseline: baseline, name: "session-photo-attach", batchID: batch.id, batchDate: batch.authoredAt)
    case let .revise(id, caption, target):
      let before = try presentPhoto(id, session: session)
      var after = before
      after.caption = caption
      after.target = target
      guard after != before else { return nil }
      let name = target != before.target ? "session-photo-target" : "session-photo-caption"
      change = .init(sessionID: sessionID, recipeID: recipeID, before: [.init(id: id, photo: before)],
        after: [.init(id: id, photo: after)], baseline: baseline, name: name, batchID: nil, batchDate: nil)
    case let .withdraw(id):
      let before = try presentPhoto(id, session: session)
      change = .init(sessionID: sessionID, recipeID: recipeID, before: [.init(id: id, photo: before)],
        after: [.init(id: id, photo: nil)], baseline: baseline, name: "session-photo-withdraw",
        batchID: nil, batchDate: nil)
    }
    return .init(sessionPhoto: change)
  }

  private func presentPhoto(_ id: SessionPhoto.ID, session: CookingSessionProjection) throws -> SessionPhoto {
    guard let photo = session.photos.first(where: { $0.id == id }) else {
      throw RecipeOrganizationHistoryError.ineligible
    }
    return photo
  }

  func photoHistoryMeaning(_ change: SessionPhotoHistoryChange) -> SessionFactDescription {
    let effect: SessionPhotoOperation = change.batchID == nil
      ? .change(change.after) : .attach(change.after.compactMap(\.photo))
    return SessionFactDescription(kind: .sessionPhoto, payload: .sessionPhoto(effect), target: nil)
  }

  func validatePhotoHistory(_ delivery: RecipeOrganizationHistoryDelivery, photos: [SessionPhotoInput],
                            session: CookingSessionProjection, receipts: [RecipeOrganizationHistoryReceipt],
                            context: ModelContext) throws {
    guard let change = delivery.change.sessionPhoto, !change.before.isEmpty,
          change.before.map(\.id) == change.after.map(\.id),
          Set(change.after.map(\.id)).count == change.after.count else {
      throw RecipeOrganizationHistoryError.invalidEvidence
    }
    if change.batchID != nil {
      guard change.batchDate == delivery.command.authoredAt, !photos.isEmpty,
            photos.map(\.photo) == change.after.compactMap(\.photo),
            photos.count == change.after.count, change.before.allSatisfy({ $0.photo == nil }) else {
        throw RecipeOrganizationHistoryError.invalidEvidence
      }
    } else if !photos.isEmpty { throw RecipeOrganizationHistoryError.invalidEvidence }
    for (before, after) in zip(change.before, change.after) {
      guard !session.conflicts.contains(where: {
        if case let .photo(id, _, _) = $0 { return id == before.id }
        return false
      }), session.photos.first(where: { $0.id == before.id }) == before.photo else {
        throw RecipeOrganizationHistoryError.ineligible
      }
      if before.photo == nil, let restored = after.photo, change.batchID == nil {
        try requirePhotoWithdrawal(restored, delivery: delivery, receipts: receipts, context: context)
      }
    }
  }

  private func requirePhotoWithdrawal(_ photo: SessionPhoto, delivery: RecipeOrganizationHistoryDelivery,
                                      receipts: [RecipeOrganizationHistoryReceipt], context: ModelContext) throws {
    let previous = receipts.filter {
      $0.delivery.scope == delivery.scope && $0.delivery.token.generation == delivery.token.generation
        && $0.delivery.change.sessionPhoto?.sessionID == delivery.change.sessionID
        && $0.delivery.change.sessionPhoto?.after.contains(where: { $0.id == photo.id }) == true
    }.max { $0.delivery.token.sequence < $1.delivery.token.sequence }
    guard let withdrawn = previous?.delivery.change.sessionPhoto?.after.first(where: { $0.id == photo.id }),
          withdrawn.photo == nil, let sessionID = delivery.change.sessionID,
          try SwiftDataCookingSessionRepository(context: context).photoBytes(
            kitchenID: delivery.scope.kitchenID, sessionID: sessionID, photo: photo) != nil else {
      throw RecipeOrganizationHistoryError.ineligible
    }
  }
}
