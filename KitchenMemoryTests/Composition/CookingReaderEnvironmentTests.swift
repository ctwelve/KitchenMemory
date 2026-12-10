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

  func testNativeWindowsShareOnlyTheTimerCollectionOfTheirPreparedScope() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: root) }
    let owner = KitchenOwner.ID(rawValue: "window-owner")
    let kitchen = Kitchen.ID()
    let primary = LocalCookingWorkScope(ownerID: owner, storeID: "primary", kitchenID: kitchen, baseURL: root)
    let app = try AppRuntime.testing(.init(library: .empty,
      cookingTimerStore: CookingTimerFileStore(file: primary.timerFile)))
    let (first, firstCollection) = try await openTimerWindow(for: app)
    defer { first.close() }
    let (second, secondCollection) = try await openTimerWindow(for: app)
    defer { second.close() }
    let session = UUID()
    let origin = Date(timeIntervalSince1970: 1_900_000_000)
    let timer = try XCTUnwrap(firstCollection.start(name: "Soup", duration: 60,
      sessionID: session, instructionID: nil, now: origin))

    XCTAssertEqual(secondCollection.runningIDs(sessionID: session, now: origin), [timer])
    XCTAssertTrue(firstCollection.pause(timer, now: origin.addingTimeInterval(10)))
    XCTAssertEqual(secondCollection.timers.first?.status(at: origin.addingTimeInterval(12)), .paused(50))

    let isolatedScopes = [
      LocalCookingWorkScope(ownerID: .init(rawValue: "other-owner"), storeID: "primary",
                            kitchenID: kitchen, baseURL: root),
      LocalCookingWorkScope(ownerID: owner, storeID: "other", kitchenID: kitchen, baseURL: root),
      LocalCookingWorkScope(ownerID: owner, storeID: "primary", kitchenID: .init(), baseURL: root),
    ]
    for scope in isolatedScopes {
      let isolated = try AppRuntime.testing(.init(library: .empty,
        cookingTimerStore: CookingTimerFileStore(file: scope.timerFile)))
      let (window, collection) = try await openTimerWindow(for: isolated)
      defer { window.close() }
      XCTAssertTrue(collection.timers.isEmpty)
    }
    XCTAssertEqual(firstCollection.timers.map(\.id), [timer])
  }

  private func openTimerWindow(for app: PreparedApp) async throws -> (ReaderEnvironmentHost, CookingTimers) {
    let appeared = expectation(description: "Window received its prepared timer collection")
    var captured: CookingTimers?
    let window = try ReaderEnvironmentHost(AnyView(TimerEnvironmentProbe { value in
      guard captured == nil, let value else { return }
      captured = value
      appeared.fulfill()
    }.modifier(CookingTimerHost(timers: app.cookingTimers))))
    await fulfillment(of: [appeared], timeout: 3)
    do {
      return (window, try XCTUnwrap(captured))
    } catch {
      window.close()
      throw error
    }
  }
}

private struct TimerEnvironmentProbe: View {
  let capture: (CookingTimers?) -> Void
  @Environment(\.cookingTimers) private var timers

  var body: some View { Color.clear.frame(height: 80).onAppear { capture(timers) } }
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
