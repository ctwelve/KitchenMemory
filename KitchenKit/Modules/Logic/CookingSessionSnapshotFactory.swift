// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CryptoKit
import Foundation

struct CookingSessionSnapshotFactory {
  let encoding: any CookingSessionEncoding

  /// One admission boundary for both ordinary Start and atomic Planned Cook handoff.
  @MainActor
  func admitRoot(
    for intention: StartCookingSessionIntention,
    kitchenID: Kitchen.ID,
    revision: RecipeRevision,
    repository: any RecipeRepository
  ) throws -> CookingSessionRootEvidence {
    let choices = intention.componentWorkingRatios ?? []
    guard choices.count <= RecipeComponentResolver.maximumOccurrences
    else { throw CookingSessionLogicError.invalidIntention }
    var ratios: [[RecipeComponentLink.ID]: RationalQuantity] = [:]
    for value in choices {
      guard !value.path.isEmpty, value.path.count <= RecipeComponentResolver.maximumDepth,
            value.multiplier.normalized == value.multiplier,
            value.multiplier.numerator > 0, ratios.updateValue(value.multiplier, forKey: value.path) == nil
      else { throw CookingSessionLogicError.invalidIntention }
    }
    let result = RecipeComponentResolver(kitchenID: kitchenID, repository: repository)
      .resolve(revision, workingRatios: ratios)
    let unresolved = result.issues.compactMap { issue -> [RecipeComponentLink.ID]? in
      if case let .workingScaleRequired(path) = issue { return path }
      return nil
    }
    guard unresolved.count == result.issues.count else { throw RecipeComponentError.invalidGraph(result.issues) }
    guard Set(ratios.keys).isSubset(of: Set(result.occurrences.map(\.path))) else {
      throw CookingSessionLogicError.invalidIntention
    }
    let multiplier = intention.workingScale?.multiplier ?? .init(numerator: 1)
    let requests = result.occurrences.enumerated().compactMap { number, component -> RecipeComponentScaleRequest? in
      let canScale = component.ratio?.multiplied(by: multiplier) != nil
      guard unresolved.contains(component.path) || (unresolved.isEmpty && !canScale) else { return nil }
      return RecipeComponentScaleRequest(component: component, number: number + 1)
    }
    if !requests.isEmpty { throw RecipeComponentError.workingScalesRequired(requests) }
    guard result.issues.isEmpty else { throw RecipeComponentError.invalidGraph(result.issues) }
    return try root(for: intention, kitchenID: kitchenID, revision: revision, components: result.occurrences)
  }

  func root(
    for intention: StartCookingSessionIntention,
    kitchenID: Kitchen.ID,
    revision: RecipeRevision,
    components: [ResolvedRecipeComponent] = []
  ) throws -> CookingSessionRootEvidence {
    guard !intention.sessionID.rawValue.isZero,
          !kitchenID.rawValue.isZero,
          !intention.recipeID.rawValue.isZero,
          !intention.recipeRevisionID.rawValue.isZero,
          intention.startedAt != .distantPast,
          !revision.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          scaleIsValid(intention.workingScale, for: revision)
    else { throw CookingSessionLogicError.insufficientSnapshot }

    let expansion = try CookingSessionComponentExpansion(sessionID: intention.sessionID, components: components)
    var snapshot = ExecutionSnapshot(
      title: revision.title,
      summary: revision.summary,
      contentLanguage: revision.contentLanguage,
      authorName: revision.authorName,
      source: revision.source,
      baseYield: revision.recipeYield,
      prepDuration: revision.prepDuration,
      cookDuration: revision.cookDuration,
      totalDuration: revision.totalDuration,
      equipment: revision.equipment,
      ingredientSections: try expansion.ingredients(of: revision),
      instructionSections: try expansion.instructions(of: revision),
      media: media(revision, sessionID: intention.sessionID),
      components: expansion.groups
    )
    snapshot.componentWorkingRatios = intention.componentWorkingRatios
    guard IngredientAlternativeOptions.accepts(intention.alternativeSelections, for: snapshot.ingredientAlternatives)
    else { throw CookingSessionLogicError.insufficientSnapshot }
    snapshot.initialWorkingScale = workingScale(
      snapshot: snapshot, scale: intention.workingScale, alternativeSelections: intention.alternativeSelections
    )
    let encoded: EncodedSessionValue
    do {
      encoded = try encoding.snapshot(snapshot)
    } catch {
      throw CookingSessionLogicError.encodingFailed
    }
    return CookingSessionRootEvidence(
      id: intention.sessionID,
      kitchenID: kitchenID,
      recipeID: intention.recipeID,
      recipeRevisionID: intention.recipeRevisionID,
      startedAt: intention.startedAt,
      snapshotFormatVersion: encoded.formatVersion,
      snapshotData: encoded.data,
      snapshotDigest: encoded.digest
    )
  }

  private func media(
    _ revision: RecipeRevision,
    sessionID: CookingSession.ID
  ) -> [SessionMediaReference] {
    revision.media.map { item in
      SessionMediaReference(
        id: .init(rawValue: derivedID(
          namespace: sessionID.rawValue,
          kind: "media",
          source: item.id.rawValue
        )),
        sourceMediaID: item.id,
        role: item.role,
        accessibilityDescription: item.accessibilityLabel
      )
    }
  }

  private func workingScale(
    snapshot: ExecutionSnapshot, scale: RecipeScale?,
    alternativeSelections: [IngredientAlternativeSelection]?
  ) -> SessionWorkingScale {
    let unit = RationalQuantity(numerator: 1)
    // Unit scaling always succeeds and doesn't invent an absent authored yield.
    let working = scale ?? RecipeScale(baseYield: unit, workingYield: unit)
    var yield = snapshot.baseYield
    if let scale {
      yield?.quantity = QuantityExpression(kind: .exact, lowerBound: scale.workingYield)
    }
    let quantities = snapshot.ingredientSections.flatMap(\.ingredients).compactMap { ingredient
      -> SessionIngredientQuantity? in
      let selected: RecipeIngredient
      if let working, scale != nil || ingredient.componentID != nil {
        selected = snapshot.scaledIngredient(ingredient, using: working).ingredient
      } else {
        selected = ingredient.value
      }
      return selected.quantity.map { .init(ingredientID: ingredient.id, quantity: $0) }
    }
    return SessionWorkingScale(
      workingYield: yield, exactScale: working?.multiplier ?? unit, quantities: quantities,
      alternativeSelections: alternativeSelections
    )
  }

  private func scaleIsValid(_ scale: RecipeScale?, for revision: RecipeRevision) -> Bool {
    guard let scale else { return true }
    return revision.recipeYield?.scalingBases.contains {
      $0.quantity == scale.baseYield
    } == true
  }
}

// Session-owned child identities must survive a retry with the same root ID;
// generating fresh UUIDs here would turn an accepted retry into a root collision.
func derivedID(namespace: UUID, kind: String, source: UUID) -> UUID {
  var input = Data()
  var namespaceBytes = namespace.uuid
  var sourceBytes = source.uuid
  withUnsafeBytes(of: &namespaceBytes) { input.append(contentsOf: $0) }
  input.append(contentsOf: kind.utf8)
  withUnsafeBytes(of: &sourceBytes) { input.append(contentsOf: $0) }
  var bytes = Array(SHA256.hash(data: input).prefix(16))
  bytes[6] = (bytes[6] & 0x0F) | 0x80
  bytes[8] = (bytes[8] & 0x3F) | 0x80
  return UUID(uuid: (
    bytes[0], bytes[1], bytes[2], bytes[3],
    bytes[4], bytes[5], bytes[6], bytes[7],
    bytes[8], bytes[9], bytes[10], bytes[11],
    bytes[12], bytes[13], bytes[14], bytes[15]
  ))
}

private extension UUID {
  var isZero: Bool {
    self == UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
  }
}
