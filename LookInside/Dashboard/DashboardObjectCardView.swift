//
//  DashboardObjectCardView.swift
//  LookInside
//
//  The first card of the floating inspector: who the selected object is
//  (its image, class, kind and address), a few numbers about it and quick
//  actions. Its class chains and the references to it have cards of their
//  own, where long names have room to wrap.
//

import AppKit

@MainActor
final class DashboardObjectCardView: BaseView {
    private static let padding: CGFloat = 14
    private static let thumbnailSize: CGFloat = 60
    private static let chipSpacing: CGFloat = 4
    private static let tileSpacing: CGFloat = 6
    private static let minimumTileWidth: CGFloat = 88
    private static let actionHeight: CGFloat = 24
    private static let titleFont = NSFont.systemFont(ofSize: 18, weight: .bold)
    /// For a class name too long for one line at the title size, so it
    /// breaks less often and never in the middle of a short name.
    private static let compactTitleFont = NSFont.systemFont(ofSize: 15, weight: .bold)

    private let backgroundView = FloatingGlassBackgroundView(cornerRadius: 22)
    private let thumbnailView = NSImageView()
    private let titleLabel = TextLabel()
    private let addressLabel = NSTextField(labelWithString: "")
    private let copyAddressButton = NSButton()
    private var chipViews: [FloatingChipView] = []
    private let tileViews: [FloatingFactTileView] = (0 ..< 6).map { _ in FloatingFactTileView() }
    private var actionButtons: [NSButton] = []
    private let focusButton = NSButton()
    private let consoleButton = NSButton()
    private let copyButton = NSButton()
    private let previewButton = NSButton()

    weak var dashboardViewController: DashboardViewController?
    private weak var displayItem: DisplayItem?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        layer?.masksToBounds = false
        addSubview(backgroundView)

        thumbnailView.imageScaling = .scaleProportionallyUpOrDown
        thumbnailView.wantsLayer = true
        thumbnailView.layer?.cornerRadius = 10
        thumbnailView.layer?.cornerCurve = .continuous
        thumbnailView.layer?.masksToBounds = true
        thumbnailView.layer?.borderWidth = 1.5
        addSubview(thumbnailView)

        titleLabel.configureForWrapping()
        titleLabel.font = Self.titleFont
        titleLabel.textColor = .labelColor
        titleLabel.isSelectable = true
        addSubview(titleLabel)

        addressLabel.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
        addressLabel.textColor = .tertiaryLabelColor
        addressLabel.isSelectable = true
        addressLabel.lineBreakMode = .byTruncatingMiddle
        addSubview(addressLabel)

        copyAddressButton.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: NSLocalizedString("Copy Address", comment: "Floating inspector: copies the selected object's memory address"))
        copyAddressButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .medium)
        copyAddressButton.isBordered = false
        copyAddressButton.contentTintColor = .tertiaryLabelColor
        copyAddressButton.toolTip = NSLocalizedString("Copy Address", comment: "Floating inspector: copies the selected object's memory address")
        copyAddressButton.target = self
        copyAddressButton.action = #selector(handleCopyAddress)
        addSubview(copyAddressButton)

        tileViews.forEach(addSubview)

        let actions: [(NSButton, String, String, Selector)] = [
            (focusButton, "scope", NSLocalizedString("Focus", comment: "Floating inspector action: focus the hierarchy on the selected object"), #selector(handleFocus)),
            (consoleButton, "apple.terminal", NSLocalizedString("Console", comment: "Floating inspector action: print the selected object in the console"), #selector(handleConsole)),
            (copyButton, "doc.on.doc", NSLocalizedString("Copy", comment: "Floating inspector action: copy the selected object's description"), #selector(handleCopy)),
            (previewButton, "eye", NSLocalizedString("Preview", comment: "Floating inspector action: show or hide the selected object in the preview"), #selector(handleTogglePreview)),
        ]
        for (button, symbolName, title, action) in actions {
            button.title = title
            button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)
            button.imagePosition = .imageLeading
            if #available(macOS 26, *) {
                button.bezelStyle = .glass
            } else {
                button.bezelStyle = .accessoryBarAction
            }
            button.controlSize = .small
            button.font = .systemFont(ofSize: 11, weight: .medium)
            button.target = self
            button.action = action
            addSubview(button)
            actionButtons.append(button)
        }
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func updateColors() {
        super.updateColors()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            thumbnailView.layer?.borderColor = NSColor.controlAccentColor.cgColor
            thumbnailView.layer?.backgroundColor = FloatingInspectorStyle.tileFillColor.cgColor
        }
    }

    // MARK: - Rendering

    func render(item: DisplayItem?) {
        displayItem = item
        guard let item else {
            isHidden = true
            return
        }
        isHidden = false

        thumbnailView.image = item.appropriateScreenshot()
            ?? NSImage(systemSymbolName: "square.dashed", accessibilityDescription: nil)
        titleLabel.stringValue = item.title()

        let object = item.displayingObject()
        addressLabel.stringValue = object?.memoryAddress ?? ""
        copyAddressButton.isHidden = (object?.memoryAddress ?? "").isEmpty

        chipViews.forEach { $0.removeFromSuperview() }
        var chips: [FloatingChipView] = []
        if let moduleName = Self.moduleName(of: object) {
            chips.append(FloatingChipView(title: moduleName, tintColor: .systemTeal))
        }
        chips.append(FloatingChipView(title: Self.kindTitle(of: item)))
        if item.isHidden {
            chips.append(FloatingChipView(title: NSLocalizedString("Hidden", comment: "Floating inspector tag: the selected object is hidden"), tintColor: .systemOrange))
        }
        if item.noPreview {
            chips.append(FloatingChipView(title: NSLocalizedString("Not in Preview", comment: "Floating inspector tag: the selected object is hidden from the preview"), tintColor: .systemGray))
        }
        chips.forEach(addSubview)
        chipViews = chips

        let frame = item.frame
        let facts: [(String, String)] = [
            (NSLocalizedString("Size", comment: "Floating inspector fact"), "\(Self.format(frame.width)) × \(Self.format(frame.height))"),
            (NSLocalizedString("Origin", comment: "Floating inspector fact"), "\(Self.format(frame.minX)), \(Self.format(frame.minY))"),
            (NSLocalizedString("Children", comment: "Floating inspector fact: number of direct children"), "\(item.subitems?.count ?? 0)"),
            (NSLocalizedString("Depth", comment: "Floating inspector fact: how deep the node is in the tree"), "\(item.indentLevel())"),
            (NSLocalizedString("Opacity", comment: "Floating inspector fact"), Self.formatPercent(item.alpha)),
            (NSLocalizedString("Hidden", comment: "Floating inspector fact"), item.isHidden ? NSLocalizedString("Yes", comment: "") : NSLocalizedString("No", comment: "")),
        ]
        for (tileView, fact) in zip(tileViews, facts) {
            tileView.render(caption: fact.0, value: fact.1)
        }

        // A file has no app to print in; taking a node out of the preview
        // works for both, as the hierarchy's context menu does.
        consoleButton.isEnabled = dashboardViewController?.isStaticMode ?? false
        previewButton.image = NSImage(systemSymbolName: item.noPreview ? "eye.slash" : "eye", accessibilityDescription: previewButton.title)
        needsLayout = true
    }

    /// Above this a value is written in exponent form, and never converted
    /// to an integer.
    private static let largestPlainValue: Double = 1e15

    /// A file can carry geometry the Server would have filtered out:
    /// infinite, not a number, or too large for an integer.
    private static func format(_ value: CGFloat) -> String {
        guard value.isFinite else { return "—" }
        if abs(value) >= largestPlainValue {
            return String(format: "%.3g", Double(value))
        }
        return value.rounded() == value ? String(Int(value)) : String(format: "%.1f", Double(value))
    }

    private static func formatPercent(_ alpha: Float) -> String {
        let percent = Double(alpha) * 100
        guard percent.isFinite, abs(percent) < largestPlainValue else { return "—" }
        return "\(Int(percent.rounded()))%"
    }

    /// The module of a Swift class (the part before the first dot of the
    /// demangled name); nil for an Objective-C class.
    private static func moduleName(of object: InspectedObject?) -> String? {
        guard let rawName = object?.classChainList?.first else { return nil }
        let demangledName = SwiftDemangler.completedParse(input: rawName)
        guard let dotIndex = demangledName.firstIndex(of: "."),
              !demangledName[..<dotIndex].contains("<")
        else {
            return nil
        }
        let moduleName = String(demangledName[..<dotIndex])
        return moduleName.isEmpty ? nil : moduleName
    }

    private static func kindTitle(of item: DisplayItem) -> String {
        switch item.resolvedNodeKind() {
        case .layer, .viewOuterLayer:
            NSLocalizedString("Layer", comment: "Floating inspector tag: node kind")
        case .backingLayer:
            NSLocalizedString("Backing Layer", comment: "Floating inspector tag: node kind")
        case .view:
            NSLocalizedString("View (node kind)", value: "View", comment: "Floating inspector tag: the node is a view (a UI element, not the View menu)")
        case .window:
            NSLocalizedString("Window", comment: "Floating inspector tag: node kind")
        case .windowScene:
            NSLocalizedString("Window Scene", comment: "Floating inspector tag: node kind")
        case .layoutGuide:
            NSLocalizedString("Layout Guide", comment: "Floating inspector tag: node kind")
        case .cell:
            NSLocalizedString("Cell", comment: "Floating inspector tag: node kind")
        case .custom:
            NSLocalizedString("Custom", comment: "Floating inspector tag: node kind")
        case .unspecified:
            item.viewObject != nil
                ? NSLocalizedString("View (node kind)", value: "View", comment: "Floating inspector tag: the node is a view (a UI element, not the View menu)")
                : NSLocalizedString("Layer", comment: "Floating inspector tag: node kind")
        @unknown default:
            NSLocalizedString("Object", comment: "Floating inspector tag: node kind")
        }
    }

    // MARK: - Layout

    override func layout() {
        super.layout()
        backgroundView.frame = bounds
        _ = layoutContents(width: bounds.width, applyingFrames: true)
    }

    override func sizeThatFits(_ limitedSize: NSSize) -> NSSize {
        NSSize(width: limitedSize.width, height: layoutContents(width: limitedSize.width, applyingFrames: false))
    }

    /// Places the contents for `width` and returns the height they need.
    private func layoutContents(width: CGFloat, applyingFrames: Bool) -> CGFloat {
        let padding = Self.padding
        let contentWidth = max(width - padding * 2, 1)
        func place(_ view: NSView, _ frame: NSRect) {
            if applyingFrames {
                view.frame = frame
            }
        }

        place(thumbnailView, NSRect(x: padding, y: padding, width: Self.thumbnailSize, height: Self.thumbnailSize))
        let textX = padding + Self.thumbnailSize + 12
        let textWidth = max(width - textX - padding, 40)
        var textY = padding
        let titleFont = Self.fittingTitleFont(for: titleLabel.stringValue, availableWidth: textWidth)
        if titleLabel.font != titleFont {
            titleLabel.font = titleFont
        }
        let titleHeight = titleLabel.sizeThatFits(NSSize(width: textWidth, height: .greatestFiniteMagnitude)).height
        place(titleLabel, NSRect(x: textX, y: textY, width: textWidth, height: titleHeight))
        textY += titleHeight + 5

        if !chipViews.isEmpty {
            var chipX = textX
            var chipY = textY
            for chipView in chipViews {
                let chipWidth = min(chipView.fittingWidth, textWidth)
                if chipX > textX, chipX + chipWidth > textX + textWidth {
                    chipX = textX
                    chipY += FloatingChipView.height + Self.chipSpacing
                }
                place(chipView, NSRect(x: chipX, y: chipY, width: chipWidth, height: FloatingChipView.height))
                chipX += chipWidth + Self.chipSpacing
            }
            textY = chipY + FloatingChipView.height + 6
        }

        if !addressLabel.stringValue.isEmpty {
            let addressHeight = addressLabel.intrinsicContentSize.height
            let addressWidth = min(ceil(addressLabel.attributedStringValue.size().width) + 4, textWidth - 20)
            place(addressLabel, NSRect(x: textX, y: textY, width: addressWidth, height: addressHeight))
            place(copyAddressButton, NSRect(x: textX + addressWidth + 2, y: textY - 1, width: 16, height: addressHeight + 2))
            textY += addressHeight
        }

        var y = max(padding + Self.thumbnailSize, textY) + 14

        let spacing = Self.tileSpacing
        let columnCount = max(1, Int((contentWidth + spacing) / (Self.minimumTileWidth + spacing)))
        let tileWidth = (contentWidth - spacing * CGFloat(columnCount - 1)) / CGFloat(columnCount)
        for (index, tileView) in tileViews.enumerated() {
            let column = index % columnCount
            let row = index / columnCount
            place(tileView, NSRect(
                x: padding + CGFloat(column) * (tileWidth + spacing),
                y: y + CGFloat(row) * (FloatingFactTileView.height + spacing),
                width: tileWidth,
                height: FloatingFactTileView.height
            ))
        }
        let rowCount = (tileViews.count + columnCount - 1) / columnCount
        y += CGFloat(rowCount) * FloatingFactTileView.height + CGFloat(max(rowCount - 1, 0)) * spacing + 12

        let buttonWidth = (contentWidth - spacing * CGFloat(actionButtons.count - 1)) / CGFloat(actionButtons.count)
        for (index, button) in actionButtons.enumerated() {
            place(button, NSRect(x: padding + CGFloat(index) * (buttonWidth + spacing), y: y, width: buttonWidth, height: Self.actionHeight))
        }
        y += Self.actionHeight + padding
        return y
    }

    /// The title size when the name fits one line at it, the compact size
    /// otherwise.
    static func fittingTitleFont(for title: String, availableWidth: CGFloat) -> NSFont {
        let singleLineWidth = NSAttributedString(string: title, attributes: [.font: titleFont]).size().width
        return singleLineWidth <= availableWidth - 4 ? titleFont : compactTitleFont
    }

    // MARK: - Actions

    @objc private func handleCopyAddress() {
        guard let address = displayItem?.displayingObject()?.memoryAddress, !address.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(address, forType: .string)
    }

    @objc private func handleFocus() {
        guard let displayItem else { return }
        dashboardViewController?.currentDataSource()?.focus(displayItem)
    }

    @objc private func handleConsole() {
        guard let displayItem else { return }
        NotificationCenter.default.post(name: NSNotification.Name(appShowConsoleNotificationName), object: displayItem)
    }

    @objc private func handleCopy() {
        guard let displayItem else { return }
        let address = displayItem.displayingObject()?.memoryAddress ?? ""
        let text = address.isEmpty ? displayItem.title() : "<\(displayItem.title()): \(address)>"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc private func handleTogglePreview() {
        guard let displayItem, let dataSource = dashboardViewController?.currentDataSource() else { return }
        if displayItem.noPreview {
            displayItem.enumerateSelfAndAncestors { item, _ in
                if item.noPreview {
                    item.noPreview = false
                }
            }
        } else {
            displayItem.noPreview = true
        }
        dataSource.itemDidChangeNoPreview.send()
        render(item: displayItem)
    }
}
