//
//  FloatingInspectorPanel.swift
//  LookInside
//
//  The inspector floats over the preview as a column of glass cards: inset
//  from the window's edges, as wide as the user drags it, shown or hidden
//  from the toolbar. The inspector windows place it with
//  FloatingInspectorPanelLayout; the dashboard draws the cards.
//

import AppKit

/// The floating inspector's width and visibility, shared by every inspector
/// window and kept across launches.
@MainActor
final class FloatingInspectorPanelLayout {
    static let shared = FloatingInspectorPanelLayout()

    /// The gap between the panel and the window's edges.
    static let margin: CGFloat = 10
    static let minimumWidth: CGFloat = 260
    static let maximumWidth: CGFloat = 640
    static let defaultWidth: CGFloat = 340
    /// The room the preview keeps when the panel is dragged wider.
    static let minimumPreviewWidth: CGFloat = 320

    static let didChangeNotification = Notification.Name("FloatingInspectorPanelLayoutDidChange")

    private static let widthDefaultsKey = "FloatingInspectorPanelWidth"
    private static let isVisibleDefaultsKey = "FloatingInspectorPanelVisible"

    /// The width of the cards, without the margins.
    private(set) var width: CGFloat
    private(set) var isVisible: Bool
    private let defaults: UserDefaults

    /// Reads the remembered width and visibility from `defaults`; every
    /// window shares the instance on `.standard`.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedWidth = defaults.double(forKey: Self.widthDefaultsKey)
        width = storedWidth > 0 ? min(max(storedWidth, Self.minimumWidth), Self.maximumWidth) : Self.defaultWidth
        isVisible = defaults.object(forKey: Self.isVisibleDefaultsKey) as? Bool ?? true
    }

    /// The widest the cards can be in a container `containerWidth` wide whose
    /// leading `leadingCover` the sidebar covers: the preview keeps at least
    /// `minimumPreviewWidth`, the cards never go below `minimumWidth`.
    private static func widthLimit(containerWidth: CGFloat, leadingCover: CGFloat) -> CGFloat {
        let roomForPanel = containerWidth - leadingCover - minimumPreviewWidth - margin * 2
        return max(min(maximumWidth, roomForPanel), minimumWidth)
    }

    /// The width the cards are shown at: the remembered width, narrower
    /// while the window or the room the sidebar leaves is too small for it.
    func displayedWidth(containerWidth: CGFloat, leadingCover: CGFloat) -> CGFloat {
        min(width, Self.widthLimit(containerWidth: containerWidth, leadingCover: leadingCover))
    }

    /// How much of the preview's trailing side the panel covers, margins
    /// included; zero while it is hidden.
    func trailingObstructionWidth(containerWidth: CGFloat, leadingCover: CGFloat) -> CGFloat {
        isVisible ? displayedWidth(containerWidth: containerWidth, leadingCover: leadingCover) + Self.margin * 2 : 0
    }

    /// Changes the width by `widthChange`, keeping the preview at least
    /// `minimumPreviewWidth` wide beside the sidebar.
    func resize(by widthChange: CGFloat, containerWidth: CGFloat, leadingCover: CGFloat) {
        let maximumWidth = Self.widthLimit(containerWidth: containerWidth, leadingCover: leadingCover)
        let shownWidth = displayedWidth(containerWidth: containerWidth, leadingCover: leadingCover)
        let newWidth = min(max(shownWidth + widthChange, Self.minimumWidth), maximumWidth)
        // A drag that changes nothing on screen keeps the remembered width,
        // which may be wider than the room allows for now.
        guard abs(newWidth - shownWidth) >= 0.5 else { return }
        width = newWidth
        defaults.set(Double(width), forKey: Self.widthDefaultsKey)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    func toggleVisibility() {
        isVisible.toggle()
        defaults.set(isVisible, forKey: Self.isVisibleDefaultsKey)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    /// The frame of the dashboard in a flipped container: from `topInset`
    /// plus the margin down to the container's bottom edge, so cards scroll
    /// off the window's bottom, and wide enough to keep the right margin
    /// for the scroller. A hidden panel sits just past the trailing edge.
    func panelFrame(inBounds bounds: CGRect, topInset: CGFloat, leadingCover: CGFloat) -> CGRect {
        let shownWidth = displayedWidth(containerWidth: bounds.width, leadingCover: leadingCover)
        let originX = isVisible ? bounds.maxX - Self.margin - shownWidth : bounds.maxX + Self.margin
        let originY = topInset + Self.margin
        return CGRect(x: originX, y: originY, width: shownWidth + Self.margin, height: max(bounds.height - originY, 0))
    }

    /// The drag strip on the panel's leading edge.
    func resizeHandleFrame(forPanelFrame panelFrame: CGRect) -> CGRect {
        CGRect(x: panelFrame.minX - 5, y: panelFrame.minY + 24, width: 10, height: max(panelFrame.height - 80, 0))
    }
}

/// A thin strip on the panel's leading edge; dragging it changes the
/// panel's width.
final class FloatingInspectorResizeHandleView: NSView {
    /// Called with the change in width: positive when the panel grows.
    var onDrag: ((CGFloat) -> Void)?
    private var lastLocationX: CGFloat = 0

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func mouseDown(with event: NSEvent) {
        lastLocationX = event.locationInWindow.x
    }

    override func mouseDragged(with event: NSEvent) {
        let locationX = event.locationInWindow.x
        onDrag?(lastLocationX - locationX)
        lastLocationX = locationX
    }
}

/// A rounded Liquid Glass background (a blur material before macOS 26) that
/// a card or the search bar draws its content over. It never takes clicks.
final class FloatingGlassBackgroundView: NSView {
    init(cornerRadius: CGFloat) {
        super.init(frame: .zero)
        let backgroundView: NSView
        if #available(macOS 26, *) {
            let glassView = NSGlassEffectView()
            glassView.cornerRadius = cornerRadius
            backgroundView = glassView
        } else {
            let effectView = NSVisualEffectView()
            effectView.material = .popover
            effectView.blendingMode = .withinWindow
            effectView.state = .active
            effectView.wantsLayer = true
            effectView.layer?.cornerRadius = cornerRadius
            effectView.layer?.cornerCurve = .continuous
            effectView.layer?.masksToBounds = true
            backgroundView = effectView
        }
        backgroundView.frame = bounds
        backgroundView.autoresizingMask = [.width, .height]
        addSubview(backgroundView)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }
}

/// Colours shared by the floating inspector's cards.
enum FloatingInspectorStyle {
    static let tileFillColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.055)
            : NSColor(white: 0, alpha: 0.035)
    }

    static let tileBorderColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.07)
            : NSColor(white: 0, alpha: 0.05)
    }

    static let chipFillColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.09)
            : NSColor(white: 0, alpha: 0.06)
    }
}

/// A rounded, filled background that follows the appearance.
final class FloatingRoundedFillView: NSView {
    private let fillColor: NSColor
    private let borderColor: NSColor
    private let cornerRadius: CGFloat

    init(fillColor: NSColor, borderColor: NSColor, cornerRadius: CGFloat) {
        self.fillColor = fillColor
        self.borderColor = borderColor
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        guard let layer else { return }
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        layer.borderWidth = 1 / (window?.backingScaleFactor ?? 2)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer.backgroundColor = fillColor.cgColor
            layer.borderColor = borderColor.cgColor
        }
    }

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }
}

/// A small rounded label.
final class FloatingChipView: NSView {
    private static let horizontalPadding: CGFloat = 8
    static let height: CGFloat = 18

    private let backgroundView: FloatingRoundedFillView
    private let titleLabel = NSTextField(labelWithString: "")

    init(title: String, tintColor: NSColor? = nil) {
        backgroundView = FloatingRoundedFillView(
            fillColor: tintColor?.withAlphaComponent(0.18) ?? FloatingInspectorStyle.chipFillColor,
            borderColor: .clear,
            cornerRadius: Self.height / 2
        )
        super.init(frame: .zero)
        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        titleLabel.textColor = tintColor ?? .secondaryLabelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(backgroundView)
        addSubview(titleLabel)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool {
        true
    }

    /// A truncating label does not report its text's width, so the text
    /// itself is measured.
    var fittingWidth: CGFloat {
        ceil(titleLabel.attributedStringValue.size().width) + 4 + Self.horizontalPadding * 2
    }

    override func layout() {
        super.layout()
        backgroundView.frame = bounds
        let titleHeight = titleLabel.intrinsicContentSize.height
        titleLabel.frame = NSRect(
            x: Self.horizontalPadding,
            y: (bounds.height - titleHeight) / 2,
            width: max(bounds.width - Self.horizontalPadding * 2, 0),
            height: titleHeight
        )
    }
}

/// One number or name with a caption above it, on a rounded fill.
final class FloatingFactTileView: NSView {
    static let height: CGFloat = 46

    private let backgroundView = FloatingRoundedFillView(
        fillColor: FloatingInspectorStyle.tileFillColor,
        borderColor: FloatingInspectorStyle.tileBorderColor,
        cornerRadius: 10
    )
    private let captionLabel = NSTextField(labelWithString: "")
    private let valueLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        captionLabel.font = .systemFont(ofSize: 10, weight: .medium)
        captionLabel.textColor = .secondaryLabelColor
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        valueLabel.lineBreakMode = .byTruncatingTail
        valueLabel.isSelectable = true
        addSubview(backgroundView)
        addSubview(captionLabel)
        addSubview(valueLabel)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool {
        true
    }

    func render(caption: String, value: String) {
        captionLabel.stringValue = caption
        valueLabel.stringValue = value
        valueLabel.toolTip = value
        needsLayout = true
    }

    override func layout() {
        super.layout()
        backgroundView.frame = bounds
        let contentWidth = max(bounds.width - 18, 0)
        captionLabel.frame = NSRect(x: 9, y: 7, width: contentWidth, height: captionLabel.intrinsicContentSize.height)
        valueLabel.frame = NSRect(x: 9, y: captionLabel.frame.maxY + 1, width: contentWidth, height: valueLabel.intrinsicContentSize.height)
    }
}

/// Swift and Objective-C class names laid out for reading: breaks only
/// after `.`, `<` and `,`, never inside a name; module prefixes and generic
/// punctuation dimmed so the type names stand out.
enum ClassNameFormatter {
    private static let zeroWidthSpace = "\u{200B}"

    static func attributedString(for className: String, fontSize: CGFloat, isEmphasized: Bool) -> NSAttributedString {
        let typeFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: isEmphasized ? .semibold : .medium)
        let quietFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let typeColor: NSColor = isEmphasized ? .labelColor : .secondaryLabelColor
        let quietColor = NSColor.tertiaryLabelColor
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byWordWrapping
        paragraphStyle.lineSpacing = 1

        let result = NSMutableAttributedString()
        let characters = Array(className)
        var index = 0
        func isIdentifierCharacter(_ character: Character) -> Bool {
            character.isLetter || character.isNumber || character == "_" || character == "$"
        }
        while index < characters.count {
            let character = characters[index]
            if isIdentifierCharacter(character) {
                var endIndex = index
                while endIndex < characters.count, isIdentifierCharacter(characters[endIndex]) {
                    endIndex += 1
                }
                let isQualifier = endIndex < characters.count && characters[endIndex] == "."
                result.append(NSAttributedString(string: String(characters[index ..< endIndex]), attributes: [
                    .font: isQualifier ? quietFont : typeFont,
                    .foregroundColor: isQualifier ? quietColor : typeColor,
                ]))
                index = endIndex
            } else {
                var punctuation = String(character)
                if character == "." || character == "<" || character == "," {
                    punctuation += zeroWidthSpace
                }
                result.append(NSAttributedString(string: punctuation, attributes: [
                    .font: quietFont,
                    .foregroundColor: quietColor,
                ]))
                index += 1
            }
        }
        result.addAttribute(.paragraphStyle, value: paragraphStyle, range: NSRange(location: 0, length: result.length))
        return result
    }
}

extension BaseView {
    /// The look of a value on a card (number and text fields, enum and
    /// colour wells, read-only values): a light translucent fill that sits
    /// well on glass, a hairline border and continuous corners.
    func applyDashboardValueStyle() {
        backgroundColorName = "DashboardCardValueBGColor"
        layer?.cornerRadius = DashboardCardControlCornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1 / (NSScreen.main?.backingScaleFactor ?? 2)
        borderColors = TwoColors(
            colorInLightMode: NSColor(white: 0, alpha: 0.10),
            colorInDarkMode: NSColor(white: 1, alpha: 0.08)
        )
    }
}

extension NSWindow {
    /// Gives up the first responder when it is `view` or inside it (a text
    /// field's field editor is inside the field while editing), so keys stop
    /// going to a view that has just been hidden.
    func resignFirstResponder(ifWithin view: NSView) {
        guard let responderView = firstResponder as? NSView, responderView === view || responderView.isDescendant(of: view) else {
            return
        }
        makeFirstResponder(nil)
    }
}

/// A context menu that copies a name as written: the Class and Relation
/// labels carry zero-width spaces for line breaking, so they are not
/// selectable and copy through this menu instead.
@MainActor
enum DashboardCopyMenu {
    static func menu(copying text: String) -> NSMenu {
        let menu = NSMenu()
        let item = NSMenuItem(
            title: String(format: NSLocalizedString("Copy text \"%@\"", comment: ""), text),
            action: #selector(DashboardCopyMenuTarget.copyRepresentedText(_:)),
            keyEquivalent: ""
        )
        item.target = DashboardCopyMenuTarget.shared
        item.representedObject = text
        menu.addItem(item)
        return menu
    }
}

final class DashboardCopyMenuTarget: NSObject {
    @MainActor static let shared = DashboardCopyMenuTarget()

    @objc func copyRepresentedText(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String, !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

extension TextLabel {
    /// Makes the label wrap onto as many lines as its text needs.
    func configureForWrapping() {
        lineBreakMode = .byWordWrapping
        maximumNumberOfLines = 0
        cell?.wraps = true
        cell?.isScrollable = false
        cell?.truncatesLastVisibleLine = false
        drawsBackground = false
    }
}
