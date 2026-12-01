/*
 Infomaniak kDrive - iOS App
 Copyright (C) 2025 Infomaniak Network SA

 This program is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import Foundation
import InfomaniakDI

public protocol DriveFileManagerResolvable {
    func manager(for file: File, in driveFileManager: DriveFileManager) -> DriveFileManager
}

public final class DriveFileManagerResolver: DriveFileManagerResolvable {
    @LazyInjectService var accountManager: AccountManageable

    public init() {}

    public func manager(for file: File, in driveFileManager: DriveFileManager) -> DriveFileManager {
        if let sourceURL = file.realm?.configuration.fileURL {
            let sharedConfiguration = DriveFileManager.configuration(
                context: .sharedWithMe,
                driveId: file.driveId,
                driveUserId: driveFileManager.drive.userId
            )
            if sourceURL == sharedConfiguration.fileURL {
                if driveFileManager.isSharedWithMe && driveFileManager.drive.id == file.driveId {
                    return driveFileManager
                }
                let owningManager = accountManager.getDriveFileManager(
                    for: file.driveId,
                    userId: driveFileManager.drive.userId
                ) ?? driveFileManager
                return owningManager.isSharedWithMe
                    ? owningManager
                    : owningManager.instanceWith(context: .sharedWithMe)
            }
        }
        guard driveFileManager.getCachedFile(uid: file.uid) == nil else { return driveFileManager }
        return accountManager.getDriveFileManager(for: file.driveId, userId: driveFileManager.drive.userId) ?? driveFileManager
    }
}
