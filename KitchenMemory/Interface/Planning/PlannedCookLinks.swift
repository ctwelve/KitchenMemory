// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI

/// Planning context and navigation supplied by the prepared scene.
@MainActor
struct PlannedCookLinks {
  let service: PlannedCooks
  let open: (PlannedCook.ID) -> Void
}

extension EnvironmentValues {
  @Entry var plannedCookLinks: PlannedCookLinks?
}
