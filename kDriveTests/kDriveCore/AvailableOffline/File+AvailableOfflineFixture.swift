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

extension File {
    /// Unmanaged file or directory with the given offline flag.
    static func availableOfflineFixture(id: Int, isDirectory: Bool = false, isFlagged: Bool = false) -> File {
        let file = File(id: id, name: "file-\(id)")
        if !isDirectory {
            file.setValue(FileType.file.rawValue, forKey: "rawType")
        }
        file.isAvailableOffline = isFlagged
        return file
    }
}
