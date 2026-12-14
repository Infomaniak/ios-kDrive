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

import Foundation
import VisionKit

struct PDFScanImportHelper {
    func convertScanToPDF(scan: VNDocumentCameraScan, pageFormat: ScanPageFormat) -> Data? {
        return convertToPDF(pageCount: scan.pageCount, pageFormat: pageFormat) { scan.imageOfPage(at: $0) }
    }

    /// Builds a PDF with every page sharing the standard page width.
    /// Standard pages keep the standard size (landscape for landscape images) with the image centered;
    /// freeform pages are as tall as needed to match the image aspect ratio.
    func convertToPDF(
        pageCount: Int,
        pageFormat: ScanPageFormat,
        standardSize: CGSize = ScanPageFormat.standardPageSize,
        imageProvider: (Int) -> UIImage
    ) -> Data? {
        let pdfData = NSMutableData()

        guard let consumer = CGDataConsumer(data: pdfData),
              let pdfContext = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            return nil
        }

        for pageIndex in 0 ..< pageCount {
            let pageImage = imageProvider(pageIndex)
            guard let pageData = pageImage.jpegData(compressionQuality: FileImportHelper.pdfCompression),
                  let compressedPageImage = UIImage(data: pageData) else {
                return nil
            }

            guard let cgImage = compressedPageImage.cgImage else { continue }
            autoreleasepool {
                let imageSize = compressedPageImage.size
                let size: CGSize
                let drawRect: CGRect
                switch pageFormat {
                case .standard:
                    let isLandscape = imageSize.width > imageSize.height
                    size = isLandscape ? CGSize(width: standardSize.height, height: standardSize.width) : standardSize
                    let scale = min(size.width / imageSize.width, size.height / imageSize.height)
                    let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
                    drawRect = CGRect(
                        x: (size.width - drawSize.width) / 2,
                        y: (size.height - drawSize.height) / 2,
                        width: drawSize.width,
                        height: drawSize.height
                    )
                case .freeform:
                    size = CGSize(width: standardSize.width, height: standardSize.width * imageSize.height / imageSize.width)
                    drawRect = CGRect(origin: .zero, size: size)
                }
                var mediaBox = CGRect(origin: .zero, size: size)
                pdfContext.beginPage(mediaBox: &mediaBox)
                pdfContext.draw(cgImage, in: drawRect)

                pdfContext.endPage()
            }
        }

        pdfContext.closePDF()

        return pdfData as Data
    }
}
