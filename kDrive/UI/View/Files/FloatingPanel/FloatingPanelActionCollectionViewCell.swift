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

import InfomaniakCore
import InfomaniakCoreUIKit
import InfomaniakDI
import kDriveCore
import kDriveResources
import UIKit

class FloatingPanelActionCollectionViewCell: UICollectionViewCell {
    @IBOutlet var disabledView: UIView!
    @IBOutlet var highlightedView: UIView!
    @IBOutlet var iconImageView: UIImageView!
    @IBOutlet var progressView: RPCircularProgress!
    @IBOutlet var titleLabel: IKLabel!
    @IBOutlet var switchView: UISwitch!
    @IBOutlet var chipContainerView: UIView!

    private var observationToken: ObservationToken?
    @LazyInjectService private var downloadQueue: DownloadQueueable

    override var isHighlighted: Bool {
        didSet {
            setHighlighting()
        }
    }

    private func setHighlighting() {
        highlightedView.isHidden = !isHighlighted
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        switchView.isHidden = true
        progressView.setInfomaniakStyle()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        stopObservingProgress()
        setProgress(nil)
        switchView.setOn(false, animated: false)
        switchView.isHidden = true
        chipContainerView.subviews.forEach { $0.removeFromSuperview() }
    }

    func configure(with item: FileActionItem) {
        titleLabel.text = item.title
        iconImageView.image = item.image
        iconImageView.tintColor = item.tintColor
        iconImageView.isAccessibilityElement = false
        setEnabled(item.isEnabled)

        if let toggle = item.toggle {
            switchView.isHidden = false
            switchView.setOn(toggle.isOn, animated: toggle.animated)
        } else {
            switchView.isHidden = true
        }

        switch item.progress {
        case .file(let id):
            observeProgress(true, fileId: id)
        case .indeterminate:
            stopObservingProgress()
            setProgress(-1)
        case nil:
            stopObservingProgress()
            setProgress(nil)
        }
    }

    func configure(with action: FloatingPanelAction,
                   file: File?,
                   showProgress: Bool,
                   driveFileManager: DriveFileManager,
                   currentPackId: DrivePackId? = nil) {
        titleLabel.text = action.name
        iconImageView.image = action.image
        iconImageView.tintColor = action.tintColor
        iconImageView.isAccessibilityElement = false

        switch action {
        case .favorite:
            guard let file, file.isFavorite else { return }
            titleLabel.text = action.reverseName
            iconImageView.tintColor = KDriveResourcesAsset.favoriteColor.color
        case .upsaleColor:
            guard currentPackId == .myKSuite else { return }
            configureChip()
        case .convertToDropbox:
            guard driveFileManager.drive.dropboxQuotaExceeded else { return }
            if currentPackId == .myKSuite {
                configureChip()
            } else if driveFileManager.drive.pack.kSuiteProUpgradePath != nil {
                configureKSuiteProChip()
            }
        case .download:
            guard let file else { return }
            observeProgress(showProgress, fileId: file.id)
        default:
            break
        }
    }

    func configure(with action: FloatingPanelAction,
                   files: [File],
                   driveFileManager: DriveFileManager,
                   showProgress: Bool,
                   archiveId: String?,
                   currentPackId: DrivePackId? = nil) {
        configure(with: action, file: nil, showProgress: false, driveFileManager: driveFileManager, currentPackId: currentPackId)

        switch action {
        case .favorite:
            if files.allSatisfy(\.isFavorite) {
                titleLabel.text = action.reverseName
                iconImageView.tintColor = KDriveResourcesAsset.favoriteColor.color
            }
        case .download:
            if let archiveId {
                observeProgress(showProgress, archiveId: archiveId)
            } else {
                setProgress(showProgress ? -1 : nil)
            }
        case .folderColor:
            let containsColorableFiles = files.contains(where: \.canBeColored)
            setEnabled(containsColorableFiles)
        case .manageCategories:
            let filesAreDisabled = files.allSatisfy(\.isDisabled)
            setEnabled(!filesAreDisabled)
        case .sendCopy:
            setProgress(showProgress ? -1 : nil)
        default:
            break
        }
    }

    func configureChip() {
        let chipView = MyKSuiteChip.instantiateGrayChip()

        chipView.translatesAutoresizingMaskIntoConstraints = false
        chipContainerView.addSubview(chipView)

        NSLayoutConstraint.activate([
            chipView.leadingAnchor.constraint(equalTo: chipContainerView.leadingAnchor),
            chipView.trailingAnchor.constraint(equalTo: chipContainerView.trailingAnchor),
            chipView.topAnchor.constraint(equalTo: chipContainerView.topAnchor),
            chipView.bottomAnchor.constraint(equalTo: chipContainerView.bottomAnchor)
        ])
    }

    func configureKSuiteProChip() {
        let chip = KSuiteProChipController()
        guard let chipView = chip.view else {
            return
        }

        chipView.translatesAutoresizingMaskIntoConstraints = false
        chipContainerView.addSubview(chipView)

        NSLayoutConstraint.activate([
            chipView.leadingAnchor.constraint(equalTo: chipContainerView.leadingAnchor),
            chipView.trailingAnchor.constraint(equalTo: chipContainerView.trailingAnchor),
            chipView.topAnchor.constraint(equalTo: chipContainerView.topAnchor),
            chipView.bottomAnchor.constraint(equalTo: chipContainerView.bottomAnchor)
        ])
    }

    func observeProgress(_ showProgress: Bool, fileId: Int) {
        stopObservingProgress()
        setProgress(showProgress ? -1 : nil)
        if showProgress {
            observationToken = downloadQueue.observeFileDownloadProgress(self, fileId: fileId) { _, progress in
                Task { @MainActor [weak self] in
                    self?.setProgress(progress)
                }
            }
        }
    }

    func observeProgress(_ showProgress: Bool, archiveId: String) {
        observationToken?.cancel()
        setProgress(showProgress ? -1 : nil)
        if showProgress {
            observationToken = downloadQueue.observeArchiveDownloadProgress(self, archiveId: archiveId) { _, progress in
                Task { @MainActor [weak self] in
                    self?.setProgress(progress)
                }
            }
        }
    }

    private func stopObservingProgress() {
        observationToken?.cancel()
        observationToken = nil
    }

    func setProgress(_ progress: CGFloat? = -1) {
        if let downloadProgress = progress, downloadProgress < 1 {
            iconImageView.isHidden = true
            progressView.isHidden = false
            if downloadProgress < 0 {
                progressView.enableIndeterminate()
            } else {
                progressView.enableIndeterminate(false)
                progressView.updateProgress(downloadProgress)
            }
        } else {
            iconImageView.isHidden = false
            progressView.isHidden = true
        }
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            disabledView.isHidden = true
            disabledView.superview?.sendSubviewToBack(disabledView)
            isUserInteractionEnabled = true
        } else {
            disabledView.backgroundColor = KDriveResourcesAsset.backgroundCardViewColor.color
            disabledView.isHidden = false
            disabledView.superview?.bringSubviewToFront(disabledView)
            isUserInteractionEnabled = false
        }
    }
}
