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

@testable import kDriveCore
import Testing

@Suite
struct UTAvailableOfflineChange {
    @Test func emptySelectionHasNoTarget() {
        let change = AvailableOfflineChange(files: [])

        #expect(!change.makeAvailable)
        #expect(change.targetFiles.isEmpty)
    }

    @Test func directoryOnlySelectionHasNoTarget() {
        let change = AvailableOfflineChange(files: [
            File.availableOfflineFixture(id: 1, isDirectory: true),
            File.availableOfflineFixture(id: 2, isDirectory: true)
        ])

        #expect(!change.makeAvailable)
        #expect(change.targetFiles.isEmpty)
    }

    @Test func allFlaggedSelectionRemovesEveryFile() {
        let change = AvailableOfflineChange(files: [
            File.availableOfflineFixture(id: 1, isFlagged: true),
            File.availableOfflineFixture(id: 2, isFlagged: true)
        ])

        #expect(!change.makeAvailable)
        #expect(change.targetFiles.map(\.id) == [1, 2])
    }

    @Test func unflaggedSelectionMakesEveryFileAvailable() {
        let change = AvailableOfflineChange(files: [
            File.availableOfflineFixture(id: 1),
            File.availableOfflineFixture(id: 2)
        ])

        #expect(change.makeAvailable)
        #expect(change.targetFiles.map(\.id) == [1, 2])
    }

    @Test func mixedSelectionMakesOnlyUnflaggedFilesAvailable() {
        let change = AvailableOfflineChange(files: [
            File.availableOfflineFixture(id: 1, isFlagged: true),
            File.availableOfflineFixture(id: 2),
            File.availableOfflineFixture(id: 3, isFlagged: true),
            File.availableOfflineFixture(id: 4)
        ])

        #expect(change.makeAvailable)
        #expect(change.targetFiles.map(\.id) == [2, 4])
    }

    @Test func directoriesDoNotAffectDirectionOrTargets() {
        let removal = AvailableOfflineChange(files: [
            File.availableOfflineFixture(id: 1, isDirectory: true),
            File.availableOfflineFixture(id: 2, isFlagged: true),
            File.availableOfflineFixture(id: 3, isDirectory: true)
        ])
        let addition = AvailableOfflineChange(files: [
            File.availableOfflineFixture(id: 1, isDirectory: true),
            File.availableOfflineFixture(id: 2),
            File.availableOfflineFixture(id: 3, isFlagged: true)
        ])

        #expect(!removal.makeAvailable)
        #expect(removal.targetFiles.map(\.id) == [2])
        #expect(addition.makeAvailable)
        #expect(addition.targetFiles.map(\.id) == [2])
    }
}
