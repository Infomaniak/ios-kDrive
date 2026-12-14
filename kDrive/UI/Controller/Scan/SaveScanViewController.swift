/*
 Infomaniak kDrive - iOS App
 Copyright (C) 2021 Infomaniak Network SA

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
import kDriveResources
import OSLog
import UIKit
import VisionKit

final class SaveScanViewController: SaveFileViewController {
    private static let logger = Logger(category: "Scan")

    var scan: VNDocumentCameraScan!
    var scanType = ScanFileFormat.pdf
    var pageFormat = ScanPageFormat.standard
    var worker: SaveScanWorker?

    override func viewDidLoad() {
        tableView.register(cellView: ScanTypeTableViewCell.self)
        tableView.register(
            ScanPageFormatTableViewCell.self,
            forCellReuseIdentifier: String(describing: ScanPageFormatTableViewCell.self)
        )
        super.viewDidLoad()
        sections = [.fileName, .fileType, .pageFormat, .directorySelection]
        worker = SaveScanWorker(scan: scan, resultDelegate: self)

        Task {
            await worker?.detectFileName()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: true)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch sections[indexPath.section] {
        case .fileType:
            let cell = tableView.dequeueReusableCell(type: ScanTypeTableViewCell.self, for: indexPath)
            cell.didSelectIndex = { [weak self] index in
                guard let self,
                      let scanType = ScanFileFormat(rawValue: index) else {
                    return
                }
                self.scanType = scanType
                self.updatePageFormatSection()
            }
            cell.configureWith(scan: scan, selectedType: scanType)
            return cell
        case .pageFormat:
            let cell = tableView.dequeueReusableCell(type: ScanPageFormatTableViewCell.self, for: indexPath)
            cell.didSelectPageFormat = { [weak self] in self?.pageFormat = $0 }
            cell.configure(selectedFormat: pageFormat)
            return cell
        default:
            return super.tableView(tableView, cellForRowAt: indexPath)
        }
    }

    override func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        switch sections[section] {
        case .fileType:
            return HomeTitleView.instantiate(title: KDriveResourcesStrings.Localizable.searchFilterTitle)
        case .pageFormat:
            return HomeTitleView.instantiate(title: KDriveResourcesStrings.Localizable.saveScanPageFormatTitle)
        default:
            return super.tableView(tableView, viewForHeaderInSection: section)
        }
    }

    /// The page format only applies to PDF files.
    private func updatePageFormatSection() {
        let existingIndex = sections.firstIndex(of: .pageFormat)
        if scanType == .pdf, existingIndex == nil, let fileTypeIndex = sections.firstIndex(of: .fileType) {
            sections.insert(.pageFormat, at: fileTypeIndex + 1)
            tableView.insertSections(IndexSet(integer: fileTypeIndex + 1), with: .automatic)
        } else if scanType != .pdf, let existingIndex {
            sections.remove(at: existingIndex)
            tableView.deleteSections(IndexSet(integer: existingIndex), with: .automatic)
        }
    }

    override func didClickOnButton(_ sender: IKLargeButton) {
        let footer = tableView.footerView(forSection: sections.count - 1) as! FooterButtonView
        footer.footerButton.setLoading(true)
        guard let filename = items.first?.name,
              let selectedDriveFileManager,
              let selectedDirectory else {
            footer.footerButton.setLoading(false)
            return
        }

        Task {
            defer { footer.footerButton.setLoading(false) }

            do {
                try await fileImportHelper.upload(
                    scan: scan,
                    name: filename,
                    scanType: scanType,
                    pageFormat: pageFormat,
                    in: selectedDirectory,
                    drive: selectedDriveFileManager.drive
                )
                dismissAndShowUploadInProgress(filename: filename)
            } catch {
                showUploadError()
            }
        }
    }

    override static func instantiate(driveFileManager: DriveFileManager?) -> SaveScanViewController {
        let viewController = Storyboard.scan
            .instantiateViewController(withIdentifier: "SaveScanViewController") as! SaveScanViewController
        viewController.selectedDriveFileManager = driveFileManager
        return viewController
    }
}

// MARK: - Snackbar

extension SaveScanViewController {
    private func dismissAndShowUploadInProgress(filename: String) {
        let parent = presentingViewController
        dismiss(animated: true) {
            parent?.dismiss(animated: true) {
                UIConstants.showSnackBar(message: KDriveResourcesStrings.Localizable.allUploadInProgress(filename))
            }
        }
    }

    private func showUploadError() {
        UIConstants.showSnackBar(message: KDriveResourcesStrings.Localizable.errorUpload)
    }
}

// MARK: - SaveScanWorkerDelegate

extension SaveScanViewController: SaveScanWorkerDelegate {
    func recognizedStrings(_ strings: [String]) {
        // Use the first string as the filename
        guard let firstResult = strings.first else {
            Self.logger.info("Unable to recognise text.")
            return
        }

        guard let fileNameSection = sections.firstIndex(of: .fileName) else {
            Self.logger.error("Unable refresh section for fileName.")
            return
        }

        items.first?.name = firstResult.localizedCapitalized
        tableView.reloadSections(IndexSet(integer: fileNameSection), with: .automatic)
    }

    func errorWhileProcessing(_ error: Error?) {
        Self.logger.error("failed with error: \(error).")
    }
}
