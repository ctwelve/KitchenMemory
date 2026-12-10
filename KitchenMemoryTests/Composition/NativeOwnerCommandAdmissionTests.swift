// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

#if os(macOS)
import AppKit
import Foundation
import KitchenKit
@testable import KitchenMemory
import SwiftUI
import XCTest

@MainActor
final class NativeOwnerCommandAdmissionTests: XCTestCase {
  func testRejectedOwnerBlocksRetainedMenuActionsUntilSameGraphRecovers() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "NativeOwnerCommands").defaults
    let firstOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.native-owner-tests:first")
    let secondOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.native-owner-tests:second")
    var observedOwner = firstOwner
    let identity = try await KitchenOwnerIdentity.resolveCloudOwner(
      containerIdentifier: "iCloud.native-owner-tests", preferences: preferences,
      eligibilityStore: CloudOwnerEligibilityStore(directory: directory), ownerID: { observedOwner }
    )
    let app = try AppRuntime.testing(.init(kitchenOwner: identity))
    app.libraryModel.loadIfNeeded()
    app.sessionModel.loadIfNeeded()
    app.libraryModel.beginEditing()
    let editor = try XCTUnwrap(app.libraryModel.editor)
    editor.session.title = "An unsaved recipe"
    var openedWindows = 0
    let openWindow = { openedWindows += 1 }
    let retainedNew = try XCTUnwrap(RecipeLibraryCommands.resolveNewRecipeActions(
      app: app, focused: nil, libraryWindowPresent: false, openLibrary: openWindow))
    let retainedImport = try XCTUnwrap(RecipeLibraryCommands.resolveImportActions(
      app: app, focused: nil, libraryWindowPresent: false, openImport: openWindow))

    observedOwner = secondOwner
    await app.storeRefresh.revalidateOwner()

    XCTAssertNil(RecipeLibraryCommands.resolveNewRecipeActions(
      app: app, focused: nil, libraryWindowPresent: false, openLibrary: openWindow))
    XCTAssertNil(RecipeLibraryCommands.resolveImportActions(
      app: app, focused: retainedImport, libraryWindowPresent: true, openImport: openWindow))
    XCTAssertFalse(retainedNew.canPerform(.newRecipe))
    XCTAssertFalse(retainedNew.perform(.newRecipe))
    XCTAssertFalse(retainedImport.perform(.importRecipe))
    XCTAssertEqual(openedWindows, 0)
    XCTAssertIdentical(app.libraryModel.editor, editor)
    XCTAssertEqual(editor.session.title, "An unsaved recipe")

    observedOwner = firstOwner
    await app.storeRefresh.revalidateOwner()

    XCTAssertIdentical(app.libraryModel.editor, editor)
    XCTAssertTrue(retainedNew.canPerform(.newRecipe))
    XCTAssertTrue(retainedImport.canPerform(.importRecipe))
  }

  func testNativeLockKeepsTheAttachedSheetAndItsDirtyTextMounted() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString,
      directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let preferences = try makeTestUserDefaults(suiteNamePrefix: "NativeOwnerSheet").defaults
    let firstOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.native-owner-tests:first")
    let secondOwner = KitchenOwner.ID(rawValue: "cloudkit:iCloud.native-owner-tests:second")
    var observedOwner = firstOwner
    let identity = try await KitchenOwnerIdentity.resolveCloudOwner(
      containerIdentifier: "iCloud.native-owner-tests", preferences: preferences,
      eligibilityStore: CloudOwnerEligibilityStore(directory: directory), ownerID: { observedOwner }
    )
    let app = try AppRuntime.testing(.init(kitchenOwner: identity))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 300),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 180),
      styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    sheet.isReleasedWhenClosed = false
    defer {
      if window.attachedSheet === sheet { window.endSheet(sheet) }
      sheet.close()
      window.close()
    }
    let shell = NSHostingView(rootView: Color.clear.modifier(NativeKitchenOwnerLock(refresh: app.storeRefresh)))
    window.contentView = shell
    window.center()
    window.makeKeyAndOrderFront(nil)
    let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 180))
    editor.isRichText = false
    sheet.contentView = editor
    window.beginSheet(sheet, completionHandler: nil)
    XCTAssertTrue(sheet.makeFirstResponder(editor))
    editor.insertText("Dirty native text", replacementRange: NSRange(location: 0, length: 0))
    let selection = NSRange(location: 6, length: 6)
    editor.setSelectedRange(selection)

    observedOwner = secondOwner
    await app.storeRefresh.revalidateOwner()
    try await waitForLock(in: window, visible: true)

    let cover = try XCTUnwrap(lock(in: window))
    XCTAssertIdentical(cover.parent, window)
    XCTAssertTrue(cover.frame.contains(sheet.frame))
    XCTAssertGreaterThanOrEqual(cover.level.rawValue, sheet.level.rawValue)
    XCTAssertIdentical(window.contentView, shell)
    XCTAssertIdentical(window.attachedSheet, sheet)
    XCTAssertIdentical(sheet.contentView, editor)
    XCTAssertTrue(editor.isAccessibilityHidden())
    XCTAssertEqual(editor.string, "Dirty native text")
    XCTAssertEqual(editor.selectedRange(), selection)

    observedOwner = firstOwner
    await app.storeRefresh.revalidateOwner()
    try await waitForLock(in: window, visible: false)

    XCTAssertIdentical(window.attachedSheet, sheet)
    XCTAssertIdentical(sheet.firstResponder, editor)
    XCTAssertFalse(editor.isAccessibilityHidden())
    XCTAssertEqual(editor.string, "Dirty native text")
    XCTAssertEqual(editor.selectedRange(), selection)
  }

  private func lock(in window: NSWindow) -> NSPanel? {
    window.childWindows?.compactMap { $0 as? NSPanel }.first(where: \.isVisible)
  }

  private func waitForLock(in window: NSWindow, visible: Bool) async throws {
    for _ in 0..<100 {
      if (lock(in: window) != nil) == visible { return }
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTFail("The native owner lock did not update visibility")
  }
}
#endif
