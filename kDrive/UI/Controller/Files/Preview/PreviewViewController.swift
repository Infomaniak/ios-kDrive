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

import AppIntents
import AVFoundation
import InfomaniakCore
import InfomaniakCoreCommonUI
import InfomaniakDI
import kDriveCore
import kDriveResources
import Nuke
import OSLog
import PDFKit
import SafariServices
import Sentry
import UIKit

@MainActor protocol PreviewContentCellDelegate: AnyObject {
    func pdfPreviewUpdated(fileId: Int, currentPage: Int, totalPages: Int)
    func setFullscreen(_ fullscreen: Bool?)
    func errorWhilePreviewing(fileId: Int, error: Error)
    func openWith(from: UIView)
    func presentVideoPlayer(_ controller: UIViewController, completion: (() -> Void)?)
    func fileActionPanelFrame(in view: UIView) -> CGRect?
    var fileActionPanelHeight: CGFloat { get }
    var isFullscreenPreview: Bool { get }
}

final class PreviewViewController: UIViewController, PreviewContentCellDelegate, SceneStateRestorable {
    @LazyInjectService private var matomo: MatomoUtils
    @LazyInjectService var accountManager: AccountManageable
    @LazyInjectService var downloadQueue: DownloadQueueable

    @IBOutlet var collectionView: UICollectionView!
    private var previewFiles = [File]()
    private var previewErrors = [Int: PreviewError]()
    private var driveFileManager: DriveFileManager!
    private var normalFolderHierarchy = true
    private var initialLoading = true
    private let breadcrumbSessionId = UUID().uuidString
    var presentationOrigin = PresentationOrigin.fileList
    private var shouldScrollToCurrentIndex = true
    var currentIndex = IndexPath(row: 0, section: 0) {
        didSet {
            saveSceneState()
        }
    }

    var currentPreviewedFileId: Int {
        return currentFile.id
    }

    var filesForRestoration: [File] {
        previewFiles
    }

    var indexForRestoration: Int {
        currentIndex.item
    }

    private var editButtonHidden: Bool {
        driveFileManager.isPublicShare
    }

    private var currentDownloadOperation: DownloadAuthenticatedOperation?
    private let pdfPageLabel = UILabel(frame: .zero)
    private var titleWidthConstraint: NSLayoutConstraint?
    private var titleHeightConstraint: NSLayoutConstraint?
    @IBOutlet var statusBarView: UIView!
    private var fullScreenPreview = false
    private var isPlaybackFullscreen = false
    private var isFileActionsTransitioning = false
    private var pendingFileActionsVisibility: (isVisible: Bool, animated: Bool)?

    var fileInformationsViewController: FileActionsFloatingPanelViewController!

    private var currentFile: File {
        get {
            return previewFiles[currentIndex.row]
        }
        set {
            previewFiles[currentIndex.row] = newValue
        }
    }

    private static let smallDetentHeight: CGFloat = 75

    private let smallDetent = UISheetPresentationController.Detent.custom(
        identifier: .init("smallDetent")
    ) { _ in
        smallDetentHeight
    }

    var fileActionPanelHeight: CGFloat {
        isBookPreviewLayout ? 0 : Self.smallDetentHeight
    }

    func fileActionPanelFrame(in view: UIView) -> CGRect? {
        guard !fullScreenPreview, !isBookPreviewLayout,
              let panel = fileInformationsViewController,
              panel.presentingViewController != nil,
              let panelView = panel.viewIfLoaded,
              let window = view.window,
              panelView.window === window else { return nil }
        return panelView.convert(panelView.bounds, to: view)
    }

    var isFullscreenPreview: Bool {
        return fullScreenPreview
    }

    private var backgroundExtensionView: UIView?
    private var backgroundExtensionImageView: UIImageView?
    var lastAppliedBookPreviewLayout: Bool?

    enum PreviewLayout {
        case standard
        case sideBySide
        case stacked
    }

    var previewLayout = PreviewLayout.standard
    var isBookPreviewLayout: Bool {
        previewLayout != .standard
    }

    var isSidebarVisible: Bool {
        guard let splitViewController = splitViewController else { return false }
        switch splitViewController.displayMode {
        case .oneBesideSecondary, .oneOverSecondary, .twoBesideSecondary, .twoOverSecondary, .twoDisplaceSecondary:
            return true
        default:
            return false
        }
    }

    var fileActionsDetents: [UISheetPresentationController.Detent] {
        if previewLayout == .sideBySide {
            return [.medium(), .large()]
        }

        if previewLayout == .stacked {
            return [.medium()]
        }

        return presentationOrigin == .activities ? [.medium()] : [smallDetent, .medium(), .large()]
    }

    private func setupBackgroundExtensionView() {
        guard #available(iOS 26.0, *) else { return }

        let extensionView = UIBackgroundExtensionView()
        let imageView = UIImageView()

        extensionView.translatesAutoresizingMaskIntoConstraints = false
        extensionView.automaticallyPlacesContentView = false

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true

        extensionView.contentView = imageView

        view.insertSubview(extensionView, at: 0)

        NSLayoutConstraint.activate([
            extensionView.topAnchor.constraint(equalTo: view.topAnchor),
            extensionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            extensionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            extensionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            imageView.topAnchor.constraint(equalTo: collectionView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: collectionView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: collectionView.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: collectionView.bottomAnchor)
        ])

        backgroundExtensionView = extensionView
        backgroundExtensionImageView = imageView
        updateBackgroundExtensionForCurrentFile()
    }

    private var navBarHeight: CGFloat {
        navigationController?.navigationBar.frame.height ?? 0
    }

    private var statusBarHeight: CGFloat {
        statusBarView.frame.height
    }

    private var networkObserver: ObservationToken?
    var indexBeforeBoundsChange: IndexPath?
    private var boundsObserver: NSKeyValueObservation?
    var isUpdatingSheetContainer = false
    var isFileActionsLayoutUpdateScheduled = false

    override func viewDidLoad() {
        super.viewDidLoad()
        collectionView.backgroundColor = KDriveResourcesAsset.previewBackgroundColor.color
        statusBarView.backgroundColor = KDriveResourcesAsset.previewBackgroundColor.color
        view.backgroundColor = KDriveResourcesAsset.previewBackgroundColor.color

        collectionView.collectionViewLayout = createFullscreenLayout()
        collectionView.register(cellView: NoPreviewCollectionViewCell.self)
        collectionView.register(cellView: DownloadingPreviewCollectionViewCell.self)
        collectionView.register(cellView: ImagePreviewCollectionViewCell.self)
        collectionView.register(cellView: PdfPreviewCollectionViewCell.self)
        collectionView.register(VideoCollectionViewCell.self, forCellWithReuseIdentifier: VideoCollectionViewCell.identifier)
        collectionView.register(cellView: OfficePreviewCollectionViewCell.self)
        collectionView.register(AudioCollectionViewCell.self, forCellWithReuseIdentifier: AudioCollectionViewCell.identifier)
        collectionView.register(cellView: CodePreviewCollectionViewCell.self)
        collectionView.contentInsetAdjustmentBehavior = .never

        boundsObserver = collectionView.observe(\.bounds, options: [.old]) { [weak self] collectionView, change in
            guard let self,
                  let oldSize = change.oldValue?.size,
                  oldSize != collectionView.bounds.size else { return }
            self.indexBeforeBoundsChange = self.indexBeforeBoundsChange ?? self.currentIndex
        }

        fileInformationsViewController = FileActionsFloatingPanelViewController(
            frozenFile: currentFile,
            driveFileManager: driveFileManager
        )

        fileInformationsViewController.presentingParent = self
        fileInformationsViewController.normalFolderHierarchy = normalFolderHierarchy
        fileInformationsViewController.presentationOrigin = presentationOrigin
        fileInformationsViewController.modalPresentationStyle = .pageSheet
        fileInformationsViewController.isModalInPresentation = true
        fileInformationsViewController.onPresentationWillAppear = { [weak self] in
            self?.updateSheetContainerFrameIfNeeded()
        }

        pdfPageLabel.font = UIFont.systemFont(ofSize: UIFontMetrics.default.scaledValue(for: 14), weight: .medium)
        pdfPageLabel.textColor = .white
        pdfPageLabel.textAlignment = .center
        pdfPageLabel.contentMode = .center
        pdfPageLabel.numberOfLines = 1

        observeNetwork()
        observeFileUpdated()
        setupBackgroundExtensionView()
        updateFileEntityIdentifier()

        if #available(iOS 27.1, *) {
            view.addInteraction(UIHingeInteraction { [weak self] _, update in
                guard let status = update.hinge?.status, status != .unknown else { return }
                self?.viewIfLoaded?.setNeedsLayout()
            })
        }
    }

    func createFullscreenLayout() -> UICollectionViewLayout {
        let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0),
                                              heightDimension: .fractionalHeight(1.0))
        let item = NSCollectionLayoutItem(layoutSize: itemSize)

        let groupSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0),
                                               heightDimension: .fractionalHeight(1.0))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, subitems: [item])

        let section = NSCollectionLayoutSection(group: group)

        let configuration = UICollectionViewCompositionalLayoutConfiguration()
        configuration.scrollDirection = .horizontal
        configuration.contentInsetsReference = .none
        return UICollectionViewCompositionalLayout(section: section, configuration: configuration)
    }

    private func updateBackgroundExtensionForCurrentFile() {
        guard #available(iOS 26.0, *) else { return }

        backgroundExtensionImageView?.image = nil
        let currentFileId = currentFile.id

        currentFile.getThumbnail(publicShareProxy: driveFileManager?.publicShareProxy) {
            [weak self] thumbnail, isThumbnailAvailable in
            guard let self, self.currentFile.id == currentFileId, isThumbnailAvailable else { return }
            self.backgroundExtensionImageView?.image = thumbnail
        }

        currentFile.getPreview(publicShareProxy: driveFileManager?.publicShareProxy) {
            [weak self] image in
            guard let self, self.currentFile.id == currentFileId else { return }
            if let image {
                self.backgroundExtensionImageView?.image = image
            }
        }
    }

    func observeFileUpdated() {
        driveFileManager?.observeFileUpdated(self, fileId: nil) { [weak self] file in
            guard !file.isInvalidated else { return }
            let frozenFile = file.freeze()
            Task { @MainActor in
                guard let self,
                      !self.currentFile.isInvalidated,
                      !file.isInvalidated,
                      self.currentFile.id == frozenFile.id else {
                    return
                }

                self.currentFile = frozenFile

                self.collectionView.endEditing(true)
                self.reloadItemsAfterOneLoop(at: self.currentIndex, reason: .fileUpdated)
            }
        }
    }

    private func observeNetwork() {
        guard networkObserver == nil else { return }
        networkObserver = ReachabilityListener.instance.observeNetworkChange(self) { [weak self] status in
            Task { @MainActor in
                guard let self else { return }

                if status != .offline {
                    guard let index = self.previewFiles.firstIndex(where: { $0.id == self.currentPreviewedFileId }) else {
                        return
                    }

                    let file = self.previewFiles[index]
                    self.previewErrors[file.id] = nil

                    self.reloadItemsAfterOneLoop(at: IndexPath(item: index, section: 0), reason: .networkChanged)
                }
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        let backButtonAppearance = UIBarButtonItemAppearance(style: .plain)
        backButtonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.clear]
        backButtonAppearance.highlighted.titleTextAttributes = [.foregroundColor: UIColor.clear]
        let navbarAppearance = UINavigationBarAppearance()
        navbarAppearance.backButtonAppearance = backButtonAppearance
        navbarAppearance.configureWithTransparentBackground()
        navbarAppearance.shadowImage = UIImage()

        if #unavailable(iOS 26.0) {
            let backImage = makeImageWithCircle(
                icon: KDriveResourcesAsset.chevronLeft.image
            )

            let adjustedBackImage = backImage.withAlignmentRectInsets(
                UIEdgeInsets(top: 8, left: -4, bottom: 8, right: 4)
            )

            navbarAppearance.setBackIndicatorImage(adjustedBackImage, transitionMaskImage: adjustedBackImage)

            let hideStatusBar = CGAffineTransform(
                translationX: 0,
                y: -navBarHeight
            )
            statusBarView.transform = hideStatusBar

            navigationController?.navigationBar.transform = CGAffineTransform(translationX: 0, y: UIConstants.Padding.medium)
        } else {
            statusBarView.isHidden = true
        }

        navigationItem.standardAppearance = navbarAppearance
        navigationItem.compactAppearance = navbarAppearance
        navigationItem.scrollEdgeAppearance = navbarAppearance
        navigationItem.title = nil

        if initialLoading {
            matomo.trackPreview(file: currentFile)

            collectionView.setNeedsLayout()
            collectionView.layoutIfNeeded()

            updateFileForCurrentIndex()

            collectionView.scrollToItem(at: currentIndex, at: .centeredHorizontally, animated: false)
            if #available(iOS 26.0, *) {
                collectionView.topEdgeEffect.style = .soft
            }
            updateNavigationBar()
            downloadFileIfNeeded(at: currentIndex)
            initialLoading = false
        }
        (tabBarController as? PlusButtonObserver)?.hideButtonAdd(true)
    }

    private func makeImageWithCircle(
        icon: UIImage,
        circleDiameter: CGFloat = 40,
        iconSize: CGSize = CGSize(width: 21, height: 21),
        circleColor: UIColor = KDriveResourcesAsset.previewBackgroundColor.color.withAlphaComponent(0.4)
    ) -> UIImage {
        let canvasSize = CGSize(width: circleDiameter, height: circleDiameter)

        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        let image = renderer.image { _ in
            let rect = CGRect(origin: .zero, size: canvasSize)

            let circlePath = UIBezierPath(ovalIn: rect)
            circleColor.setFill()
            circlePath.fill()

            let iconImage = icon
                .withRenderingMode(.alwaysTemplate)
            let iconRect = CGRect(
                x: (canvasSize.width - iconSize.width) / 2.0,
                y: (canvasSize.height - iconSize.height) / 2.0,
                width: iconSize.width,
                height: iconSize.height
            )

            UIColor.white.setFill()
            UIColor.white.setStroke()
            iconImage.draw(in: iconRect, blendMode: .normal, alpha: 1.0)
        }

        return image.withRenderingMode(.alwaysOriginal)
    }

    private func updateFileForCurrentIndex() {
        fileInformationsViewController.updateAndObserveFile(withFileUid: currentFile.uid, driveFileManager: driveFileManager)
    }

    private func updateFileEntityIdentifier() {
        guard #available(iOS 18.4, *), !driveFileManager.isPublicShare else { return }
        view.appEntityIdentifier = KDriveSpotlightEntity.fileEntityIdentifier(
            for: currentFile,
            userId: accountManager.currentUserId
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        let currentCell = collectionView.cellForItem(at: currentIndex) as? PreviewCollectionViewCell
        currentCell?.didStartDisplaying()
        let prefersFullscreen = currentCell?.prefersFullscreenPreview ?? false
        setFullscreen(prefersFullscreen)
        isPlaybackFullscreen = prefersFullscreen

        UIApplication.shared.beginReceivingRemoteControlEvents()
        becomeFirstResponder()

        matomo.track(view: [MatomoUtils.View.preview.displayName, "File"])

        saveSceneState()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.navigationBar.transform = .identity
        let currentCell = (collectionView.cellForItem(at: currentIndex) as? PreviewCollectionViewCell)
        currentCell?.didEndDisplaying()
        previewErrors.values.compactMap { $0 as? OfficePreviewError }.forEach { $0.downloadTask?.cancel() }

        UIApplication.shared.endReceivingRemoteControlEvents()
        resignFirstResponder()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        hideFloatingPanel(true, isViewDisappearing: true)
    }

    override func willMove(toParent parent: UIViewController?) {
        super.willMove(toParent: parent)
        guard parent == nil else {
            return
        }

        pendingFileActionsVisibility = nil
        dismissFileActionsPanel(animated: false)
    }

    func dismissFileActionsPanelForHandoff() {
        pendingFileActionsVisibility = nil
        dismissFileActionsPanel(animated: false)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        let centerIndexPathBeforeRotate = currentIndex
        indexBeforeBoundsChange = indexBeforeBoundsChange ?? centerIndexPathBeforeRotate
        coordinator.animate { _ in
            self.collectionView.scrollToItem(at: centerIndexPathBeforeRotate, at: .centeredHorizontally, animated: false)
        }
    }

    override func remoteControlReceived(with event: UIEvent?) {
        guard let cell = collectionView.visibleCells.first as? AudioCollectionViewCell else { return }
        switch event?.subtype {
        case .remoteControlTogglePlayPause:
            cell.togglePlayPause()
        default:
            break
        }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        backgroundExtensionView?.alpha = isSidebarVisible ? 1 : 0
        updatePreviewViewPort()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if shouldScrollToCurrentIndex {
            collectionView.scrollToItem(at: currentIndex, at: .centeredHorizontally, animated: false)
            indexBeforeBoundsChange = nil
            shouldScrollToCurrentIndex = false
        } else if let indexPath = indexBeforeBoundsChange {
            let wasPagingEnabled = collectionView.isPagingEnabled
            collectionView.isPagingEnabled = false
            collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: false)
            collectionView.isPagingEnabled = wasPagingEnabled
            indexBeforeBoundsChange = nil
        }

        scheduleFileActionsLayoutUpdate()
    }

    deinit {
        boundsObserver?.invalidate()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation {
        return .slide
    }

    override var prefersStatusBarHidden: Bool {
        return fullScreenPreview
    }

    func updateNavigationBar() {
        guard !currentFile.isLocalVersionOlderThanRemote else {
            setNavbarStandard()
            return
        }

        switch currentFile.convertedType {
        case .pdf:
            if let pdfCell = (collectionView.cellForItem(at: currentIndex) as? PdfPreviewCollectionViewCell),
               let currentPage = pdfCell.pdfPreview.currentPage?.pageRef?.pageNumber,
               let totalPages = pdfCell.pdfPreview.document?.pageCount {
                setNavbarForPdf(currentPage: currentPage, totalPages: totalPages)
            } else {
                setNavbarStandard()
            }
        case .text, .code, .presentation, .spreadsheet, .form:
            if currentFile.isOfficeFile && currentFile.capabilities.canWrite {
                setNavbarForEditing()
            } else {
                setNavbarStandard()
            }
        case .url:
            setNavbarForOpening()
        default:
            setNavbarStandard()
        }
    }

    func pdfPreviewUpdated(fileId: Int, currentPage: Int, totalPages: Int) {
        guard currentFile.id == fileId,
              currentFile.convertedType == .pdf,
              !currentFile.isLocalVersionOlderThanRemote else { return }
        setNavbarForPdf(currentPage: currentPage, totalPages: totalPages)
    }

    private func setNavbarStandard() {
        pdfPageLabel.isHidden = true
        navigationItem.titleView = nil
        navigationItem.rightBarButtonItem = nil
    }

    private func setNavbarForEditing() {
        pdfPageLabel.isHidden = true
        navigationItem.titleView = nil

        if #available(iOS 26.0, *) {
            let editItem = UIBarButtonItem(image: KDriveResourcesAsset.editDocument.image,
                                           style: .plain, target: self, action: #selector(editFile))
            editItem.accessibilityLabel = KDriveResourcesStrings.Localizable.buttonEdit
            navigationItem.rightBarButtonItem = editButtonHidden ? nil : editItem
        } else {
            let editImage = makeImageWithCircle(
                icon: KDriveResourcesAsset.editDocument.image
            )

            let editItem = UIBarButtonItem(image: editImage, style: .plain, target: self, action: #selector(editFile))
            editItem.accessibilityLabel = KDriveResourcesStrings.Localizable.buttonEdit

            editItem.imageInsets = UIEdgeInsets(top: -1, left: -2, bottom: 1, right: 2)
            navigationItem.rightBarButtonItem = editButtonHidden ? nil : editItem
        }
    }

    private func setNavbarForOpening() {
        pdfPageLabel.isHidden = true
        navigationItem.titleView = nil

        if #available(iOS 26.0, *) {
            let openItem = UIBarButtonItem(image: KDriveResourcesAsset.openWith.image,
                                           style: .plain, target: self, action: #selector(openFile))
            openItem.accessibilityLabel = KDriveResourcesStrings.Localizable.buttonOpenWith

            navigationItem.rightBarButtonItem = openItem
        } else {
            let openImage = makeImageWithCircle(
                icon: KDriveResourcesAsset.openWith.image
            )

            let openItem = UIBarButtonItem(image: openImage, style: .plain, target: self, action: #selector(openFile))
            openItem.accessibilityLabel = KDriveResourcesStrings.Localizable.buttonOpenWith

            openItem.imageInsets = UIEdgeInsets(top: -2, left: -2, bottom: 2, right: 2)
            navigationItem.rightBarButtonItem = openItem
        }
    }

    private func setNavbarForPdf(currentPage: Int, totalPages: Int) {
        navigationItem.rightBarButtonItem = nil
        pdfPageLabel.text = KDriveResourcesStrings.Localizable.previewPdfPages(currentPage, totalPages)
        pdfPageLabel.sizeToFit()
        let width = pdfPageLabel.frame.width + 32
        let height = pdfPageLabel.frame.height + 16
        titleHeightConstraint?.constant = height
        pdfPageLabel.setNeedsUpdateConstraints()
        pdfPageLabel.layer.cornerRadius = height / 2
        pdfPageLabel.clipsToBounds = true
        pdfPageLabel.backgroundColor = KDriveResourcesAsset.previewBackgroundColor.color.withAlphaComponent(0.4)
        pdfPageLabel.isHidden = false

        pdfPageLabel.frame = CGRect(
            x: 0,
            y: 0,
            width: width,
            height: height
        )

        pdfPageLabel.layer.cornerRadius = pdfPageLabel.frame.height / 2
        navigationItem.titleView = pdfPageLabel
    }

    @objc private func editFile() {
        @InjectService var appRouter: AppNavigable

        guard !driveFileManager.isPublicShare else { return }
        matomo.track(eventWithCategory: .mediaPlayer, name: "edit")
        dismissFileActionsPanel(animated: true) { [weak self] in
            guard let self else { return }
            appRouter.presentOnlyOfficeViewController(driveFileManager: driveFileManager,
                                                      file: currentFile, viewController: self)
        }
    }

    @objc private func openFile() {
        guard currentFile.isBookmark else {
            return
        }

        dismissFileActionsPanel(animated: false) { [weak self] in
            guard let self else { return }
            FilePresenter(viewController: self).present(
                for: currentFile,
                files: [],
                driveFileManager: driveFileManager,
                normalFolderHierarchy: true
            ) { success in
                if !success {
                    self.presentFileActionsPanel(animated: false)
                }
            }
        }
    }

    func setFullscreen(_ fullscreen: Bool? = nil) {
        isPlaybackFullscreen = false
        applyFullscreen(fullscreen)
    }

    private func applyFullscreen(_ fullscreen: Bool?) {
        if isBookPreviewLayout {
            fullScreenPreview = false
            let hideBackButton = fullscreen ?? !navigationItem.hidesBackButton
            navigationItem.setHidesBackButton(hideBackButton, animated: true)
        } else if let value = fullscreen {
            fullScreenPreview = value
        } else {
            fullScreenPreview.toggle()
        }
        UIView.animate(withDuration: 0.2) {
            self.setNeedsStatusBarAppearanceUpdate()
            let hideStatusBar = CGAffineTransform(
                translationX: 0,
                y: self.fullScreenPreview ? -self.statusBarHeight - self.navBarHeight : -self.navBarHeight
            )
            self.statusBarView.transform = hideStatusBar
        }

        let isAudioCell = collectionView.cellForItem(at: currentIndex) is AudioCollectionViewCell
        hideFloatingPanel(fullScreenPreview, hideNavigationBar: !isAudioCell)
        for case let cell as PreviewCollectionViewCell in collectionView.visibleCells {
            cell.fullscreenDidChange()
        }
    }

    func hideFloatingPanel(_ hide: Bool, isViewDisappearing: Bool = false, hideNavigationBar: Bool = true) {
        if !isViewDisappearing {
            navigationController?.setNavigationBarHidden(hide && hideNavigationBar, animated: true)
        }
        let targetTopInset = hide && hideNavigationBar ? navBarHeight : 0.0
        additionalSafeAreaInsets.top = targetTopInset
        view.layoutIfNeeded()
        pendingFileActionsVisibility = (isVisible: !hide, animated: hide ? !isViewDisappearing : true)
        applyPendingFileActionsVisibility()
    }

    private func applyPendingFileActionsVisibility() {
        guard !isFileActionsTransitioning,
              fileInformationsViewController.presentedViewController == nil,
              let pending = pendingFileActionsVisibility else { return }
        pendingFileActionsVisibility = nil
        if pending.isVisible {
            presentFileActionsPanel(animated: pending.animated)
        } else {
            dismissFileActionsPanel(animated: pending.animated)
        }
    }

    private func presentFileActionsPanel(animated: Bool) {
        if let blockingViewController = presentedViewController,
           blockingViewController !== fileInformationsViewController,
           blockingViewController.isBeingDismissed {
            retryFileActionsPresentation(after: blockingViewController, animated: animated)
            return
        }

        guard viewIfLoaded?.window != nil, presentedViewController == nil,
              fileInformationsViewController.presentingViewController == nil else {
            return
        }
        isFileActionsTransitioning = true

        view.layoutIfNeeded()

        if let sheet = fileInformationsViewController.sheetPresentationController {
            sheet.delegate = self
            let canExpand = presentationOrigin != .activities
            sheet.detents = fileActionsDetents
            sheet.largestUndimmedDetentIdentifier = canExpand && previewLayout != .stacked ? .large : .medium
            sheet.prefersGrabberVisible = canExpand
            sheet.prefersEdgeAttachedInCompactHeight = true
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
        }

        present(fileInformationsViewController, animated: animated) { [weak self] in
            guard let self else { return }
            isFileActionsTransitioning = false
            scheduleFileActionsLayoutUpdate()
            applyPendingFileActionsVisibility()
        }
    }

    private func retryFileActionsPresentation(after blockingViewController: UIViewController, animated: Bool) {
        pendingFileActionsVisibility = (isVisible: true, animated: animated)
        let retry: () -> Void = { [weak self] in
            self?.applyPendingFileActionsVisibility()
        }

        if let coordinator = blockingViewController.transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { _ in
                DispatchQueue.main.async(execute: retry)
            }
        } else {
            DispatchQueue.main.async(execute: retry)
        }
    }

    private func dismissFileActionsPanel(animated: Bool, completion: (() -> Void)? = nil) {
        guard fileInformationsViewController.presentingViewController != nil else {
            completion?()
            return
        }

        isFileActionsTransitioning = true
        fileInformationsViewController.dismiss(animated: animated) { [weak self] in
            self?.isFileActionsTransitioning = false
            completion?()
            self?.applyPendingFileActionsVisibility()
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let center = CGPoint(x: collectionView.bounds.midX, y: collectionView.bounds.midY)
        guard !shouldScrollToCurrentIndex, indexBeforeBoundsChange == nil,
              let centerCellIndexPath = collectionView.indexPathForItem(at: center),
              currentIndex != centerCellIndexPath else {
            return
        }

        matomo.trackPreview(file: currentFile)

        let previousCell = (collectionView.cellForItem(at: currentIndex) as? PreviewCollectionViewCell)
        previousCell?.didEndDisplaying()
        previousCell?.didLeavePage()

        currentIndex = centerCellIndexPath
        let currentCell = collectionView.cellForItem(at: currentIndex) as? PreviewCollectionViewCell
        currentCell?.didStartDisplaying()
        if isPlaybackFullscreen && !(currentCell?.prefersFullscreenPreview ?? false) {
            setFullscreen(false)
        }
        updateFileForCurrentIndex()

        updateNavigationBar()
        downloadFileIfNeeded(at: currentIndex)
        updateBackgroundExtensionForCurrentFile()
        updateFileEntityIdentifier()
    }

    func errorWhilePreviewing(fileId: Int, error: Error) {
        guard let index = previewFiles.firstIndex(where: { $0.id == fileId }) else {
            return
        }

        let file = previewFiles[index]
        if ConvertedType.documentTypes.contains(file.convertedType) {
            handleOfficePreviewError(error, previewIndex: index)
        } else if file.convertedType == .audio {
            handleAudioPreviewError(error, previewIndex: index)
        } else if file.convertedType == .video {
            handleVideoPreviewError(error, previewIndex: index)
        } else if let dataLoadingError = (error as? ImagePipeline.Error)?.dataLoadingError,
                  case .statusCodeUnacceptable(let statusCode) = dataLoadingError as? DataLoader.Error,
                  statusCode == 404 {
            removeFileIfDeletedRemotely(file.proxify())
        }

        // We have to delay reload because errorWhilePreviewing can be called when the collectionView requests a new cell in
        // cellForItemAt and iOS 18 seems unhappy about this.
    }

    private func removeFileIfDeletedRemotely(_ proxyFile: ProxyFile) {
        guard !driveFileManager.isPublicShare else { return }

        Task {
            do {
                _ = try await driveFileManager.file(proxyFile, forceRefresh: true)
            } catch let error as DriveError where error == .objectNotFound {
                driveFileManager.removeDeletedFileLocally(proxyFile)
                removeFile(id: proxyFile.id)
                UIConstants.showSnackBarIfNeeded(error: DriveError.fileNotFound)
            } catch {
                Logger.general.error("Failed to check if the file was deleted remotely: \(error)")
            }
        }
    }

    private func removeFile(id fileId: Int) {
        guard let index = previewFiles.firstIndex(where: { $0.id == fileId }) else { return }

        guard previewFiles.count > 1 else {
            if let navigationController {
                if navigationController.topViewController === self {
                    navigationController.popViewController(animated: true)
                } else {
                    navigationController.setViewControllers(
                        navigationController.viewControllers.filter { $0 !== self },
                        animated: false
                    )
                }
            }
            return
        }

        previewFiles.remove(at: index)

        if index < currentIndex.row || currentIndex.row >= previewFiles.count {
            currentIndex = IndexPath(row: currentIndex.row - 1, section: 0)
        }

        indexBeforeBoundsChange = currentIndex

        collectionView.reloadData()
        collectionView.layoutIfNeeded()
        collectionView.scrollToItem(at: currentIndex, at: .centeredHorizontally, animated: false)
        updateNavigationBar()
        updateFileForCurrentIndex()
        downloadFileIfNeeded(at: currentIndex)
        updateBackgroundExtensionForCurrentFile()
        updateFileEntityIdentifier()
    }

    func handleAudioPreviewError(_ error: Error, previewIndex: Int) {
        let file = previewFiles[previewIndex]

        guard let avError = error as? AVError else {
            return
        }

        if avError.code == .fileFormatNotRecognized {
            previewErrors[file.id] = PreviewError(fileId: file.id, underlyingError: nil)
            guard file.isLocalVersionOlderThanRemote else { return }
            downloadFile(at: IndexPath(item: previewIndex, section: 0))
        } else {
            let previewError = PreviewError(fileId: file.id, underlyingError: avError)
            previewErrors[file.id] = previewError
        }
    }

    func handleVideoPreviewError(_ error: Error, previewIndex: Int) {
        let file = previewFiles[previewIndex]

        guard let videoError = error as? VideoPlayer.ErrorDomain,
              videoError == .incompatibleFile else {
            return
        }

        previewErrors[file.id] = PreviewError(fileId: file.id, underlyingError: nil)
    }

    func handleOfficePreviewError(_ error: Error, previewIndex: Int) {
        let safeFile = previewFiles[previewIndex].freezeIfNeeded()
        let previewError = OfficePreviewError(fileId: safeFile.id, pdfGenerationProgress: Progress(totalUnitCount: 10))

        PdfPreviewCache.shared.retrievePdf(forSafeFile: safeFile, driveFileManager: driveFileManager) { downloadTask in
            previewError.addDownloadTask(downloadTask)
            self.reloadItemsAfterOneLoop(at: IndexPath(item: previewIndex, section: 0), reason: .officePreviewProgress)
        } completion: { url, error in
            previewError.removeDownloadTask()
            if let url {
                previewError.pdfUrl = url
            } else {
                previewError.underlyingError = error
            }
            self.reloadItemsAfterOneLoop(at: IndexPath(item: previewIndex, section: 0), reason: .officePreviewCompleted)
        }

        previewErrors[safeFile.id] = previewError
    }

    func openWith(from: UIView) {
        let frame = from.convert(from.bounds, to: view)
        dismissFileActionsPanel(animated: true) { [weak self] in
            guard let self else { return }
            if currentFile.isMostRecentDownloaded {
                FileActionsHelper.instance.openWith(file: currentFile, from: frame, in: view, delegate: self)
            } else {
                downloadToOpenWith { [weak self] in
                    guard let self else { return }
                    FileActionsHelper.instance.openWith(file: currentFile, from: frame, in: view, delegate: self)
                }
            }
        }
    }

    private func downloadToOpenWith(completion: @escaping () -> Void) {
        guard let currentCell = collectionView.cellForItem(at: currentIndex) as? NoPreviewCollectionViewCell else { return }

        downloadQueue.observeFileDownloaded(self, fileId: currentFile.id) { [weak self] _, error in
            guard let self else { return }
            Task { @MainActor in
                if error == nil {
                    completion()
                    currentCell.observeProgress(false, file: self.currentFile)
                } else {
                    UIConstants.showSnackBarIfNeeded(error: DriveError.downloadFailed)
                }
            }
        }

        if let publicShareProxy = driveFileManager.publicShareProxy {
            downloadQueue.addPublicShareToQueue(file: currentFile,
                                                driveFileManager: driveFileManager,
                                                publicShareProxy: publicShareProxy,
                                                itemIdentifier: nil,
                                                onOperationCreated: nil,
                                                completion: nil)
        } else {
            downloadQueue.addToQueue(file: currentFile, userId: accountManager.currentUserId, itemIdentifier: nil)
        }

        currentCell.observeProgress(true, file: currentFile)
    }

    private func downloadFileIfNeeded(at indexPath: IndexPath) {
        let currentFile = previewFiles[indexPath.row]
        previewErrors.values.compactMap { $0 as? OfficePreviewError }.forEach { $0.downloadTask?.cancel() }
        currentDownloadOperation?.cancel()
        currentDownloadOperation = nil
        guard currentFile.isLocalVersionOlderThanRemote && ConvertedType.downloadableTypes.contains(currentFile.convertedType)
        else {
            return
        }

        downloadFile(at: indexPath)
    }

    private func downloadFile(at indexPath: IndexPath) {
        if let publicShareProxy = driveFileManager.publicShareProxy {
            downloadPublicShareFile(at: indexPath, publicShareProxy: publicShareProxy)
        } else {
            downloadQueue.temporaryDownload(
                file: currentFile,
                userId: accountManager.currentUserId,
                onOperationCreated: { operation in
                    self.trackOperationCreated(at: indexPath, downloadOperation: operation)
                },
                completion: { error in
                    self.downloadCompletion(at: indexPath, error: error)
                }
            )
        }
    }

    private func downloadPublicShareFile(at indexPath: IndexPath, publicShareProxy: PublicShareProxy) {
        downloadQueue.addPublicShareToQueue(
            file: currentFile,
            driveFileManager: driveFileManager,
            publicShareProxy: publicShareProxy, itemIdentifier: nil,
            onOperationCreated: { operation in
                self.trackOperationCreated(at: indexPath, downloadOperation: operation)
            }, completion: { error in
                self.downloadCompletion(at: indexPath, error: error)
            }
        )
    }

    private func trackOperationCreated(at indexPath: IndexPath, downloadOperation: DownloadAuthenticatedOperation?) {
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            currentDownloadOperation = downloadOperation
            if let progress = currentDownloadOperation?.progress,
               let cell = collectionView.cellForItem(at: indexPath) as? DownloadProgressObserver {
                cell.setDownloadProgress(progress)
            }
        }
    }

    private func downloadCompletion(at indexPath: IndexPath, error: DriveError?) {
        Task { @MainActor [weak self] in
            guard let self else { return }

            PreviewBreadcrumb.record("download.completed", error: error, metadata: previewBreadcrumbMetadata(at: indexPath))
            self.updateFileForCurrentIndex()
            currentDownloadOperation = nil

            guard view.window != nil else { return }

            if let error {
                if error != .taskCancelled {
                    previewErrors[currentFile.id] = PreviewError(fileId: currentFile.id, underlyingError: error)
                    self.reloadItemsAfterOneLoop(at: indexPath, reason: .downloadFailed)
                }
            } else {
                (collectionView.cellForItem(at: indexPath) as? DownloadingPreviewCollectionViewCell)?
                    .previewDownloadTask?.cancel()
                previewErrors[currentFile.id] = nil
                collectionView.endEditing(true)
                self.reloadItemsAfterOneLoop(at: indexPath, reason: .downloadCompleted)
                updateNavigationBar()
            }
        }
    }

    func presentVideoPlayer(_ controller: UIViewController, completion: (() -> Void)?) {
        guard !fileInformationsViewController.isBeingDismissed else { return }

        dismissFileActionsPanel(animated: true) { [weak self] in
            guard let self, self.viewIfLoaded?.window != nil,
                  self.presentedViewController == nil else {
                return
            }

            self.present(controller, animated: true, completion: completion)
        }
    }

    static func instantiate(
        files: [File],
        index: Int,
        driveFileManager: DriveFileManager,
        normalFolderHierarchy: Bool,
        presentationOrigin: PresentationOrigin
    ) -> PreviewViewController {
        let previewPageViewController = Storyboard.files
            .instantiateViewController(withIdentifier: "PreviewViewController") as! PreviewViewController
        previewPageViewController.previewFiles = files
        previewPageViewController.driveFileManager = driveFileManager
        previewPageViewController.normalFolderHierarchy = normalFolderHierarchy
        previewPageViewController.presentationOrigin = presentationOrigin
        // currentIndex should be set at the end of the function as the it takes time
        // and the viewDidLoad() is called before the function returns
        // this should be fixed in the future with the refactor of the init
        previewPageViewController.currentIndex = IndexPath(row: index, section: 0)
        return previewPageViewController
    }

    // MARK: - State restoration

    var currentSceneMetadata: [AnyHashable: Any] {
        let allFilesIds = previewFiles.map(\.id)
        let currentIndexRow = currentIndex.row
        guard currentIndexRow <= allFilesIds.count else {
            return [:]
        }

        return [
            SceneRestorationKeys.lastViewController.rawValue: SceneRestorationScreens.PreviewViewController.rawValue,
            SceneRestorationValues.driveId.rawValue: driveFileManager.driveId,
            SceneRestorationValues.Carousel.filesIds.rawValue: allFilesIds,
            SceneRestorationValues.Carousel.currentIndex.rawValue: currentIndexRow,
            SceneRestorationValues.Carousel.normalFolderHierarchy.rawValue: normalFolderHierarchy,
            SceneRestorationValues.Carousel.presentationOrigin.rawValue: presentationOrigin.rawValue
        ]
    }
}

// MARK: - Collection view data source

extension PreviewViewController: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return previewFiles.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        let file = previewFiles[indexPath.row]
        if let cell = cell as? DownloadingPreviewCollectionViewCell {
            cell.progressiveLoadingForFile(file, publicShareProxy: driveFileManager?.publicShareProxy)
        }

        (cell as? PreviewCollectionViewCell)?.willDisplayInCollectionView()
        if indexPath == currentIndex {
            (cell as? PreviewCollectionViewCell)?.didStartDisplaying()
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didEndDisplaying cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        (cell as? PreviewCollectionViewCell)?.didEndDisplayingInCollectionView()
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let file = previewFiles[indexPath.row]
        let metadata = previewBreadcrumbMetadata(at: indexPath)
        PreviewBreadcrumb.record("cell.provision.begin", metadata: metadata)
        defer { PreviewBreadcrumb.record("cell.provision.end", metadata: metadata) }
        // File is already downloaded and up to date OR we can remote play it (audio / video)
        if previewErrors[file.id] == nil &&
            (!file.isLocalVersionOlderThanRemote || ConvertedType.remotePlayableTypes.contains(file.convertedType)) {
            switch file.convertedType {
            case .image:
                if let image = UIImage(contentsOfFile: file.localUrl.path) {
                    let cell = collectionView.dequeueReusableCell(type: ImagePreviewCollectionViewCell.self, for: indexPath)
                    cell.previewDelegate = self
                    cell.imagePreview.image = image
                    return cell
                } else {
                    return getNoLocalPreviewCellFor(file: file, indexPath: indexPath)
                }
            case .pdf:
                let cell = collectionView.dequeueReusableCell(type: PdfPreviewCollectionViewCell.self, for: indexPath)
                cell.previewDelegate = self
                cell.breadcrumbContext = PreviewBreadcrumb.CellContext(sessionId: breadcrumbSessionId, item: indexPath.item)
                cell.configureWith(file: file)
                return cell
            case .video:
                let cell = collectionView.dequeueReusableCell(type: VideoCollectionViewCell.self, for: indexPath)
                cell.previewDelegate = self
                cell.driveFileManager = driveFileManager
                cell.configureWith(file: file)
                return cell
            case .audio:
                let cell = collectionView.dequeueReusableCell(type: AudioCollectionViewCell.self, for: indexPath)
                cell.previewDelegate = self
                cell.driveFileManager = driveFileManager
                cell.configureWith(file: file)
                return cell
            case .spreadsheet, .presentation, .text:
                let cell = collectionView.dequeueReusableCell(type: OfficePreviewCollectionViewCell.self, for: indexPath)
                cell.previewDelegate = self
                cell.configureWith(file: file)
                return cell
            case .code:
                let cell = collectionView.dequeueReusableCell(type: CodePreviewCollectionViewCell.self, for: indexPath)
                cell.previewDelegate = self
                cell.configure(with: file)
                return cell
            default:
                return getNoLocalPreviewCellFor(file: file, indexPath: indexPath)
            }
        } else {
            return getNoLocalPreviewCellFor(file: file, indexPath: indexPath)
        }
    }

    private func getNoLocalPreviewCellFor(file: File, indexPath: IndexPath) -> UICollectionViewCell {
        if let officePreviewError = previewErrors[file.id] as? OfficePreviewError {
            if let url = officePreviewError.pdfUrl {
                let cell = collectionView.dequeueReusableCell(type: PdfPreviewCollectionViewCell.self, for: indexPath)
                cell.previewDelegate = self
                cell.breadcrumbContext = PreviewBreadcrumb.CellContext(sessionId: breadcrumbSessionId, item: indexPath.item)
                cell.configureWith(documentUrl: url, fileId: file.id)
                return cell
            } else {
                let cell = collectionView.dequeueReusableCell(type: NoPreviewCollectionViewCell.self, for: indexPath)
                cell.configureWith(file: file)
                if let progress = officePreviewError.pdfGenerationProgress {
                    cell.setDownloadProgress(progress)
                } else if officePreviewError.underlyingError != nil {
                    cell.errorDownloading()
                }
                cell.previewDelegate = self
                return cell
            }
        } else if let previewError = previewErrors[file.id], let avError = previewError.underlyingError as? AVError {
            let errorMessage = avError.userInfo[NSLocalizedFailureReasonErrorKey] as? String
                ?? KDriveResourcesStrings.Localizable.errorGeneric
            let cell = collectionView.dequeueReusableCell(type: NoPreviewCollectionViewCell.self, for: indexPath)
            cell.configureWith(file: file, errorReason: errorMessage)
            cell.previewDelegate = self
            return cell
        } else if file.supportedBy.contains(.thumbnail) && !ConvertedType.ignoreThumbnailTypes.contains(file.convertedType) {
            let cell = collectionView.dequeueReusableCell(type: DownloadingPreviewCollectionViewCell.self, for: indexPath)
            if let downloadOperation = currentDownloadOperation,
               let progress = downloadOperation.progress,
               downloadOperation.fileId == file.id {
                cell.setDownloadProgress(progress)
            }
            cell.previewDelegate = self
            return cell
        } else if ReachabilityListener.instance.currentStatus == .offline {
            let cell = collectionView.dequeueReusableCell(type: NoPreviewCollectionViewCell.self, for: indexPath)
            cell.configureWith(file: file, isOffline: true)
            cell.previewDelegate = self
            return cell
        } else {
            let cell = collectionView.dequeueReusableCell(type: NoPreviewCollectionViewCell.self, for: indexPath)
            cell.configureWith(file: file)
            if let downloadOperation = currentDownloadOperation,
               let progress = downloadOperation.progress,
               downloadOperation.fileId == file.id {
                cell.setDownloadProgress(progress)
            }
            cell.previewDelegate = self
            return cell
        }
    }

    private func previewBreadcrumbMetadata(at indexPath: IndexPath) -> [String: Any] {
        return [
            "sessionId": breadcrumbSessionId,
            "requestedItem": indexPath.item,
            "currentItem": currentIndex.item,
            "modelItemCount": previewFiles.count,
            "isAttachedToWindow": viewIfLoaded?.window != nil
        ]
    }

    private func reloadBreadcrumbMetadata(
        at indexPath: IndexPath,
        reloadId: String,
        reason: PreviewBreadcrumb.ReloadReason
    ) -> [String: Any] {
        var metadata = previewBreadcrumbMetadata(at: indexPath)
        metadata["reloadId"] = reloadId
        metadata["reason"] = reason.rawValue
        return metadata
    }

    private func reloadItemsAfterOneLoop(at indexPath: IndexPath, reason: PreviewBreadcrumb.ReloadReason) {
        let reloadId = UUID().uuidString
        let metadata = reloadBreadcrumbMetadata(at: indexPath, reloadId: reloadId, reason: reason)
        PreviewBreadcrumb.record("reload.requested", metadata: metadata)
        Task { @MainActor in
            var metadata = reloadBreadcrumbMetadata(at: indexPath, reloadId: reloadId, reason: reason)
            let itemCount = collectionView.numberOfItems(inSection: 0)
            metadata["collectionItemCount"] = itemCount
            guard (0 ..< itemCount).contains(indexPath.item) else {
                PreviewBreadcrumb.record("reload.skipped", metadata: metadata)
                return
            }
            PreviewBreadcrumb.record("reload.begin", metadata: metadata)
            collectionView.reloadItems(at: [indexPath])
            PreviewBreadcrumb.record("reload.end", metadata: metadata)
        }
    }
}

// MARK: - Collection view delegate

extension PreviewViewController: UICollectionViewDelegate {}

// MARK: - Document interaction controller delegate

extension PreviewViewController: UIDocumentInteractionControllerDelegate {
    func documentInteractionController(
        _ controller: UIDocumentInteractionController,
        willBeginSendingToApplication application: String?
    ) {
        // Dismiss interaction controller when the user taps an app
        controller.dismissMenu(animated: true)
    }

    func documentInteractionControllerDidDismissOpenInMenu(_ controller: UIDocumentInteractionController) {
        hideFloatingPanel(false)
    }
}
