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

import UIKit

/// Rendering values of a floating panel action, resolved by the panel so that the cell does not query services.
struct FileActionItem: Equatable {
    struct Toggle: Equatable {
        let isOn: Bool
        let animated: Bool
    }

    enum Progress: Equatable {
        case indeterminate
        case file(id: Int)
    }

    let action: FloatingPanelAction
    var title: String
    var image: UIImage
    var tintColor: UIColor
    var isEnabled = true
    var toggle: Toggle?
    var progress: Progress?
}
