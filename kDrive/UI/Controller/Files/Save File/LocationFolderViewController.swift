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

import InfomaniakCore
import InfomaniakCoreUIKit
import InfomaniakDI
import kDriveCore
import kDriveResources
import RealmSwift
import UIKit

class LocationFolderViewController: SidebarViewController {
    private static let recentItems: [RootMenuItem] = [RootMenuItem(name: KDriveResourcesStrings.Localizable.lastEditsTitle,
                                                                   image: KDriveResourcesAsset.clock.image,
                                                                   destination: .file(DriveFileManager
                                                                       .lastModificationsRootFile))]

    private static let mainItems: [RootMenuItem] = [RootMenuItem(name: KDriveResourcesStrings.Localizable.favoritesTitle,
                                                                 image: KDriveResourcesAsset.favorite.image,
                                                                 destination: .file(DriveFileManager.favoriteRootFile)),
                                                    RootMenuItem(name: KDriveResourcesStrings.Localizable.sharedWithMeTitle,
                                                                 image: KDriveResourcesAsset.folderSelect2.image,
                                                                 destination: .file(DriveFileManager.sharedWithMeRootFile)),
                                                    RootMenuItem(name: KDriveResourcesStrings.Localizable.mySharesTitle,
                                                                 image: KDriveResourcesAsset.folderSelect.image,
                                                                 destination: .file(DriveFileManager.mySharedRootFile))]

    override var sections: [RootMenuSection] {
        [RootMenuSection.recent, RootMenuSection.main]
    }

    private var selectedIndexPath: IndexPath?
    private let selectHandler: ((File, DriveFileManager) -> Void)?
    private let originDirectory: File?
    private let disabledDirectoriesSelection: [Int]
    private let fileToMove: ProxyFile?
    private let restrictedDriveId: Int?
    private weak var locationDelegate: SelectFolderDelegate?
    private let viewModel: FileListViewModel

    private var rootChildrenObservationToken: NotificationToken?
    private var dataSource: MenuDataSource?
    override var itemsSnapshot: DataSourceSnapshot {
        var snapshot = DataSourceSnapshot()
        let userRootFolders = rootViewChildren?.compactMap {
            RootMenuItem(
                name: $0.formattedLocalizedName,
                image: $0.icon,
                destination: .file($0)
            )
        } ?? []

        let recentFrozenFoldersSlice = driveFileManager.database.fetchResults(ofType: File.self) { lazyCollection in
            lazyCollection
                .filter("rawType == %@", FileType.dir.rawValue)
                .filter("id > %@", DriveFileManager.constants.rootID)
                .filter("parentId > %@", DriveFileManager.constants.rootID)
                .filter("_capabilities.canWrite == true")
                .sorted(byKeyPath: "lastModifiedAt", ascending: false)
                .freeze()
        }.prefix(3)
        let recentFrozenFolders = Array(recentFrozenFoldersSlice)

        let recentDirectories = recentFrozenFolders.enumerated().map { index, file in
            RootMenuItem(
                name: file.name,
                image: file.icon,
                destination: .file(file),
                isFirst: index == 0,
                isLast: index == recentFrozenFolders.count - 1
            )
        }

        let firstSectionItems = recentDirectories
        let secondSectionItems = userRootFolders + LocationFolderViewController.mainItems
        let sectionItems = [firstSectionItems, secondSectionItems]

        for i in 0 ... sectionItems.count - 1 {
            guard var sectionItem = sectionItems[safe: i] else { continue }
            guard let section = sections[safe: i] else { continue }
            if !sectionItem.isEmpty {
                sectionItem[0].isFirst = true
                sectionItem[sectionItem.count - 1].isLast = true

                snapshot.appendSections([section])
                snapshot.appendItems(sectionItem, toSection: section)
            }
        }

        return snapshot
    }

    init(
        driveFileManager: DriveFileManager,
        viewModel: FileListViewModel,
        selectMode: Bool,
        isCompactView: Bool,
        originDirectory: File?,
        disabledDirectoriesSelection: [Int],
        fileToMove: ProxyFile?,
        restrictedDriveId: Int? = nil,
        locationDelegate: SelectFolderDelegate? = nil,
        selectHandler: ((File, DriveFileManager) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.locationDelegate = locationDelegate
        self.originDirectory = originDirectory
        self.disabledDirectoriesSelection = disabledDirectoriesSelection
        self.fileToMove = fileToMove
        self.restrictedDriveId = restrictedDriveId
        self.selectHandler = selectHandler
        super.init(driveFileManager: driveFileManager, selectMode: selectMode, isCompactView: isCompactView)
    }

    @objc func closeButtonPressed() {
        dismiss(animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let closeButton = UIBarButtonItem(
            image: UIImage(systemName: "xmark"),
            style: .plain,
            target: self,
            action: #selector(closeButtonPressed)
        )
        closeButton.accessibilityLabel = KDriveResourcesStrings.Localizable.buttonClose
        navigationItem.title = driveFileManager.drive.name
        navigationItem.leftBarButtonItem = closeButton
        navigationItem.rightBarButtonItem = nil
        updateNavigationBarAppearance()
        dataSource = configureDataSource(for: collectionView)
        setItemsSnapshot(for: collectionView)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        saveSceneState()
    }

    override func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let selectedRootDestination = dataSource?.itemIdentifier(for: indexPath)?.destination,
              case .file(let selectedRootFile) = selectedRootDestination
        else { return }
        let destinationViewModel: FileListViewModel

        switch selectedRootFile.id {
        case DriveFileManager.favoriteRootFile.id:
            destinationViewModel = FavoritesViewModel(driveFileManager: driveFileManager)
        case DriveFileManager.sharedWithMeRootFile.id:
            let sharedWithMeDriveFileManager = driveFileManager.instanceWith(context: .sharedWithMe)
            destinationViewModel = SharedWithMeViewModel(driveFileManager: sharedWithMeDriveFileManager)
        case DriveFileManager.mySharedRootFile.id:
            destinationViewModel = MySharesViewModel(driveFileManager: driveFileManager)
        case DriveFileManager.lastModificationsRootFile.id:
            destinationViewModel = LastModificationsViewModel(driveFileManager: driveFileManager)
        default:
            destinationViewModel = ConcreteFileListViewModel(
                driveFileManager: driveFileManager,
                currentDirectory: selectedRootFile,
                rightBarButtons: selectedRootFile.capabilities.canCreateDirectory ? [.addFolder] : nil
            )
        }

        let destinationViewController = SelectFolderViewController(
            viewModel: destinationViewModel,
            originDirectory: originDirectory,
            disabledDirectoriesSelection: disabledDirectoriesSelection,
            fileToMove: fileToMove,
            restrictedDriveId: restrictedDriveId,
            delegate: locationDelegate,
            selectHandler: selectHandler
        )
        destinationViewModel.onDismissViewController = { [weak destinationViewController] in
            destinationViewController?.dismiss(animated: true)
        }

        navigationController?.pushViewController(destinationViewController, animated: true)
    }
}
