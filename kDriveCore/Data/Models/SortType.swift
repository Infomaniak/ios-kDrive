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

import kDriveResources
import RealmSwift

public enum SortType: String {
    case nameAZ
    case nameZA
    case older
    case newer
    case biggest
    case smallest
    case ext
    case olderDelete
    case newerDelete
    case type
    case relevance

    public struct SortTypeValue {
        public let apiValue: String
        public let order: String
        public let translation: String
        public let realmKeyPath: PartialKeyPath<File>

        public var sortDescriptor: RealmSwift.SortDescriptor {
            return SortDescriptor(keyPath: realmKeyPath, ascending: order == "asc")
        }
    }

    public var value: SortTypeValue {
        switch self {
        case .nameAZ:
            return SortTypeValue(
                apiValue: "name",
                order: "asc",
                translation: KDriveResourcesStrings.Localizable.sortNameAZ,
                realmKeyPath: \.sortedName
            )
        case .nameZA:
            return SortTypeValue(
                apiValue: "name",
                order: "desc",
                translation: KDriveResourcesStrings.Localizable.sortNameZA,
                realmKeyPath: \.sortedName
            )
        case .older:
            return SortTypeValue(
                apiValue: "last_modified_at",
                order: "asc",
                translation: KDriveResourcesStrings.Localizable.sortOlder,
                realmKeyPath: \.lastModifiedAt
            )
        case .newer:
            return SortTypeValue(
                apiValue: "last_modified_at",
                order: "desc",
                translation: KDriveResourcesStrings.Localizable.sortRecent,
                realmKeyPath: \.lastModifiedAt
            )
        case .biggest:
            return SortTypeValue(
                apiValue: "size",
                order: "desc",
                translation: KDriveResourcesStrings.Localizable.sortBigger,
                realmKeyPath: \.size
            )
        case .smallest:
            return SortTypeValue(
                apiValue: "size",
                order: "asc",
                translation: KDriveResourcesStrings.Localizable.sortSmaller,
                realmKeyPath: \.size
            )
        case .ext:
            return SortTypeValue(
                apiValue: "files",
                order: "asc",
                translation: KDriveResourcesStrings.Localizable.sortExtension,
                realmKeyPath: \.name
            )
        case .olderDelete:
            return SortTypeValue(
                apiValue: "deleted_at",
                order: "asc",
                translation: KDriveResourcesStrings.Localizable.sortOlder,
                realmKeyPath: \.deletedAt
            )
        case .newerDelete:
            return SortTypeValue(
                apiValue: "deleted_at",
                order: "desc",
                translation: KDriveResourcesStrings.Localizable.sortRecent,
                realmKeyPath: \.deletedAt
            )
        case .type:
            return SortTypeValue(apiValue: "type", order: "asc", translation: "", realmKeyPath: \.type)
        case .relevance:
            return SortTypeValue(
                apiValue: "relevance",
                order: "asc",
                translation: KDriveResourcesStrings.Localizable.sortMostRelevant,
                realmKeyPath: \.sortedName
            )
        }
    }

    public func compare(_ lhs: File, _ rhs: File) -> Bool {
        switch self {
        case .nameAZ, .ext, .relevance, .type, .olderDelete, .newerDelete:
            return lhs.sortedName < rhs.sortedName
        case .nameZA:
            return lhs.sortedName > rhs.sortedName
        case .older:
            return lhs.lastModifiedAt < rhs.lastModifiedAt
        case .newer:
            return lhs.lastModifiedAt > rhs.lastModifiedAt
        case .biggest:
            return (lhs.size ?? 0) > (rhs.size ?? 0)
        case .smallest:
            return (lhs.size ?? 0) < (rhs.size ?? 0)
        }
    }
}
