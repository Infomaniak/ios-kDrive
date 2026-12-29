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
import InfomaniakCore
import InfomaniakCoreDB
@testable import InfomaniakDI
@testable import kDrive
@testable import kDriveCore
import RealmSwift
import Testing
import UIKit

extension ResolverTests {
    @Suite
    @MainActor
    struct UTPublicShareImportDestination {
        @Test func folderPickerDisablesFolderFromAnotherDrive() throws {
            let fixture = try PublicShareImportFixture()
            defer { fixture.tearDown() }

            let picker = try fixture.folderPicker(folderDriveId: fixture.otherDriveId, restrictedDriveId: fixture.drive.id)
            picker.loadViewIfNeeded()

            #expect(!picker.selectFolderButton.isEnabled)
        }

        @Test func folderPickerAllowsFolderFromImportDrive() throws {
            let fixture = try PublicShareImportFixture()
            defer { fixture.tearDown() }

            let picker = try fixture.folderPicker(folderDriveId: fixture.drive.id, restrictedDriveId: fixture.drive.id)
            picker.loadViewIfNeeded()

            #expect(picker.selectFolderButton.isEnabled)
        }

        @Test func folderPickerWithoutRestrictionAllowsFolderFromAnotherDrive() throws {
            let fixture = try PublicShareImportFixture()
            defer { fixture.tearDown() }

            let picker = try fixture.folderPicker(folderDriveId: fixture.otherDriveId, restrictedDriveId: nil)
            picker.loadViewIfNeeded()

            #expect(picker.selectFolderButton.isEnabled)
        }

        @Test func saveFileRejectsFolderFromAnotherDrive() throws {
            let fixture = try PublicShareImportFixture()
            defer { fixture.tearDown() }
            let ownFolder = File(id: 7, name: "Own folder", driveId: fixture.drive.id)
            let controller = fixture.publicShareSaveFileController(selectedDirectory: ownFolder)

            controller.didSelectFolder(File(id: 8, name: "External folder", driveId: fixture.otherDriveId))
            #expect(controller.selectedDirectory?.id == ownFolder.id)

            controller.didSelectFolder(File(id: 9, name: "Shared folder", driveId: fixture.drive.id))
            #expect(controller.selectedDirectory?.id == 9)
        }

        @Test func failedImportShowsErrorAndKeepsSheetOpen() async throws {
            let apiFetcher = FailingImportApiFetcher()
            let fixture = try PublicShareImportFixture(apiFetcher: apiFetcher)
            defer { fixture.tearDown() }
            let folder = File(id: 7, name: "Own folder", driveId: fixture.drive.id)
            let controller = fixture.publicShareSaveFileController(selectedDirectory: folder)
            var didSave = false
            var didDismiss = false
            controller.onSave = { didSave = true }
            controller.onDismissViewController = { didDismiss = true }

            let saveButton = IKLargeButton(frame: .zero)
            controller.didClickOnButton(saveButton)
            #expect(!saveButton.isEnabled)

            try await waitUntil { saveButton.isEnabled }

            #expect(saveButton.isEnabled)
            #expect(apiFetcher.destinationDriveId == fixture.drive.id)
            #expect(apiFetcher.destinationFolderId == folder.id)
            #expect(!didSave)
            #expect(!didDismiss)
        }

        private func waitUntil(_ condition: () -> Bool) async throws {
            var attempts = 0
            while !condition(), attempts < 200 {
                attempts += 1
                try await Task.sleep(for: .milliseconds(10))
            }
        }
    }
}

@MainActor
private final class PublicShareImportFixture {
    let drive = Drive()
    let otherDriveId: Int
    let driveFileManager: DriveFileManager
    private let driveInfoRealm: Realm
    private let savedFactories: [String: Factoryable]
    private let savedServices: [String: Any]

    init(apiFetcher: DriveApiFetcher = DriveApiFetcher()) throws {
        let resolver = SimpleResolver.sharedResolver
        savedFactories = resolver.factories
        savedServices = resolver.store
        resolver.removeAll()
        _ = TestTargetAssemblyHelper(configuration: .minimal)

        let configuration = Realm.Configuration(inMemoryIdentifier: UUID().uuidString)
        driveInfoRealm = try Realm(configuration: configuration)
        let database = TransactionExecutor(realmAccessible: RealmAccessor(
            realmURL: nil, realmConfiguration: configuration, excludeFromBackup: false
        ))
        resolver.store(factory: Factory(type: Transactionable.self) { _, _ in database },
                       forCustomTypeIdentifier: kDriveDBID.driveInfo)
        let accountManager = MockAccountManager()
        resolver.store(factory: Factory(type: AccountManageable.self) { _, _ in accountManager })

        drive.id = Int.random(in: 100_000 ... 999_999_999)
        drive.userId = drive.id
        otherDriveId = drive.id + 1
        driveFileManager = DriveFileManager(drive: drive, apiFetcher: apiFetcher)
        accountManager.currentDriveFileManager = driveFileManager
    }

    func folderPicker(folderDriveId: Int, restrictedDriveId: Int?) throws -> SelectFolderViewController {
        let folder = File(id: 42, name: "Folder", driveId: folderDriveId)
        let rights = Rights()
        rights.canMoveInto = true
        folder.capabilities = rights
        try driveFileManager.database.writeTransaction { $0.add(folder) }

        return SelectFolderViewController(
            viewModel: SelectFolderViewModel(driveFileManager: driveFileManager, currentDirectory: folder),
            originDirectory: nil,
            restrictedDriveId: restrictedDriveId
        )
    }

    func publicShareSaveFileController(selectedDirectory: File) -> SaveFileViewController {
        let controller = SaveFileViewController.instantiate(driveFileManager: driveFileManager)
        controller.publicShareProxy = PublicShareProxy(driveId: otherDriveId, fileId: 1, shareLinkUid: "share-link-uid")
        controller.selectedDirectory = selectedDirectory
        controller.loadViewIfNeeded()
        return controller
    }

    func tearDown() {
        _ = try? Realm.deleteFiles(for: driveFileManager.realmConfiguration)
        withExtendedLifetime(driveInfoRealm) {}
        let resolver = SimpleResolver.sharedResolver
        resolver.removeAll()
        resolver.factories = savedFactories
        resolver.store = savedServices
    }
}

private final class FailingImportApiFetcher: DriveApiFetcher {
    struct ImportError: Error {}

    private(set) var destinationDriveId: Int?
    private(set) var destinationFolderId: Int?

    override func importShareLinkFiles(publicShareProxy: PublicShareProxy,
                                       destinationDriveId: Int,
                                       destinationFolderId: Int,
                                       fileIds: [Int]?,
                                       exceptIds: [Int]?,
                                       password: String? = nil) async throws -> ValidServerResponse<FileExternalImport> {
        self.destinationDriveId = destinationDriveId
        self.destinationFolderId = destinationFolderId
        throw ImportError()
    }
}
