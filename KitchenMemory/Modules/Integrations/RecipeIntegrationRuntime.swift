// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// Processes integrations inside the native app process, with one launch graph and
/// one navigation state. A background action never creates another library/store.
@MainActor
final class RecipeIntegrationRuntime {
  static let shared = RecipeIntegrationRuntime()
  weak var startup: AppStartupCoordinator?

#if os(macOS)
  let libraryWindows = NSHashTable<NSWindow>.weakObjects()
  var openLibraryWindow: (() -> Void)?
#endif

  func actions() async throws -> RecipeIntegrationActions {
#if os(iOS)
    guard UIApplication.shared.isProtectedDataAvailable else {
      throw RecipeIntegrationFailure.libraryUnavailable
    }
#endif
    guard let startup, let app = await startup.prepareForIntegration() else {
      throw RecipeIntegrationFailure.libraryUnavailable
    }
    try Task.checkCancellation()
    guard app.storeRefresh.validatedOwnerEpoch != nil else { throw RecipeIntegrationFailure.libraryUnavailable }
    return app.recipeIntegrations
  }

  func open(_ reference: RecipeIntegrationReference) async throws {
    let actions = try await actions()
#if os(macOS)
    let windows = libraryWindows.allObjects.filter { $0.isVisible || $0.isMiniaturized }
    let selected = windows.first(where: \.isKeyWindow)
      ?? windows.first(where: \.isMainWindow)
      ?? NSApp.orderedWindows.first(where: { ordered in windows.contains { $0 === ordered } })
      ?? windows.first
    guard selected != nil || openLibraryWindow != nil else {
      throw RecipeIntegrationFailure.windowUnavailable
    }
    try actions.open(reference)
    if let selected {
      if selected.isMiniaturized { selected.deminiaturize(nil) }
      selected.makeKeyAndOrderFront(nil)
    } else { openLibraryWindow?() }
    NSApp.activate()
#else
    // App Intents use the operating system's foreground scene activation.
    // Spotlight continuation is delivered to an existing or system-created scene.
    try actions.open(reference)
#endif
  }
}

#if os(macOS)
/// Registers only library windows, never Settings or the standalone import scene.
struct RecipeIntegrationWindowRegistration: NSViewRepresentable {
  @Environment(\.openWindow) private var openWindow

  func makeNSView(context: Context) -> Observer { Observer() }

  func updateNSView(_ view: Observer, context: Context) {
    let open = openWindow
    RecipeIntegrationRuntime.shared.openLibraryWindow = { open(id: RecipeLibraryCommands.windowID) }
  }

  final class Observer: NSView {
    private weak var registered: NSWindow?

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      let windows = RecipeIntegrationRuntime.shared.libraryWindows
      if let registered { windows.remove(registered) }
      if let window { windows.add(window) }
      registered = window
    }
  }
}
#endif
