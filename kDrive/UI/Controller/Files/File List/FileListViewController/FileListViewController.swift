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

import AppIntents
import Combine
import DifferenceKit
import InfomaniakCore
import InfomaniakCoreCommonUI
import InfomaniakDI
import kDriveCore
import kDriveResources
import OSLog
import RealmSwift
import UIKit

class FileListViewController: UICollectionViewController, SceneStateRestorable {
    @LazyInjectService var matomo: MatomoUtils
    @LazyInjectService var accountManager: AccountManageable
    @LazyInjectService var router: AppNavigable
    @LazyInjectService var driveFileManagerResolvable: DriveFileManagerResolvable

    private static let logger = Logger(category: "FileListViewController")

    // MARK: - Properties

    private var paddingBottom: CGFloat {
        guard !driveFileManager.isPublicShare else {
            return UIConstants.List.publicSharePaddingBottom
        }
        return UIConstants.List.paddingBottom
    }

    let layoutHelper: FileListLayout
    let refreshControl = UIRefreshControl()
    var headerView: FilesHeaderView?
    var selectView: SelectView?
    private weak var emptyView: EmptyTableView?

    #if !ISEXTENSION
    lazy var filePresenter = FilePresenter(viewController: self)
    var mediaHelper: OpenMediaHelper?
    private var plusBarButtonItem: UIBarButtonItem?
    #endif

    private var hasHinge = false

    private var networkObserver: ObservationToken?

    let viewModel: FileListViewModel
    var uploadCount = 0
    var sections = [FileListSection(id: .files, elements: [])]

    private var fileSectionIndex: Int? {
        sections.firstIndex { $0.id == .files }
    }

    var bindStore = Set<AnyCancellable>()
    var currentFileLoadingTask: Task<Void, Never>?

    var driveFileManager: DriveFileManager {
        viewModel.driveFileManager
    }

    lazy var addToKDriveButton: IKLargeButton = {
        let button = IKLargeButton(frame: .zero)
        button.setTitle(KDriveResourcesStrings.Localizable.buttonAddToKDrive, for: .normal)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(addToMyDriveButtonTapped(_:)), for: .touchUpInside)
        return button
    }()

    lazy var packId = DrivePackId(rawValue: driveFileManager.drive.pack.name)

    override var debugDescription: String {
        """
        <\(super.debugDescription) title:'\(viewModel.title)' folder id:'\(viewModel.currentDirectory.id)'>
        """
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    init(viewModel: FileListViewModel, listLayout: FileListLayout? = nil) {
        self.viewModel = viewModel
        layoutHelper = listLayout ?? DefaultFileListLayout()
        super.init(collectionViewLayout: layoutHelper.createLayoutFor(viewModel: viewModel))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        navigationItem.scrollEdgeAppearance = appearance
        if #available(iOS 26.0, *) {
            navigationItem.standardAppearance = appearance
        }
        navigationItem.hideBackButtonText()
        navigationItem.largeTitleDisplayMode = .always
        navigationController?.navigationBar.tintColor = nil

        collectionView.backgroundColor = KDriveResourcesAsset.backgroundColor.color
        collectionView.register(cellView: FileCollectionViewCell.self)
        collectionView.register(cellView: FileGridCollectionViewCell.self)
        #if !ISEXTENSION
        collectionView.register(cellView: UploadCardCell.self)
        #endif
        collectionView.register(
            FilesHeaderReusableView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: String(describing: FilesHeaderReusableView.self)
        )
        collectionView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: paddingBottom, right: 0)
        collectionView.allowsMultipleSelectionDuringEditing = true
        collectionView.dropDelegate = self
        collectionView.dragDelegate = self

        refreshControl.addTarget(self, action: #selector(forceRefresh), for: .valueChanged)

        observeNetwork()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )

        setupViewModel()
        setupFooterIfNeeded()

        if #available(iOS 18.4, *), !driveFileManager.isPublicShare {
            collectionView.appIntentsDataSource = self
        }

        if #available(iOS 27.1, *) {
            let isInsideSearchNavigationStack: Bool =
                navigationController?.viewControllers.contains { $0 is SearchViewController } == true
            guard viewModel.currentDirectory.id >= DriveFileManager.constants.rootID,
                  !viewModel.currentDirectory.isTrashed,
                  viewModel.currentDirectory.capabilities.canCreateFile,
                  !isInsideSearchNavigationStack
            else {
                return
            }

            #if !ISEXTENSION
            plusBarButtonItem = makePlusBarButtonItem(
                driveFileManager: driveFileManager,
                currentFolder: viewModel.currentDirectory,
                presentedAboveFileList: true
            ) { [weak self] panel in
                self?.mediaHelper = panel.mediaHelper
            }
            view.addInteraction(UIHingeInteraction { [weak self] _, update in
                guard let self,
                      let status = update.hinge?.status,
                      status != .unknown else { return }
                hasHinge = true
                updateRightBarButtons(viewModel.currentRightBarButtons.map(makeBarButtons) ?? [])
            })
            #endif
        }
    }

    open func setUpHeaderView(_ headerView: FilesHeaderView, isEmptyViewHidden: Bool) {
        if viewModel.currentDirectory.visibility == .isTeamSpace {
            let driveOrganisationName = viewModel.driveFileManager.drive.account.name
            let commonDocumentsDescription = KDriveResourcesStrings.Localizable.commonDocumentsDescription(driveOrganisationName)

            headerView.commonDocumentsDescriptionLabel.text = commonDocumentsDescription
            headerView.commonDocumentsDescriptionLabel.isHidden = false
        } else {
            headerView.commonDocumentsDescriptionLabel.isHidden = true
        }

        let isTrash = viewModel.currentDirectory.id == DriveFileManager.trashRootFile.id
        headerView.updateInformationView(drivePackId: packId, isTrash: isTrash)
        headerView.sortView.isHidden = !isEmptyViewHidden

        headerView.sortButton.isHidden = viewModel.configuration.sortingOptions.isEmpty
        UIView.performWithoutAnimation {
            headerView.sortButton.setTitle(viewModel.sortType.value.translation, for: .normal)
            headerView.sortButton.layoutIfNeeded()
            headerView.listOrGridButton.setImage(viewModel.listStyle.icon, for: .normal)
            headerView.listOrGridButton.layoutIfNeeded()
        }

        headerView.offlineView.isHidden = ReachabilityListener.instance.currentStatus != .offline
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        navigationController?.setInfomaniakAppearanceNavigationBar()
        #if !ISEXTENSION
        if #available(iOS 26.0, *), self is PhotoListViewController {
            collectionView.topEdgeEffect.style = .soft
        }
        #endif

        tryLoadingFilesOrDisplayError()
    }

    override func beginAppearanceTransition(_ isAppearing: Bool, animated: Bool) {
        super.beginAppearanceTransition(isAppearing, animated: animated)

        (tabBarController as? PlusButtonObserver)?.updateCenterButton()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        matomo.track(view: viewModel.configuration.matomoViewPath)

        saveSceneState()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if let emptyView = collectionView?.backgroundView as? EmptyTableView {
            updateEmptyView(emptyView)
        }
    }

    override func willMove(toParent parent: UIViewController?) {
        super.willMove(toParent: parent)
        if parent == nil {
            currentFileLoadingTask?.cancel()
        }
    }

    @objc func appWillEnterForeground() {
        tryLoadingFilesOrDisplayError()
    }

    private func makeBarButtons(_ buttons: [FileListBarButtonType]) -> [UIBarButtonItem] {
        buttons.map { FileListBarButton(type: $0, target: self, action: #selector(self.barButtonPressed(_:))) }
    }

    private func updateRightBarButtons(_ barButtons: [UIBarButtonItem]) {
        #if ISEXTENSION
        navigationItem.rightBarButtonItems = barButtons
        #else
        var items = barButtons.filter { $0 != plusBarButtonItem }

        if hasHinge,
           splitViewController?.traitCollection.horizontalSizeClass == .compact,
           let plusBarButtonItem {
            items.insert(plusBarButtonItem, at: 0)
        }

        guard items != (navigationItem.rightBarButtonItems ?? []) else { return }

        if let emptyTrashButton = barButtons.first(where: { ($0 as? FileListBarButton)?.type == .emptyTrash }) {
            if #available(iOS 27.1, *),
               traitCollection.verticalBarEdge != .unspecified {
                emptyTrashButton.image = KDriveResourcesAsset.delete.image
            } else {
                emptyTrashButton.image = nil
            }
        }

        navigationItem.rightBarButtonItems = items
        view.layoutIfNeeded()
        #endif
    }

    private func setupViewModel() {
        bindViewModels()
        if viewModel.configuration.isRefreshControlEnabled {
            collectionView.refreshControl = refreshControl
        }

        viewModel.startObservation()
    }

    private func bindViewModels() {
        bindFileListViewModel()
        bindUploadCardViewModel()
        bindMultipleSelectionViewModel()
    }

    private func bindFileListViewModel() {
        headerView?.sortButton.setTitle(viewModel.sortType.value.translation, for: .normal)

        navigationItem.title = viewModel.title
        viewModel.$title.receiveOnMain(store: &bindStore) { [weak self] title in
            self?.navigationItem.title = title
        }

        viewModel.$isRefreshing.receiveOnMain(store: &bindStore) { [weak self] isRefreshing in
            self?.toggleRefreshing(isRefreshing)
        }

        viewModel.$listStyle.receiveOnMain(store: &bindStore) { [weak self] listStyle in
            self?.updateListStyle(listStyle)
        }

        viewModel.onFilePresented = { [weak self] file in
            self?.onFilePresented(file)
        }

        viewModel.$currentLeftBarButtons.receiveOnMain(store: &bindStore) { [weak self] leftBarButtons in
            guard let self else { return }
            navigationItem.leftBarButtonItems = leftBarButtons?
                .map { FileListBarButton(type: $0, target: self, action: #selector(self.barButtonPressed(_:))) }
        }

        updateRightBarButtons(viewModel.currentRightBarButtons.map(makeBarButtons) ?? [])
        viewModel.$currentRightBarButtons.receiveOnMain(store: &bindStore) { [weak self] rightBarButtons in
            guard let self else { return }
            updateRightBarButtons(rightBarButtons.map(makeBarButtons) ?? [])
        }

        viewModel.onPresentViewController = { [weak self] presentationType, viewController, animated in
            self?.present(viewController, presentationType: presentationType, animated: animated)
        }

        viewModel.onPresentQuickActionPanel = { [weak self] files, type in
            self?.showQuickActionsPanel(files: files, actionType: type)
        }

        viewModel.$files.receiveOnMain(store: &bindStore) { [weak self] newContent in
            self?.reloadCollectionViewWith(files: newContent)
        }

        viewModel.$isShowingEmptyView.receiveOnMain(store: &bindStore) { [weak self] isShowingEmptyView in
            self?.showEmptyView(isShowingEmptyView)
        }
    }

    private func bindUploadCardViewModel() {
        viewModel.uploadViewModel?.$uploadCount
            .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
            .sink { [weak self] uploadCount in
                self?.updateUploadCard(uploadCount: uploadCount)
            }
            .store(in: &bindStore)
    }

    private func bindMultipleSelectionViewModel() {
        viewModel.multipleSelectionViewModel?.$isMultipleSelectionEnabled
            .receiveOnMain(store: &bindStore) { [weak self] isMultipleSelectionEnabled in
                self?.toggleMultipleSelection(isMultipleSelectionEnabled)
            }

        viewModel.multipleSelectionViewModel?.$selectedCount.receiveOnMain(store: &bindStore) { [weak self] selectedCount in
            guard self?.viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled == true else { return }
            self?.selectView?.updateTitle(selectedCount)
        }

        viewModel.multipleSelectionViewModel?.onItemSelected = { [weak self] selectedIndexPath in
            self?.collectionView.selectItem(at: selectedIndexPath, animated: true, scrollPosition: .init(rawValue: 0))
        }

        viewModel.multipleSelectionViewModel?.onSelectAll = { [weak self] in
            guard let self, let fileSection = fileSectionIndex else { return }
            for i in 0 ..< self.viewModel.files.count {
                self.collectionView.selectItem(at: IndexPath(row: i, section: fileSection), animated: true, scrollPosition: [])
            }
        }

        viewModel.multipleSelectionViewModel?.onDeselectAll = { [weak self] in
            for indexPath in self?.collectionView.indexPathsForSelectedItems ?? [] {
                self?.collectionView.deselectItem(at: indexPath, animated: true)
            }
        }

        viewModel.multipleSelectionViewModel?.$multipleSelectionActions.receiveOnMain(store: &bindStore) { [weak self] actions in
            self?.selectView?.setActions(actions)
        }
    }

    func setupFooterIfNeeded() {
        guard case .publicShare(_, let metadata) = driveFileManager.context, metadata.capabilities.canDownload else { return }

        view.addSubview(addToKDriveButton)
        view.bringSubviewToFront(addToKDriveButton)

        let leadingConstraint = addToKDriveButton.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor,
                                                                           constant: 16)
        leadingConstraint.priority = .defaultHigh
        let trailingConstraint = addToKDriveButton.trailingAnchor.constraint(
            greaterThanOrEqualTo: view.trailingAnchor,
            constant: -16
        )
        trailingConstraint.priority = .defaultHigh
        let widthConstraint = addToKDriveButton.widthAnchor.constraint(lessThanOrEqualToConstant: 360)

        NSLayoutConstraint.activate([
            addToKDriveButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            leadingConstraint,
            trailingConstraint,
            addToKDriveButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            addToKDriveButton.heightAnchor.constraint(equalToConstant: 60),
            widthConstraint
        ])
    }

    @objc func addToMyDriveButtonTapped(_ sender: UIButton?) {
        defer {
            sender?.isSelected = false
            sender?.isEnabled = true
            sender?.isHighlighted = false
        }

        guard accountManager.currentAccount != nil else {
            #if !ISEXTENSION
            let upsaleFloatingPanelController = UpsaleViewController.instantiateInFloatingPanel(rootViewController: self)
            present(upsaleFloatingPanelController, animated: true, completion: nil)
            #else
            dismiss(animated: true)
            #endif

            return
        }

        viewModel.barButtonPressed(sender: sender, type: .addToMyDrive)
    }

    private func makeSections(files: [File]) -> [FileListSection] {
        var sections: [FileListSection] = []

        #if !ISEXTENSION
        let shouldShowUploadSection = uploadCount > 0 && viewModel.configuration.showUploadingFiles

        if shouldShowUploadSection {
            sections.append(
                FileListSection(
                    id: .uploads,
                    elements: [
                        .uploadCard
                    ]
                )
            )
        }
        #endif

        sections.append(
            FileListSection(
                id: .files,
                elements: files.map { .file($0) }
            )
        )

        return sections
    }

    func reloadCollectionViewWith(files: [File]) {
        let newSections = makeSections(files: files)
        let changeset = StagedChangeset(source: sections, target: newSections)

        collectionView.reload(using: changeset,
                              interrupt: { $0.changeCount > Endpoint.itemsPerPage },
                              setData: { self.sections = $0 })

        if let headerView {
            setUpHeaderView(headerView, isEmptyViewHidden: viewModel.isShowingEmptyView)
        }
    }

    func getDisplayedFile(at indexPath: IndexPath) -> File? {
        guard sections[safe: indexPath.section]?.id == .files,
              case .file(let file) = sections[safe: indexPath.section]?.elements[safe: indexPath.item] else {
            return nil
        }
        return file
    }

    func toggleRefreshing(_ refreshing: Bool) {
        if refreshing {
            refreshControl.beginRefreshing()
        } else {
            UIView.performWithoutAnimation {
                refreshControl.endRefreshing()
            }
        }
    }

    func updateListStyle(_ listStyle: ListStyle) {
        collectionView.collectionViewLayout.invalidateLayout()
        headerView?.listOrGridButton.setImage(listStyle.icon, for: .normal)
        let newLayout = layoutHelper.createLayoutFor(viewModel: viewModel)

        if let fileSection = fileSectionIndex {
            collectionView.reloadSections([fileSection])
        }

        if let headerView {
            setUpHeaderView(headerView, isEmptyViewHidden: !viewModel.isShowingEmptyView)
            if viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled == true {
                headerView.selectView.isHidden = false
                headerView.selectView.setActions(viewModel.multipleSelectionViewModel?.multipleSelectionActions ?? [])
                headerView.selectView.updateTitle(viewModel.multipleSelectionViewModel?.selectedCount ?? 0)
            } else {
                headerView.selectView.isHidden = true
            }
        }

        collectionView.setNeedsLayout()
        collectionView.layoutIfNeeded()
        collectionView.setCollectionViewLayout(newLayout, animated: true)
        collectionView.contentInset.top = 0
        setSelectedCells()
    }

    private func present(_ viewController: UIViewController, presentationType: ControllerPresentationType, animated: Bool) {
        if presentationType == .push,
           let navigationController {
            navigationController.pushViewController(viewController, animated: animated)
        } else {
            present(viewController, animated: animated)
        }
    }

    func updateUploadCard(uploadCount: Int) {
        self.uploadCount = uploadCount
        let newSections = makeSections(files: viewModel.files)
        let changeset = StagedChangeset(source: sections, target: newSections)

        collectionView.reload(using: changeset) { [weak self] sections in
            self?.sections = sections
        }
    }

    private func showQuickActionsPanel(files: [File], actionType: FileListQuickActionType) {
        #if !ISEXTENSION
        switch actionType {
        case .file:
            guard let file = files.first else {
                Self.logger.error("Unable to show quick actions panel without a file")
                return
            }
            let fileInformationsViewController = FileActionsFloatingPanelViewController(frozenFile: file,
                                                                                        driveFileManager: driveFileManagerResolvable
                                                                                            .manager(
                                                                                                for: file,
                                                                                                in: driveFileManager
                                                                                            ))

            fileInformationsViewController.presentingParent = self
            fileInformationsViewController.normalFolderHierarchy = viewModel.configuration.normalFolderHierarchy

            fileInformationsViewController.modalPresentationStyle = .pageSheet
            if let sheet = fileInformationsViewController.sheetPresentationController {
                sheet.detents = [.medium(), .large()]
                sheet.prefersEdgeAttachedInCompactHeight = true
                sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
                sheet.prefersGrabberVisible = true
            }
            present(fileInformationsViewController, animated: true)
        case .trash:
            let trashFloatingPanelTableViewController = TrashFloatingPanelTableViewController()
            trashFloatingPanelTableViewController.delegate = (viewModel as? TrashListViewModel)

            present(trashFloatingPanelTableViewController, animated: true)

            trashFloatingPanelTableViewController.trashedFiles = files
        case .multipleSelection(let downloadOnly):
            let allItemsSelected: Bool
            let forceMoveDistinctFiles: Bool
            let exceptFileIds: [Int]?
            let selectedFiles: [File]
            if viewModel.multipleSelectionViewModel?.isSelectAllModeEnabled == true {
                allItemsSelected = true
                selectedFiles = viewModel.files
                exceptFileIds = Array(viewModel.multipleSelectionViewModel?.exceptItemIds ?? Set<Int>())
            } else {
                allItemsSelected = false
                selectedFiles = files
                exceptFileIds = nil
            }

            if viewModel.multipleSelectionViewModel?.forceMoveDistinctFiles == true {
                forceMoveDistinctFiles = true
            } else {
                forceMoveDistinctFiles = false
            }
            let selectViewController = MultipleSelectionFloatingPanelViewController(
                driveFileManager: driveFileManager,
                currentDirectory: viewModel.currentDirectory,
                files: selectedFiles,
                allItemsSelected: allItemsSelected,
                forceMoveDistinctFiles: forceMoveDistinctFiles,
                exceptFileIds: exceptFileIds,
                reloadAction: { [weak self] in
                    self?.viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled = false
                },
                presentingParent: self
            )

            if downloadOnly {
                selectViewController.actions = [.download]
            } else {
                selectViewController.setupContent()
            }

            guard !selectViewController.actions.isEmpty else { return }

            present(selectViewController, animated: true)
        }
        #endif
    }

    private func updateEmptyView(_ emptyBackground: EmptyTableView) {
        let isSpaceLimited = traitCollection.verticalSizeClass == .compact && traitCollection.horizontalSizeClass == .compact
        emptyBackground.emptyImageFrameViewHeightConstant.constant = isSpaceLimited ? 120 : 200
        emptyBackground.emptyImageFrameView.cornerRadius = emptyBackground.emptyImageFrameViewHeightConstant.constant / 2
    }

    private func tryLoadingFilesOrDisplayError() {
        guard !viewModel.isLoading else { return }

        currentFileLoadingTask = Task {
            do {
                try await self.viewModel.loadFiles()
            } catch {
                if let driveError = error as? DriveError,
                   driveError == .objectNotFound {
                    navigationController?.popViewController(animated: true)
                    // Only Concrete lists are backed by the drive cache; in-memory lists (e.g. Trash) must not delete
                    // a cached file that shares the same ID, such as a folder restored in the meantime.
                    if viewModel is ConcreteFileListViewModel {
                        let directory = viewModel.currentDirectory.proxify()
                        driveFileManager.removeDeletedFileLocally(directory)
                    }
                    UIConstants.showSnackBarIfNeeded(error: DriveError.objectNotFound)
                } else {
                    UIConstants.showSnackBarIfNeeded(error: error)
                }
            }
        }
    }

    // MARK: - Actions

    func handleLongPress(indexPath: IndexPath) {
        guard let multipleSelectionViewModel = viewModel.multipleSelectionViewModel,
              !multipleSelectionViewModel.isMultipleSelectionEnabled
        else { return }

        multipleSelectionViewModel.enableMultipleSelection(realmDirectoryCount: viewModel.directoryFilesCount)
        // Necessary for events to trigger in the right order
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let file = getDisplayedFile(at: indexPath) {
                multipleSelectionViewModel.didSelectFile(file, at: indexPath)
            }
        }
    }

    #if !ISEXTENSION
    func makeContextMenuQuickActions(indexPath: IndexPath) -> [UIAction] {
        guard let file = getDisplayedFile(at: indexPath) else { return [] }
        let fileInformationsViewController = FileActionsFloatingPanelViewController(frozenFile: file,
                                                                                    driveFileManager: driveFileManagerResolvable
                                                                                        .manager(
                                                                                            for: file,
                                                                                            in: driveFileManager
                                                                                        ),
                                                                                    sourceView: collectionView
                                                                                        .cellForItem(at: indexPath) ??
                                                                                        collectionView)
        fileInformationsViewController.presentingParent = self
        fileInformationsViewController.setupContent()
        let actions = fileInformationsViewController.quickActions

        guard !actions.isEmpty else { return [] }
        return actions.map { action in
            UIAction(
                title: action.name,
                image: action.image,
                attributes: action.isEnabled ? [] : .disabled
            ) { _ in
                fileInformationsViewController.handleAction(action, at: indexPath, isFromMenu: true)
            }
        }
    }

    override func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let indexPath = indexPaths.first,
              indexPath.section == fileSectionIndex else { return nil }
        if (viewModel.getFile(at: indexPath)?.isDirectory == false && ReachabilityListener.instance.currentStatus == .offline) ||
            viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled == true {
            return nil
        }
        return UIContextMenuConfiguration(
            // swiftlint:disable:next trailing_closure
            actionProvider: { _ in
                let selectionAction = UIAction(
                    title: KDriveResourcesStrings.Localizable.buttonSelect,
                    image: KDriveResourcesAsset.checklist.image
                ) { _ in
                    self.handleLongPress(indexPath: indexPath)
                }
                let listQuickActions = self.makeContextMenuQuickActions(indexPath: indexPath)

                return UIMenu(
                    options: .displayInline,
                    children: [
                        UIMenu(options: .displayInline, children: [selectionAction]),
                        UIMenu(options: .displayInline, children: [listQuickActions].flatMap { $0 })
                    ]
                )
            }
        )
    }
    #endif

    @objc func barButtonPressed(_ sender: FileListBarButton) {
        viewModel.barButtonPressed(sender: sender, type: sender.type)
    }

    @objc func forceRefresh() {
        viewModel.forceRefresh()
    }

    // MARK: - Public methods

    func onFilePresented(_ file: File) {
        #if !ISEXTENSION
        let fileDriveFileManager = driveFileManagerResolvable.manager(for: file, in: viewModel.driveFileManager)
        let previewFiles = viewModel.files
            .filter { $0.driveId == file.driveId }
            .filter {
                viewModel.currentDirectory.id != DriveFileManager.offlineRoot.id
                    || fileDriveFileManager.getCachedFile(uid: $0.uid) != nil
            }
        filePresenter.present(for: file,
                              files: previewFiles,
                              driveFileManager: fileDriveFileManager,
                              normalFolderHierarchy: viewModel.configuration.normalFolderHierarchy,
                              presentationOrigin: viewModel.configuration.presentationOrigin)
        #endif
    }

    private func observeNetwork() {
        guard networkObserver == nil else { return }
        networkObserver = ReachabilityListener.instance.observeNetworkChange(self) { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                self.headerView?.offlineView.isHidden = status != .offline
                self.collectionView.collectionViewLayout.invalidateLayout()
                self.collectionView.reloadItems(at: self.collectionView.indexPathsForVisibleItems)
            }
        }
    }

    func showEmptyView(_ isShowing: Bool) {
        guard (emptyView == nil) == isShowing || headerView?.sortView.isHidden == !isShowing else { return }

        if isShowing {
            let newEmptyView = EmptyTableView.instantiate(type: bestEmptyViewType(), button: false)
            newEmptyView.actionHandler = { [weak self] _ in
                self?.forceRefresh()
            }
            collectionView.backgroundView = newEmptyView
        } else {
            collectionView.backgroundView = nil
        }

        if let headerView {
            setUpHeaderView(headerView, isEmptyViewHidden: !isShowing)
        }
    }

    private func bestEmptyViewType() -> EmptyTableView.EmptyTableViewType {
        var type = viewModel.configuration.emptyViewType
        if tabBarController?.tabBar.isHidden == false ||
            traitCollection.horizontalSizeClass == .regular,
            type == .emptyFolder &&
            viewModel.currentDirectory.capabilities.canCreateFile &&
            !viewModel.currentDirectory.isTrashed {
            type = .emptyFolderWithCreationRights
        }
        return type
    }

    // MARK: - Multiple selection

    func toggleMultipleSelection(_ on: Bool) {
        collectionView.collectionViewLayout.invalidateLayout()
        if on {
            navigationItem.title = nil
            headerView?.selectView.isHidden = false
            headerView?.selectView.setActions(viewModel.multipleSelectionViewModel?.multipleSelectionActions ?? [])
            collectionView.allowsMultipleSelection = true
            navigationController?.navigationBar.prefersLargeTitles = false
            let generator = UIImpactFeedbackGenerator()
            generator.prepare()
            generator.impactOccurred()
        } else {
            headerView?.selectView.isHidden = true
            collectionView.allowsMultipleSelection = false
            navigationController?.navigationBar.prefersLargeTitles = true
            navigationItem.title = viewModel.title
        }
        collectionView.setNeedsLayout()
        collectionView.layoutIfNeeded()
        collectionView.contentInset.top = 0
        collectionView.reloadItems(at: collectionView.indexPathsForVisibleItems)
    }

    func setSelectedCells() {
        guard let multipleSelectionViewModel = viewModel.multipleSelectionViewModel,
              let fileSection = fileSectionIndex else { return }
        if multipleSelectionViewModel.isSelectAllModeEnabled {
            for i in 0 ..< viewModel.files.count {
                collectionView.selectItem(at: IndexPath(row: i, section: fileSection), animated: false, scrollPosition: [])
            }
        } else {
            if multipleSelectionViewModel.isMultipleSelectionEnabled && !multipleSelectionViewModel.selectedItems.isEmpty {
                /*
                 Scroll to the selected cells only if the view is currently visible
                 Scrolling when the view is not visible causes the layout to break
                 */
                let scrollPosition: UICollectionView.ScrollPosition = viewIfLoaded?.window != nil ? .centeredVertically : []
                for i in 0 ..< viewModel.files.count {
                    guard let file = getDisplayedFile(at: IndexPath(item: i, section: fileSection)),
                          multipleSelectionViewModel.selectedItems.contains(file) else {
                        continue
                    }
                    collectionView.selectItem(at: IndexPath(item: i, section: fileSection),
                                              animated: false, scrollPosition: scrollPosition)
                }
            }
        }
    }

    // MARK: - FilesHeaderViewDelegate - Subclasses override

    func removeFilterButtonPressed(_ filter: Filterable) {
        // Overriden in subclasses
    }

    // MARK: - State restoration

    var currentSceneMetadata: [AnyHashable: Any] {
        [
            SceneRestorationKeys.lastViewController.rawValue: SceneRestorationScreens.FileListViewController.rawValue,
            SceneRestorationValues.driveId.rawValue: driveFileManager.driveId,
            SceneRestorationValues.fileId.rawValue: viewModel.currentDirectory.id
        ]
    }
}

// MARK: - UICollectionViewDataSource

extension FileListViewController {
    override func numberOfSections(in _: UICollectionView) -> Int {
        return sections.count
    }

    override func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return sections[section].elements.count
    }

    override func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let item = sections[safe: indexPath.section]?.elements[safe: indexPath.item] else {
            return collectionView.dequeueReusableCell(type: FileCollectionViewCell.self, for: indexPath)
        }

        switch item {
        case .uploadCard:
            #if !ISEXTENSION
            guard let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: UploadCardCell.identifier,
                for: indexPath
            ) as? UploadCardCell else {
                fatalError("Failed to dequeue cell")
            }
            cell.configure(driveFileManager: driveFileManager, presenter: self)
            return cell
            #else
            return collectionView.dequeueReusableCell(type: FileCollectionViewCell.self, for: indexPath)
            #endif
        case .file(let file):
            let cellType: FileCollectionViewCell.Type

            switch viewModel.listStyle {
            case .list:
                cellType = FileCollectionViewCell.self
            case .grid:
                cellType = FileGridCollectionViewCell.self
            }

            let cell = collectionView.dequeueReusableCell(type: cellType, for: indexPath)

            cell.initStyle(inFolderSelectMode: false)
            cell.configureWith(
                driveFileManager: viewModel.driveFileManager,
                file: file,
                selectionMode: viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled == true
            )
            cell.delegate = self
            if ReachabilityListener.instance.currentStatus == .offline && !file.isDirectory && !file.isAvailableOffline {
                cell.setEnabled(false)
            } else {
                cell.setEnabled(true)
            }

            if viewModel.configuration.presentationOrigin == PresentationOrigin.activities {
                cell.moreButton.isHidden = true
            }

            return cell
        }
    }

    override func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        if viewModel.multipleSelectionViewModel?.isSelectAllModeEnabled == true,
           let file = getDisplayedFile(at: indexPath),
           viewModel.multipleSelectionViewModel?.exceptItemIds.contains(file.id) != true {
            collectionView.selectItem(at: indexPath, animated: true, scrollPosition: [])
        }
        (cell as? FileCollectionViewCell)?
            .setSelectionMode(viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled == true)
    }

    override func collectionView(
        _ collectionView: UICollectionView,
        viewForSupplementaryElementOfKind kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView {
        if kind == UICollectionView.elementKindSectionHeader {
            let reusableView = collectionView.dequeueReusableSupplementaryView(
                ofKind: kind,
                view: FilesHeaderReusableView.self,
                for: indexPath
            )

            setUpHeaderView(reusableView.headerView, isEmptyViewHidden: !viewModel.isShowingEmptyView)
            reusableView.headerView.delegate = self
            selectView = reusableView.headerView.selectView
            let header = reusableView.headerView
            if #available(iOS 26.0, *) {
                header.backgroundColor = .clear
                header.sortView.backgroundColor = .clear
                header.offlineView.backgroundColor = .clear
                header.activityListView.backgroundColor = .clear
                header.selectView.backgroundColor = .clear
            }
            headerView = header

            return reusableView
        }

        return UICollectionReusableView()
    }
}

// MARK: - UICollectionViewDelegate

extension FileListViewController {
    override func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled == true {
            guard let file = getDisplayedFile(at: indexPath) else { return }
            viewModel.multipleSelectionViewModel?.didSelectFile(file, at: indexPath)
        } else {
            viewModel.didSelectFile(at: indexPath)
        }
    }

    override func collectionView(_ collectionView: UICollectionView, didDeselectItemAt indexPath: IndexPath) {
        guard viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled == true,
              let file = getDisplayedFile(at: indexPath) else {
            return
        }
        viewModel.multipleSelectionViewModel?.didDeselectFile(file, at: indexPath)
    }

    override func collectionView(
        _ collectionView: UICollectionView,
        shouldBeginMultipleSelectionInteractionAt indexPath: IndexPath
    ) -> Bool {
        return viewModel.multipleSelectionViewModel != nil && indexPath.section == fileSectionIndex
    }

    override func collectionView(_ collectionView: UICollectionView,
                                 didBeginMultipleSelectionInteractionAt indexPath: IndexPath) {
        guard indexPath.section == fileSectionIndex,
              let multipleSelectionViewModel = viewModel.multipleSelectionViewModel else { return }
        if !multipleSelectionViewModel.isMultipleSelectionEnabled {
            viewModel.multipleSelectionViewModel?.isMultipleSelectionEnabled = true
        }
    }
}

// MARK: - FileCellDelegate

extension FileListViewController: FileCellDelegate {
    func didTapMoreButton(_ cell: FileCollectionViewCell) {
        guard let indexPath = collectionView.indexPath(for: cell) else {
            return
        }
        viewModel.didTapMore(at: indexPath)
    }
}

// MARK: - TopScrollable

extension FileListViewController: TopScrollable {
    func scrollToTop() {
        if isViewLoaded {
            collectionView.scrollToTop(animated: true, navigationController: navigationController)
        }
    }
}

@available(iOS 18.4, *)
extension FileListViewController: UICollectionViewAppIntentsDataSource {
    func collectionView(_ collectionView: UICollectionView,
                        appEntityIdentifierForItemAt indexPath: IndexPath) -> EntityIdentifier? {
        guard let file = getDisplayedFile(at: indexPath) else {
            return nil
        }

        return KDriveSpotlightEntity.fileEntityIdentifier(for: file, userId: driveFileManager.drive.userId)
    }
}
