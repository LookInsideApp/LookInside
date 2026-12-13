//
//  InspectorSplitViewController.swift
//  LookInside
//
//  The two panes of an inspector window as a system split view controller:
//  the hierarchy in a sidebar, and the preview (with the floating inspector
//  and the console) as content. On macOS 26 and later the sidebar is
//  Liquid Glass with the filter field in its bottom bar, and the content
//  runs under it, so the preview shows through the glass.
//

import AppKit

@MainActor
final class InspectorSplitViewController: NSSplitViewController {
    private static let sidebarWidthDefaultsKey = "InspectorSidebarWidth"

    private let hierarchyController: HierarchyController
    private let contentController: NSViewController
    private var hasAppliedInitialWidth = false
    private var resizeObserver: NSObjectProtocol?

    /// Called whenever the sidebar changes width or collapses.
    var sidebarWidthDidChange: (() -> Void)?

    init(hierarchyController: HierarchyController, contentView: NSView) {
        self.hierarchyController = hierarchyController
        contentController = ContainedViewController(containedView: contentView)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// How much of the content's leading side the sidebar covers: its width
    /// when the content runs under it, zero otherwise.
    var sidebarCoverWidth: CGFloat {
        guard #available(macOS 26, *), let sidebarItem = splitViewItems.first, !sidebarItem.isCollapsed else {
            return 0
        }
        return sidebarItem.viewController.view.frame.width
    }

    deinit {
        if let resizeObserver {
            NotificationCenter.default.removeObserver(resizeObserver)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: hierarchyController)
        sidebarItem.minimumThickness = HierarchyMinWidth
        sidebarItem.maximumThickness = 700
        sidebarItem.canCollapse = true
        sidebarItem.holdingPriority = NSLayoutConstraint.Priority(260)
        // The Filter command shows a collapsed sidebar before its field takes
        // the keys.
        hierarchyController.hierarchyView.filterFieldWillActivate = { [weak sidebarItem] in
            if let sidebarItem, sidebarItem.isCollapsed {
                sidebarItem.isCollapsed = false
            }
        }
        if #available(macOS 26, *) {
            let hierarchyView = hierarchyController.hierarchyView
            hierarchyView.usesExternalFilterField = true
            hierarchyView.drawsOwnBackground = false
            sidebarItem.addBottomAlignedAccessoryViewController(HierarchyFilterAccessoryViewController(hierarchyView: hierarchyView))
        }
        addSplitViewItem(sidebarItem)

        let contentItem = NSSplitViewItem(viewController: contentController)
        contentItem.minimumThickness = 400
        contentItem.holdingPriority = NSLayoutConstraint.Priority(250)
        if #available(macOS 26, *) {
            contentItem.automaticallyAdjustsSafeAreaInsets = true
        }
        addSplitViewItem(contentItem)

        resizeObserver = NotificationCenter.default.addObserver(
            forName: NSSplitView.didResizeSubviewsNotification,
            object: splitView,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.splitViewDidChangeLayout()
            }
        }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        guard !hasAppliedInitialWidth else { return }
        DispatchQueue.main.async { [self] in
            let storedWidth = UserDefaults.standard.double(forKey: Self.sidebarWidthDefaultsKey)
            let width = storedWidth > 0 ? storedWidth : min(max(350, view.bounds.width * 0.3), 700)
            splitView.setPosition(width, ofDividerAt: 0)
            hasAppliedInitialWidth = true
            sidebarWidthDidChange?()
        }
    }

    private func splitViewDidChangeLayout() {
        if hasAppliedInitialWidth, let sidebarItem = splitViewItems.first, !sidebarItem.isCollapsed {
            UserDefaults.standard.set(Double(sidebarItem.viewController.view.frame.width), forKey: Self.sidebarWidthDefaultsKey)
        }
        sidebarWidthDidChange?()
    }
}

/// A view controller for a view that already exists.
private final class ContainedViewController: NSViewController {
    private let containedView: NSView

    init(containedView: NSView) {
        self.containedView = containedView
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        view = containedView
    }
}

/// The hierarchy's filter field in the sidebar's bottom bar, where the
/// rows scroll under it.
@available(macOS 26, *)
private final class HierarchyFilterAccessoryViewController: NSSplitViewItemAccessoryViewController, NSSearchFieldDelegate {
    private weak var hierarchyView: HierarchyView?
    private let searchField = NSSearchField()

    init(hierarchyView: HierarchyView) {
        self.hierarchyView = hierarchyView
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        searchField.placeholderString = NSLocalizedString("Filter", comment: "")
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        let containerView = NSView()
        containerView.addSubview(searchField)
        NSLayoutConstraint.activate([
            searchField.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            searchField.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            searchField.topAnchor.constraint(equalTo: containerView.topAnchor),
            searchField.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
        ])
        view = containerView
        hierarchyView?.externalFilterFieldActivation = { [weak self] in
            guard let self else { return }
            view.window?.makeFirstResponder(searchField)
        }
        hierarchyView?.externalFilterFieldAvailabilityDidChange = { [weak self] isAvailable in
            guard let self else { return }
            if !isAvailable {
                view.window?.resignFirstResponder(ifWithin: searchField)
                searchField.stringValue = ""
            }
            searchField.isEnabled = isAvailable
        }
    }

    func controlTextDidChange(_: Notification) {
        hierarchyView?.setFilterText(searchField.stringValue)
    }

    func searchFieldDidEndSearching(_: NSSearchField) {
        hierarchyView?.setFilterText("")
    }
}
