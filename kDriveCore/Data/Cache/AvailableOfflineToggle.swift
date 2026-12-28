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

import InfomaniakCore
import InfomaniakDI

/// Sets the Available Offline flag of a single file and downloads, keeps or relocates its local copy accordingly.
///
/// `completion` receives `nil` on success. Callers must not assume it runs synchronously, later, or on the main actor.
public protocol AvailableOfflineSettable {
    func setFileAvailableOffline(file: File, available: Bool, completion: @escaping (Error?) -> Void)
}

extension DriveFileManager: AvailableOfflineSettable {}

/// Toggles Available Offline on a selection following ``AvailableOfflineChange``, then reports once every targeted file
/// has completed.
@MainActor
public struct AvailableOfflineToggle {
    /// Completion of one targeted file. `error` is `nil` when its change succeeded.
    public struct FileOutcome: Sendable {
        public let fileId: Int
        public let error: (any Error)?

        public init(fileId: Int, error: (any Error)?) {
            self.fileId = fileId
            self.error = error
        }
    }

    /// The applied direction and the outcome of every targeted file, in selection order.
    public struct Outcome: Sendable {
        public let makeAvailable: Bool
        public let fileOutcomes: [FileOutcome]

        public init(makeAvailable: Bool, fileOutcomes: [FileOutcome]) {
            self.makeAvailable = makeAvailable
            self.fileOutcomes = fileOutcomes
        }
    }

    private let setter: any AvailableOfflineSettable
    private let offlineManager: any AvailableOfflineManageable

    public init(
        setter: any AvailableOfflineSettable,
        offlineManager: any AvailableOfflineManageable = InjectService<AvailableOfflineManageable>().wrappedValue
    ) {
        self.setter = setter
        self.offlineManager = offlineManager
    }

    /// When making files available, calls `willMakeAvailable` and synchronizes the files already available offline
    /// before starting any file. Starts every targeted file at once, and returns immediately when there is none.
    public func toggle(
        files: [File],
        networkStatus: ReachabilityListener.NetworkStatus,
        willMakeAvailable: () -> Void = {}
    ) async -> Outcome {
        let change = AvailableOfflineChange(files: files)
        if change.makeAvailable {
            willMakeAvailable()
            offlineManager.updateAvailableOfflineFiles(status: networkStatus)
        }

        guard !change.targetFiles.isEmpty else {
            return Outcome(makeAvailable: change.makeAvailable, fileOutcomes: [])
        }

        let fileOutcomes = await withCheckedContinuation { (continuation: CheckedContinuation<[FileOutcome], Never>) in
            let collector = FileOutcomeCollector(fileIds: change.targetFiles.map(\.id), continuation: continuation)
            for (index, file) in change.targetFiles.enumerated() {
                // Completions may run off the main actor, so they hop back before touching the collector.
                setter.setFileAvailableOffline(file: file, available: change.makeAvailable) { @Sendable error in
                    Task { @MainActor in
                        collector.complete(index: index, error: error)
                    }
                }
            }
        }
        return Outcome(makeAvailable: change.makeAvailable, fileOutcomes: fileOutcomes)
    }
}

@MainActor
private final class FileOutcomeCollector {
    private let fileIds: [Int]
    private let continuation: CheckedContinuation<[AvailableOfflineToggle.FileOutcome], Never>
    private var outcomes: [AvailableOfflineToggle.FileOutcome?]
    private var remainingCount: Int

    init(fileIds: [Int], continuation: CheckedContinuation<[AvailableOfflineToggle.FileOutcome], Never>) {
        self.fileIds = fileIds
        self.continuation = continuation
        outcomes = Array(repeating: nil, count: fileIds.count)
        remainingCount = fileIds.count
    }

    /// Keeps the first completion of each file, so the continuation resumes exactly once, after the last file.
    func complete(index: Int, error: (any Error)?) {
        guard outcomes[index] == nil else { return }
        outcomes[index] = AvailableOfflineToggle.FileOutcome(fileId: fileIds[index], error: error)
        remainingCount -= 1
        if remainingCount == 0 {
            continuation.resume(returning: outcomes.compactMap { $0 })
        }
    }
}
