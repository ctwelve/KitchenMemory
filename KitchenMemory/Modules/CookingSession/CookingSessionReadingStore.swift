// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation

extension DefaultsCookingSessionPresentationStore {
  static let readingPreferencesKey = "cookingSessions.readingPreferences"

  /// Reading preferences share the presentation scope and have their own local value.
  var readingPreferences: [CookingSessionReadingPreference] {
    get {
      guard let data = defaults.data(forKey: storageKey(Self.readingPreferencesKey)) else { return [] }
      return (try? PropertyListDecoder().decode([CookingSessionReadingPreference].self, from: data)) ?? []
    }
    set {
      let key = storageKey(Self.readingPreferencesKey)
      guard !newValue.isEmpty else {
        defaults.removeObject(forKey: key)
        return
      }
      guard let data = try? PropertyListEncoder().encode(newValue) else {
        preconditionFailure("Cooking Session reading preferences must remain encodable")
      }
      defaults.set(data, forKey: key)
    }
  }
}
