import Foundation
import XCTest
@testable import Onye

final class LocalListenEventsTests: XCTestCase {
    private func defaults() throws -> UserDefaults {
        let name = "Onye.LocalListenEventsTests.\(UUID().uuidString)"
        let value = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { value.removePersistentDomain(forName: name) }
        return value
    }
    private func event(_ filename: String = "song.mp3", time: Double = 100) -> LocalListenEvent {
        LocalListenEvent(id: UUID(), filename: filename, timestamp: time)
    }

    func testOptInRecordClearAndDisable() throws {
        let store = try defaults()
        XCTAssertEqual(LocalListenEvents.read(store), .disabled)
        XCTAssertTrue(LocalListenEvents.write([], expected: .disabled, defaults: store))
        let one = event()
        let updated = try XCTUnwrap(LocalListenEvents.adding(one, to: []))
        XCTAssertTrue(LocalListenEvents.write(updated, expected: .enabled([]), defaults: store))
        XCTAssertEqual(LocalListenEvents.read(store), .enabled([one]))
        XCTAssertTrue(LocalListenEvents.write([], expected: .enabled([one]), defaults: store))
        XCTAssertTrue(LocalListenEvents.disable(expected: [], defaults: store))
        XCTAssertEqual(LocalListenEvents.read(store), .disabled)
    }
    func testInvalidDataNeverOverwrittenOrDisabled() throws {
        let store = try defaults()
        store.set("not data", forKey: LocalListenEvents.key)
        XCTAssertEqual(LocalListenEvents.read(store), .invalid)
        XCTAssertFalse(LocalListenEvents.write([], expected: .disabled, defaults: store))
        XCTAssertFalse(LocalListenEvents.disable(expected: [], defaults: store))
        XCTAssertEqual(store.string(forKey: LocalListenEvents.key), "not data")
    }
    func testStaleConfirmationDoesNotEraseNewEvent() throws {
        let store = try defaults()
        let old = event("old.mp3"), new = event("new.mp3")
        XCTAssertTrue(LocalListenEvents.write([old], expected: .disabled, defaults: store))
        XCTAssertTrue(LocalListenEvents.write([new, old], expected: .enabled([old]), defaults: store))
        XCTAssertFalse(LocalListenEvents.write([], expected: .enabled([old]), defaults: store))
        XCTAssertFalse(LocalListenEvents.disable(expected: [old], defaults: store))
        XCTAssertEqual(LocalListenEvents.read(store), .enabled([new, old]))
    }
    func testRetentionDropsOldestInsertionNotTimestamp() throws {
        let events = (0..<LocalListenEvents.maximumEvents).map { event("\($0).mp3", time: Double($0)) }
        let new = event("new.mp3", time: 1)
        let result = try XCTUnwrap(LocalListenEvents.adding(new, to: events))
        XCTAssertEqual(result.count, LocalListenEvents.maximumEvents)
        XCTAssertEqual(result.first, new)
        XCTAssertFalse(result.contains(events.last!))
        XCTAssertEqual(result.last, events[events.count - 2])
    }
    func testInvalidNamesTimesAndDuplicatesRejected() {
        let one = event()
        XCTAssertFalse(LocalListenEvents.valid([one, one]))
        for name in ["", ".", "..", "a/b", "a\\b", "a\nb"] { XCTAssertFalse(LocalListenEvents.valid([event(name)])) }
        for time in [Double.nan, .infinity, -1, LocalLastListens.maximumTimestamp + 1] {
            XCTAssertFalse(LocalListenEvents.valid([event(time: time)]))
        }
        XCTAssertNil(LocalListenEvents.adding(one, to: [one]))
        XCTAssertTrue(LocalListenEvents.valid([event("Bài hát.mp3", time: 0)]))
    }
    func testMalformedOrOversizedDataRemainsUntouched() throws {
        let store = try defaults()
        for data in [Data("[bad".utf8), Data(repeating: 65, count: LocalListenEvents.maximumBytes + 1)] {
            store.set(data, forKey: LocalListenEvents.key)
            XCTAssertEqual(LocalListenEvents.read(store), .invalid)
            XCTAssertFalse(LocalListenEvents.write([], expected: .invalid, defaults: store))
            XCTAssertEqual(store.data(forKey: LocalListenEvents.key), data)
        }
    }
    func testSelectedRemovalPreservesOtherEventsEvenForSameSong() throws {
        let first = event("song.mp3", time: 100), second = event("song.mp3", time: 200), third = event("else.mp3", time: 300)
        let plan = try XCTUnwrap(LocalListenEventRemoval.plan(events: [third, second, first], ids: [first.id, third.id]))
        XCTAssertEqual(plan.before, [third, second, first])
        XCTAssertEqual(plan.selected, [third, first])
        XCTAssertEqual(plan.after, [second])
    }
    func testSelectedRemovalRejectsEmptyUnknownAndInvalidSnapshot() {
        let one = event(), other = event()
        XCTAssertNil(LocalListenEventRemoval.plan(events: [one], ids: []))
        XCTAssertNil(LocalListenEventRemoval.plan(events: [one], ids: [one.id, other.id]))
        XCTAssertNil(LocalListenEventRemoval.plan(events: [one, one], ids: [one.id]))
    }
    func testRemovalSnapshotIsRejectedIfEventAddedOrRemoved() throws {
        let store = try defaults()
        let one = event(), two = event(), new = event()
        XCTAssertTrue(LocalListenEvents.write([two, one], expected: .disabled, defaults: store))
        let plan = try XCTUnwrap(LocalListenEventRemoval.plan(events: [two, one], ids: [one.id]))
        XCTAssertTrue(LocalListenEvents.write([new, two, one], expected: .enabled([two, one]), defaults: store))
        XCTAssertFalse(LocalListenEvents.write(plan.after, expected: .enabled(plan.before), defaults: store))
        XCTAssertEqual(LocalListenEvents.read(store), .enabled([new, two, one]))
        XCTAssertTrue(LocalListenEvents.write([two], expected: .enabled([new, two, one]), defaults: store))
        XCTAssertFalse(LocalListenEvents.write(plan.after, expected: .enabled(plan.before), defaults: store))
        XCTAssertEqual(LocalListenEvents.read(store), .enabled([two]))
    }
    func testSingleEventRemovalCanKeepHistoryEnabled() throws {
        let store = try defaults(), one = event()
        XCTAssertTrue(LocalListenEvents.write([one], expected: .disabled, defaults: store))
        let plan = try XCTUnwrap(LocalListenEventRemoval.plan(events: [one], ids: [one.id]))
        XCTAssertTrue(LocalListenEvents.write(plan.after, expected: .enabled(plan.before), defaults: store))
        XCTAssertEqual(LocalListenEvents.read(store), .enabled([]))
    }

    func testOlderHistoryDecodesWithoutDurationAndNewEventsRoundTrip() throws {
        let store = try defaults()
        let id = UUID()
        let old = Data("[{\"id\":\"\(id.uuidString)\",\"filename\":\"old.mp3\",\"timestamp\":100}]".utf8)
        store.set(old, forKey: LocalListenEvents.key)
        guard case .enabled(let values) = LocalListenEvents.read(store) else { return XCTFail("Old history must remain readable") }
        XCTAssertNil(values.first?.listenedSeconds)
        let new = LocalListenEvent(id: UUID(), filename: "new.mp3", timestamp: 100, listenedSeconds: 32.5)
        let updated = try XCTUnwrap(LocalListenEvents.adding(new, to: values))
        XCTAssertTrue(LocalListenEvents.write(updated, expected: .enabled(values), defaults: store))
        XCTAssertEqual(LocalListenEvents.read(store), .enabled(updated))
    }

    func testDurationUpdateIsMonotonicAndNeverResurrectsDeletedOrOldEvents() throws {
        let measured = LocalListenEvent(id: UUID(), filename: "a.mp3", timestamp: 100, listenedSeconds: 30)
        let old = event("old.mp3")
        let updated = try XCTUnwrap(LocalListenEvents.updatingDuration(id: measured.id, filename: measured.filename, seconds: 45, in: [measured, old]))
        XCTAssertEqual(updated.first?.listenedSeconds, 45)
        XCTAssertNil(LocalListenEvents.updatingDuration(id: measured.id, filename: "other.mp3", seconds: 50, in: updated))
        XCTAssertNil(LocalListenEvents.updatingDuration(id: measured.id, filename: measured.filename, seconds: 20, in: updated))
        XCTAssertNil(LocalListenEvents.updatingDuration(id: measured.id, filename: measured.filename, seconds: 50, in: [old]))
        XCTAssertNil(LocalListenEvents.updatingDuration(id: old.id, filename: old.filename, seconds: 50, in: [old]))
        XCTAssertNil(LocalListenEvents.updatingDuration(id: measured.id, filename: measured.filename, seconds: .infinity, in: updated))
    }

    func testRejectsInvalidEstimatedDuration() {
        for seconds in [-1.0, .infinity, .nan, LocalListenEvents.maximumListenedSeconds + 1] {
            let item = LocalListenEvent(id: UUID(), filename: "a.mp3", timestamp: 1, listenedSeconds: seconds)
            XCTAssertFalse(LocalListenEvents.valid([item]))
        }
    }

}
