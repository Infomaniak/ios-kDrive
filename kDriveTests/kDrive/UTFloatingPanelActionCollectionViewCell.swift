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
import kDriveResources
import Testing
import UIKit

@Suite
@MainActor
struct UTFloatingPanelActionCollectionViewCell {
    @Test func rendersAvailableItemWithoutProgress() throws {
        let cell = try makeCell()

        cell.configure(with: .availableOffline(status: .available, fileId: 1))

        #expect(cell.titleLabel.text == FloatingPanelAction.offline.name)
        #expect(cell.iconImageView.image == KDriveResourcesAsset.check.image)
        #expect(!cell.iconImageView.isHidden)
        #expect(cell.progressView.isHidden)
        #expect(!cell.switchView.isHidden)
        #expect(cell.switchView.isOn)
        #expect(cell.disabledView.isHidden)
        #expect(cell.isUserInteractionEnabled)
    }

    @Test func rendersIndeterminateProgressUntilReuse() throws {
        let cell = try makeCell()

        cell.configure(with: .availableOffline(selectionIsAvailableOffline: false, isRunning: true))

        #expect(cell.iconImageView.isHidden)
        #expect(!cell.progressView.isHidden)
        #expect(!cell.switchView.isHidden)
        #expect(!cell.switchView.isOn)

        cell.prepareForReuse()

        #expect(!cell.iconImageView.isHidden)
        #expect(cell.progressView.isHidden)
        #expect(cell.switchView.isHidden)
        #expect(!cell.switchView.isOn)
    }

    @Test func reconfiguringClearsToggleAndProgress() throws {
        let cell = try makeCell()
        cell.configure(with: .availableOffline(selectionIsAvailableOffline: true, isRunning: true))
        let download = FloatingPanelAction.download

        cell.configure(with: FileActionItem(
            action: download,
            title: download.name,
            image: download.image,
            tintColor: download.tintColor,
            isEnabled: false
        ))

        #expect(cell.titleLabel.text == download.name)
        #expect(cell.iconImageView.image == download.image)
        #expect(!cell.iconImageView.isHidden)
        #expect(cell.progressView.isHidden)
        #expect(cell.switchView.isHidden)
        #expect(!cell.disabledView.isHidden)
        #expect(!cell.isUserInteractionEnabled)
    }

    private func makeCell() throws -> FloatingPanelActionCollectionViewCell {
        let cellType = FloatingPanelActionCollectionViewCell.self
        let nib = UINib(nibName: String(describing: cellType), bundle: Bundle(for: cellType))
        let cell = nib.instantiate(withOwner: nil).first { $0 is FloatingPanelActionCollectionViewCell }
        return try #require(cell as? FloatingPanelActionCollectionViewCell)
    }
}
