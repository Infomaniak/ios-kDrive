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

import Foundation
import InfomaniakCore
import InfomaniakDI
import kDriveCore

final class DirectoryEnumerator: NSObject, NSFileProviderEnumerator {
    @LazyInjectService var uploadDataSource: UploadServiceDataSourceable

    let containerItemIdentifier: NSFileProviderItemIdentifier
    let driveFileManager: DriveFileManager
    let domain: NSFileProviderDomain?

    init(
        containerItemIdentifier: NSFileProviderItemIdentifier,
        driveFileManager: DriveFileManager,
        domain: NSFileProviderDomain?
    ) {
        self.containerItemIdentifier = containerItemIdentifier
        self.driveFileManager = driveFileManager
        self.domain = domain
        super.init()
    }

    func invalidate() {}

    func fetchDroppingCursorIfNeeded(in directory: ProxyFile,
                                     cursor: FileCursor?) async throws -> ValidApiResponse<ListingResult> {
        let apiFetcher = driveFileManager.apiFetcher
        do {
            return try await apiFetcher.files(in: directory, advancedListingCursor: cursor, sortType: .nameAZ).validApiResponse
        } catch let error as DriveError where error == DriveError.invalidCursorError {
            return try await apiFetcher.files(in: directory, advancedListingCursor: nil, sortType: .nameAZ).validApiResponse
        }
    }

    func enumerateItems(for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage) {
        Log.fileProvider("enumerateItems \(String(decoding: page.rawValue, as: UTF8.self))")
        Task { [weak self] in
            Log.fileProvider("enumerateItems start")
            defer {
                Log.fileProvider("enumerateItems end")
            }
            guard let self else {
                observer.finishEnumeratingWithError(NSFileProviderError(.serverUnreachable))
                return
            }

            do {
                let parentDirectory = try driveFileManager.getCachedFile(itemIdentifier: containerItemIdentifier)

                // Add uploading files within the first page
                var uploadFilesItems = [NSFileProviderItem]()
                if page.isInitialPage {
                    let uploadingFiles = uploadDataSource.getUploadingFiles(withParent: parentDirectory.id,
                                                                            userId: driveFileManager.drive.userId,
                                                                            driveId: driveFileManager.driveId)
                    for uploadFile in uploadingFiles {
                        let uploadFileItem = uploadFile.toFileProviderItem(parent: nil,
                                                                           drive: driveFileManager.drive,
                                                                           domain: domain)
                        uploadFilesItems.append(uploadFileItem)
                    }
                    Log.fileProvider("files uploading in progress: \(uploadFilesItems.count) INITIAL")
                } else {
                    Log.fileProvider("skip upload queue, not first page")
                }

                guard !parentDirectory.fullyDownloaded else {
                    let files = Array(parentDirectory.children) + [parentDirectory]
                    let filesItems = files.map { item in
                        autoreleasepool {
                            return item.toFileProviderItem(parent: nil, drive: self.driveFileManager.drive, domain: self.domain)
                        }
                    }

                    let objectsToEnumerate: [NSFileProviderItemProtocol] = uploadFilesItems + filesItems
                    observer.didEnumerate(objectsToEnumerate)
                    observer.finishEnumerating(upTo: nil)
                    return
                }

                let currentPageCursor = page.isInitialPage ? nil : page.toCursor

                let response = try await fetchDroppingCursorIfNeeded(in: parentDirectory.proxify(), cursor: currentPageCursor)

                let files = response.data.files

                try driveFileManager.database.writeTransaction { writableRealm in
                    let liveParentDirectory = try self.driveFileManager.getCachedFile(
                        itemIdentifier: self.containerItemIdentifier,
                        freeze: false,
                        using: writableRealm
                    )

                    for child in files {
                        self.driveFileManager.keepCacheAttributesForFile(
                            newFile: child,
                            keepProperties: [.standard],
                            writableRealm: writableRealm
                        )
                    }

                    try self.driveFileManager.writeChildrenToParent(
                        files,
                        liveParent: liveParentDirectory,
                        responseAt: response.responseAt,
                        isInitialCursor: page.isInitialPage,
                        writableRealm: writableRealm
                    )

                    if let nextCursor = response.cursor {
                        // Last page can contain BOTH files and actions and cannot be handled this way on file provider.
                        // So we process the files and save the previous cursor to get the actions in the enumerate changes
                        if !response.data.actions.isEmpty {
                            liveParentDirectory.lastCursor = currentPageCursor
                        } else {
                            liveParentDirectory.lastCursor = nextCursor
                        }
                        liveParentDirectory.fullyDownloaded = !response.hasMore
                    }
                }

                let pageItems: [NSFileProviderItemProtocol] = uploadFilesItems
                    + response.data.files.map { item in
                        autoreleasepool {
                            return item.toFileProviderItem(parent: nil, drive: self.driveFileManager.drive, domain: self.domain)
                        }
                    }

                Log.fileProvider("didEnumerate \(pageItems.count) items")

                observer.didEnumerate(pageItems)

                if response.hasMore,
                   let nextCursor = response.cursor {
                    observer.finishEnumerating(upTo: NSFileProviderPage(nextCursor))
                } else {
                    observer.finishEnumerating(upTo: nil)
                }
            } catch let error as NSFileProviderError {
                observer.finishEnumeratingWithError(error)
            } catch {
                Log.fileProvider("DirectoryEnumerator - Error in enumerateItems \(error)", level: .error)
                SentryDebug.capture(error: error, context: ["fileId": containerItemIdentifier.rawValue],
                                    contextKey: "DirectoryEnumerator enumerateItems")
                observer.finishEnumeratingWithError(NSFileProviderError(.serverUnreachable))
            }
        }
    }

    func enumerateChanges(for observer: NSFileProviderChangeObserver, from syncAnchor: NSFileProviderSyncAnchor) {
        Log.fileProvider("enumerateChanges \(String(decoding: syncAnchor.rawValue, as: UTF8.self))")
        Task { [weak self] in
            guard let self else {
                observer.finishEnumeratingWithError(NSFileProviderError(.serverUnreachable))
                return
            }

            guard containerItemIdentifier != .rootContainer,
                  let fileId = containerItemIdentifier.toFileId(),
                  let cursor = syncAnchor.toCursor else {
                observer.finishEnumeratingWithError(NSFileProviderError(.syncAnchorExpired))
                return
            }

            do {
                let proxyFile = ProxyFile(driveId: driveFileManager.driveId, id: fileId)
                let response = try await driveFileManager.apiFetcher.files(in: proxyFile,
                                                                           advancedListingCursor: cursor,
                                                                           sortType: .nameAZ).validApiResponse

                let handledActions = FileProviderActionsReducer().reduce(
                    actions: response.data.actions,
                    actionsFiles: response.data.actionsFiles,
                    containerId: fileId
                )

                var updatedItems = [File]()
                var deletedItems = [NSFileProviderItemIdentifier]()

                try driveFileManager.database.writeTransaction { writableRealm in
                    let parentDirectory = try self.driveFileManager.getCachedFile(
                        itemIdentifier: self.containerItemIdentifier,
                        freeze: false,
                        using: writableRealm
                    )

                    for updatedChild in handledActions.updated {
                        self.driveFileManager.keepCacheAttributesForFile(
                            newFile: updatedChild,
                            keepProperties: [.standard],
                            writableRealm: writableRealm
                        )
                        writableRealm.add(updatedChild, update: .all)
                        if updatedChild.id != parentDirectory.id {
                            parentDirectory.children.insert(updatedChild)
                        }
                        updatedItems.append(updatedChild)
                    }

                    let driveId = self.driveFileManager.driveId
                    for movedOutFileId in handledActions.movedOutFileIds {
                        deletedItems.append(NSFileProviderItemIdentifier(movedOutFileId))

                        let movedOutFileUid = File.uid(driveId: driveId, fileId: movedOutFileId)
                        if let existingMovedFile: File = writableRealm.getObject(id: movedOutFileUid) {
                            parentDirectory.children.remove(existingMovedFile)
                        }
                    }

                    for deletedFileId in handledActions.deletedFileIds {
                        deletedItems.append(NSFileProviderItemIdentifier(deletedFileId))
                        updatedItems.removeAll { $0.id == deletedFileId }

                        let deletedFileUid = File.uid(driveId: driveId, fileId: deletedFileId)
                        if let existingDeletedFile: File = writableRealm.getObject(id: deletedFileUid) {
                            writableRealm.delete(existingDeletedFile)
                        }
                    }

                    // parentDirectory could have been deleted above, rendering it invalid
                    if !parentDirectory.isInvalidated {
                        parentDirectory.lastCursor = response.cursor
                    }
                }

                observer.didUpdate(updatedItems.map {
                    $0.toFileProviderItem(
                        parent: nil,
                        drive: self.driveFileManager.drive,
                        domain: self.domain
                    )
                })
                observer.didDeleteItems(withIdentifiers: deletedItems)

                guard let newLastCursor = response.cursor,
                      let nextAnchor = NSFileProviderSyncAnchor(newLastCursor) else {
                    try? resetCursor()
                    observer.finishEnumeratingWithError(NSFileProviderError(.syncAnchorExpired))
                    return
                }

                observer.finishEnumeratingChanges(
                    upTo: nextAnchor,
                    moreComing: response.hasMore
                )
            } catch let error as DriveError where error == DriveError.invalidCursorError {
                try? resetCursor()
                observer.finishEnumeratingWithError(NSFileProviderError(.syncAnchorExpired))
            } catch let error as NSFileProviderError {
                observer.finishEnumeratingWithError(error)
            } catch {
                Log.fileProvider("DirectoryEnumerator - Error in enumerateChanges \(error)", level: .error)
                SentryDebug.capture(error: error, context: ["fileId": containerItemIdentifier.rawValue],
                                    contextKey: "DirectoryEnumerator enumerateChanges")
                observer.finishEnumeratingWithError(NSFileProviderError(.serverUnreachable))
            }
        }
    }

    private func resetCursor() throws {
        try driveFileManager.database.writeTransaction { writableRealm in
            let parentDirectory = try self.driveFileManager.getCachedFile(
                itemIdentifier: self.containerItemIdentifier,
                freeze: false,
                using: writableRealm
            )

            parentDirectory.lastCursor = nil
            parentDirectory.fullyDownloaded = false
        }
    }

    func currentSyncAnchor() async -> NSFileProviderSyncAnchor? {
        guard let file = try? driveFileManager.getCachedFile(itemIdentifier: containerItemIdentifier) else {
            return nil
        }

        guard let lastCursor = file.lastCursor,
              file.fullyDownloaded,
              let anchor = NSFileProviderSyncAnchor(lastCursor) else {
            return nil
        }

        return anchor
    }
}
