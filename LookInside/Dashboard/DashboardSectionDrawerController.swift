//
//  DashboardSectionDrawerController.swift
//  LookInside
//
//  What a card's More Sections button opens: a drawer sliding out of the
//  window's trailing edge, beside the cards, that lists the sections the
//  card hides with their current values, each with a button that adds it
//  back to the card. A long list scrolls.
//

import AppKit

@MainActor
protocol DashboardSectionDrawerControllerDelegate: AnyObject {
    func dashboardSectionDrawerControllerDidClose(_ controller: DashboardSectionDrawerController)
}

@MainActor
final class DashboardSectionDrawerController {
    static let contentWidth: CGFloat = 300
    private static let padding: CGFloat = 14

    private let group: AttributesGroup.Identifier?
    private weak var dashboardController: DashboardViewController?
    private let drawer: SideDrawer
    private let scrollView = NSScrollView()
    private let documentView = BaseView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let emptyLabel = NSTextField(labelWithString: NSLocalizedString("Every section is on the card.", comment: "Floating inspector: the section drawer of a card that hides none"))
    /// Keyed by section identifier.
    private var sectionViews: [AttributesSection.Identifier: DashboardSectionView] = [:]

    weak var delegate: DashboardSectionDrawerControllerDelegate?

    init(dashboardController: DashboardViewController?, group: AttributesGroup.Identifier?, title: String) {
        self.group = group
        self.dashboardController = dashboardController

        // Slides out beside the window, leaving the cards uncovered; the
        // sections inside hold editable fields.
        drawer = SideDrawer(contentWidth: Self.contentWidth)

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        documentView.addSubview(titleLabel)

        emptyLabel.font = .systemFont(ofSize: 12)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.isHidden = true
        documentView.addSubview(emptyLabel)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = documentView

        drawer.contentView = scrollView
        drawer.onClose = { [weak self] in
            guard let self else { return }
            self.delegate?.dashboardSectionDrawerControllerDidClose(self)
        }
    }

    var isOpen: Bool {
        drawer.isOpen
    }

    /// The height the listed sections need; for tests.
    var documentHeight: CGFloat {
        documentView.frame.height
    }

    /// The section views listed now, top to bottom; for tests.
    var listedSectionViews: [DashboardSectionView] {
        documentView.subviews.compactMap { $0 as? DashboardSectionView }
            .filter { !$0.isHidden }
            .sorted { $0.frame.minY < $1.frame.minY }
    }

    /// Whether the drawer says the card hides no section; for tests.
    var showsEmptyState: Bool {
        !emptyLabel.isHidden
    }

    func open(beside window: NSWindow) {
        drawer.open(beside: window)
    }

    func close() {
        drawer.close()
    }

    /// Lists `sections`, the ones the card hides, in the card's order.
    func render(hiddenSections sections: [AttributesSection]) {
        var needlessViews = Array(sectionViews.values)
        for section in sections {
            let identifier = section.identifier ?? ""
            let view: DashboardSectionView
            if let existing = sectionViews[identifier] {
                view = existing
                needlessViews.removeAll { $0 === existing }
                view.isHidden = false
            } else {
                view = DashboardSectionView()
                sectionViews[identifier] = view
                documentView.addSubview(view)
            }
            view.dashboardViewController = dashboardController
            view.manageState = .canAdd
            view.attrSection = section
        }
        needlessViews.forEach { $0.isHidden = true }

        let padding = Self.padding
        let width = Self.contentWidth - padding * 2
        titleLabel.frame = NSRect(x: padding, y: padding, width: width, height: titleLabel.intrinsicContentSize.height)
        var y = titleLabel.frame.maxY + 10
        var isFirst = true
        let order = group.flatMap(DashboardBlueprint.sectionIdentifiers(in:)) ?? []
        for sectionIdentifier in order {
            guard let view = sectionViews[sectionIdentifier], !view.isHidden else { continue }
            view.showTopSeparator = !isFirst
            isFirst = false
            view.dashboardLayout.x(padding).width(width).heightToFit().y(y)
            y = view.frame.maxY + DashboardMetrics.sectionMarginTop
        }
        emptyLabel.isHidden = !isFirst
        if !emptyLabel.isHidden {
            emptyLabel.frame = NSRect(x: padding, y: y, width: width, height: emptyLabel.intrinsicContentSize.height)
            y = emptyLabel.frame.maxY
        }
        documentView.frame = NSRect(x: 0, y: 0, width: Self.contentWidth, height: y + padding)
    }
}
