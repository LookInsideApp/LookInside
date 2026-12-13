//
//  ReadViewController.swift
//  Lookin
//
//  Created by Li Kai on 2019/5/12.
//  https://lookin.work
//

import AppKit

/// The reader window's content: the hierarchy list on the left; the
/// preview, the dashboard or the measure panel on the right; and a tip
/// while the tree is in focus mode.
final class ReadViewController: BaseViewController {
    let hierarchyDataSource: ReadHierarchyDataSource

    /// Holds the split view controller's view and, above it, the tips.
    private let rootView = BaseView()
    private let inspectorSplitViewController: InspectorSplitViewController

    /// The split view whose sidebar the toolbar's leading items follow.
    var sidebarSplitView: NSSplitView {
        inspectorSplitViewController.splitView
    }
    private let hierarchyController: ReadHierarchyController
    private let splitRightView = BaseView()
    private let previewController: PreviewController
    private let dashboardController: DashboardViewController
    private let measureController: MeasureController
    private let focusTipView = YellowTipsView()
    private let inspectorResizeHandleView = FloatingInspectorResizeHandleView()
    private var stateObservation: NSKeyValueObservation?
    private var panelLayoutObserver: NSObjectProtocol?
    /// The cards' width and visibility; every window shares `.shared`.
    private let panelLayout: FloatingInspectorPanelLayout

    /// `panelLayout` is for tests; windows share `FloatingInspectorPanelLayout.shared`.
    init(file: HierarchyFile, preferenceManager manager: PreferenceManager, panelLayout: FloatingInspectorPanelLayout? = nil) {
        let panelLayout = panelLayout ?? .shared
        self.panelLayout = panelLayout
        let dataSource = ReadHierarchyDataSource(file: file, preferenceManager: manager)
        hierarchyDataSource = dataSource
        hierarchyController = ReadHierarchyController(dataSource: dataSource)
        previewController = PreviewController(dataSource: dataSource)
        previewController.panelLayout = panelLayout
        dashboardController = DashboardViewController(readDataSource: dataSource)
        measureController = MeasureController(dataSource: dataSource)
        inspectorSplitViewController = InspectorSplitViewController(hierarchyController: hierarchyController, contentView: splitRightView)
        super.init(containerView: nil)

        addChild(inspectorSplitViewController)
        inspectorSplitViewController.view.frame = rootView.bounds
        inspectorSplitViewController.view.autoresizingMask = [.width, .height]
        rootView.addSubview(inspectorSplitViewController.view)
        inspectorSplitViewController.sidebarWidthDidChange = { [weak self] in
            self?.view.needsLayout = true
        }

        splitRightView.addSubview(previewController.view)
        addChild(previewController)

        splitRightView.addSubview(dashboardController.view)
        addChild(dashboardController)

        splitRightView.addSubview(inspectorResizeHandleView)

        measureController.view.isHidden = true
        splitRightView.addSubview(measureController.view)
        addChild(measureController)

        focusTipView.image = NSImage(named: "icon_info")
        focusTipView.title = NSLocalizedString("Currently in focus mode", comment: "")
        focusTipView.isHidden = true
        focusTipView.buttonText = NSLocalizedString("Exit", comment: "")
        focusTipView.target = self
        focusTipView.clickAction = #selector(handleExitFocusTipView)
        view.addSubview(focusTipView)

        manager.measureState.subscribe(self, action: #selector(handleMeasureStateChange(_:)), relatedObject: nil)

        inspectorResizeHandleView.onDrag = { [weak self] widthChange in
            guard let self else { return }
            self.panelLayout.resize(by: widthChange, containerWidth: splitRightView.bounds.width, leadingCover: self.inspectorSplitViewController.sidebarCoverWidth)
        }
        panelLayoutObserver = NotificationCenter.default.addObserver(
            forName: FloatingInspectorPanelLayout.didChangeNotification,
            object: panelLayout,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.view.needsLayout = true
                self.previewController.view.needsLayout = true
                if !self.panelLayout.isVisible {
                    // Every window's cards hide together; keys must not go
                    // on into a search field in any of them.
                    self.view.window?.resignFirstResponder(ifWithin: self.dashboardController.view)
                }
            }
        }

        stateObservation = dataSource.observe(\.state, options: [.initial, .new]) { [weak self] dataSource, _ in
            MainActor.assumeIsolated {
                self?.updateFocusTip(isFocus: dataSource.state == .focus)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        if let panelLayoutObserver {
            NotificationCenter.default.removeObserver(panelLayoutObserver)
        }
    }

    override func makeContainerView() -> NSView {
        rootView
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        ViewFrameLayout(previewController.view).fullFrame()
        let sidebarCoverWidth = inspectorSplitViewController.sidebarCoverWidth
        if abs(previewController.leadingCoverWidth - sidebarCoverWidth) > 0.5 {
            previewController.leadingCoverWidth = sidebarCoverWidth
            previewController.view.needsLayout = true
        }
        let panelFrame = panelLayout.panelFrame(inBounds: splitRightView.bounds, topInset: NavigationManager.shared.windowTitleBarHeight, leadingCover: sidebarCoverWidth)
        dashboardController.view.frame = panelFrame
        dashboardController.view.alphaValue = panelLayout.isVisible ? 1 : 0
        inspectorResizeHandleView.frame = panelLayout.resizeHandleFrame(forPanelFrame: panelFrame)
        inspectorResizeHandleView.isHidden = !panelLayout.isVisible || !measureController.view.isHidden
        ViewFrameLayout(measureController.view).width(MeasureViewWidth).right(DashboardHorInset).fullHeight()

        var tipsY = NavigationManager.shared.windowTitleBarHeight + 10
        let visibleTips = [focusTipView].filter { !$0.isHidden && $0.superview != nil && $0.alphaValue >= 0.01 }
        for tipsView in visibleTips {
            let contentMinX = rootView.convert(previewController.view.bounds, from: previewController.view).minX
            let visibleMinX = contentMinX + sidebarCoverWidth
            let visibleMaxX = contentMinX + previewController.view.bounds.width - panelLayout.trailingObstructionWidth(containerWidth: splitRightView.bounds.width, leadingCover: sidebarCoverWidth)
            let midX = (visibleMinX + visibleMaxX) / 2
            ViewFrameLayout(tipsView).sizeToFit().y(tipsY).midX(midX)
            tipsY = tipsView.frame.maxY + 5
        }
    }

    /// The reader's hierarchy list.
    func currentHierarchyView() -> HierarchyView? {
        hierarchyController.hierarchyView
    }

    private func updateFocusTip(isFocus: Bool) {
        focusTipView.isHidden = !isFocus
        if isFocus {
            focusTipView.startAnimation()
        } else {
            focusTipView.endAnimation()
        }
        view.needsLayout = true
    }

    @objc private func handleMeasureStateChange(_ param: MessageActionParameters) {
        let isMeasure = param.integerValue != MeasureState.no.rawValue
        dashboardController.view.isHidden = isMeasure
        measureController.view.isHidden = !isMeasure
        // The resize handle belongs to the cards, not to the measure panel.
        view.needsLayout = true
    }

    @objc private func handleExitFocusTipView() {
        hierarchyDataSource.endFocus()
    }

    /// Shows or hides the hierarchy sidebar; the preview re-centres when
    /// the split view reports the change.
    func toggleSidebar() {
        inspectorSplitViewController.toggleSidebar(nil)
    }

    func toggleInspectorPanel() {
        panelLayout.toggleVisibility()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.allowsImplicitAnimation = true
            view.layoutSubtreeIfNeeded()
            previewController.view.layoutSubtreeIfNeeded()
        }
    }
}
