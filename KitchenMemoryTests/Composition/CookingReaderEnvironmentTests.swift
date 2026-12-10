// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import KitchenKit
import SwiftUI
@testable import KitchenMemory
import XCTest

@MainActor
final class CookingReaderEnvironmentTests: XCTestCase {
  func testNativeReaderRetainsTheSceneHistoryCaptionPlanAndRefreshOwners() async throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: .init(title: "Soup", ingredientLines: []))
    app.sessionModel.loadIfNeeded()
    XCTAssertTrue(app.sessionModel.start(from: recipe))
    let session = try XCTUnwrap(app.sessionModel.currentSession)
    let history = app.organizationHistory.presentation(for: UUID())
    let captions = SessionPhotoCaptionDrafts()
    let appeared = expectation(description: "Content mounted inside the native reader")
    var captured: ReaderEnvironmentSnapshot?
    let reader = OrganizationHistoryNativeHost(history: history) {
      CookingSessionReadingSurface(model: app.sessionModel, session: session,
        layoutMode: .regular, context: {
          DeferredReaderEnvironmentProbe { value in
            if captured == nil { captured = value; appeared.fulfill() }
          }
        })
        .environment(\.organizationHistory, history)
        .environment(\.plannedCookLinks, .init(service: app.plannedCooks, open: { _ in }))
    }
    .environment(\.sessionPhotoCaptions, captions)
    .environment(\.storeRefresh, app.storeRefresh)
    let host = try ReaderEnvironmentHost(AnyView(reader))
    defer { host.close() }
    await fulfillment(of: [appeared], timeout: 3)

    XCTAssertTrue(captured?.history === history)
    XCTAssertTrue(captured?.captions === captions)
    XCTAssertTrue(captured?.plans?.service === app.plannedCooks)
    XCTAssertTrue(captured?.refresh === app.storeRefresh)
  }
}

private struct ReaderEnvironmentSnapshot {
  let history: OrganizationHistoryPresentation?
  let captions: SessionPhotoCaptionDrafts?
  let plans: PlannedCookLinks?
  let refresh: AppStoreRefresh?
}

private struct DeferredReaderEnvironmentProbe: View {
  let capture: (ReaderEnvironmentSnapshot) -> Void
  var body: some View { ReaderEnvironmentProbe(capture: capture) }
}

private struct ReaderEnvironmentProbe: View {
  let capture: (ReaderEnvironmentSnapshot) -> Void
  @Environment(\.organizationHistory) private var history
  @Environment(\.sessionPhotoCaptions) private var captions
  @Environment(\.plannedCookLinks) private var plans
  @Environment(\.storeRefresh) private var refresh

  var body: some View {
    Color.clear.frame(height: 80).onAppear {
      capture(.init(history: history, captions: captions, plans: plans, refresh: refresh))
    }
  }
}

#if os(macOS)
import AppKit

@MainActor
private final class ReaderEnvironmentHost {
  private let window: NSWindow
  init(_ content: AnyView) throws {
    let hosting = NSHostingView(rootView: content)
    hosting.frame = NSRect(x: 0, y: 0, width: 400, height: 250)
    window = NSWindow(contentRect: hosting.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.makeKeyAndOrderFront(nil)
    hosting.layoutSubtreeIfNeeded()
  }
  func close() { window.close() }
}
#else
import UIKit

@MainActor
private final class ReaderEnvironmentHost {
  private let window: UIWindow
  private let controller: UIHostingController<AnyView>
  init(_ content: AnyView) throws {
    controller = UIHostingController(rootView: content)
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    window = UIWindow(windowScene: scene)
    window.rootViewController = controller
    window.makeKeyAndVisible()
    controller.view.layoutIfNeeded()
  }
  func close() { window.isHidden = true }
}
#endif
