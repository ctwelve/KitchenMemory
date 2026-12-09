// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation

/// A photo inverse carries only metadata and references to previously secured exact bytes.
enum RecipeDraftPhotoChange: Codable, Sendable {
  typealias Attachment = RecipeDraftPhotoStore.Attachment
  typealias Gap = RecipeDraftHistoryPlacement<RecipeMedia.ID>
  case hero(before: Attachment?, after: Attachment?, removalGap: Gap?)
  case galleryAdd([Attachment], Gap)
  case galleryRemove(Attachment, Gap)
  case galleryMove(RecipeDraftListEdit<RecipeMedia>)

  var retainedKeys: Set<String> {
    let attachments: [Attachment]
    switch self {
    case .hero(let before, let after, _): attachments = [before, after].compactMap { $0 }
    case .galleryAdd(let retained, _): attachments = retained
    case .galleryRemove(let retained, _): attachments = [retained]
    case .galleryMove: attachments = []
    }
    return Set(attachments.compactMap(\.retainedKey))
  }

  private enum GalleryDelivery {
    case insertBatch
    case insertExact
    case removeBatch
    case removeExact
  }

  func apply(to session: inout RecipeEditSession, forward: Bool, store: RecipeDraftPhotoStore) -> Bool {
    var media = session.media ?? []
    do {
      switch self {
      case .hero(let before, let after, let removalGap):
        guard after != nil || removalGap != nil,
              try Self.applyHero(to: &media, from: forward ? before : after, to: forward ? after : before,
                                 removalGap: removalGap, store: store) else { return false }
      case .galleryAdd(let members, let gap):
        guard try Self.applyGallery(members, at: gap, delivery: forward ? .insertBatch : .removeBatch,
                                    media: &media, store: store) else { return false }
      case .galleryRemove(let member, let gap):
        guard try Self.applyGallery([member], at: gap, delivery: forward ? .removeExact : .insertExact,
                                    media: &media, store: store) else { return false }
      case .galleryMove(let move):
        var next = media.filter { $0.role == .gallery }
        guard move.apply(to: &next, forward: forward) else { return false }
        for (photo, index) in zip(next, media.indices.filter({ media[$0].role == .gallery })) { media[index] = photo }
      }
      session.media = media
      return true
    } catch { return false }
  }

  private static func applyHero(to media: inout [RecipeMedia], from expected: Attachment?, to next: Attachment?,
                                removalGap: Gap?, store: RecipeDraftPhotoStore) throws -> Bool {
    let positions = media.indices.filter { media[$0].role == .hero }
    if let expected {
      guard positions.count == 1, let index = positions.first, expected.matches(media[index]) else { return false }
      if let next {
        guard !media.contains(where: { $0.id == next.photo.id }) else { return false }
        media[index] = try store.restore(next)
      } else {
        if let removalGap {
          var remaining = media.map(\.id)
          remaining.remove(at: index)
          guard !remaining.contains(expected.photo.id), removalGap.index(in: remaining) == index else { return false }
        }
        media.remove(at: index)
      }
    } else {
      guard positions.isEmpty, let next, !media.contains(where: { $0.id == next.photo.id }) else { return false }
      let index: Int
      if let removalGap {
        guard let insertion = removalGap.index(in: media.map(\.id)) else { return false }
        index = insertion
      } else {
        index = media.endIndex
      }
      media.insert(try store.restore(next), at: index)
    }
    return true
  }

  private static func applyGallery(
    _ members: [Attachment], at gap: Gap, delivery: GalleryDelivery,
    media: inout [RecipeMedia], store: RecipeDraftPhotoStore
  ) throws -> Bool {
    let ids = Set(members.map(\.photo.id))
    guard !ids.isEmpty, ids.count == members.count else { return false }
    let gallery = media.filter { $0.role == .gallery }
    if delivery == .insertBatch || delivery == .insertExact {
      let galleryIDs = gallery.map(\.id)
      let placement = delivery == .insertBatch ? gap.indexAfterLeadingAnchor(in: galleryIDs) : gap.index(in: galleryIDs)
      guard !media.contains(where: { ids.contains($0.id) }), let insertion = placement else {
        return false
      }
      let indices = media.indices.filter { media[$0].role == .gallery }
      let afterGallery = indices.last.map { $0 + 1 } ?? media.count
      let start = indices.indices.contains(insertion) ? indices[insertion] : afterGallery
      let restored = try members.map(store.restore)
      media.insert(contentsOf: restored, at: start)
      return true
    }
    let matched = gallery.filter { ids.contains($0.id) }
    guard matched.count == members.count, zip(members, matched).allSatisfy({ $0.matches($1) }) else { return false }
    let retainedIDs = gallery.map(\.id).filter { !ids.contains($0) }
    let placement = delivery == .removeExact ? gap.index(in: retainedIDs) : gap.indexAfterLeadingAnchor(in: retainedIDs)
    guard let placement, Array(gallery.dropFirst(placement).prefix(members.count)) == matched else { return false }
    media.removeAll { ids.contains($0.id) }
    return true
  }
}

private extension RecipeDraftHistoryPlacement {
  /// A picker batch appended as one ordered block. Later appends can remain
  /// after it, but the accepted leading neighbor still has to anchor that block.
  func indexAfterLeadingAnchor(in ids: [ID]) -> Int? {
    guard let before else { return 0 }
    guard let index = ids.firstIndex(of: before), ids.lastIndex(of: before) == index else { return nil }
    return index + 1
  }
}

/// Staged in memory until the ordered host accepts the corresponding request.
/// It is never serialized into UndoKit as image bytes.
enum RecipeDraftPhotoPreparation {
  case hero(before: RecipeMedia?, after: RecipeMedia?)
  case galleryAdd([RecipeMedia])
  case galleryRemove(RecipeMedia)
  case galleryMove(RecipeMedia.ID, Int)

  init?(_ command: RecipeDraftPhotoCommand, from media: [RecipeMedia]) {
    switch command {
    case .replaceHero(let image):
      guard !image.isEmpty, media.filter({ $0.role == .hero }).count <= 1 else { return nil }
      self = .hero(before: media.first { $0.role == .hero }, after: RecipeMedia(role: .hero, imageData: image))
    case .removeHero:
      let heroes = media.filter { $0.role == .hero }
      guard heroes.count == 1, let hero = heroes.first else { return nil }
      self = .hero(before: hero, after: nil)
    case .addGallery(let images):
      let available = images.filter { !$0.isEmpty }
      guard !available.isEmpty else { return nil }
      self = .galleryAdd(available.map { RecipeMedia(role: .gallery, imageData: $0) })
    case .removeGallery(let id):
      guard let photo = media.first(where: { $0.role == .gallery && $0.id == id }) else { return nil }
      self = .galleryRemove(photo)
    case .moveGallery(let id, let offset):
      self = .galleryMove(id, offset)
    }
  }

  var action: RecipeDraftHistoryAction {
    switch self {
    case .hero(.none, _): .addHeroPhoto
    case .hero(_, .none): .removeHeroPhoto
    case .hero: .replaceHeroPhoto
    case .galleryAdd: .addGalleryPhotos
    case .galleryRemove: .removeGalleryPhoto
    case .galleryMove: .moveGalleryPhoto
    }
  }

  func prepare(in media: [RecipeMedia], store: RecipeDraftPhotoStore) throws -> RecipeDraftPhotoChange? {
    let gallery = media.filter { $0.role == .gallery }
    switch self {
    case .hero(let before, let after):
      let positions = media.indices.filter { media[$0].role == .hero }
      let current = positions.first.map { media[$0] }
      guard positions.count == (before == nil ? 0 : 1), before?.sameAuthoredPhoto(as: current) ?? true else {
        return nil
      }
      let removalGap = after == nil ? positions.first.map {
        RecipeDraftPhotoChange.Gap(around: media.map(\.id), at: $0)
      } : nil
      return .hero(before: try current.map(store.retain), after: try after.map(store.retain), removalGap: removalGap)
    case .galleryAdd(let photos):
      return .galleryAdd(try photos.map(store.retain), .init(gapIn: gallery.map(\.id), at: gallery.count))
    case .galleryRemove(let target):
      guard let index = gallery.firstIndex(where: { target.sameAuthoredPhoto(as: $0) }) else { return nil }
      return .galleryRemove(try store.retain(gallery[index]), .init(around: gallery.map(\.id), at: index))
    case .galleryMove(let id, let offset):
      return RecipeDraftListEdit.moving(id, by: offset, in: gallery).map(RecipeDraftPhotoChange.galleryMove)
    }
  }

  func fallback(draftID: UUID) -> RecipeDraftPhotoFallback? {
    switch self {
    case .hero(.some(let before), let after):
      RecipeDraftPhotoFallback(id: UUID(), draftID: draftID, original: before, replacement: after)
    case .galleryRemove(let original):
      RecipeDraftPhotoFallback(id: UUID(), draftID: draftID, original: original, replacement: nil)
    default: nil
    }
  }
}

extension RecipeMedia {
  func sameAuthoredPhoto(as candidate: Self?) -> Bool {
    guard let candidate else { return false }
    return id == candidate.id && role == candidate.role && assetName == candidate.assetName
      && accessibilityLabel == candidate.accessibilityLabel
  }
}
