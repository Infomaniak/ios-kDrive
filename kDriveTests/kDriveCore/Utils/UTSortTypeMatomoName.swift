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

@Suite("UTSortTypeMatomoName")
struct UTSortTypeMatomoName {
    @Test("File list sort types map to shared Matomo names", arguments: [
        (SortType.nameAZ, "sortNameAsc"),
        (SortType.nameZA, "sortNameDesc"),
        (SortType.newer, "sortRecent"),
        (SortType.older, "sortOlder"),
        (SortType.biggest, "sortBigger"),
        (SortType.smallest, "sortSmaller"),
        (SortType.relevance, "sortMostRelevant"),
        (SortType.olderDelete, "sortOlder"),
        (SortType.newerDelete, "sortRecent")
    ])
    func fileListSortNames(type: SortType, expected: String) {
        #expect(type.matomoName == expected)
    }

    @Test("Sort types unavailable in the file list are not tracked", arguments: [SortType.ext, .type])
    func untrackedSortTypes(type: SortType) {
        #expect(type.matomoName == nil)
    }
}
