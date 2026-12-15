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

import Foundation
import kDriveResources

public enum ScanPageFormat: Int, CaseIterable {
    case standard, freeform

    // Sizes are expressed in PostScript points
    static let metricPageSize = CGSize(width: 595.28, height: 841.89)
    static let usLetterPageSize = CGSize(width: 612.00, height: 792.00)

    /// The printable page size matching the user's locale: US Letter for the US measurement system, A4 otherwise.
    static var standardPageSize: CGSize {
        switch Locale.current.measurementSystem {
        case .us:
            return usLetterPageSize
        default:
            return metricPageSize
        }
    }

    public var title: String {
        switch self {
        case .standard:
            return Self.standardPageSize == Self.usLetterPageSize ? "US Letter" : "A4"
        case .freeform:
            return KDriveResourcesStrings.Localizable.saveScanPageFormatFreeform
        }
    }
}
