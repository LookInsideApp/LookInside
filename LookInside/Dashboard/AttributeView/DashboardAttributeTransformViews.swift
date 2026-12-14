//
//  DashboardAttributeTransformViews.swift
//  LookInside
//
//  The transform attributes: a read-only field per component, read back
//  from the line of text the Server's `.structure` presentation sends.
//

import AppKit

/// Reads back the line of text the Server's `.structure` presentation makes
/// of a CGAffineTransform or a CATransform3D
/// (`AttributePresenter.structureText`), keeping every number as the Server
/// wrote it.
enum DashboardTransformText {
    private static let identityMatrix = [
        "1", "0", "0", "0",
        "0", "1", "0", "0",
        "0", "0", "1", "0",
        "0", "0", "0", "1",
    ]

    /// a, b, c, d, tx, ty of "[a, b, c, d, tx, ty]"; nil for any other text.
    static func affineValues(from text: String) -> [String]? {
        bracketedNumbers(in: text, count: 6)
    }

    /// m11 ... m44, row by row, of "identity", "translate(x, y, z)",
    /// "scale(x, y, z)" (both separated by one space, translate first) or
    /// sixteen numbers in brackets; nil for any other text.
    static func transform3DValues(from text: String) -> [String]? {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedText.hasPrefix("[") {
            return bracketedNumbers(in: trimmedText, count: 16)
        }
        var values = identityMatrix
        if trimmedText == "identity" {
            return values
        }
        // A matrix that only translates and scales.
        var remainder = Substring(trimmedText)
        let translation = takeCall(named: "translate", from: &remainder)
        if translation != nil, !remainder.isEmpty {
            guard remainder.hasPrefix(" ") else { return nil }
            remainder.removeFirst()
        }
        let scale = takeCall(named: "scale", from: &remainder)
        guard remainder.isEmpty, translation != nil || scale != nil else { return nil }
        if let translation {
            values.replaceSubrange(12 ..< 15, with: translation)
        }
        if let scale {
            values[0] = scale[0]
            values[5] = scale[1]
            values[10] = scale[2]
        }
        return values
    }

    /// The three numbers of the call "name(x, y, z)" that `text` starts
    /// with, after which `text` holds what follows the call; nil, leaving
    /// `text` alone, when it starts with no such call.
    private static func takeCall(named name: String, from text: inout Substring) -> [String]? {
        guard text.hasPrefix(name + "("), let closingIndex = text.firstIndex(of: ")") else { return nil }
        let argumentsStart = text.index(text.startIndex, offsetBy: name.count + 1)
        guard let numbers = numbers(in: text[argumentsStart ..< closingIndex], count: 3) else { return nil }
        text = text[text.index(after: closingIndex)...]
        return numbers
    }

    /// The `count` numbers of "[n, n, ...]"; nil for any other text.
    private static func bracketedNumbers(in text: String, count: Int) -> [String]? {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedText.hasPrefix("["), trimmedText.hasSuffix("]"), trimmedText.count >= 2 else { return nil }
        return numbers(in: trimmedText.dropFirst().dropLast(), count: count)
    }

    /// The comma-separated numbers of `list` as written; nil unless there
    /// are exactly `count` and each reads as a number (nan and inf do).
    private static func numbers(in list: Substring, count: Int) -> [String]? {
        let items = list.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard items.count == count, items.allSatisfy({ Double($0) != nil }) else { return nil }
        return items
    }
}

/// A transform the Server sent as text, one read-only field per component
/// under the attribute's short title; the plain text value when the text
/// cannot be read back.
class DashboardAttributeTransformView: DashboardAttributeView {
    /// The field titles, row by row.
    class var fieldTitles: [String] {
        []
    }

    class var columnCount: Int {
        2
    }

    class var fieldStyle: NumberInputViewStyle {
        .horizontal
    }

    /// The components of `text`, in field order; nil when it is not this
    /// view's transform.
    class func values(from _: String) -> [String]? {
        nil
    }

    private let titleLabel = TextLabel()
    private var inputViews: [NumberInputView] = []
    /// Shown instead of the title and the fields when the text cannot be
    /// read back, so the value looks as it did before these views.
    private let fallbackTextView = DashboardAttributeTextView(frame: .zero)

    private var showsFallback: Bool {
        !fallbackTextView.isHidden
    }

    private var fieldHeight: CGFloat {
        Self.fieldStyle == .horizontal ? DashboardMetrics.numberInputHorizontalHeight : DashboardMetrics.numberInputVerticalHeight
    }

    private var rowCount: Int {
        (inputViews.count + Self.columnCount - 1) / Self.columnCount
    }

    /// The height above the fields: the title and the gap under it.
    private var titleAreaHeight: CGFloat {
        titleLabel.isHidden ? 0 : titleLabel.sizeThatFits(DashboardMetrics.maxSize).height + 4
    }

    required init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        titleLabel.textColor = NSColor(named: "DashboardInputAccessoryColor")
        titleLabel.font = DashboardStyle.font(10)
        titleLabel.maximumNumberOfLines = 1
        titleLabel.isHidden = true
        addSubview(titleLabel)

        inputViews = Self.fieldTitles.map { title in
            let view = NumberInputView()
            view.title = title
            view.viewStyle = Self.fieldStyle
            view.textFieldView.textField.isEditable = false
            view.textFieldView.applyDashboardValueStyle()
            addSubview(view)
            return view
        }

        fallbackTextView.isHidden = true
        addSubview(fallbackTextView)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        if showsFallback {
            fallbackTextView.dashboardLayout.fullFrame()
            return
        }
        if !titleLabel.isHidden {
            titleLabel.dashboardLayout.x(2).toRight(2).heightToFit().y(0)
        }
        let horizontalSpace = DashboardMetrics.attrItemHorInterspace
        let columnCount = CGFloat(Self.columnCount)
        let itemWidth = (frame.width - horizontalSpace * (columnCount - 1)) / columnCount
        let firstRowY = titleAreaHeight
        for (index, view) in inputViews.enumerated() {
            let column = CGFloat(index % Self.columnCount)
            let row = CGFloat(index / Self.columnCount)
            view.dashboardLayout
                .width(itemWidth)
                .height(fieldHeight)
                .x(column * (itemWidth + horizontalSpace))
                .y(firstRowY + row * (fieldHeight + DashboardMetrics.attrItemVerInterspace))
        }
    }

    override func sizeThatFits(_ limitedSize: NSSize) -> NSSize {
        if showsFallback {
            return fallbackTextView.sizeThatFits(limitedSize)
        }
        var size = limitedSize
        let rows = CGFloat(rowCount)
        size.height = titleAreaHeight + fieldHeight * rows + DashboardMetrics.attrItemVerInterspace * (rows - 1)
        return size
    }

    override func renderWithAttribute() {
        guard let attribute else { return }
        guard let values = (attribute.value as? String).flatMap(Self.values(from:)) else {
            titleLabel.isHidden = true
            inputViews.forEach { $0.isHidden = true }
            fallbackTextView.isHidden = false
            fallbackTextView.attribute = attribute
            needsLayout = true
            return
        }
        fallbackTextView.isHidden = true

        // As on a text value: a known attribute's short title above it.
        if !attribute.isUserCustom(), let briefTitle = attribute.identifier.flatMap(DashboardBlueprint.briefTitle(of:)), !briefTitle.isEmpty {
            titleLabel.stringValue = briefTitle
            titleLabel.isHidden = false
        } else {
            titleLabel.isHidden = true
        }
        for (view, value) in zip(inputViews, values) {
            view.isHidden = false
            view.textFieldView.textField.stringValue = value
            // A long value is cut short in a narrow column.
            view.textFieldView.textField.toolTip = value
        }
        needsLayout = true
    }

    override func dashboardViewControllerDidChange() {
        for view in inputViews {
            view.textFieldView.applyDashboardValueStyle()
        }
        fallbackTextView.dashboardViewController = dashboardViewController
    }
}

/// A CGAffineTransform: a, b / c, d / tx, ty.
final class DashboardAttributeAffineTransformView: DashboardAttributeTransformView {
    override class var fieldTitles: [String] {
        ["a", "b", "c", "d", "tx", "ty"]
    }

    override class func values(from text: String) -> [String]? {
        DashboardTransformText.affineValues(from: text)
    }
}

/// A CATransform3D: its matrix, four by four, each element titled above.
final class DashboardAttributeTransform3DView: DashboardAttributeTransformView {
    override class var fieldTitles: [String] {
        (1 ... 4).flatMap { row in (1 ... 4).map { column in "m\(row)\(column)" } }
    }

    override class var columnCount: Int {
        4
    }

    override class var fieldStyle: NumberInputViewStyle {
        .verticalTitleAbove
    }

    override class func values(from text: String) -> [String]? {
        DashboardTransformText.transform3DValues(from: text)
    }
}
