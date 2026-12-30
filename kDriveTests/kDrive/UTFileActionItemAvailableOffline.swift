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

@testable import kDrive
import kDriveCore
import kDriveResources
import Testing
import UIKit

@Suite
@MainActor
struct UTFileActionItemAvailableOffline {
    struct SingleFileCase: CustomTestStringConvertible, Sendable {
        let status: AvailableOfflineStatus
        let showsAvailable: Bool
        let isOn: Bool
        let animated: Bool
        let showsFileProgress: Bool
        let testDescription: String
    }

    struct SelectionCase: CustomTestStringConvertible, Sendable {
        let selectionIsAvailableOffline: Bool
        let isRunning: Bool
        let showsAvailable: Bool
        let isOn: Bool
        let showsIndeterminateProgress: Bool
        let testDescription: String
    }

    @Test(arguments: [
        SingleFileCase(status: .available, showsAvailable: true, isOn: true, animated: false,
                       showsFileProgress: false, testDescription: "available"),
        SingleFileCase(status: .downloading, showsAvailable: false, isOn: true, animated: true,
                       showsFileProgress: true, testDescription: "downloading"),
        SingleFileCase(status: .notAvailable, showsAvailable: false, isOn: false, animated: true,
                       showsFileProgress: false, testDescription: "not available"),
        SingleFileCase(status: .flaggedWithoutLocalCopy, showsAvailable: false, isOn: false, animated: true,
                       showsFileProgress: false,
                       testDescription: "documented quirk: flagged without local copy shows as not available")
    ])
    func singleFileItemFollowsStatus(singleFileCase: SingleFileCase) {
        let fileId = 42
        let item = FileActionItem.availableOffline(status: singleFileCase.status, fileId: fileId)

        expectOfflineItem(
            item,
            showsAvailable: singleFileCase.showsAvailable,
            defaultImage: KDriveResourcesAsset.availableOffline.image,
            defaultTint: KDriveResourcesAsset.iconColor.color
        )
        #expect(item.toggle == FileActionItem.Toggle(isOn: singleFileCase.isOn, animated: singleFileCase.animated))
        let expectedProgress: FileActionItem.Progress? = singleFileCase.showsFileProgress ? .file(id: fileId) : nil
        #expect(item.progress == expectedProgress)
    }

    @Test(arguments: [
        SelectionCase(selectionIsAvailableOffline: true, isRunning: false, showsAvailable: true, isOn: true,
                      showsIndeterminateProgress: false, testDescription: "available selection"),
        SelectionCase(selectionIsAvailableOffline: true, isRunning: true, showsAvailable: true, isOn: true,
                      showsIndeterminateProgress: true, testDescription: "available selection while running"),
        SelectionCase(selectionIsAvailableOffline: false, isRunning: false, showsAvailable: false, isOn: false,
                      showsIndeterminateProgress: false, testDescription: "unavailable selection"),
        SelectionCase(selectionIsAvailableOffline: false, isRunning: true, showsAvailable: false, isOn: false,
                      showsIndeterminateProgress: true, testDescription: "unavailable selection while running")
    ])
    func selectionItemFollowsSelectionAndActivity(selectionCase: SelectionCase) {
        let item = FileActionItem.availableOffline(
            selectionIsAvailableOffline: selectionCase.selectionIsAvailableOffline,
            isRunning: selectionCase.isRunning
        )

        expectOfflineItem(
            item,
            showsAvailable: selectionCase.showsAvailable,
            defaultImage: FloatingPanelAction.offline.image,
            defaultTint: FloatingPanelAction.offline.tintColor
        )
        #expect(item.toggle == FileActionItem.Toggle(isOn: selectionCase.isOn, animated: false))
        let expectedProgress: FileActionItem.Progress? = selectionCase.showsIndeterminateProgress ? .indeterminate : nil
        #expect(item.progress == expectedProgress)
    }

    private func expectOfflineItem(
        _ item: FileActionItem,
        showsAvailable: Bool,
        defaultImage: UIImage,
        defaultTint: UIColor
    ) {
        #expect(item.action == FloatingPanelAction.offline)
        #expect(item.title == FloatingPanelAction.offline.name)
        #expect(item.isEnabled)
        #expect(item.image == (showsAvailable ? KDriveResourcesAsset.check.image : defaultImage))
        expectSameColor(item.tintColor, showsAvailable ? KDriveResourcesAsset.greenColor.color : defaultTint)
    }

    private func expectSameColor(_ color: UIColor, _ expectedColor: UIColor) {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            #expect(color.resolvedColor(with: traits) == expectedColor.resolvedColor(with: traits))
        }
    }
}
