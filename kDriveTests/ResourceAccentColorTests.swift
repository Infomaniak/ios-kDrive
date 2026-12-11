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

import kDriveResources
import Testing
import UIKit

@MainActor
@Suite("App global accent color")
struct ResourceAccentColorTests {
    @Test func appDeclaresSharedAccentColor() throws {
        let accentName = try #require(Bundle.main.object(forInfoDictionaryKey: "NSAccentColorName") as? String)
        #expect(accentName == "infomaniakColor")

        let appColor = try #require(UIColor(named: accentName, in: .main, compatibleWith: nil))
        expectSameColor(appColor, KDriveResourcesAsset.infomaniakColor.color)
    }

    private func expectSameColor(_ lhs: UIColor, _ rhs: UIColor, sourceLocation: SourceLocation = #_sourceLocation) {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let lhsComponents = rgbaComponents(of: lhs.resolvedColor(with: traits))
            let rhsComponents = rgbaComponents(of: rhs.resolvedColor(with: traits))
            #expect(
                zip(lhsComponents, rhsComponents).allSatisfy { abs($0 - $1) < 0.01 },
                "\(style.rawValue): \(lhsComponents) != \(rhsComponents)",
                sourceLocation: sourceLocation
            )
        }
    }

    private func rgbaComponents(of color: UIColor) -> [CGFloat] {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }
}
