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

@testable import kDriveCore
import PDFKit
import Testing
import UIKit

@Suite("UTPDFScanImportHelper")
struct UTPDFScanImportHelper {
    private let pageSize = ScanPageFormat.metricPageSize

    private func makeImage(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test("Every page uses the standard size, swapped for landscape images")
    func pagesUseStandardSize() throws {
        let images = [
            makeImage(width: 1500, height: 2000),
            makeImage(width: 1000, height: 2000),
            makeImage(width: 2000, height: 1000)
        ]

        let data = try #require(PDFScanImportHelper().convertToPDF(
            pageCount: images.count,
            pageFormat: .standard,
            standardSize: pageSize
        ) { images[$0] })
        let document = try #require(PDFDocument(data: data))

        #expect(document.pageCount == 3)
        let expectedSizes = [
            pageSize,
            pageSize,
            CGSize(width: pageSize.height, height: pageSize.width)
        ]
        for (index, expected) in expectedSizes.enumerated() {
            let bounds = try #require(document.page(at: index)).bounds(for: .mediaBox)
            #expect(bounds.size == expected)
        }
    }

    @Test("Freeform pages share the standard width and follow the image aspect ratio")
    func freeformPagesFollowImageAspectRatio() throws {
        let images = [
            makeImage(width: 1000, height: 2000),
            makeImage(width: 2000, height: 1000)
        ]

        let data = try #require(PDFScanImportHelper().convertToPDF(
            pageCount: images.count,
            pageFormat: .freeform,
            standardSize: pageSize
        ) { images[$0] })
        let document = try #require(PDFDocument(data: data))

        #expect(document.pageCount == 2)
        let expectedHeights = [pageSize.width * 2, pageSize.width / 2]
        for (index, expectedHeight) in expectedHeights.enumerated() {
            let bounds = try #require(document.page(at: index)).bounds(for: .mediaBox)
            #expect(abs(bounds.width - pageSize.width) < 0.01)
            #expect(abs(bounds.height - expectedHeight) < 0.01)
        }
    }
}
