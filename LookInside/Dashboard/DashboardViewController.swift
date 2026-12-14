//
//  DashboardViewController.swift
//  LookInside
//
//  Created by Li Kai on 2018/8/6.
//  https://lookin.work
//

import AppKit
import FoundationToolbox

/// The attribute panel on the right of the inspector: one card per
/// attribute group of the selected item, and a search over attributes and
/// methods. Edits are sent to the inspected app on a live document; a
/// document read from a file is read-only.
@Loggable(subsystem: "com.lookinside.app")
final class DashboardViewController: BaseViewController, DashboardCardViewDelegate, DashboardHeaderViewDelegate, DashboardSearchPropertyViewDelegate, DashboardSearchMethodsViewDelegate {
    /// Read by the DEBUG UI snapshots.
    let scrollView = NSScrollView()
    private let documentView = BaseView()
    private let cardContainerView = DashboardCardContainerView()
    private let searchContainerView = BaseView()
    private let headerView = DashboardHeaderView()
    /// The glass behind the search, pinned above the scrolling cards.
    private let searchBarBackgroundView = FloatingGlassBackgroundView(cornerRadius: 19)
    /// The selected object's own card, first in the column.
    private let objectCardView = DashboardObjectCardView()
    private var hasScrolledToTop = false
    /// How long the previous node's cards stay while a newly selected
    /// node's attribute groups are on their way; when they are later, the
    /// cards go until they arrive.
    var attributeGroupsWaitLimit: Duration = .milliseconds(500)
    /// Counts selections, so a wait that runs out drops the kept cards only
    /// for the selection that started it.
    private var selectionCount = 0

    private var groupList: [AttributesGroup] = []
    /// Keyed by `AttributesGroup.uniqueKey`.
    private var cardViews: [String: DashboardCardView] = [:]

    private var searchPropViews: [DashboardSearchPropertyView] = []
    private var searchMethodsView: DashboardSearchMethodsView?
    private var methodsDataSource: DashboardSearchMethodsDataSource?

    private let staticDataSource: StaticHierarchyDataSource?
    private let readDataSource: ReadHierarchyDataSource?

    private var selectedItemObservation: NSKeyValueObservation?
    private var sectionShowingObserver: NSObjectProtocol?
    private var dataSourceSubscriptions: [SyncSubscription] = []

    /// Whether this dashboard shows a live document (rather than one read
    /// from a file).
    let isStaticMode: Bool

    /// The update manager of the owning inspector, which patches the
    /// preview after modifications that need it.
    weak var asyncUpdateManager: StaticAsyncUpdateManager?

    /// The live document that owns this dashboard; its inspectable app
    /// receives attribute modifications and method invocations. Nil on a
    /// document read from a file.
    weak var liveDocument: LiveDocument? {
        didSet { methodsDataSource?.liveDocument = liveDocument }
    }

    /// Whether the dashboard offers changing the inspected app; false for a
    /// watch app, which the Host inspects read-only.
    var allowsModification: Bool {
        liveDocument?.inspectableApp.allowsModification ?? true
    }

    init(staticDataSource dataSource: StaticHierarchyDataSource) {
        staticDataSource = dataSource
        readDataSource = nil
        isStaticMode = true
        super.init(containerView: nil)
        didInitialize()
    }

    init(readDataSource dataSource: ReadHierarchyDataSource) {
        staticDataSource = nil
        readDataSource = dataSource
        isStaticMode = false
        super.init(containerView: nil)
        didInitialize()
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        if let sectionShowingObserver {
            NotificationCenter.default.removeObserver(sectionShowingObserver)
        }
        dataSourceSubscriptions.forEach { $0.cancel() }
    }

    override func makeContainerView() -> NSView {
        let containerView = BaseView()

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.scrollerStyle = .overlay
        scrollView.contentView.documentView = documentView
        containerView.addSubview(scrollView)

        // The cards scroll under the pinned search bar.
        containerView.addSubview(searchBarBackgroundView)
        headerView.delegate = self
        containerView.addSubview(headerView)

        objectCardView.dashboardViewController = self
        documentView.addSubview(objectCardView)

        documentView.addSubview(cardContainerView)

        searchContainerView.isHidden = true
        documentView.addSubview(searchContainerView)

        return containerView
    }

    private func didInitialize() {
        if let staticDataSource {
            observeSelectedItem(of: staticDataSource)

            // Reloads on a later main-queue turn, after the sender is done.
            dataSourceSubscriptions.append(staticDataSource.itemDidChangeAttrGroup.observe { [weak self] item in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.staticDataSource?.selectedItem === item else { return }
                        self.reload(groupList: self.groupList(for: item))
                    }
                }
            })

            let methodsDataSource = DashboardSearchMethodsDataSource()
            methodsDataSource.liveDocument = liveDocument
            self.methodsDataSource = methodsDataSource
            dataSourceSubscriptions.append(staticDataSource.didReloadHierarchyInfo.observe { [weak self] in
                self?.methodsDataSource?.clearAllCache()
            })
        } else if let readDataSource {
            observeSelectedItem(of: readDataSource)
        }

        // What the object card shows also changes without a new selection:
        // the hierarchy's and the preview's context menus take a node out of
        // the preview, a refresh changes whether it is hidden.
        if let dataSource = currentDataSource() {
            dataSourceSubscriptions.append(dataSource.itemDidChangeNoPreview.observe { [weak self] in
                self?.refreshObjectCard()
            })
            dataSourceSubscriptions.append(dataSource.itemDidChangeHiddenAlphaValue.observe { [weak self] _ in
                self?.refreshObjectCard()
            })
        }

        sectionShowingObserver = NotificationCenter.default.addObserver(forName: NSNotification.Name(NotificationName_DidChangeSectionShowing), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reloadCurrentDisplayItem()
            }
        }
    }

    /// Renders the selected item now and whenever the selection changes,
    /// each time on a later turn of the main queue.
    private func observeSelectedItem(of dataSource: HierarchyDataSource) {
        selectedItemObservation = dataSource.observe(\.selectedItem, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.selectedItemDidChange()
            }
        }
    }

    /// A node selected in a live window gets its attribute groups from the
    /// inspected app (selected-node-attributes-plan.md). Hiding the cards
    /// until they arrive would make the column collapse and grow back on
    /// every click, so the previous node's cards stay, taking no clicks,
    /// while the object card already shows the new node; the groups' arrival
    /// replaces them, or the wait limit takes them away.
    private func selectedItemDidChange() {
        selectionCount += 1
        let item = currentDataSource()?.selectedItem
        guard let item, staticDataSource != nil, item.canFetchDetails, !item.hasEveryAttributeGroup, !groupList.isEmpty else {
            reload(groupList: groupList(for: item))
            return
        }
        cardContainerView.takesClicks = false
        refreshObjectCard()
        let selection = selectionCount
        let waitLimit = attributeGroupsWaitLimit
        Task { [weak self] in
            try? await Task.sleep(for: waitLimit)
            guard let self, selectionCount == selection, !cardContainerView.takesClicks else { return }
            reloadCurrentDisplayItem()
        }
    }

    // MARK: - Layout

    override func viewDidLayout() {
        super.viewDidLayout()

        scrollView.dashboardLayout.fullFrame()

        // The dashboard's frame keeps the window's right margin for the
        // scroller; the cards and the search bar stop short of it.
        let margin = FloatingInspectorPanelLayout.margin
        let verMargin: CGFloat = 10
        let contentWidth = max(view.bounds.width - margin, 1)
        let searchBarHeight: CGFloat = 40

        searchBarBackgroundView.frame = NSRect(x: 0, y: 0, width: contentWidth, height: searchBarHeight)
        headerView.frame = searchBarBackgroundView.frame.insetBy(dx: 7, dy: 0)

        let topInset = headerView.isHidden ? 0 : searchBarHeight + verMargin
        if abs(scrollView.contentInsets.top - topInset) > 0.5 {
            scrollView.contentInsets = NSEdgeInsets(top: topInset, left: 0, bottom: margin, right: 0)
            scrollView.scrollerInsets = NSEdgeInsets(top: topInset, left: 0, bottom: margin, right: 0)
        }

        if !cardContainerView.isHidden {
            var cardContainerY: CGFloat = 0
            if !objectCardView.isHidden {
                objectCardView.dashboardLayout.width(contentWidth).x(0).y(0).heightToFit()
                cardContainerY = objectCardView.frame.maxY + verMargin
            }
            cardContainerView.dashboardLayout.width(contentWidth).x(0).y(cardContainerY)
            var y: CGFloat = 0
            for group in groupList {
                guard let view = cardViews[group.uniqueKey() ?? ""], !view.isHidden else { continue }
                view.dashboardLayout.width(contentWidth).y(y).heightToFit()
                y = view.frame.maxY + verMargin
            }
            cardContainerView.dashboardLayout.height(y)
            documentView.dashboardLayout.fullWidth().y(0).toMaxY(cardContainerView.frame.maxY)
        }

        if !searchContainerView.isHidden {
            searchContainerView.dashboardLayout.width(contentWidth).x(0).y(0)
            var y: CGFloat = 0
            for view in searchPropViews where !view.isHidden {
                view.dashboardLayout.width(contentWidth).x(0).heightToFit().y(y)
                y = view.frame.maxY + verMargin
            }
            if let searchMethodsView, searchMethodsView.isVisible {
                searchMethodsView.dashboardLayout.width(contentWidth).y(y).heightToFit()
                y = searchMethodsView.frame.maxY
            }
            searchContainerView.dashboardLayout.height(y)
            documentView.dashboardLayout.fullWidth().y(0).toMaxY(searchContainerView.frame.maxY)
        }

        if !hasScrolledToTop, documentView.frame.height > 0 {
            hasScrolledToTop = true
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: -topInset))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
    }

    // MARK: - Rendering

    private func groupList(for item: DisplayItem?) -> [AttributesGroup] {
        guard let item else { return [] }
        let groups = PrivateDiscriminatorStore.shared.appendingPrivateDiscriminatorGroup(to: item.queryAllAttrGroupList(), for: item)
        // Older servers send some object attributes untyped; the cards, the
        // search and the edits all read the repaired type.
        DashboardModification.typeUntypedAttributes(in: groups)
        // Cards are keyed by uniqueKey, so a duplicated key would lay the
        // shared card out twice and leave a blank gap. Servers 0.2.8 and
        // 0.2.9 sent a duplicate Layout group for UIWindowScene nodes.
        return AttributesGroup.groupsByKeepingFirstGroup(forEachUniqueKey: groups)
    }

    private func reload(groupList list: [AttributesGroup]) {
        groupList = list
        cardContainerView.takesClicks = true

        renderObjectCard()
        searchBarBackgroundView.isHidden = list.isEmpty
        headerView.isHidden = list.isEmpty
        // The object card does not need the attribute groups: it shows as
        // soon as a node is selected, before its details arrive.
        scrollView.isHidden = currentDataSource()?.selectedItem == nil

        var needlessViews = Array(cardViews.values)
        for group in list {
            let key = group.uniqueKey() ?? ""
            let cardView: DashboardCardView
            if let existing = cardViews[key] {
                cardView = existing
                needlessViews.removeAll { $0 === existing }
            } else {
                cardView = DashboardCardView()
                cardView.dashboardViewController = self
                cardView.delegate = self
                cardViews[key] = cardView
                cardContainerView.addSubview(cardView)
            }
            cardView.isHidden = false
            cardView.attrGroup = group
            cardView.isCollapsed = group.identifier.map { PreferenceManager.shared.collapsedAttributeGroups.contains($0) } ?? false
            cardView.render()
        }
        needlessViews.forEach { $0.isHidden = true }

        view.needsLayout = true
    }

    /// Renders the selected item on the object card, which stays hidden
    /// while the attribute search shows its results in its place.
    private func renderObjectCard() {
        objectCardView.render(item: currentDataSource()?.selectedItem)
        if headerView.isActive {
            objectCardView.isHidden = true
        }
    }

    private func refreshObjectCard() {
        renderObjectCard()
        view.needsLayout = true
    }

    func reloadCurrentDisplayItem() {
        reload(groupList: groupList(for: currentDataSource()?.selectedItem))
    }

    func currentDataSource() -> HierarchyDataSource? {
        if let staticDataSource {
            return staticDataSource
        }
        if let readDataSource {
            return readDataSource
        }
        assertionFailure()
        return nil
    }

    // MARK: - Modification

    /// Sends `newValue` for `attribute` to the inspected app. Returns
    /// whether a modification was made: a user-custom attribute without a
    /// setter (such as the SwiftUI attributes) is left alone. Failures are
    /// shown in the window, then thrown.
    func modifyAttribute(_ attribute: InspectedAttribute, newValue: Any?) async throws -> Bool {
        if attribute.isUserCustom() {
            // The attribute views already refuse edits of read-only
            // attributes; this keeps any other caller from sending one.
            guard let setterID = attribute.customSetterID, !setterID.isEmpty else {
                return false
            }
            try await modifyCustomAttribute(attribute, newValue: newValue)
        } else {
            try await modifyInbuiltAttribute(attribute, newValue: newValue)
        }
        return true
    }

    private func failModification(_ error: Error) -> Error {
        DashboardStyle.alert(error, window: view.window)
        return error
    }

    private func modifyCustomAttribute(_ attribute: InspectedAttribute, newValue: Any?) async throws {
        guard let modification = DashboardModification.custom(attribute: attribute, newValue: newValue) else {
            assertionFailure()
            throw failModification(ConnectionError.inner)
        }
        // The live document's inspectable app applies the modification.
        guard let inspectableApp = liveDocument?.inspectableApp else {
            throw failModification(ConnectionError.noConnect)
        }
        do {
            _ = try await inspectableApp.submit(modification)
        } catch {
            throw failModification(error)
        }
        #log(.default, "custom modification - succ")
        attribute.value = newValue
    }

    private func modifyInbuiltAttribute(_ attribute: InspectedAttribute, newValue: Any?) async throws {
        let modifyingItem = attribute.targetDisplayItem
        guard let modification = DashboardModification.inbuilt(attribute: attribute, newValue: newValue, clientReadableVersion: AppHelper.readableVersion()) else {
            assertionFailure()
            throw failModification(ConnectionError.inner)
        }
        // The live document's inspectable app applies the modification.
        guard let inspectableApp = liveDocument?.inspectableApp else {
            throw failModification(ConnectionError.noConnect)
        }
        let detail: DisplayItemDetail
        do {
            detail = try await inspectableApp.submit(modification)
        } catch {
            throw failModification(error)
        }
        #log(.default, "modification - succ")
        guard let staticDataSource else {
            assertionFailure()
            return
        }
        // Pressing Return ends editing, which submits; applying the result
        // reloads the cards, which removes the field and ends editing again.
        // The flag keeps that second end-of-editing from submitting (and
        // syncing the image) a second time.
        DashboardTextControlEditingFlag.shared.shouldIgnoreTextEditingChangeEvent = true
        staticDataSource.modify(with: detail)
        DashboardTextControlEditingFlag.shared.shouldIgnoreTextEditingChangeEvent = false

        if attribute.identifier.map(DashboardBlueprint.needsPatchAfterModification) ?? false, let modifyingItem {
            asyncUpdateManager?.updateAfterModifyingDisplayItem(modifyingItem)
        }
    }

    // MARK: - DashboardCardViewDelegate

    func dashboardCardViewNeedToggleCollapse(_ view: DashboardCardView) {
        guard let manager = currentDataSource()?.preferenceManager(), let identifier = view.attrGroup?.identifier else { return }
        let collapsed = manager.collapsedAttributeGroups
        if collapsed.contains(identifier) {
            view.isCollapsed = false
            manager.collapsedAttributeGroups = collapsed.filter { $0 != identifier }
        } else {
            view.isCollapsed = true
            manager.collapsedAttributeGroups = collapsed + [identifier]
        }
        self.view.needsLayout = true
    }

    // MARK: - DashboardHeaderViewDelegate

    func dashboardHeaderView(_: DashboardHeaderView, didInputString string: String) {
        guard string.count >= 3 else {
            searchContainerView.isHidden = true
            return
        }
        let searchString = string.lowercased()

        // Attributes
        var resultAttrs: [InspectedAttribute] = []
        for group in groupList(for: currentDataSource()?.selectedItem) {
            for section in group.attrSections ?? [] {
                for attr in section.attributes ?? [] {
                    let title = attr.isUserCustom() ? attr.displayTitle : attr.identifier.flatMap(DashboardBlueprint.fullTitle(of:))
                    if (title ?? "").lowercased().contains(searchString) {
                        resultAttrs.append(attr)
                    }
                }
            }
        }

        while searchPropViews.count < resultAttrs.count {
            let propView = DashboardSearchPropertyView()
            propView.delegate = self
            searchContainerView.addSubview(propView)
            searchPropViews.append(propView)
        }
        for (idx, propView) in searchPropViews.enumerated() {
            if idx < resultAttrs.count {
                propView.render(attribute: resultAttrs[idx])
                propView.isHidden = false
            } else {
                propView.isHidden = true
            }
        }

        // Methods, on a live document of an app the Host may change only
        guard let staticDataSource, currentDataSource() === staticDataSource, let methodsDataSource, allowsModification else {
            searchContainerView.isHidden = false
            searchMethodsView?.isHidden = true
            view.needsLayout = true
            return
        }

        let methodsView: DashboardSearchMethodsView
        if let searchMethodsView {
            methodsView = searchMethodsView
        } else {
            methodsView = DashboardSearchMethodsView()
            methodsView.delegate = self
            searchContainerView.addSubview(methodsView)
            searchMethodsView = methodsView
        }

        let selectedObject = staticDataSource.selectedItem?.displayingObject()
        let selectedClassName = selectedObject?.rawClassName()
        Task { @MainActor [weak self] in
            do {
                let methodsList = try await methodsDataSource.nonArgMethods(ofClass: selectedClassName)
                guard let self, searchString == self.headerView.currentInputString else { return }
                let searchedMethods = AppHelper.bestMatches(inCandidates: methodsList, input: searchString, maxResultsCount: 5)
                methodsView.render(methods: searchedMethods, oid: selectedObject?.oid ?? 0)
                self.searchContainerView.isHidden = false
                self.view.needsLayout = true
            } catch {
                guard let self, searchString == self.headerView.currentInputString else { return }
                methodsView.render(error: error)
                self.searchContainerView.isHidden = false
                self.view.needsLayout = true
            }
        }
    }

    func dashboardHeaderView(_ view: DashboardHeaderView, didToggleActive isActive: Bool) {
        objectCardView.isHidden = isActive || currentDataSource()?.selectedItem == nil
        if isActive {
            cardContainerView.animator().isHidden = true
            currentDataSource()?.shouldAvoidChangingPreviewSelectionDueToDashboardSearch = true
        } else {
            cardContainerView.animator().isHidden = false
            searchContainerView.animator().isHidden = true
            self.view.needsLayout = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                // Ending the search by clicking the preview first resigns
                // here, then (about 0.1 s later) deselects the layer in the
                // preview. The user did not mean to deselect, so the flag
                // stays on a little longer.
                if !view.isActive {
                    self?.currentDataSource()?.shouldAvoidChangingPreviewSelectionDueToDashboardSearch = false
                }
            }
        }
    }

    // MARK: - DashboardSearchMethodsViewDelegate

    func dashboardSearchMethodsView(_: DashboardSearchMethodsView, requestToInvokeMethod method: String, oid: UInt) {
        // The live document's inspectable app invokes the method.
        let inspectableApp = liveDocument?.inspectableApp
        Task { @MainActor [weak self] in
            do {
                guard oid != 0, !method.isEmpty else { throw ConnectionError.inner }
                guard let inspectableApp else { throw ConnectionError.noConnect }
                let value = try await inspectableApp.invokeMethod(oid: oid, text: method)
                let alert = NSAlert()
                alert.messageText = method
                alert.informativeText = value["description"] as? String ?? ""
                alert.alertStyle = .informational
                if let window = self?.view.window {
                    alert.beginSheetModal(for: window, completionHandler: nil)
                } else {
                    alert.runModal()
                }
            } catch {
                DashboardStyle.alert(error, window: self?.view.window)
            }
        }
    }

    // MARK: - DashboardSearchPropertyViewDelegate

    func dashboardSearchPropView(_: DashboardSearchPropertyView, didClickRevealAttribute clickedAttribute: InspectedAttribute) {
        headerView.isActive = false

        var target: (group: AttributesGroup, section: AttributesSection)?
        search: for group in groupList(for: currentDataSource()?.selectedItem) {
            for section in group.attrSections ?? [] where (section.attributes ?? []).contains(where: { $0 === clickedAttribute }) {
                if let identifier = section.identifier, !PreferenceManager.shared.isSectionShowing(identifier) {
                    // Adds the section to its card.
                    PreferenceManager.shared.showSection(identifier)
                }
                target = (group, section)
                break search
            }
        }

        guard let target, let targetCardView = cardViews[target.group.uniqueKey() ?? ""] else {
            assertionFailure()
            return
        }
        if targetCardView.isCollapsed {
            dashboardCardViewNeedToggleCollapse(targetCardView)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, let targetSectionView = targetCardView.querySectionView(with: target.section) else { return }
            let sectionRect = self.scrollView.contentView.convert(targetSectionView.frame, from: targetSectionView.superview)
            self.scrollView.contentView.animator().scrollToVisible(sectionRect)

            for cardView in self.cardViews.values where !cardView.isHidden {
                if cardView === targetCardView {
                    cardView.playFadeAnimation(highlightRect: cardView.convert(targetSectionView.frame, from: targetSectionView.superview))
                } else {
                    cardView.playFadeAnimation(highlightRect: .zero)
                }
            }
        }
    }
}

/// The column of attribute cards. While it still holds the previous node's
/// cards, clicks pass through it.
private final class DashboardCardContainerView: BaseView {
    var takesClicks = true

    override func hitTest(_ point: NSPoint) -> NSView? {
        takesClicks ? super.hitTest(point) : nil
    }
}
