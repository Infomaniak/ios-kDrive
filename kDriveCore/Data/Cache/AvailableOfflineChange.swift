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

/// Direction and targets of an Available Offline toggle on a selection.
///
/// Directories are ignored. When every remaining file is flagged, including when none remain, the toggle removes the flag
/// from all of them. Otherwise, it flags only the files that are not flagged yet.
public struct AvailableOfflineChange {
    public let makeAvailable: Bool
    /// Files to update, in selection order.
    public let targetFiles: [File]

    public init(files: [File]) {
        let onlyFiles = files.filter { !$0.isDirectory }
        let areAvailableOffline = onlyFiles.allSatisfy(\.isAvailableOffline)
        makeAvailable = !areAvailableOffline
        targetFiles = onlyFiles.filter { $0.isAvailableOffline == areAvailableOffline }
    }
}
