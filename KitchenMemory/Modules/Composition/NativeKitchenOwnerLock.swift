// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Covers the native presentation without replacing its view tree or dismissing its sheets.
struct NativeKitchenOwnerLock: ViewModifier {
  let refresh: AppStoreRefresh?
  @Environment(\.locale) private var locale

  func body(content: Content) -> some View {
    let locked = refresh?.nativeOwnerIsAdmitted == false
    content.background {
      KitchenOwnerLockAnchor(surface: locked ? refresh.map { KitchenOwnerLockedView(refresh: $0, locale: locale) }
        : nil)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
  }
}

private struct KitchenOwnerLockedView: View {
  let refresh: AppStoreRefresh
  let locale: Locale
  @State private var checking = false

  var body: some View {
    ContentUnavailableView {
      Label(.kitchenOwnerLockedTitle, systemImage: "lock")
    } description: {
      Text(.kitchenOwnerLockedMessage)
    } actions: {
      Button(.actionTryAgain) {
        guard !checking else { return }
        checking = true
        Task {
          await refresh.revalidateOwner()
          checking = false
        }
      }
      .disabled(checking)
      .accessibilityIdentifier("retry-kitchen-owner")
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color("AppBackground").ignoresSafeArea())
    .environment(\.locale, locale)
  }
}

#if os(macOS)
private struct KitchenOwnerLockAnchor: NSViewRepresentable {
  let surface: KitchenOwnerLockedView?

  func makeNSView(context: Context) -> AnchorView { AnchorView() }
  func updateNSView(_ view: AnchorView, context: Context) { view.surface = surface }
  static func dismantleNSView(_ view: AnchorView, coordinator: ()) { view.surface = nil }

  final class AnchorView: NSView {
    var surface: KitchenOwnerLockedView? {
      didSet {
        if let surface { (cover?.contentView as? NSHostingView<KitchenOwnerLockedView>)?.rootView = surface }
        reconcile()
      }
    }
    private weak var sourceWindow: NSWindow?
    private weak var previousKeyWindow: NSWindow?
    private var cover: OwnerLockPanel?
    private var observers: [NSObjectProtocol] = []
    private var hiddenViews: [NSView: Bool] = [:]

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      removeCover(restoreKey: false)
      stopObserving()
      sourceWindow = window
      guard let window else { return }
      for name in [NSWindow.didUpdateNotification, NSWindow.didResizeNotification,
                   NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification] {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
          [weak self, weak window] event in
          let changed = event.object as? NSWindow
          MainActor.assumeIsolated {
            guard let window, let changed,
                  changed === window || changed.sheetParent === window || changed.parent === window,
                  changed !== self?.cover else { return }
            self?.reconcile()
          }
        })
      }
      reconcile()
    }

    private func reconcile() {
      guard let surface, let window = sourceWindow else { removeCover(); return }
      guard window.isVisible else { return }
      let attached = window.sheets + (window.childWindows ?? [])
      let coveredWindows = [window] + attached.filter { $0.isVisible && $0 !== cover }
      let frame = coveredWindows.reduce(window.frame) { $0.union($1.frame) }
      let level = coveredWindows.max { $0.level.rawValue < $1.level.rawValue }?.level ?? window.level
      for covered in coveredWindows {
        guard let view = covered.contentView, hiddenViews[view] == nil else { continue }
        hiddenViews[view] = view.isAccessibilityHidden()
        view.setAccessibilityHidden(true)
      }
      let key = coveredWindows.first(where: \.isKeyWindow)
      let panel: OwnerLockPanel
      if let cover {
        panel = cover
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if panel.level != level {
          panel.level = level
          panel.orderFront(nil)
        }
      } else {
        panel = OwnerLockPanel(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isExcludedFromWindowsMenu = true
        panel.hidesOnDeactivate = false
        panel.worksWhenModal = true
        panel.hasShadow = false
        panel.level = level
        panel.backgroundColor = .windowBackgroundColor
        panel.contentView = NSHostingView(rootView: surface)
        cover = panel
        window.addChildWindow(panel, ordered: .above)
        panel.orderFront(nil)
      }
      if let key, !panel.isKeyWindow {
        previousKeyWindow = key
        panel.makeKeyAndOrderFront(nil)
      }
    }

    private func removeCover(restoreKey: Bool = true) {
      for (view, wasHidden) in hiddenViews { view.setAccessibilityHidden(wasHidden) }
      hiddenViews.removeAll()
      guard let panel = cover else { return }
      let preferred = previousKeyWindow ?? sourceWindow?.attachedSheet ?? sourceWindow
      let wasKey = panel.isKeyWindow
      cover = nil
      previousKeyWindow = nil
      sourceWindow?.removeChildWindow(panel)
      panel.orderOut(nil)
      if restoreKey, wasKey, preferred?.isVisible == true { preferred?.makeKey() }
    }

    private func stopObserving() {
      for observer in observers { NotificationCenter.default.removeObserver(observer) }
      observers.removeAll()
    }

    isolated deinit { stopObserving() }
  }
}

private final class OwnerLockPanel: NSPanel {
  override var canBecomeKey: Bool { true }
}
#else
private struct KitchenOwnerLockAnchor: UIViewRepresentable {
  let surface: KitchenOwnerLockedView?

  func makeUIView(context: Context) -> AnchorView { AnchorView() }
  func updateUIView(_ view: AnchorView, context: Context) { view.surface = surface }
  static func dismantleUIView(_ view: AnchorView, coordinator: ()) { view.surface = nil }

  final class AnchorView: UIView {
    var surface: KitchenOwnerLockedView? { didSet { reconcile() } }
    private weak var sourceWindow: UIWindow?
    private weak var previousKeyWindow: UIWindow?
    private var sourceAccessibilityWasHidden = false
    private var cover: UIWindow?

    override func didMoveToWindow() {
      super.didMoveToWindow()
      if sourceWindow !== window {
        removeCover(restoreKey: false)
        sourceWindow = window
      }
      reconcile()
    }

    private func reconcile() {
      guard let surface, let sourceWindow, let scene = sourceWindow.windowScene else { removeCover(); return }
      if let controller = cover?.rootViewController as? UIHostingController<KitchenOwnerLockedView> {
        controller.rootView = surface
        return
      }
      let controller = UIHostingController(rootView: surface)
      let shield = UIWindow(windowScene: scene)
      previousKeyWindow = scene.windows.first(where: \.isKeyWindow) ?? sourceWindow
      sourceAccessibilityWasHidden = sourceWindow.accessibilityElementsHidden
      sourceWindow.accessibilityElementsHidden = true
      shield.windowLevel = .alert
      shield.backgroundColor = .systemBackground
      shield.accessibilityViewIsModal = true
      shield.rootViewController = controller
      cover = shield
      shield.makeKeyAndVisible()
      UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    private func removeCover(restoreKey: Bool = true) {
      guard let shield = cover else { return }
      let wasKey = shield.isKeyWindow
      let previous = previousKeyWindow
      cover = nil
      previousKeyWindow = nil
      sourceWindow?.accessibilityElementsHidden = sourceAccessibilityWasHidden
      shield.isHidden = true
      if restoreKey, wasKey, previous?.isHidden == false { previous?.makeKey() }
    }
  }
}
#endif
