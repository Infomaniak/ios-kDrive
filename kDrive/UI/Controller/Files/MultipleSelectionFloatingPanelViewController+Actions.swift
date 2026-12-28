/*
 Infomaniak kDrive - iOS App
 Copyright (C) 2023 Infomaniak Network SA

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
import InfomaniakDI
import kDriveCore
import kDriveResources
import OSLog
import UIKit

// MARK: - Actions

extension MultipleSelectionFloatingPanelViewController {
    func handleAction(_ action: FloatingPanelAction, at indexPath: IndexPath) {
        let action = actions[indexPath.row]
        success = true
        addAction = true
        let group = DispatchGroup()

        switch action {
        case .offline:
            offlineAction()
            return
        case .favorite:
            favoriteAction(group: group)
        case .manageCategories:
            manageCategoriesAction(group: group)
        case .folderColor:
            folderColorAction(group: group)
        case .upsaleColor:
            upsaleColorAction()
        case .download:
            downloadAction(group: group, at: indexPath)
        case .move:
            moveAction()
        case .duplicate:
            duplicateAction(group: group, at: indexPath)
        case .sendCopy:
            sendCopyAction(group: group, at: indexPath)
            return
        default:
            break
        }

        // Callback on main queue
        actionCompletion(action, group: group)
    }

    private func offlineAction() {
        let toggle = AvailableOfflineToggle(setter: driveFileManager)
        let networkStatus = ReachabilityListener.instance.currentStatus
        Task { @MainActor [self, selectedFiles = files] in
            let outcome = await toggle.toggle(files: selectedFiles, networkStatus: networkStatus) {
                downloadInProgress = true
                reloadItem(for: .offline)
            }
            addAction = outcome.makeAvailable
            for fileOutcome in outcome.fileOutcomes {
                if fileOutcome.error != nil {
                    success = false
                }
                if let file = driveFileManager.getCachedFile(id: fileOutcome.fileId) {
                    changedFiles?.append(file)
                }
            }
            finishAction(.offline)
        }
    }

    private func favoriteAction(group: DispatchGroup) {
        group.enter()
        Task {
            let isFavored = try await FileActionsHelper.favorite(files: files,
                                                                 driveFileManager: driveFileManager,
                                                                 completion: favorite)
            addAction = isFavored
            group.leave()
        }
    }

    private func manageCategoriesAction(group: DispatchGroup) {
        let frozenFiles = files.map { $0.freezeIfNeeded() }
        FileActionsHelper.manageCategories(frozenFiles: frozenFiles,
                                           driveFileManager: driveFileManager,
                                           from: self,
                                           group: group,
                                           presentingParent: presentingParent)
    }

    private func folderColorAction(group: DispatchGroup) {
        FileActionsHelper.folderColor(files: files,
                                      driveFileManager: driveFileManager,
                                      from: self,
                                      presentingParent: presentingParent,
                                      group: group) { isSuccess in
            self.success = isSuccess
        }
    }

    private func upsaleColorAction() {
        FileActionsHelper.upsaleFolderColor()
    }

    private func downloadAction(group: DispatchGroup, at indexPath: IndexPath) {
        if !allItemsSelected || forceMoveDistinctFiles,
           files.allSatisfy({ $0.convertedType == .image || $0.convertedType == .video }) || files.count <= 1 {
            downloadActionMediaOrSingleFile(group: group, at: indexPath)
        } else {
            downloadActionArchive(group: group, at: indexPath)
        }
    }

    private func downloadActionMediaOrSingleFile(group: DispatchGroup, at indexPath: IndexPath) {
        let estimatedSize = files.filter { !$0.isDownloaded }.compactMap(\.size).reduce(0, +)

        @LazyInjectService var freeSpaceService: FreeSpaceService
        guard freeSpaceService.checkEnoughAvailableSpaceForDownload(estimatedSize: estimatedSize) else {
            success = false
            downloadError = .errorDeviceStorage
            return
        }

        for file in files {
            guard !file.isDownloaded else {
                FileActionsHelper.save(file: file, from: self, showSuccessSnackBar: false)
                continue
            }

            guard let observerViewController = view.window?.rootViewController else {
                return
            }

            downloadInProgress = true
            collectionView.reloadItems(at: [indexPath])
            group.enter()
            downloadQueue
                .observeFileDownloaded(observerViewController, fileId: file.id) { [weak self] _, error in
                    guard let self else { return }
                    if error == nil {
                        Task { @MainActor in
                            FileActionsHelper.save(file: file, from: self, showSuccessSnackBar: false)
                        }
                    } else {
                        success = false
                    }
                    group.leave()
                }

            if let publicShareProxy = driveFileManager.publicShareProxy {
                downloadQueue.addPublicShareToQueue(file: file,
                                                    driveFileManager: driveFileManager,
                                                    publicShareProxy: publicShareProxy,
                                                    itemIdentifier: nil,
                                                    onOperationCreated: nil,
                                                    completion: nil)
            } else {
                downloadQueue.addToQueue(file: file, userId: accountManager.currentUserId, itemIdentifier: nil)
            }
        }
    }

    private func downloadActionArchive(group: DispatchGroup, at indexPath: IndexPath) {
        if downloadInProgress,
           let currentArchiveId,
           let operation = downloadQueue.archiveOperationsInQueue[currentArchiveId] {
            group.enter()
            let alert = AlertTextViewController(
                title: KDriveResourcesStrings.Localizable.cancelDownloadTitle,
                message: KDriveResourcesStrings.Localizable.cancelDownloadDescription,
                action: KDriveResourcesStrings.Localizable.buttonYes,
                destructive: true
            ) {
                operation.cancel()
                self.downloadError = .taskCancelled
                self.success = false
                group.leave()
            }
            present(alert, animated: true)
        } else {
            downloadedArchiveUrl = nil
            downloadInProgress = true
            collectionView.reloadItems(at: [indexPath])
            group.enter()

            if let publicShareProxy = driveFileManager.publicShareProxy {
                downloadPublicShareArchivedFiles(downloadCellPath: indexPath,
                                                 publicShareProxy: publicShareProxy) { result in
                    switch result {
                    case .success(let archiveUrl):
                        self.downloadedArchiveUrl = archiveUrl
                        self.success = true
                    case .failure(let error):
                        self.downloadError = error
                        self.success = false
                    }
                    group.leave()
                }
            } else {
                downloadArchivedFiles(downloadCellPath: indexPath) { result in
                    switch result {
                    case .success(let archiveUrl):
                        self.downloadedArchiveUrl = archiveUrl
                        self.success = true
                    case .failure(let error):
                        self.downloadError = error
                        self.success = false
                    }
                    group.leave()
                }
            }
        }
    }

    private func moveAction() {
        FileActionsHelper.move(files: files,
                               exceptFileIds: exceptFileIds ?? [],
                               from: currentDirectory,
                               allItemsSelected: allItemsSelected,
                               forceMoveDistinctFiles: forceMoveDistinctFiles,
                               observer: self,
                               sourceDriveFileManager: driveFileManager) { [weak self] viewController in
            guard let self else {
                return
            }

            dismiss(animated: true) {
                self.presentingParent?.present(viewController, animated: true)
            }
        }
    }

    private func duplicateAction(group: DispatchGroup, at indexPath: IndexPath) {
        let selectFolderNavigationController = SelectFolderViewController.instantiateInNavigationController(
            driveFileManager: driveFileManager
        ) { [files = files.map { $0.freezeIfNeeded() }] selectedDirectory, _ in
            Task {
                do {
                    try await self.copy(files: files, to: selectedDirectory)
                    if let presentingParent = self.presentingParent as? FileListViewController {
                        try await presentingParent.viewModel.loadActivities()
                    }
                } catch {
                    self.success = false
                }
            }
            group.leave()
        }
        group.enter()
        present(selectFolderNavigationController, animated: true)
        collectionView.reloadItems(at: [indexPath])
    }

    private func actionCompletion(_ action: FloatingPanelAction, group: DispatchGroup) {
        group.notify(queue: .main) {
            self.finishAction(action)
        }
    }

    private func finishAction(_ action: FloatingPanelAction) {
        if success {
            switch action {
            case .offline:
                let filesUpdatedNumber = files.filter { !$0.isDirectory }.count
                if addAction {
                    UIConstants
                        .showSnackBar(message: KDriveResourcesStrings.Localizable
                            .fileListAddOfflineConfirmationSnackbar(filesUpdatedNumber))
                } else {
                    UIConstants
                        .showSnackBar(message: KDriveResourcesStrings.Localizable
                            .fileListRemoveOfflineConfirmationSnackbar(filesUpdatedNumber))
                }
            case .favorite:
                if addAction {
                    UIConstants
                        .showSnackBar(message: KDriveResourcesStrings.Localizable
                            .fileListAddFavoritesConfirmationSnackbar(files.count))
                } else {
                    UIConstants
                        .showSnackBar(message: KDriveResourcesStrings.Localizable
                            .fileListRemoveFavoritesConfirmationSnackbar(files.count))
                }
            case .folderColor:
                UIConstants
                    .showSnackBar(message: KDriveResourcesStrings.Localizable
                        .fileListColorFolderConfirmationSnackbar(files.filter(\.canBeColored).count))
            case .duplicate:
                guard addAction else { break }
                UIConstants
                    .showSnackBar(message: KDriveResourcesStrings.Localizable
                        .fileListDuplicationConfirmationSnackbar(files.count))
            case .download:
                guard !files.isEmpty && files
                    .allSatisfy({ $0.convertedType == .image || $0.convertedType == .video }) else { break }
                if files.count <= 1, let file = files.first {
                    let message = file.convertedType == .image
                        ? KDriveResourcesStrings.Localizable.snackbarImageSavedConfirmation
                        : KDriveResourcesStrings.Localizable.snackbarVideoSavedConfirmation
                    UIConstants.showSnackBar(message: message)
                } else {
                    UIConstants
                        .showSnackBar(message: KDriveResourcesStrings.Localizable.snackBarImageVideoSaved(files.count))
                }
            default:
                break
            }
        } else {
            UIConstants.showSnackBarIfNeeded(error: downloadError ?? DriveError.unknownError)
        }
        files = changedFiles ?? []
        downloadInProgress = false
        reloadItem(for: action)
        if action == .download {
            if let downloadedArchiveUrl {
                // Present from root view controller if the panel is no longer presented
                let viewController = view.window != nil
                    ? self
                    : appNavigable.topMostViewController
                guard viewController as? UIDocumentPickerViewController == nil else { return }
                let documentExportViewController = UIDocumentPickerViewController(
                    forExporting: [downloadedArchiveUrl],
                    asCopy: true
                )
                viewController?.present(documentExportViewController, animated: true)
            }
        } else {
            dismiss(animated: true)
        }
        reloadAction?()
        changedFiles = []
    }

    private func reloadItem(for action: FloatingPanelAction) {
        guard let item = actions.firstIndex(of: action) else { return }
        collectionView.reloadItems(at: [IndexPath(item: item, section: 0)])
    }

    private func sendCopyAction(group: DispatchGroup, at indexPath: IndexPath) {
        guard !downloadInProgress else { return }
        guard canSendCopyOfSelection else {
            UIConstants.showSnackBarIfNeeded(error: DriveError.unknownError)
            return
        }

        let selectedFiles = files.map { $0.freezeIfNeeded() }
        let filesToDownload = selectedFiles.filter { !$0.isMostRecentDownloaded }

        guard hasEnoughSpaceToSend(selectedFiles, filesToDownload: filesToDownload) else {
            UIConstants.showSnackBarIfNeeded(error: DriveError.errorDeviceStorage)
            return
        }

        downloadError = nil
        setSendCopyLoading(true, at: indexPath)

        observeDownloads(of: filesToDownload, group: group)
        group.notify(queue: .main) { [weak self] in
            self?.finishSendCopy(of: selectedFiles, at: indexPath)
        }

        startDownloads(of: filesToDownload)
    }

    private func hasEnoughSpaceToSend(_ selectedFiles: [File], filesToDownload: [File]) -> Bool {
        let downloadSize = filesToDownload.compactMap(\.size).reduce(0, +)
        let copySize = selectedFiles.compactMap(\.size).reduce(0, +)

        @LazyInjectService var freeSpaceService: FreeSpaceService
        return freeSpaceService.checkEnoughAvailableSpaceForDownload(estimatedSize: downloadSize + copySize)
    }

    private func setSendCopyLoading(_ isLoading: Bool, at indexPath: IndexPath) {
        downloadInProgress = isLoading
        collectionView.isUserInteractionEnabled = !isLoading
        collectionView.reloadItems(at: [indexPath])
    }

    private func observeDownloads(of filesToDownload: [File], group: DispatchGroup) {
        guard !filesToDownload.isEmpty else { return }

        var remainingFileIds = Set(filesToDownload.map(\.id))
        remainingFileIds.forEach { _ in group.enter() }

        shareDownloadObserver?.cancel()
        shareDownloadObserver = downloadQueue.observeFileDownloaded(self, fileId: nil) { [weak self] fileId, error in
            Task { @MainActor in
                guard remainingFileIds.remove(fileId) != nil else { return }
                if let error, self?.downloadError == nil {
                    self?.downloadError = error
                }
                group.leave()
            }
        }
    }

    private func startDownloads(of filesToDownload: [File]) {
        for file in filesToDownload {
            if let publicShareProxy = driveFileManager.publicShareProxy {
                downloadQueue.addPublicShareToQueue(file: file,
                                                    driveFileManager: driveFileManager,
                                                    publicShareProxy: publicShareProxy,
                                                    itemIdentifier: nil,
                                                    onOperationCreated: nil,
                                                    completion: nil)
            } else {
                downloadQueue.addToQueue(file: file, userId: accountManager.currentUserId, itemIdentifier: nil)
            }
        }
    }

    private func finishSendCopy(of selectedFiles: [File],
                                at indexPath: IndexPath) {
        shareDownloadObserver?.cancel()
        shareDownloadObserver = nil

        if let error = downloadError {
            setSendCopyLoading(false, at: indexPath)
            UIConstants.showSnackBarIfNeeded(error: error)
            return
        }

        presentShareSheet(for: localURLs(of: selectedFiles), from: indexPath)
    }

    private func localURLs(of selectedFiles: [File]) -> [URL] {
        selectedFiles.map { file in
            (driveFileManager.getCachedFile(id: file.id) ?? file).localUrl
        }
    }

    @concurrent
    private func prepareShareCopies(
        from sourceURLs: [URL]
    ) async throws -> (directory: URL, files: [URL]) {
        let exportDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)

        do {
            let shareURLs = try await sourceURLs.concurrentMap { sourceURL in
                try Task.checkCancellation()
                let directory = exportDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let shareURL = directory.appendingPathComponent(sourceURL.lastPathComponent)
                try FileManager.default.copyItem(at: sourceURL, to: shareURL)
                return shareURL
            }

            try Task.checkCancellation()
            return (exportDirectory, shareURLs)
        } catch {
            await removeShareCopies(at: exportDirectory)
            throw error
        }
    }

    @concurrent
    private func removeShareCopies(at directory: URL) async {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: directory.path) else { return }

        do {
            try fileManager.removeItem(at: directory)
        } catch {
            Logger.general.error("Error removing temporary share copies: \(error)")
        }
    }

    private func presentShareSheet(
        for sourceURLs: [URL],
        from indexPath: IndexPath
    ) {
        Task { @MainActor in
            defer {
                setSendCopyLoading(false, at: indexPath)
            }

            do {
                let export = try await prepareShareCopies(from: sourceURLs)

                guard viewIfLoaded?.window != nil else {
                    await removeShareCopies(at: export.directory)
                    return
                }

                let activityViewController = UIActivityViewController(activityItems: export.files, applicationActivities: nil)

                activityViewController.completionWithItemsHandler = { _, _, _, error in
                    Task { @MainActor in
                        await self.removeShareCopies(at: export.directory)

                        if let error {
                            UIConstants.showSnackBarIfNeeded(error: error)
                        }
                    }
                }

                let sourceView = collectionView.cellForItem(at: indexPath) ?? collectionView
                activityViewController.popoverPresentationController?.sourceView = sourceView
                present(activityViewController, animated: true)
            } catch {
                UIConstants.showSnackBarIfNeeded(error: error)
            }
        }
    }
}
