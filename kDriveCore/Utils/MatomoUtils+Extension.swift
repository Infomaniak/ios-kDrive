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

import InfomaniakCoreCommonUI
import InfomaniakDI

public extension MatomoUtils.View {
    static let shareAndRights = MatomoUtils.View(displayName: "ShareAndRights")
    static let save = MatomoUtils.View(displayName: "Save")
    static let search = MatomoUtils.View(displayName: "Search")
    static let uploadQueue = MatomoUtils.View(displayName: "UploadQueue")
    static let preview = MatomoUtils.View(displayName: "Preview")
    static let menu = MatomoUtils.View(displayName: "Menu")
    static let settings = MatomoUtils.View(displayName: "Settings")
    static let store = MatomoUtils.View(displayName: "Store")
    static let security = MatomoUtils.View(displayName: "Security")
}

public extension MatomoUtils.EventCategory {
    static let newElement = MatomoUtils.EventCategory(displayName: "newElement")
    static let fileListFileAction = MatomoUtils.EventCategory(displayName: "fileListFileAction")
    static let picturesFileAction = MatomoUtils.EventCategory(displayName: "picturesFileAction")
    static let fileInfo = MatomoUtils.EventCategory(displayName: "fileInfo")
    static let shareAndRights = MatomoUtils.EventCategory(displayName: "shareAndRights")
    static let colorFolder = MatomoUtils.EventCategory(displayName: "colorFolder")
    static let categories = MatomoUtils.EventCategory(displayName: "categories")
    static let search = MatomoUtils.EventCategory(displayName: "search")
    static let fileList = MatomoUtils.EventCategory(displayName: "fileList")
    static let comment = MatomoUtils.EventCategory(displayName: "comment")
    static let drive = MatomoUtils.EventCategory(displayName: "drive")
    static let settings = MatomoUtils.EventCategory(displayName: "settings")
    static let photoSync = MatomoUtils.EventCategory(displayName: "photoSync")
    static let displayStyle = MatomoUtils.EventCategory(displayName: "displayStyle")
    static let inApp = MatomoUtils.EventCategory(displayName: "inApp")
    static let trash = MatomoUtils.EventCategory(displayName: "trash")
    static let dropbox = MatomoUtils.EventCategory(displayName: "dropbox")
    static let preview = MatomoUtils.EventCategory(displayName: "preview")
    static let mediaPlayer = MatomoUtils.EventCategory(displayName: "mediaPlayer")
    static let shortcuts = MatomoUtils.EventCategory(displayName: "shortcuts")
    static let deeplink = MatomoUtils.EventCategory(displayName: "deeplink")
    static let publicShareAction = MatomoUtils.EventCategory(displayName: "publicShareAction")
    static let myKSuite = MatomoUtils.EventCategory(displayName: "myKSuite")
    static let myKSuiteUpgradeBottomSheet = MatomoUtils.EventCategory(displayName: "myKSuiteUpgradeBottomSheet")
    static let kSuiteProUpgradeBottomSheet = MatomoUtils.EventCategory(displayName: "kSuiteProUpgradeBottomSheet")
}

/// Multi-selection actions tracked as `bulk<Action>` / `bulkSingle<Action>`, with suffixes shared with Android.
public enum MatomoBulkAction: String {
    case addFavorite = "AddFavorite"
    case colorFolder = "ColorFolder"
    case copy = "Copy"
    case download = "Download"
    case setOffline = "SetOffline"

    /// `bulkSingle` is used when exactly one item is targeted, `bulk` otherwise.
    public func eventName(numberOfItems: Int) -> String {
        "bulk\(numberOfItems <= 1 ? "Single" : "")\(rawValue)"
    }
}

public extension MatomoUtils {
    func trackBulk(_ action: MatomoBulkAction, category: MatomoUtils.EventCategory, numberOfItems: Int) {
        track(eventWithCategory: category, name: action.eventName(numberOfItems: numberOfItems), value: Float(numberOfItems))
    }
}

public extension SortType {
    /// Shared cross-platform Matomo name for the sort options offered in the file list.
    /// Types that are not available there have no name and are not tracked.
    var matomoName: String? {
        switch self {
        case .nameAZ: return "sortNameAsc"
        case .nameZA: return "sortNameDesc"
        case .newer: return "sortRecent"
        case .older: return "sortOlder"
        case .biggest: return "sortBigger"
        case .smallest: return "sortSmaller"
        case .relevance: return "sortMostRelevant"
        case .olderDelete: return "sortOlder"
        case .newerDelete: return "sortRecent"
        case .ext, .type: return nil
        }
    }
}

public extension MatomoUtils {
    enum MediaPlayerType: String {
        case audio, video
    }

    // MARK: - DropBox

    func trackDropBoxSettings(_ settings: DropBoxSettings, passwordEnabled: Bool) {
        track(eventWithCategory: .dropbox, name: "switchEmailOnFileImport", value: settings.emailWhenFinished)
        track(eventWithCategory: .dropbox, name: "switchProtectWithPassword", value: passwordEnabled)
        track(eventWithCategory: .dropbox, name: "switchExpirationDate", value: settings.validUntil != nil)
        track(eventWithCategory: .dropbox, name: "switchLimitStorageSpace", value: settings.limitFileSize != nil)
        if let size = settings.limitFileSize {
            track(eventWithCategory: .dropbox, action: .input, name: "changeLimitStorage", value: Float(size.toGibibytes))
        }
    }

    // MARK: - Preview file

    func trackPreview(file: File) {
        track(eventWithCategory: .preview, name: "preview\(file.convertedType.rawValue.capitalized)")
    }

    // MARK: - Media player

    func trackMediaPlayer(playMedia: MatomoUtils.MediaPlayerType) {
        track(eventWithCategory: .mediaPlayer, name: "play\(playMedia.rawValue.capitalized)")
    }

    func trackMediaPlayer(leaveAt percentage: Double?) {
        track(eventWithCategory: .mediaPlayer, name: "duration", value: Float(percentage ?? 0))
    }
}
