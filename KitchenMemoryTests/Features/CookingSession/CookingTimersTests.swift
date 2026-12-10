// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
@testable import KitchenMemory
import XCTest

@MainActor
final class CookingTimersTests: XCTestCase {
  func testRejectedOwnerDefersPrivateElapsedAnnouncementWithoutConsumingIt() throws {
    let origin = Date(timeIntervalSince1970: 1_900_000_000)
    let timers = CookingTimers(store: VolatileCookingTimerStore(), alerts: InertCookingTimerAlerts())
    let timer = try XCTUnwrap(timers.start(name: "Private Recipe", duration: 30,
      sessionID: UUID(), instructionID: nil, now: origin))
    var admitted = false
    timers.announcementIsAllowed = { admitted }

    XCTAssertTrue(timers.takeNewlyElapsed(now: origin.addingTimeInterval(60)).isEmpty)
    admitted = true
    XCTAssertEqual(timers.takeNewlyElapsed(now: origin.addingTimeInterval(61)).map(\.id), [timer])
    XCTAssertTrue(timers.takeNewlyElapsed(now: origin.addingTimeInterval(62)).isEmpty)
  }

  func testDurableRunningAndPausedTimersSurviveReopenAndExpiryRetainsElapsedTime() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "Timers.json")
    let origin = Date(timeIntervalSince1970: 1_900_000_000)
    let sessionID = UUID()
    let instructionID = UUID()
    let store = CookingTimerFileStore(file: file)
    let opened = CookingTimers(store: store, alerts: InertCookingTimerAlerts())
    let bread = try XCTUnwrap(opened.start(name: " Bread ", duration: 90, sessionID: sessionID,
                                           instructionID: instructionID, now: origin))
    let tea = try XCTUnwrap(opened.start(name: "Tea", duration: 25, sessionID: sessionID,
                                         instructionID: nil, now: origin))
    XCTAssertTrue(opened.pause(bread, now: origin.addingTimeInterval(15.25)))

    let reopened = CookingTimers(store: CookingTimerFileStore(file: file), alerts: InertCookingTimerAlerts())
    let later = origin.addingTimeInterval(65)
    let retained = try XCTUnwrap(reopened.timers.first { $0.id == bread })
    XCTAssertEqual(retained.name, "Bread")
    XCTAssertEqual(retained.instructionID, instructionID)
    XCTAssertEqual(retained.originalDuration, 90)
    XCTAssertEqual(retained.status(at: later), .paused(74.75))
    XCTAssertEqual(reopened.timers.first { $0.id == tea }?.status(at: later), .elapsed(40))
    XCTAssertEqual(reopened.takeNewlyElapsed(now: later).map(\.id), [tea])
    XCTAssertTrue(reopened.takeNewlyElapsed(now: later.addingTimeInterval(1)).isEmpty)

    XCTAssertTrue(reopened.resume(bread, now: later))
    XCTAssertEqual(reopened.timers.first { $0.id == bread }?.status(at: later.addingTimeInterval(1)), .running(73.75))
    XCTAssertTrue(reopened.restart(bread, now: later))
    XCTAssertEqual(reopened.timers.first { $0.id == bread }?.status(at: later), .running(90))
    XCTAssertTrue(reopened.cancel(tea))
    let final = CookingTimers(store: store, alerts: InertCookingTimerAlerts())
    XCTAssertEqual(final.timers.map(\.id), [bread])
  }

  func testDeniedAlertsNeverDisableTimerAndReconciliationTracksAcceptedChanges() async throws {
    let origin = Date(timeIntervalSince1970: 1_900_000_000)
    let alerts = TimerAlertProbe()
    let timers = CookingTimers(store: VolatileCookingTimerStore(), alerts: alerts, clock: { origin })
    let session = UUID()

    XCTAssertNil(timers.start(name: "Bread", duration: 0, sessionID: session, instructionID: nil, now: origin))
    XCTAssertNil(timers.start(name: " ", duration: 30, sessionID: session, instructionID: nil, now: origin))
    let timerID = try XCTUnwrap(timers.start(name: "Bread", duration: 60, sessionID: session,
                                             instructionID: nil, now: origin))
    await timers.refreshAlerts()
    XCTAssertEqual(timers.alertAccess, .denied)
    XCTAssertEqual(alerts.desired, [])
    XCTAssertEqual(timers.timers.first?.status(at: origin), .running(60))

    await timers.requestAlertAccess()
    XCTAssertEqual(timers.alertAccess, .available)
    XCTAssertEqual(alerts.desired, [CookingTimerAlertRequest(id: timerID, deadline: origin.addingTimeInterval(60))])
    XCTAssertTrue(timers.pause(timerID, now: origin.addingTimeInterval(20)))
    await timers.refreshAlerts()
    XCTAssertEqual(alerts.desired, [])
    XCTAssertTrue(alerts.removed.contains(timerID))

    XCTAssertTrue(timers.resume(timerID, now: origin.addingTimeInterval(30)))
    await timers.refreshAlerts()
    XCTAssertEqual(alerts.desired, [CookingTimerAlertRequest(id: timerID, deadline: origin.addingTimeInterval(70))])
  }

  func testFailedWriteLeavesCountdownAndAlertUntilTheChangeIsAccepted() async throws {
    let origin = Date(timeIntervalSince1970: 1_900_000_000)
    let store = TimerStorageProbe()
    let alerts = TimerAlertProbe()
    alerts.permitted = true
    let timers = CookingTimers(store: store, alerts: alerts, clock: { origin })
    let timer = try XCTUnwrap(timers.start(name: "Bread", duration: 60,
      sessionID: UUID(), instructionID: nil, now: origin))
    await timers.refreshAlerts()

    var persistedAtRemoval: CookingTimer.Status?
    let pauseTime = origin.addingTimeInterval(20)
    alerts.onRemove = { persistedAtRemoval = (try? store.load())?.first?.status(at: pauseTime) }
    store.refusesWrites = true
    XCTAssertFalse(timers.pause(timer, now: pauseTime))
    XCTAssertTrue(timers.storageFailed)
    XCTAssertEqual(timers.timers.first?.status(at: pauseTime), .running(40))
    XCTAssertNil(persistedAtRemoval)
    XCTAssertEqual(alerts.desired, [CookingTimerAlertRequest(id: timer, deadline: origin.addingTimeInterval(60))])

    store.refusesWrites = false
    XCTAssertTrue(timers.pause(timer, now: pauseTime))
    XCTAssertFalse(timers.storageFailed)
    XCTAssertEqual(persistedAtRemoval, .paused(40))
    await timers.refreshAlerts()
    XCTAssertEqual(alerts.desired, [])
  }

  func testSchedulingFailureRetainsAcceptedTimerAndReopenSkipsExpiredAlert() async throws {
    let origin = Date(timeIntervalSince1970: 1_900_000_000)
    let store = VolatileCookingTimerStore()
    let alerts = TimerAlertProbe()
    alerts.permitted = true
    alerts.rejectsScheduling = true
    let timers = CookingTimers(store: store, alerts: alerts, clock: { origin })
    let timer = try XCTUnwrap(timers.start(name: "Bread", duration: 60,
      sessionID: UUID(), instructionID: nil, now: origin))
    await timers.refreshAlerts()
    XCTAssertTrue(timers.alertFailed)
    XCTAssertEqual(try store.load().map(\.id), [timer])
    XCTAssertEqual(timers.timers.first?.status(at: origin), .running(60))

    alerts.rejectsScheduling = false
    await timers.refreshAlerts()
    XCTAssertFalse(timers.alertFailed)
    XCTAssertEqual(alerts.desired, [CookingTimerAlertRequest(id: timer, deadline: origin.addingTimeInterval(60))])

    let reopened = CookingTimers(store: store, alerts: alerts, clock: { origin.addingTimeInterval(61) })
    await reopened.refreshAlerts()
    XCTAssertEqual(reopened.timers.first?.status(at: origin.addingTimeInterval(61)), .elapsed(1))
    XCTAssertEqual(alerts.desired, [])
  }

  func testHostedFinishAppliesOnlyExplicitTimerChoice() throws {
    for choice in [CookingTimerFinishChoice.keepRunning, .cancelRunning] {
      let app = try AppRuntime.testing(.init(library: .empty))
      let recipe = try app.libraryModel.library.create(from: .init(title: "Soup", ingredientLines: []))
      let model = app.sessionModel
      model.loadIfNeeded()
      XCTAssertTrue(model.start(from: recipe))
      let session = try XCTUnwrap(model.currentSession)
      let origin = Date(timeIntervalSince1970: 1_900_000_000)
      let timers = app.cookingTimers
      let active = try XCTUnwrap(timers.start(name: "Active", duration: 90, sessionID: session.id.rawValue,
        instructionID: nil, now: origin))
      let paused = try XCTUnwrap(timers.start(name: "Paused", duration: 90, sessionID: session.id.rawValue,
        instructionID: nil, now: origin))
      XCTAssertTrue(timers.pause(paused, now: origin))
      let elapsed = try XCTUnwrap(timers.start(name: "Elapsed", duration: 10, sessionID: session.id.rawValue,
        instructionID: nil, now: origin))
      let unrelated = try XCTUnwrap(timers.start(name: "Other", duration: 90, sessionID: UUID(),
        instructionID: nil, now: origin))

      choice.finish(sessionID: session.id.rawValue, timers: timers, now: origin.addingTimeInterval(15)) {
        XCTAssertTrue(model.finishCurrentSession())
      }

      guard case let .session(finished)? = try app.cookingSessions.session(id: session.id) else {
        XCTFail("Expected the accepted Finished Session")
        return
      }
      XCTAssertEqual(finished.lifecycle, .finished)
      let remaining = Set(timers.timers.map(\.id))
      var expected = Set([paused, elapsed, unrelated])
      if choice == .keepRunning { expected.insert(active) }
      XCTAssertEqual(remaining, expected)
    }
  }

  func testLocalFinishCancellationLeavesPausedElapsedAndOtherSessionTimersAlone() throws {
    let origin = Date(timeIntervalSince1970: 1_900_000_000)
    let timers = CookingTimers(store: VolatileCookingTimerStore(), alerts: InertCookingTimerAlerts())
    let session = UUID()
    let paused = try XCTUnwrap(timers.start(name: "Paused", duration: 90, sessionID: session,
                                            instructionID: nil, now: origin))
    XCTAssertTrue(timers.pause(paused, now: origin.addingTimeInterval(20)))
    let elapsed = try XCTUnwrap(timers.start(name: "Elapsed", duration: 15, sessionID: session,
                                             instructionID: nil, now: origin))
    let active = try XCTUnwrap(timers.start(name: "Active", duration: 90, sessionID: session,
                                            instructionID: UUID(), now: origin))
    let unrelated = try XCTUnwrap(timers.start(name: "Other", duration: 90, sessionID: UUID(),
                                               instructionID: nil, now: origin))

    let finish = origin.addingTimeInterval(40)
    XCTAssertEqual(timers.runningIDs(sessionID: session, now: finish), [active])
    XCTAssertTrue(timers.cancelRunning(sessionID: session, now: finish))
    XCTAssertEqual(Set(timers.timers.map(\.id)), [paused, elapsed, unrelated])
  }

  func testUnreadableFileIsNotReplacedByAnEmptyCollection() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "Timers.json")
    let original = Data("synthetic damaged timer file".utf8)
    try original.write(to: file)
    let alerts = TimerAlertProbe()
    let timers = CookingTimers(store: CookingTimerFileStore(file: file), alerts: alerts)
    XCTAssertTrue(timers.storageFailed)
    XCTAssertTrue(timers.storageNeedsRecovery)
    XCTAssertNil(timers.start(name: "Bread", duration: 10, sessionID: UUID(), instructionID: nil))
    XCTAssertFalse(timers.clear())
    await timers.refreshAlerts()
    XCTAssertNil(alerts.desired)
    XCTAssertEqual(try Data(contentsOf: file), original)
  }

  func testInstructionProgressNavigationAndRemoteFinishDoNotOwnTimerState() throws {
    let app = try AppRuntime.testing(.init(library: .empty))
    let recipe = try app.libraryModel.library.create(from: RecipeDraft(
      title: "Synthetic soup",
      instructionSections: [InstructionSection(steps: [InstructionStep(text: "Simmer")])]
    ))
    let model = app.sessionModel
    model.loadIfNeeded()
    XCTAssertTrue(model.start(from: recipe))
    let session = try XCTUnwrap(model.currentSession)
    let step = try XCTUnwrap(session.snapshot.instructionSections.first?.steps.first)
    let timers = app.cookingTimers
    let timer = try XCTUnwrap(timers.start(name: "Simmer", duration: 120, sessionID: session.id.rawValue,
                                           instructionID: step.id.rawValue))
    let before = timers.timers

    XCTAssertTrue(model.setInstruction(step.id, to: .completed))
    XCTAssertTrue(model.stopCurrentSession())
    XCTAssertTrue(model.resumeCurrentSession())
    XCTAssertTrue(model.leaveCurrentSession())
    let result = try app.cookingSessions.perform(.finish(.init(
      closureID: SessionClosure.ID(), sessionID: session.id, finishedAt: Date(), hasMeaningfulDraft: false
    )))
    guard case let .accepted(finished) = result else {
      XCTFail("Expected Finish to be accepted")
      return
    }
    XCTAssertEqual(finished.lifecycle, .finished)
    model.reload(preservingNavigation: true)
    XCTAssertEqual(timers.timers, before)
    XCTAssertEqual(timers.runningIDs(sessionID: session.id.rawValue), [timer])
  }
}

@MainActor
private final class TimerAlertProbe: CookingTimerAlerting {
  var permitted = false
  var desired: [CookingTimerAlertRequest]?
  var removed: Set<UUID> = []
  var rejectsScheduling = false
  var onRemove: (() -> Void)?

  func access() async -> CookingTimerAlertAccess { permitted ? .available : .denied }
  func requestAccess() async throws { permitted = true }
  func reconcile(_ desired: [CookingTimerAlertRequest], now: Date) async throws {
    if rejectsScheduling { throw CocoaError(.featureUnsupported) }
    self.desired = desired
  }
  func remove(_ ids: Set<UUID>) {
    removed.formUnion(ids)
    onRemove?()
  }
}

@MainActor
private final class TimerStorageProbe: CookingTimerStoring {
  var refusesWrites = false
  private var timers: [CookingTimer] = []

  func load() throws -> [CookingTimer] { timers }
  func save(_ timers: [CookingTimer]) throws {
    if refusesWrites { throw CocoaError(.fileWriteUnknown) }
    self.timers = timers
  }
}
