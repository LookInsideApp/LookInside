//
//  DashboardAttributeStringArrayView.swift
//  LookInside
//
//  Created by Li Kai on 2019/6/15.
//  https://lookin.work
//

import AppKit
import LookInsideHostCore

/// The class chains of the object as vertical timelines: one dot per class,
/// the full demangled name wrapped (never cut) with module prefixes and
/// generic punctuation dimmed, and under it the binary the class comes from,
/// whose full path shows on hover. A view's own chain comes first, then the
/// chain of the view controller it is the view of.
final class DashboardAttributeClassView: DashboardAttributeView {
    private struct Row {
        let nameLabel: TextLabel
        let imageLabel: NSTextField
        let dotLayer: CALayer
        let lineLayer: CALayer
        let chainIndex: Int
        let isFirstInChain: Bool
    }

    private static let dotSize: CGFloat = 8
    private static let textX: CGFloat = 20
    private static let rowSpacing: CGFloat = 8
    private static let chainSpacing: CGFloat = 14

    /// The image each class comes from, nested like the attribute's value
    /// (InspectedAttribute.Identifier.Class.Class.imagePaths); nil from a Server that does not
    /// send them. Set before the attribute, which renders.
    var classImagePaths: [[String]]?

    private var rows: [Row] = []
    private var chainTitleLabels: [NSTextField] = []
    private var danceButton: NSButton?

    override func renderWithAttribute() {
        rows.forEach { row in
            row.nameLabel.removeFromSuperview()
            row.imageLabel.removeFromSuperview()
            row.dotLayer.removeFromSuperlayer()
            row.lineLayer.removeFromSuperlayer()
        }
        rows.removeAll()
        chainTitleLabels.forEach { $0.removeFromSuperview() }
        chainTitleLabels.removeAll()
        guard let attribute else { return }

        let chains = classLists(of: attribute)
        for (chainIndex, classNames) in chains.enumerated() {
            if chains.count > 1 {
                let title = chainIndex == 0
                    ? NSLocalizedString("View (class chain)", value: "View", comment: "Floating inspector: title of the view's own class chain (a UI element, not the View menu)")
                    : NSLocalizedString("View Controller", comment: "Floating inspector: the class chain of the view's controller")
                let titleLabel = NSTextField(labelWithString: title)
                titleLabel.font = .systemFont(ofSize: 11, weight: .semibold)
                titleLabel.textColor = .secondaryLabelColor
                addSubview(titleLabel)
                chainTitleLabels.append(titleLabel)
            }
            for (classIndex, className) in classNames.enumerated() {
                let isFirst = classIndex == 0
                let nameLabel = TextLabel()
                nameLabel.configureForWrapping()
                nameLabel.attributedStringValue = ClassNameFormatter.attributedString(for: className, fontSize: 11.5, isEmphasized: isFirst)
                nameLabel.menu = DashboardCopyMenu.menu(copying: className)
                addSubview(nameLabel)

                let path = imagePath(chainIndex: chainIndex, classIndex: classIndex) ?? ""
                let imageLabel = NSTextField(labelWithString: ClientDisplayText.imageShortName(ofImagePath: path) ?? "")
                imageLabel.font = .systemFont(ofSize: 10.5)
                imageLabel.textColor = .tertiaryLabelColor
                imageLabel.lineBreakMode = .byTruncatingMiddle
                imageLabel.toolTip = path.isEmpty ? nil : path
                nameLabel.toolTip = path.isEmpty ? nil : path
                addSubview(imageLabel)

                let dotLayer = CALayer()
                dotLayer.removeImplicitAnimations()
                dotLayer.cornerRadius = Self.dotSize / 2
                dotLayer.borderWidth = 1.5
                let lineLayer = CALayer()
                lineLayer.removeImplicitAnimations()
                layer?.addSublayer(lineLayer)
                layer?.addSublayer(dotLayer)
                rows.append(Row(nameLabel: nameLabel, imageLabel: imageLabel, dotLayer: dotLayer, lineLayer: lineLayer, chainIndex: chainIndex, isFirstInChain: isFirst))
            }
        }

        danceButton?.isHidden = true
        if attribute.identifier == InspectedAttribute.Identifier.Class.Class.class, danceSource(of: attribute) != nil {
            let button = danceButtonIfNeeded()
            button.title = NSLocalizedString("Navigate…", comment: "")
            button.isHidden = false
        }
        updateColors()
        needsLayout = true
    }

    override func updateColors() {
        super.updateColors()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            for row in rows {
                let tint = row.chainIndex == 0 ? NSColor.controlAccentColor : NSColor.systemOrange
                row.dotLayer.backgroundColor = row.isFirstInChain ? tint.cgColor : NSColor.clear.cgColor
                row.dotLayer.borderColor = (row.isFirstInChain ? tint : NSColor.tertiaryLabelColor).cgColor
                row.lineLayer.backgroundColor = NSColor.quaternaryLabelColor.cgColor
            }
        }
    }

    override func layout() {
        super.layout()
        _ = layoutRows(width: bounds.width, applyingFrames: true)
        if let danceButton, !danceButton.isHidden {
            danceButton.dashboardLayout.width(150).horAlign().height(25).bottom(0)
        }
    }

    override func sizeThatFits(_ limitedSize: NSSize) -> NSSize {
        var height = layoutRows(width: limitedSize.width, applyingFrames: false)
        if let danceButton, !danceButton.isHidden {
            height += 35
        }
        return NSSize(width: limitedSize.width, height: height)
    }

    private func layoutRows(width: CGFloat, applyingFrames: Bool) -> CGFloat {
        let textWidth = max(width - Self.textX, 20)
        var y: CGFloat = 0
        var titleIndex = 0
        var previousDotFrame: CGRect?
        for (index, row) in rows.enumerated() {
            if row.isFirstInChain {
                if index > 0 {
                    y += Self.chainSpacing
                }
                previousDotFrame = nil
                if chainTitleLabels.indices.contains(titleIndex) {
                    let titleLabel = chainTitleLabels[titleIndex]
                    let titleHeight = titleLabel.intrinsicContentSize.height
                    if applyingFrames {
                        titleLabel.frame = NSRect(x: 0, y: y, width: width, height: titleHeight)
                    }
                    y += titleHeight + 4
                    titleIndex += 1
                }
            }
            let nameHeight = row.nameLabel.sizeThatFits(NSSize(width: textWidth, height: .greatestFiniteMagnitude)).height
            let imageHeight = row.imageLabel.stringValue.isEmpty ? 0 : row.imageLabel.intrinsicContentSize.height
            let dotFrame = CGRect(x: 2, y: y + 4, width: Self.dotSize, height: Self.dotSize)
            if applyingFrames {
                row.nameLabel.frame = NSRect(x: Self.textX, y: y, width: textWidth, height: nameHeight)
                row.imageLabel.frame = NSRect(x: Self.textX, y: y + nameHeight, width: textWidth, height: imageHeight)
                row.dotLayer.frame = dotFrame
                if let previousDotFrame {
                    row.lineLayer.isHidden = false
                    row.lineLayer.frame = CGRect(x: dotFrame.midX - 0.5, y: previousDotFrame.maxY + 2, width: 1, height: max(dotFrame.minY - previousDotFrame.maxY - 4, 0))
                } else {
                    row.lineLayer.isHidden = true
                }
            }
            previousDotFrame = dotFrame
            y += nameHeight + imageHeight + Self.rowSpacing
        }
        return max(y - Self.rowSpacing, 0)
    }

    private func classLists(of attribute: InspectedAttribute) -> [[String]] {
        (attribute.value as? [[String]] ?? []).map { rawClassList in
            rawClassList.map { SwiftDemangler.completedParse(input: $0) }
        }
    }

    private func imagePath(chainIndex: Int, classIndex: Int) -> String? {
        guard let classImagePaths, classImagePaths.indices.contains(chainIndex),
              classImagePaths[chainIndex].indices.contains(classIndex)
        else {
            return nil
        }
        return classImagePaths[chainIndex][classIndex]
    }

    private func danceSource(of attribute: InspectedAttribute?) -> String? {
        let item = attribute?.targetDisplayItem
        return item?.danceuiSource ?? item?.customInfo?.danceuiSource
    }

    private func danceButtonIfNeeded() -> NSButton {
        if let danceButton {
            return danceButton
        }
        let button = NSButton.normalButton(withTitle: "", target: self, action: #selector(handleDanceButton))
        button.font = DashboardStyle.font(12)
        addSubview(button)
        danceButton = button
        return button
    }

    @objc private func handleDanceButton() {
        DanceScriptManager.shared().handleText(danceSource(of: attribute))
    }
}

/// The references to the object, one row each: the holder's full class name
/// (wrapped, dimmed module prefixes) and under it the member that points
/// here. "(Holder *) -> member" rows show the member; "(Controller *).view"
/// rows say the object is that controller's view. The Swift class names are
/// demangled and cached on the attribute.
final class DashboardAttributeRelationView: DashboardAttributeView {
    private struct Row {
        let hostLabel: TextLabel
        let arrowView: NSImageView
        let memberLabel: TextLabel
        let separatorLayer: CALayer
    }

    private static let cacheKey = "cachedDemangled"
    private static let memberRegex = try! NSRegularExpression(pattern: #"\(\s*(\w+)\s*:\s*(\w+)\s*\*\s*\)"#)
    private static let objectRegex = try! NSRegularExpression(pattern: #"\(\s*(\w+)\s*\*\s*\)"#)
    private static let rowSpacing: CGFloat = 12
    private static let memberX: CGFloat = 20

    private var rows: [Row] = []

    override func renderWithAttribute() {
        rows.forEach { row in
            row.hostLabel.removeFromSuperview()
            row.arrowView.removeFromSuperview()
            row.memberLabel.removeFromSuperview()
            row.separatorLayer.removeFromSuperlayer()
        }
        rows.removeAll()
        guard let attribute else { return }

        for (index, text) in demangledTexts(of: attribute).enumerated() {
            let relation = Self.parse(text)
            let hostLabel = TextLabel()
            hostLabel.configureForWrapping()
            hostLabel.attributedStringValue = ClassNameFormatter.attributedString(for: relation.hostClassName, fontSize: 11.5, isEmphasized: false)
            hostLabel.menu = DashboardCopyMenu.menu(copying: relation.hostClassName)
            addSubview(hostLabel)

            let arrowView = NSImageView(image: NSImage(
                systemSymbolName: relation.isControllerView ? "rectangle.on.rectangle" : "arrow.turn.down.right",
                accessibilityDescription: nil
            ) ?? NSImage())
            arrowView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            arrowView.contentTintColor = relation.isControllerView ? .systemOrange : .tertiaryLabelColor
            addSubview(arrowView)

            let memberLabel = TextLabel()
            memberLabel.configureForWrapping()
            memberLabel.isSelectable = true
            memberLabel.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
            memberLabel.textColor = relation.isControllerView ? .systemOrange : .controlAccentColor
            memberLabel.stringValue = relation.isControllerView
                ? String(format: NSLocalizedString("%@  — this object is its view", comment: "Floating inspector relation: the object is the controller's view"), relation.memberName)
                : relation.memberName
            addSubview(memberLabel)

            let separatorLayer = CALayer()
            separatorLayer.removeImplicitAnimations()
            separatorLayer.isHidden = index == 0
            layer?.addSublayer(separatorLayer)
            rows.append(Row(hostLabel: hostLabel, arrowView: arrowView, memberLabel: memberLabel, separatorLayer: separatorLayer))
        }
        updateColors()
        needsLayout = true
    }

    override func updateColors() {
        super.updateColors()
        let color = DashboardStyle.separatorColor(isDarkMode: isDarkMode()).cgColor
        rows.forEach { $0.separatorLayer.backgroundColor = color }
    }

    override func layout() {
        super.layout()
        _ = layoutRows(width: bounds.width, applyingFrames: true)
    }

    override func sizeThatFits(_ limitedSize: NSSize) -> NSSize {
        NSSize(width: limitedSize.width, height: layoutRows(width: limitedSize.width, applyingFrames: false))
    }

    private func layoutRows(width: CGFloat, applyingFrames: Bool) -> CGFloat {
        var y: CGFloat = 0
        for (index, row) in rows.enumerated() {
            if index > 0 {
                if applyingFrames {
                    row.separatorLayer.frame = CGRect(x: 0, y: y + Self.rowSpacing / 2, width: width, height: 1)
                }
                y += Self.rowSpacing
            }
            let hostHeight = row.hostLabel.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height
            let memberWidth = max(width - Self.memberX, 20)
            let memberHeight = row.memberLabel.sizeThatFits(NSSize(width: memberWidth, height: .greatestFiniteMagnitude)).height
            if applyingFrames {
                row.hostLabel.frame = NSRect(x: 0, y: y, width: width, height: hostHeight)
                row.memberLabel.frame = NSRect(x: Self.memberX, y: y + hostHeight + 2, width: memberWidth, height: memberHeight)
                row.arrowView.frame = NSRect(x: 2, y: y + hostHeight + 3, width: 14, height: 14)
            }
            y += hostHeight + 2 + memberHeight
        }
        return y
    }

    /// Splits "(Holder *) -> member" and "(Controller *).view"; any other
    /// text is shown whole as the holder.
    static func parse(_ text: String) -> (hostClassName: String, memberName: String, isControllerView: Bool) {
        guard text.hasPrefix("("), let closingRange = text.range(of: "*)") else {
            return (text, "", false)
        }
        let hostClassName = text[text.index(after: text.startIndex) ..< closingRange.lowerBound].trimmingCharacters(in: .whitespaces)
        let remainder = text[closingRange.upperBound...].trimmingCharacters(in: .whitespaces)
        if remainder.hasPrefix("->") {
            return (hostClassName, remainder.dropFirst(2).trimmingCharacters(in: .whitespaces), false)
        }
        if remainder.hasPrefix(".") {
            // `(NSButton *).cell` and `(NSWindowController *).window` read a
            // property too; only `.view` makes the object the host's view.
            let propertyName = String(remainder.dropFirst())
            return (hostClassName, propertyName, propertyName == "view")
        }
        return (hostClassName, remainder, false)
    }

    private func demangledTexts(of attribute: InspectedAttribute) -> [String] {
        if let cache = attribute.getBindObject(forKey: Self.cacheKey) as? [String] {
            return cache
        }
        let raw = attribute.value as? [String] ?? []
        let demangled = raw.map(Self.demangle)
        attribute.bindObject(demangled, forKey: Self.cacheKey)
        return demangled
    }

    static func demangle(_ rawText: String) -> String {
        let text = rawText as NSString
        let fullRange = NSRange(location: 0, length: text.length)

        // "(AAA : BBB *)"
        if let match = memberRegex.firstMatch(in: rawText, range: fullRange) {
            let range1 = match.range(at: 1)
            let range2 = match.range(at: 2)
            let substring1 = text.substring(with: range1)
            let substring2 = text.substring(with: range2)
            let demangled1 = SwiftDemangler.simpleParse(input: substring1)
            let demangled2 = SwiftDemangler.simpleParse(input: substring2)
            let replaced = text.replacingCharacters(in: range1, with: demangled1) as NSString
            return replaced.replacingOccurrences(of: substring2, with: demangled2)
        }

        // "(AAA *)"
        if let match = objectRegex.firstMatch(in: rawText, range: fullRange) {
            let range = match.range(at: 1)
            let demangled = SwiftDemangler.simpleParse(input: text.substring(with: range))
            return text.replacingCharacters(in: range, with: demangled)
        }

        return rawText
    }
}
