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

@testable import kDriveCore
import Testing

@Suite
struct UTAvailableOfflineStatus {
    struct Inputs: CustomTestStringConvertible, Sendable {
        let isFlagged: Bool
        let hasLocalCopy: Bool
        let isDownloadQueued: Bool
        let expected: AvailableOfflineStatus
        let testDescription: String
    }

    @Test(arguments: [
        Inputs(isFlagged: true, hasLocalCopy: true, isDownloadQueued: true, expected: .available,
               testDescription: "flagged with local copy and queued download"),
        Inputs(isFlagged: true, hasLocalCopy: true, isDownloadQueued: false, expected: .available,
               testDescription: "flagged with local copy"),
        Inputs(isFlagged: true, hasLocalCopy: false, isDownloadQueued: true, expected: .downloading,
               testDescription: "flagged with queued download"),
        Inputs(isFlagged: true, hasLocalCopy: false, isDownloadQueued: false, expected: .flaggedWithoutLocalCopy,
               testDescription: "documented quirk: flagged without local copy or queued download"),
        Inputs(isFlagged: false, hasLocalCopy: true, isDownloadQueued: true, expected: .notAvailable,
               testDescription: "not flagged with local copy and queued download"),
        Inputs(isFlagged: false, hasLocalCopy: true, isDownloadQueued: false, expected: .notAvailable,
               testDescription: "not flagged with local copy"),
        Inputs(isFlagged: false, hasLocalCopy: false, isDownloadQueued: true, expected: .downloading,
               testDescription: "documented quirk: queued download without flag is downloading"),
        Inputs(isFlagged: false, hasLocalCopy: false, isDownloadQueued: false, expected: .notAvailable,
               testDescription: "not flagged without local copy or queued download")
    ])
    func statusFollowsFlagLocalCopyAndQueuedDownload(inputs: Inputs) {
        let status = AvailableOfflineStatus(
            isFlagged: inputs.isFlagged,
            hasLocalCopy: inputs.hasLocalCopy,
            isDownloadQueued: inputs.isDownloadQueued
        )

        #expect(status == inputs.expected)
    }
}
