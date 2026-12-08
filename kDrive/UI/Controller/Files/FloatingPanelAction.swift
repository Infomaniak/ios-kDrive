/*
 Infomaniak kDrive - iOS App
 Copyright (C) 2024 Infomaniak Network SA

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

import kDriveCore
import kDriveResources
import UIKit

public class FloatingPanelAction: Equatable {
    let id: ActionIdentifier
    let name: String
    var reverseName: String?
    let image: UIImage
    var tintColor: UIColor = KDriveResourcesAsset.iconColor.color
    var isLoading = false
    var isEnabled = true

    enum ActionIdentifier {
        case openWith
        case edit
        case manageCategories
        case favorite
        case convertToDropbox
        case folderColor
        case manageDropbox
        case seeFolder
        case offline
        case download
        case move
        case duplicate
        case rename
        case delete
        case leaveShare
        case cancelImport
        case informations
        case add
        case sendCopy
        case shareAndRights
        case shareLink
        case upsaleColor
        case addToMyDrive
    }

    init(
        id: ActionIdentifier,
        name: String,
        reverseName: String? = nil,
        image: UIImage,
        tintColor: UIColor = KDriveResourcesAsset.iconColor.color
    ) {
        self.id = id
        self.name = name
        self.reverseName = reverseName
        self.image = image
        self.tintColor = tintColor
    }

    func reset() -> FloatingPanelAction {
        isEnabled = true
        isLoading = false
        return self
    }

    static let openWith = FloatingPanelAction(
        id: .openWith,
        name: KDriveResourcesStrings.buttonOpenWith,
        image: KDriveResourcesAsset.openWith.image
    )
    static let edit = FloatingPanelAction(
        id: .edit,
        name: KDriveResourcesStrings.buttonEdit,
        image: KDriveResourcesAsset.editDocument.image
    )
    static let manageCategories = FloatingPanelAction(
        id: .manageCategories,
        name: KDriveResourcesStrings.manageCategoriesTitle,
        image: KDriveResourcesAsset.categories.image
    )
    static let favorite = FloatingPanelAction(
        id: .favorite,
        name: KDriveResourcesStrings.buttonAddFavorites,
        reverseName: KDriveResourcesStrings.buttonRemoveFavorites,
        image: KDriveResourcesAsset.favorite.image
    )
    static let convertToDropbox = FloatingPanelAction(
        id: .convertToDropbox,
        name: KDriveResourcesStrings.buttonConvertToDropBox,
        image: KDriveResourcesAsset.folderDropBox.image.withRenderingMode(.alwaysTemplate)
    )
    static let folderColor = FloatingPanelAction(
        id: .folderColor,
        name: KDriveResourcesStrings.buttonChangeFolderColor,
        image: KDriveResourcesAsset.colorBucket.image
    )
    static let manageDropbox = FloatingPanelAction(
        id: .manageDropbox,
        name: KDriveResourcesStrings.buttonManageDropBox,
        image: KDriveResourcesAsset.folderDropBox.image.withRenderingMode(.alwaysTemplate)
    )
    static let seeFolder = FloatingPanelAction(
        id: .seeFolder,
        name: KDriveResourcesStrings.buttonSeeFolder,
        image: KDriveResourcesAsset.folderFilled.image.withRenderingMode(.alwaysTemplate)
    )
    static let offline = FloatingPanelAction(
        id: .offline,
        name: KDriveResourcesStrings.buttonAvailableOffline,
        image: KDriveResourcesAsset.availableOffline.image
    )
    static let download = FloatingPanelAction(
        id: .download,
        name: KDriveResourcesStrings.buttonDownload,
        image: KDriveResourcesAsset.download.image
    )
    static let move = FloatingPanelAction(
        id: .move,
        name: KDriveResourcesStrings.buttonMoveTo,
        image: KDriveResourcesAsset.folderSelect.image
    )
    static let duplicate = FloatingPanelAction(
        id: .duplicate,
        name: KDriveResourcesStrings.buttonDuplicate,
        image: KDriveResourcesAsset.duplicate.image
    )
    static let rename = FloatingPanelAction(
        id: .rename,
        name: KDriveResourcesStrings.buttonRename,
        image: KDriveResourcesAsset.edit.image
    )
    static let delete = FloatingPanelAction(
        id: .delete,
        name: KDriveResourcesStrings.modalMoveTrashTitle,
        image: KDriveResourcesAsset.delete.image,
        tintColor: KDriveResourcesAsset.binColor.color
    )
    static let leaveShare = FloatingPanelAction(
        id: .leaveShare,
        name: KDriveResourcesStrings.buttonLeaveShare,
        image: KDriveResourcesAsset.linkBroken.image
    )
    static let cancelImport = FloatingPanelAction(
        id: .cancelImport,
        name: KDriveResourcesStrings.buttonCancelImport,
        image: KDriveResourcesAsset.remove.image,
        tintColor: KDriveResourcesAsset.binColor.color
    )
    static let informations = FloatingPanelAction(
        id: .informations,
        name: KDriveResourcesStrings.fileDetailsInfosTitle,
        image: KDriveResourcesAsset.info.image
    )
    static let add = FloatingPanelAction(
        id: .add,
        name: KDriveResourcesStrings.buttonAdd,
        image: KDriveResourcesAsset.add.image
    )
    static let sendCopy = FloatingPanelAction(
        id: .sendCopy,
        name: KDriveResourcesStrings.buttonSendCopy,
        image: KDriveResourcesAsset.exportIos.image
    )
    static let shareAndRights = FloatingPanelAction(
        id: .shareAndRights,
        name: KDriveResourcesStrings.buttonFileRights,
        image: KDriveResourcesAsset.share.image
    )
    static let shareLink = FloatingPanelAction(
        id: .shareLink,
        name: KDriveResourcesStrings.buttonCreatePublicLink,
        reverseName: KDriveResourcesStrings.buttonSharePublicLink,
        image: KDriveResourcesAsset.link.image
    )
    static let upsaleColor = FloatingPanelAction(
        id: .upsaleColor,
        name: KDriveResourcesStrings.buttonChangeFolderColor,
        image: KDriveResourcesAsset.colorBucket.image
    )
    static let addToMyDrive = FloatingPanelAction(
        id: .addToMyDrive,
        name: KDriveResourcesStrings.buttonAddToKDrive,
        image: KDriveResourcesAsset.drive.image
    )

    static var listActions: [FloatingPanelAction] {
        return [
            openWith,
            edit,
            manageCategories,
            favorite,
            seeFolder,
            offline,
            download,
            move,
            duplicate,
            rename,
            leaveShare,
            delete
        ].map { $0.reset() }
    }

    static var folderListActions: [FloatingPanelAction] {
        return [
            manageCategories,
            favorite,
            upsaleColor,
            folderColor,
            convertToDropbox,
            manageDropbox,
            seeFolder,
            download,
            move,
            duplicate,
            rename,
            leaveShare,
            delete,
            cancelImport
        ].map { $0.reset() }
    }

    static var publicShareActions: [FloatingPanelAction] {
        return [openWith, sendCopy, download, addToMyDrive].map { $0.reset() }
    }

    static var publicShareFolderActions: [FloatingPanelAction] {
        return [download].map { $0.reset() }
    }

    static var multipleSelectionPublicShareActions: [FloatingPanelAction] {
        return [download].map { $0.reset() }
    }

    static var quickActions: [FloatingPanelAction] {
        return [informations, sendCopy, shareAndRights, shareLink].map { $0.reset() }
    }

    static var folderQuickActions: [FloatingPanelAction] {
        return [informations, add, shareAndRights, shareLink].map { $0.reset() }
    }

    static var multipleSelectionActions: [FloatingPanelAction] {
        return [manageCategories, favorite, offline, sendCopy, download, move, duplicate].map { $0.reset() }
    }

    static var multipleSelectionActionsOnlyFolders: [FloatingPanelAction] {
        return [manageCategories, favorite, upsaleColor, folderColor, offline, download, move, duplicate].map { $0.reset() }
    }

    static var multipleSelectionSharedWithMeActions: [FloatingPanelAction] {
        return [download].map { $0.reset() }
    }

    static var multipleSelectionPhotosListActions: [FloatingPanelAction] {
        return [manageCategories, favorite, download, move, duplicate, .offline].map { $0.reset() }
    }

    static var multipleSelectionBulkActions: [FloatingPanelAction] {
        return [offline, download, move, duplicate].map { $0.reset() }
    }

    static var multipleSelectionOfflineActions: [FloatingPanelAction] {
        return [.offline, download].map { $0.reset() }
    }

    static var selectAllActions: [FloatingPanelAction] {
        return [.offline, download, move, duplicate].map { $0.reset() }
    }

    public static func == (lhs: FloatingPanelAction, rhs: FloatingPanelAction) -> Bool {
        return lhs.id == rhs.id
    }
}
