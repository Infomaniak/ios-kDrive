/*
 Infomaniak kDrive - iOS App
 Copyright (C) 2026 Infomaniak Network SA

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
import Testing

@Suite("UTMatomoBulkAction")
struct UTMatomoBulkAction {
    @Test("Several items use the bulk prefix with the shared suffix", arguments: [
        (MatomoBulkAction.addFavorite, "bulkAddFavorite"),
        (MatomoBulkAction.colorFolder, "bulkColorFolder"),
        (MatomoBulkAction.copy, "bulkCopy"),
        (MatomoBulkAction.download, "bulkDownload"),
        (MatomoBulkAction.setOffline, "bulkSetOffline"),
        (MatomoBulkAction.trash, "bulkTrash")
    ])
    func multipleItems(action: MatomoBulkAction, expected: String) {
        #expect(action.eventName(numberOfItems: 2) == expected)
    }

    @Test("A single item uses the bulkSingle prefix with the shared suffix", arguments: [
        (MatomoBulkAction.addFavorite, "bulkSingleAddFavorite"),
        (MatomoBulkAction.colorFolder, "bulkSingleColorFolder"),
        (MatomoBulkAction.copy, "bulkSingleCopy"),
        (MatomoBulkAction.download, "bulkSingleDownload"),
        (MatomoBulkAction.setOffline, "bulkSingleSetOffline"),
        (MatomoBulkAction.trash, "bulkSingleTrash")
    ])
    func singleItem(action: MatomoBulkAction, expected: String) {
        #expect(action.eventName(numberOfItems: 1) == expected)
    }
}
