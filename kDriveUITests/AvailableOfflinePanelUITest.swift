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

import kDriveResources
import XCTest

extension AppUITest {
    private var offlinePhotoCell: XCUIElement {
        collectionViewsQuery.cells.containing(.staticText, identifier: AppUITest.imageFileName).firstMatch
    }

    private var offlinePhotoMenuButton: XCUIElement {
        offlinePhotoCell.buttons[KDriveResourcesStrings.Localizable.buttonMenu]
    }

    private var offlineActionCell: XCUIElement {
        collectionViewsQuery.cells
            .containing(.staticText, identifier: KDriveResourcesStrings.Localizable.buttonAvailableOffline)
            .firstMatch
    }

    private var offlineActionSwitch: XCUIElement {
        offlineActionCell.switches.firstMatch
    }

    func testAvailableOfflinePanelRedisplaysToggledState() {
        let testName = "UITest - Available offline panel - \(Date())"
        launchAppFromScratch()
        goToMyFolders()

        let root = createDirectoryWithPhoto(name: testName)
        currentName = root

        openOfflinePhotoActionPanel()
        assertOfflineSwitch(isOn: false, "Photo should not be available offline yet")
        offlineActionCell.tap()
        XCTAssertTrue(waitForOfflineSwitch(isOn: true), "Switch should turn on once the photo is available offline")
        closeOfflineActionPanel()
        waitForOfflinePhotoIndicator(isShown: true)

        openOfflinePhotoActionPanel()
        assertOfflineSwitch(isOn: true, "Reopened panel should show the photo as available offline")
        attachOfflineScreenshot(named: "single-reopened-on")

        offlineActionCell.tap()
        XCTAssertTrue(waitForOfflineSwitch(isOn: false), "Switch should turn off once the photo is no longer offline")
        closeOfflineActionPanel()
        waitForOfflinePhotoIndicator(isShown: false)

        openOfflinePhotoActionPanel()
        assertOfflineSwitch(isOn: false, "Reopened panel should show the photo as not available offline")
        attachOfflineScreenshot(named: "single-reopened-off")
        closeOfflineActionPanel()
    }

    func testAvailableOfflineMultiSelectionRedisplaysToggledState() {
        let testName = "UITest - Available offline selection panel - \(Date())"
        launchAppFromScratch()
        goToMyFolders()

        let root = createDirectoryWithPhoto(name: testName)
        currentName = root

        openOfflinePhotoSelectionPanel()
        assertOfflineSwitch(isOn: false, "Selected photo should not be available offline yet")
        offlineActionCell.tap()
        waitForOfflineSelectionPanelCompletion(
            snackbarMessage: KDriveResourcesStrings.Localizable.fileListAddOfflineConfirmationSnackbar(1)
        )
        waitForOfflinePhotoIndicator(isShown: true)

        openOfflinePhotoSelectionPanel()
        assertOfflineSwitch(isOn: true, "Reopened panel should show the selection as available offline")
        attachOfflineScreenshot(named: "multi-reopened-on")

        offlineActionCell.tap()
        waitForOfflineSelectionPanelCompletion(
            snackbarMessage: KDriveResourcesStrings.Localizable.fileListRemoveOfflineConfirmationSnackbar(1)
        )
        waitForOfflinePhotoIndicator(isShown: false)

        openOfflinePhotoSelectionPanel()
        assertOfflineSwitch(isOn: false, "Reopened panel should show the selection as not available offline")
        attachOfflineScreenshot(named: "multi-reopened-off")
        closeOfflineActionPanel()
        endOfflinePhotoSelection()
    }

    // MARK: - Helping methods

    private func openOfflinePhotoActionPanel() {
        XCTAssertTrue(
            offlinePhotoMenuButton.waitForExistence(timeout: AppUITest.defaultTimeout),
            "Uploaded photo should be displayed with its menu button"
        )
        offlinePhotoMenuButton.tap()
        app.swipeUp()
        XCTAssertTrue(
            offlineActionSwitch.waitForExistence(timeout: defaultTimeOut),
            "Available offline switch should be displayed in the file action panel"
        )
    }

    private func openOfflinePhotoSelectionPanel() {
        XCTAssertTrue(
            offlinePhotoMenuButton.waitForExistence(timeout: AppUITest.defaultTimeout),
            "Uploaded photo should be displayed outside selection mode"
        )
        longPressToSelect(cellNamed: AppUITest.imageFileName)
        // Cells hide their menu button in selection mode, leaving the selection bar menu as the only match.
        XCTAssertTrue(
            waitForOffline(offlinePhotoMenuButton, toMatch: NSPredicate(format: "exists == false")),
            "Selection mode should hide the photo menu button"
        )
        let selectionMenuButton = collectionViewsQuery.buttons[KDriveResourcesStrings.Localizable.buttonMenu].firstMatch
        XCTAssertTrue(
            waitForOffline(selectionMenuButton, toMatch: NSPredicate(format: "isEnabled == true")),
            "Selection menu button should be enabled once the photo is selected"
        )
        selectionMenuButton.tap()
        XCTAssertTrue(
            offlineActionSwitch.waitForExistence(timeout: defaultTimeOut),
            "Available offline switch should be displayed in the multiple selection panel"
        )
    }

    private func closeOfflineActionPanel() {
        closeFileMenu()
        XCTAssertTrue(
            waitForOffline(offlineActionCell, toMatch: NSPredicate(format: "exists == false")),
            "Action panel should be dismissed"
        )
    }

    /// Once every selected file is updated, the panel shows a snackbar, dismisses itself and ends selection mode.
    private func waitForOfflineSelectionPanelCompletion(snackbarMessage: String) {
        XCTAssertTrue(
            app.staticTexts[snackbarMessage].waitForExistence(timeout: AppUITest.defaultTimeout),
            "Confirmation snackbar should be displayed once the selection is updated"
        )
        XCTAssertTrue(
            waitForOffline(offlineActionCell, toMatch: NSPredicate(format: "exists == false")),
            "Multiple selection panel should dismiss itself"
        )
        XCTAssertTrue(
            offlinePhotoMenuButton.waitForExistence(timeout: defaultTimeOut),
            "Selection mode should end once the panel is dismissed"
        )
    }

    private func endOfflinePhotoSelection() {
        let closeSelectionButton = navigationBars.buttons[KDriveResourcesStrings.Localizable.buttonClose].firstMatch
        XCTAssertTrue(
            closeSelectionButton.waitForExistence(timeout: defaultTimeOut),
            "Selection close button should be displayed"
        )
        closeSelectionButton.tap()
        XCTAssertTrue(offlinePhotoMenuButton.waitForExistence(timeout: defaultTimeOut), "Selection mode should end")
    }

    private func assertOfflineSwitch(isOn: Bool, _ message: String) {
        XCTAssertEqual(offlineActionSwitch.value as? String, isOn ? "1" : "0", message)
    }

    private func waitForOfflineSwitch(isOn: Bool) -> Bool {
        let predicate = NSPredicate(format: "value == %@", isOn ? "1" : "0")
        return waitForOffline(offlineActionSwitch, toMatch: predicate)
    }

    /// The file list row shows its Available Offline indicator only while the photo has an offline local copy.
    private func waitForOfflinePhotoIndicator(isShown: Bool) {
        let indicator = offlinePhotoCell.images[KDriveResourcesStrings.Localizable.buttonAvailableOffline]
        let predicate = NSPredicate(format: "exists == %@", NSNumber(value: isShown))
        XCTAssertTrue(
            waitForOffline(indicator, toMatch: predicate),
            "File list indicator should be \(isShown ? "shown" : "hidden") after closing the panel"
        )
    }

    private func waitForOffline(
        _ element: XCUIElement,
        toMatch predicate: NSPredicate,
        timeout: TimeInterval = AppUITest.defaultTimeout
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    private func attachOfflineScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
