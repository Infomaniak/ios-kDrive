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

import AppLock
import BackgroundTasks
import DeviceAssociation
import Foundation
import InAppTwoFactorAuthentication
import InfomaniakBugTracker
import InfomaniakCore
import InfomaniakCoreCommonUI
import InfomaniakCoreDB
import InfomaniakDI
import InfomaniakLogin
import InfomaniakNotifications
import InterAppLogin
import kDriveResources
import MyKSuite
import os.log

/// Something that can associate a custom identifier with a `Factory`
public typealias FactoryWithIdentifier = (factory: Factory, identifier: String?)

/// Something that setups the service factories
open class CoreTargetAssembly: TargetAssembly {
    private static let appGroupName = "group.\(bundleId)"
    private static let sharedAppGroupName = "group.com.infomaniak"
    private static let realmRootPath = "drives"

    public static let bundleId = "com.infomaniak.drive"
    public static let loginConfig = InfomaniakLogin.Config(clientId: "9473D73C-C20F-4971-9E10-D957C563FA68",
                                                           loginURL: URL(
                                                               string: "https://\(ApiEnvironment.current.loginHost)/"
                                                           )!,
                                                           accessType: nil)
    /// Networking related services
    private static var networkingServices: [Factory] {
        return [
            Factory(type: InfomaniakNetworkLogin.self) { _, _ in
                return InfomaniakNetworkLogin(config: loginConfig)
            },
            Factory(type: InfomaniakNetworkLoginable.self) { _, resolver in
                try resolver.resolve(type: InfomaniakNetworkLogin.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: InfomaniakLoginable.self) { _, _ in
                InfomaniakLogin(config: loginConfig)
            },
            Factory(type: AccountManageable.self) { _, _ in
                AccountManager()
            },
            Factory(type: BackgroundUploadSessionManager.self) { _, _ in
                BackgroundUploadSessionManager()
            },
            Factory(type: BackgroundDownloadSessionManager.self) { _, _ in
                BackgroundDownloadSessionManager()
            },
            Factory(type: PhotoLibraryUploader.self) { _, _ in
                PhotoLibraryUploader()
            },
            Factory(type: PhotoLibraryUploadable.self) { _, resolver in
                try resolver.resolve(type: PhotoLibraryUploader.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: PhotoLibraryQueryable.self) { _, resolver in
                try resolver.resolve(type: PhotoLibraryUploader.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: PhotoLibraryScanable.self) { _, resolver in
                try resolver.resolve(type: PhotoLibraryUploader.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: PhotoLibrarySyncable.self) { _, resolver in
                try resolver.resolve(type: PhotoLibraryUploader.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: FileImportHelper.self) { _, _ in
                FileImportHelper()
            },
            Factory(type: FileProviderServiceable.self) { _, _ in
                FileProviderService()
            },
            Factory(type: DeeplinkServiceable.self) { _, _ in
                DeeplinkService()
            },
            Factory(type: DeeplinkParsable.self) { _, _ in
                DeeplinkParser(
                    sharedContainerURL: FileManager.default.containerURL(
                        forSecurityApplicationGroupIdentifier: KDriveFileSharingConstants.appGroupIdentifier
                    )
                )
            },
            Factory(type: PublicShareApiFetcher.self) { _, _ in
                PublicShareApiFetcher()
            }
        ]
    }

    /// Misc services
    private static var miscServices: [Factory] {
        return [
            Factory(type: KeychainHelper.self) { _, _ in
                KeychainHelper(accessGroup: AccountManager.accessGroup)
            },
            Factory(type: TokenStore.self) { _, _ in
                TokenStore()
            },
            Factory(type: ConnectedAccountManagerable.self) { _, _ in
                ConnectedAccountManager(currentAppKeychainIdentifier: AppIdentifierBuilder.driveKeychainIdentifier)
            },
            Factory(type: DownloadQueueable.self) { _, _ in
                DownloadQueue()
            },
            Factory(type: UploadServiceable.self) { _, _ in
                UploadService()
            },
            Factory(type: DynamicIslandServiceable.self) { _, _ in
                if #available(iOS 26.0, *) {
                    DynamicIslandService()
                } else {
                    UnavailableDynamicIslandService()
                }
            },
            Factory(type: DynamicIslandUploadProgressTracker.self) { _, _ in
                DynamicIslandUploadProgressTracker()
            },
            Factory(type: DriveFileManagerResolvable.self) { _, _ in
                DriveFileManagerResolver()
            },
            Factory(type: UploadServiceDataSourceable.self) { _, resolver in
                try resolver.resolve(type: UploadServiceable.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: UploadNotifiable.self) { _, resolver in
                try resolver.resolve(type: UploadServiceable.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: UploadObservable.self) { _, resolver in
                try resolver.resolve(type: UploadServiceable.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: UploadPublishable.self) { _, resolver in
                try resolver.resolve(type: UploadServiceable.self,
                                     forCustomTypeIdentifier: nil,
                                     factoryParameters: nil,
                                     resolver: resolver)
            },
            Factory(type: UploadQueueStateDelegate.self) { _, _ in
                UploadParallelismOrchestrator()
            },
            Factory(type: BGTaskScheduler.self) { _, _ in
                BGTaskScheduler.shared
            },
            Factory(type: AppLockHelping.self) { _, _ in
                AppLockHelper(
                    appLockUIConfiguration: AppLockUIConfiguration(
                        logoImage: KDriveResourcesAsset.logo.swiftUIImage,
                        lockImage: KDriveResourcesAsset.lockInfomaniak.swiftUIImage,
                        ikButtonTheme: .drive
                    ),
                    userDefaults: UserDefaults.shared
                )
            },
            Factory(type: FileManagerable.self) { _, _ in
                FileManager.default
            },
            Factory(type: FileMetadatable.self) { _, _ in
                FileMetadata()
            },
            Factory(type: FreeSpaceService.self) { _, _ in
                FreeSpaceService()
            },
            Factory(type: NotificationsHelpable.self) { _, _ in
                NotificationsHelper()
            },
            Factory(type: AppGroupPathProvidable.self) { _, _ in
                guard let provider = AppGroupPathProvider(realmRootPath: realmRootPath, appGroupIdentifier: appGroupName) else {
                    fatalError("unable to initialise AppGroupPathProvider securely")
                }
                return provider
            },
            Factory(type: DeviceManagerable.self) { _, _ in
                let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as! String? ?? "x.x"
                return DeviceManager(appGroupIdentifier: sharedAppGroupName,
                                     appMarketingVersion: version,
                                     capabilities: [.twoFactorAuthenticationChallengeApproval])
            },
            Factory(type: InAppTwoFactorAuthenticationManagerable.self) { _, _ in
                InAppTwoFactorAuthenticationManager()
            },
            Factory(type: InfomaniakNotifications.self) { _, _ in
                InfomaniakNotifications(appGroup: appGroupName)
            },
            Factory(type: PhotoLibrarySavable.self) { _, _ in
                PhotoLibrarySaver()
            },
            Factory(type: PhotoLibraryCleanerServiceable.self) { _, _ in
                PhotoLibraryCleanerService()
            },
            Factory(type: BackgroundTasksServiceable.self) { _, _ in
                BackgroundTasksService()
            },
            Factory(type: ReviewManageable.self) { _, _ in
                ReviewManager(userDefaults: UserDefaults.shared, actionBeforeFirstReview: 50)
            },
            Factory(type: AvailableOfflineManageable.self) { _, _ in
                AvailableOfflineManager()
            },
            Factory(type: DriveInfosManager.self) { _, _ in
                DriveInfosManager()
            },
            Factory(type: MediaPlayerOrchestrator.self) { _, _ in
                MediaPlayerOrchestrator()
            },
            Factory(type: MyKSuiteStore.self) { _, _ in
                MyKSuiteStore()
            },
            Factory(type: MatomoUtils.self) { _, _ in
                let matomo = MatomoUtils(siteId: Constants.matomoId, baseURL: URLConstants.matomo.url)
                #if DEBUG
                matomo.optOut(true)
                #endif
                return matomo
            },
            Factory(type: BugTracker.self) { _, _ in
                BugTracker(info: BugTrackerInfo(project: "app-mobile-drive"))
            }
        ]
    }

    /// Debug services
    static var debugServices: [FactoryWithIdentifier] {
        let loggerFactory = Factory(type: Logger.self) { parameters, _ in
            guard let category = parameters?["category"] as? String else {
                fatalError("Please pass a category")
            }
            let subsystem = Bundle.main.bundleIdentifier!
            return Logger(subsystem: subsystem, category: category)
        }

        return [
            (loggerFactory, "UploadOperation"),
            (loggerFactory, "BackgroundSessionManager"),
            (loggerFactory, "UploadQueue"),
            (loggerFactory, "DownloadQueue"),
            (loggerFactory, "BGTaskScheduling"),
            (loggerFactory, "PhotoLibraryUploader"),
            (loggerFactory, "AppDelegate"),
            (loggerFactory, "FileProvider"),
            (loggerFactory, "DriveInfosManager"),
            (loggerFactory, "SceneDelegate"),
            (loggerFactory, "SyncedAuthenticator"),
            (loggerFactory, "FileList"),
            (loggerFactory, "Default")
        ]
    }

    /// DB Transactions
    static var transactionableServices: [FactoryWithIdentifier] {
        let uploadsTransactionable = Factory(type: Transactionable.self) { _, _ in
            let realmConfiguration = DriveFileManager.constants.uploadsRealmConfiguration
            let realmAccessor = RealmAccessor(realmURL: realmConfiguration.fileURL,
                                              realmConfiguration: realmConfiguration,
                                              excludeFromBackup: true)
            return TransactionExecutor(realmAccessible: realmAccessor)
        }

        let driveInfoTransactionable = Factory(type: Transactionable.self) { _, _ in
            let realmConfiguration = DriveInfosManager.realmConfiguration
            let realmAccessible = RealmAccessor(realmURL: nil,
                                                realmConfiguration: realmConfiguration,
                                                excludeFromBackup: false)
            return TransactionExecutor(realmAccessible: realmAccessible)
        }

        return [
            (uploadsTransactionable, kDriveDBID.uploads),
            (driveInfoTransactionable, kDriveDBID.driveInfo)
        ]
    }

    static var uploadQueues: [FactoryWithIdentifier] {
        let globalUploadQueue = Factory(type: UploadQueueable.self) { _, resolver in
            let queueCoordinationDelegate = try resolver.resolve(type: UploadQueueStateDelegate.self,
                                                                 forCustomTypeIdentifier: nil,
                                                                 factoryParameters: nil,
                                                                 resolver: resolver)

            return UploadQueue(queueCoordinationDelegate: queueCoordinationDelegate)
        }

        let photoUploadQueue = Factory(type: UploadQueueable.self) { _, resolver in
            let queueCoordinationDelegate = try resolver.resolve(type: UploadQueueStateDelegate.self,
                                                                 forCustomTypeIdentifier: nil,
                                                                 factoryParameters: nil,
                                                                 resolver: resolver)

            return PhotoUploadQueue(queueCoordinationDelegate: queueCoordinationDelegate)
        }

        return [
            (globalUploadQueue, UploadQueueID.global),
            (photoUploadQueue, UploadQueueID.photo)
        ]
    }

    override public init() {
        ApiEnvironment.current = .prod
        super.init()
    }

    override open class func getTargetServices() -> [Factory] {
        return networkingServices + miscServices
    }

    override public class func getServicesWithIdentifier() -> [FactoryWithIdentifier] {
        return debugServices + transactionableServices + uploadQueues
    }
}

public extension SimpleResolver {
    static func register(_ factories: [Factory]) {
        factories.forEach { SimpleResolver.sharedResolver.store(factory: $0) }
    }

    static func register(_ factoriesWithIdentifier: [FactoryWithIdentifier]) {
        factoriesWithIdentifier.forEach { SimpleResolver.sharedResolver.store(factory: $0.0, forCustomTypeIdentifier: $0.1) }
    }
}
