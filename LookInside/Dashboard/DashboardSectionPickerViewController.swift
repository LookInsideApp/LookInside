//
//  DashboardSectionPickerViewController.swift
//  LookInside
//
//  What a card's More Sections button opens: every section of the card's
//  group, each with a line of its current values and a switch that shows it
//  on the card or hides it. A long list scrolls.
//

import AppKit

/// Reads and changes which sections the cards show; the app's own reads
/// and writes the shared preferences.
struct DashboardSectionVisibility {
    var isShowing: @MainActor (AttributesSection.Identifier) -> Bool
    var setShowing: @MainActor (AttributesSection.Identifier, Bool) -> Void

    @MainActor static var preferences: DashboardSectionVisibility {
        DashboardSectionVisibility(
            isShowing: { PreferenceManager.shared.isSectionShowing($0) },
            setShowing: { identifier, isShowing in
                if isShowing {
                    PreferenceManager.shared.showSection(identifier)
                } else {
                    PreferenceManager.shared.hideSection(identifier)
                }
            }
        )
    }
}

@MainActor
final class DashboardSectionPickerViewController: NSViewController {
    private static let width: CGFloat = 300
    private static let maximumHeight: CGFloat = 440
    private static let horizontalPadding: CGFloat = 14

    /// The group's sections in the order the card shows them.
    let sections: [AttributesSection]
    private let visibility: DashboardSectionVisibility
    private var switchesBySection: [AttributesSection.Identifier: NSSwitch] = [:]
    private var sectionShowingObserver: NSObjectProtocol?

    init(group: AttributesGroup, visibility: DashboardSectionVisibility? = nil) {
        let order = group.identifier.flatMap(DashboardBlueprint.sectionIdentifiers(in:)) ?? []
        let available = (group.attrSections ?? []).filter { !$0.isUserCustom() }
        sections = order.compactMap { identifier in available.first { $0.identifier == identifier } }
        self.visibility = visibility ?? .preferences
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        if let sectionShowingObserver {
            NotificationCenter.default.removeObserver(sectionShowingObserver)
        }
    }

    override func loadView() {
        let stackView = NSStackView()
        stackView.orientation = .vertical
        // Rows span the width; separators keep the padding on both sides.
        stackView.alignment = .centerX
        stackView.spacing = 0
        stackView.edgeInsets = NSEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        for (index, section) in sections.enumerated() {
            if index > 0 {
                let separator = NSBox()
                separator.boxType = .separator
                stackView.addArrangedSubview(separator)
                separator.widthAnchor.constraint(equalTo: stackView.widthAnchor, constant: -Self.horizontalPadding * 2).isActive = true
                stackView.setCustomSpacing(0, after: separator)
            }
            let row = makeRow(for: section)
            stackView.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        }

        let documentView = FlippedDocumentView()
        documentView.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            stackView.topAnchor.constraint(equalTo: documentView.topAnchor),
            stackView.bottomAnchor.constraint(equalTo: documentView.bottomAnchor),
            documentView.widthAnchor.constraint(equalToConstant: Self.width),
        ])

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = documentView
        documentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor).isActive = true
        documentView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor).isActive = true

        let fittingHeight = stackView.fittingSize.height
        scrollView.frame = NSRect(x: 0, y: 0, width: Self.width, height: min(fittingHeight, Self.maximumHeight))
        view = scrollView
        preferredContentSize = scrollView.frame.size

        sectionShowingObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name(NotificationName_DidChangeSectionShowing),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshSwitches()
            }
        }
        refreshSwitches()
    }

    /// The switch of `section`; for tests and the row's own action.
    func sectionSwitch(for section: AttributesSection.Identifier) -> NSSwitch? {
        switchesBySection[section]
    }

    private func makeRow(for section: AttributesSection) -> NSView {
        let titleLabel = NSTextField(labelWithString: Self.title(of: section))
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail

        let summaryLabel = NSTextField(labelWithString: Self.summary(of: section))
        summaryLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        summaryLabel.textColor = .secondaryLabelColor
        summaryLabel.lineBreakMode = .byTruncatingTail
        summaryLabel.isHidden = summaryLabel.stringValue.isEmpty

        let textStack = NSStackView(views: [titleLabel, summaryLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        summaryLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let toggle = NSSwitch()
        toggle.controlSize = .small
        toggle.target = self
        toggle.action = #selector(handleToggle(_:))
        toggle.identifier = section.identifier.map { NSUserInterfaceItemIdentifier($0.rawValue) }
        toggle.setAccessibilityLabel(titleLabel.stringValue)
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
        if let identifier = section.identifier {
            switchesBySection[identifier] = toggle
        }

        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        row.addView(textStack, in: .leading)
        row.addView(toggle, in: .trailing)
        row.edgeInsets = NSEdgeInsets(top: 7, left: Self.horizontalPadding, bottom: 7, right: Self.horizontalPadding)
        return row
    }

    private func refreshSwitches() {
        for (identifier, toggle) in switchesBySection {
            toggle.state = visibility.isShowing(identifier) ? .on : .off
        }
    }

    @objc private func handleToggle(_ sender: NSSwitch) {
        guard let rawValue = sender.identifier?.rawValue else { return }
        let identifier = AttributesSection.Identifier(rawValue: rawValue)
        visibility.setShowing(identifier, sender.state == .on)
        refreshSwitches()
    }

    /// The section's title, or its first attribute's for a section of one.
    static func title(of section: AttributesSection) -> String {
        if let title = section.identifier.flatMap(DashboardBlueprint.title(of:)), !title.isEmpty {
            return title
        }
        if let attributeTitle = section.attributes?.first?.identifier.flatMap(DashboardBlueprint.fullTitle(of:)), !attributeTitle.isEmpty {
            return attributeTitle
        }
        return section.identifier?.rawValue ?? ""
    }

    /// The section's current values on one line.
    static func summary(of section: AttributesSection) -> String {
        (section.attributes ?? []).compactMap { attribute -> String? in
            switch attribute.attrType {
            case .none, .void, .customObject:
                // Nothing a line of text can show.
                return nil
            default:
                let text = DashboardSearchPropertyView.stringValue(of: attribute)
                return text.isEmpty ? nil : text
            }
        }
        .joined(separator: " · ")
    }
}

/// A document view laid out from the top, as a list reads.
private final class FlippedDocumentView: NSView {
    override var isFlipped: Bool {
        true
    }
}
