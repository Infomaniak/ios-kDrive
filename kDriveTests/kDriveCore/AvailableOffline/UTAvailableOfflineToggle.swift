/*
 Infomaniak kDrive - iOS App
 Copyright (C) 2026 Infomaniak Network SA

 This program is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with this program. If not, see <http://www.gnu.org/licenses/>.
 */

import Foundation
import InfomaniakCore
@testable import kDriveCore
import Testing

@Suite
@MainActor
struct UTAvailableOfflineToggle {
    enum TestError: Error {
        case failed
    }

    enum Delivery {
        case synchronous
        case background
        case manual
    }

    @Test(.timeLimit(.minutes(1)))
    func makingAvailableNotifiesAndSynchronizesBeforeStartingFiles() async {
        let fixture = ToggleFixture(delivery: .synchronous)
        let files = [
            File.availableOfflineFixture(id: 1),
            File.availableOfflineFixture(id: 2, isFlagged: true),
            File.availableOfflineFixture(id: 3)
        ]

        let outcome = await fixture.toggle.toggle(files: files, networkStatus: .cellular) {
            fixture.log.events.append(.willMakeAvailable)
        }

        #expect(outcome.makeAvailable)
        #expect(outcome.fileOutcomes.map(\.fileId) == [1, 3])
        #expect(fixture.log.events == [
            .willMakeAvailable,
            .updateAvailableOfflineFiles(.cellular),
            .set(fileId: 1, available: true),
            .set(fileId: 3, available: true)
        ])
    }

    @Test(.timeLimit(.minutes(1)))
    func removingAvailabilityStartsFilesWithoutPreWork() async {
        let fixture = ToggleFixture(delivery: .synchronous)
        let files = [
            File.availableOfflineFixture(id: 1, isFlagged: true),
            File.availableOfflineFixture(id: 2, isFlagged: true)
        ]

        let outcome = await fixture.toggle.toggle(files: files, networkStatus: .wifi) {
            fixture.log.events.append(.willMakeAvailable)
        }

        #expect(!outcome.makeAvailable)
        #expect(outcome.fileOutcomes.map(\.fileId) == [1, 2])
        #expect(fixture.log.events == [
            .set(fileId: 1, available: false),
            .set(fileId: 2, available: false)
        ])
    }

    @Test(.timeLimit(.minutes(1)))
    func selectionWithoutTargetReturnsWithoutStartingFiles() async {
        for files in [[], [File.availableOfflineFixture(id: 1, isDirectory: true)]] {
            let fixture = ToggleFixture(delivery: .synchronous)

            let outcome = await fixture.toggle.toggle(files: files, networkStatus: .wifi) {
                fixture.log.events.append(.willMakeAvailable)
            }

            #expect(!outcome.makeAvailable)
            #expect(outcome.fileOutcomes.isEmpty)
            #expect(fixture.log.events.isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [Delivery.synchronous, .background])
    func outcomesFollowInputOrderAndSurfaceErrors(delivery: Delivery) async throws {
        let fixture = ToggleFixture(delivery: delivery)
        fixture.setter.errors = [2: .failed]
        let files = (1 ... 3).map { File.availableOfflineFixture(id: $0) }

        let outcome = await fixture.toggle.toggle(files: files, networkStatus: .wifi)

        #expect(outcome.makeAvailable)
        #expect(outcome.fileOutcomes.map(\.fileId) == [1, 2, 3])
        try #require(outcome.fileOutcomes.count == 3)
        #expect(outcome.fileOutcomes[0].error == nil)
        #expect(outcome.fileOutcomes[1].error as? TestError == .failed)
        #expect(outcome.fileOutcomes[2].error == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func deferredCompletionsInReverseOrderKeepInputOrder() async throws {
        let fixture = ToggleFixture(delivery: .manual)
        let files = (1 ... 3).map { File.availableOfflineFixture(id: $0) }
        let task = Task { await fixture.toggle.toggle(files: files, networkStatus: .wifi) }
        let completions = await fixture.waitForStartedFiles(count: files.count)
        try #require(completions.count == 3)

        completions[2](nil)
        completions[1](nil)
        completions[0](TestError.failed)
        let outcome = await task.value

        #expect(outcome.fileOutcomes.map(\.fileId) == [1, 2, 3])
        try #require(outcome.fileOutcomes.count == 3)
        #expect(outcome.fileOutcomes[0].error as? TestError == .failed)
        #expect(outcome.fileOutcomes[1].error == nil)
        #expect(outcome.fileOutcomes[2].error == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func duplicateCompletionIsIgnored() async throws {
        let fixture = ToggleFixture(delivery: .manual)
        let files = (1 ... 2).map { File.availableOfflineFixture(id: $0) }
        let task = Task { await fixture.toggle.toggle(files: files, networkStatus: .wifi) }
        let completions = await fixture.waitForStartedFiles(count: files.count)
        try #require(completions.count == 2)

        completions[0](nil)
        completions[0](TestError.failed)
        await drainMainQueue()
        completions[1](nil)
        let outcome = await task.value

        #expect(outcome.fileOutcomes.map(\.fileId) == [1, 2])
        #expect(outcome.fileOutcomes.allSatisfy { $0.error == nil })

        completions[1](TestError.failed)
        await drainMainQueue()
    }

    private func drainMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}

@MainActor
private struct ToggleFixture {
    let log: EventLog
    let setter: FakeAvailableOfflineSetter
    let toggle: AvailableOfflineToggle
    private let startedFiles: AsyncStream<Void>

    init(delivery: UTAvailableOfflineToggle.Delivery) {
        let log = EventLog()
        let started = AsyncStream<Void>.makeStream()
        let setter = FakeAvailableOfflineSetter(log: log, delivery: delivery) {
            started.continuation.yield(())
        }
        self.log = log
        self.setter = setter
        startedFiles = started.stream
        toggle = AvailableOfflineToggle(setter: setter, offlineManager: FakeAvailableOfflineManager(log: log))
    }

    /// Waits until the toggle has started `count` files, then returns their pending completions in start order.
    func waitForStartedFiles(count: Int) async -> [(Error?) -> Void] {
        var iterator = startedFiles.makeAsyncIterator()
        for _ in 0 ..< count {
            _ = await iterator.next()
        }
        return setter.pendingCompletions
    }
}

private final class EventLog {
    enum Event: Equatable {
        case willMakeAvailable
        case updateAvailableOfflineFiles(ReachabilityListener.NetworkStatus)
        case set(fileId: Int, available: Bool)
    }

    var events: [Event] = []
}

private final class FakeAvailableOfflineSetter: AvailableOfflineSettable {
    private let log: EventLog
    private let delivery: UTAvailableOfflineToggle.Delivery
    private let onStart: () -> Void
    var errors: [Int: UTAvailableOfflineToggle.TestError] = [:]
    private(set) var pendingCompletions: [(Error?) -> Void] = []

    init(log: EventLog, delivery: UTAvailableOfflineToggle.Delivery, onStart: @escaping () -> Void) {
        self.log = log
        self.delivery = delivery
        self.onStart = onStart
    }

    func setFileAvailableOffline(file: File, available: Bool, completion: @escaping (Error?) -> Void) {
        log.events.append(.set(fileId: file.id, available: available))
        let error = errors[file.id]
        switch delivery {
        case .synchronous:
            completion(error)
        case .background:
            DispatchQueue.global().async { completion(error) }
        case .manual:
            pendingCompletions.append(completion)
        }
        onStart()
    }
}

private final class FakeAvailableOfflineManager: AvailableOfflineManageable {
    private let log: EventLog

    init(log: EventLog) {
        self.log = log
    }

    func updateAvailableOfflineFiles(status: ReachabilityListener.NetworkStatus) {
        log.events.append(.updateAvailableOfflineFiles(status))
    }
}
