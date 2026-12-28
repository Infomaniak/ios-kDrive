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

import kDriveCore
import kDriveResources
import UIKit

extension FileActionItem {
    /// Single file: only a file with a local copy shows as available; a queued download shows its progress.
    static func availableOffline(status: AvailableOfflineStatus, fileId: Int) -> FileActionItem {
        let action = FloatingPanelAction.offline
        switch status {
        case .available:
            return FileActionItem(
                action: action,
                title: action.name,
                image: KDriveResourcesAsset.check.image,
                tintColor: KDriveResourcesAsset.greenColor.color,
                toggle: Toggle(isOn: true, animated: false)
            )
        case .downloading:
            return FileActionItem(
                action: action,
                title: action.name,
                image: KDriveResourcesAsset.availableOffline.image,
                tintColor: KDriveResourcesAsset.iconColor.color,
                toggle: Toggle(isOn: true, animated: true),
                progress: .file(id: fileId)
            )
        case .notAvailable, .flaggedWithoutLocalCopy:
            return FileActionItem(
                action: action,
                title: action.name,
                image: KDriveResourcesAsset.availableOffline.image,
                tintColor: KDriveResourcesAsset.iconColor.color,
                toggle: Toggle(isOn: false, animated: true)
            )
        }
    }

    /// Multiple selection: available when every selected file is flagged, as decided by `AvailableOfflineChange`.
    static func availableOffline(selectionIsAvailableOffline: Bool, isRunning: Bool) -> FileActionItem {
        let action = FloatingPanelAction.offline
        return FileActionItem(
            action: action,
            title: action.name,
            image: selectionIsAvailableOffline ? KDriveResourcesAsset.check.image : action.image,
            tintColor: selectionIsAvailableOffline ? KDriveResourcesAsset.greenColor.color : action.tintColor,
            toggle: Toggle(isOn: selectionIsAvailableOffline, animated: false),
            progress: isRunning ? .indeterminate : nil
        )
    }
}
