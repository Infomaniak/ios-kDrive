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

import InfomaniakCoreCommonUI
import InfomaniakDI
import InfomaniakPrivacyManagement
import kDriveCore
import kDriveResources
import SwiftPackageListUI
import SwiftUI
import UIKit

class AboutTableViewController: BaseGroupedTableViewController {
    private enum AboutRow: CaseIterable {
        case privacy, dataPrivacy, sourceCode, libraries, license, version

        var url: URL? {
            switch self {
            case .privacy:
                return URLConstants.rgpd.url
            case .sourceCode:
                return URLConstants.sourceCode.url
            case .license:
                return URLConstants.gpl.url
            default:
                return nil
            }
        }
    }

    private let rows = AboutRow.allCases
    private let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    private let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String

    override func viewDidLoad() {
        super.viewDidLoad()
        title = KDriveResourcesStrings.aboutTitle

        tableView.register(cellView: ParameterAboutTableViewCell.self)
        tableView.register(cellView: AboutDetailTableViewCell.self)

        navigationItem.hideBackButtonText()
    }

    override func viewDidAppear(_ animated: Bool) {
        @InjectService var matomo: MatomoUtils
        super.viewDidAppear(animated)
        matomo.track(view: [MatomoUtils.View.menu.displayName, MatomoUtils.View.settings.displayName, "About"])
    }

    // MARK: - Table view data source

    override func numberOfSections(in _: UITableView) -> Int {
        return 1
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return rows.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch rows[indexPath.row] {
        case .privacy:
            let cell = tableView.dequeueReusableCell(type: ParameterAboutTableViewCell.self, for: indexPath)
            cell.titleLabel.text = KDriveResourcesStrings.aboutPrivacyTitle
            return cell
        case .dataPrivacy:
            let cell = tableView.dequeueReusableCell(type: ParameterAboutTableViewCell.self, for: indexPath)
            cell.titleLabel.text = KDriveResourcesStrings.settingsOptionDataManagement
            return cell
        case .sourceCode:
            let cell = tableView.dequeueReusableCell(type: ParameterAboutTableViewCell.self, for: indexPath)
            cell.titleLabel.text = KDriveResourcesStrings.aboutSourceCodeTitle
            return cell
        case .libraries:
            let cell = tableView.dequeueReusableCell(type: ParameterAboutTableViewCell.self, for: indexPath)
            cell.titleLabel.text = KDriveResourcesStrings.aboutLibrariesTitle
            return cell
        case .license:
            let cell = tableView.dequeueReusableCell(type: AboutDetailTableViewCell.self, for: indexPath)
            cell.titleLabel.text = KDriveResourcesStrings.aboutLicenseTitle
            cell.detailLabel.text = KDriveResourcesStrings.aboutLicenseDescription
            return cell
        case .version:
            let cell = tableView.dequeueReusableCell(type: AboutDetailTableViewCell.self, for: indexPath)
            cell.accessoryImageView.isHidden = true
            cell.titleLabel.text = KDriveResourcesStrings.aboutAppVersionTitle
            cell.detailLabel.text = Constants.appVersionLabel()
            return cell
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = rows[indexPath.row]
        switch row {
        case .privacy, .sourceCode, .license:
            if let url = row.url {
                UIApplication.shared.open(url)
            }
        case .dataPrivacy:
            let privacyVC = AboutPrivacyViewBridgeController.instantiate()
            navigationController?.pushViewController(privacyVC, animated: true)
        case .libraries:
            let acknowledgmentsViewController = SPLAcknowledgmentsTableViewController()
            acknowledgmentsViewController.tableView.backgroundColor =
                KDriveResourcesAsset.backgroundColor.color
            acknowledgmentsViewController.canOpenRepositoryLink = true
            navigationController?.pushViewController(acknowledgmentsViewController, animated: true)
            acknowledgmentsViewController.navigationItem.title =
                KDriveResourcesStrings.aboutLibrariesTitle
        case .version: break
        }
    }
}
