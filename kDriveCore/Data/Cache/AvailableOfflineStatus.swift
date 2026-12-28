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

/// Available Offline state of a file, derived from its offline flag, its local copy and its pending download.
public enum AvailableOfflineStatus: Equatable, Sendable {
    case notAvailable
    case downloading
    case available
    /// Flagged for offline use, but without a local copy or a pending download.
    case flaggedWithoutLocalCopy

    /// A pending download without a local copy is `downloading`, even when the file is not flagged.
    public init(isFlagged: Bool, hasLocalCopy: Bool, isDownloadQueued: Bool) {
        if isFlagged && hasLocalCopy {
            self = .available
        } else if isDownloadQueued && !hasLocalCopy {
            self = .downloading
        } else if isFlagged {
            self = .flaggedWithoutLocalCopy
        } else {
            self = .notAvailable
        }
    }

    /// Reads the local copy and the download queue. A cancelled download operation does not count as pending.
    public init(file: File, downloadQueue: any DownloadQueueable, fileManager: FileManager = .default) {
        self.init(
            isFlagged: file.isAvailableOffline,
            hasLocalCopy: fileManager.fileExists(atPath: file.localUrl.path),
            isDownloadQueued: downloadQueue.operation(for: file.id)?.isCancelled == false
        )
    }
}
