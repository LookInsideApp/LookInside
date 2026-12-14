//
//  NumberInputView.swift
//  LookInside
//

import AppKit

extension NumberInputView {
    /// The field's height in the horizontal and the vertical style.
    static let horizontalHeight: CGFloat = 24
    static let verticalHeight: CGFloat = 41
}

enum NumberInputViewStyle: UInt {
    /// The title sits inside the field: a component symbol of one or two
    /// characters (X, W, tx…) on its left as a prefix, a longer title on its
    /// right.
    case horizontal
    /// The title sits under the field.
    case vertical
    /// The title sits over the field, as a column heading.
    case verticalTitleAbove
}

/// A Dashboard number field with a short title.
class NumberInputView: BaseView {
    let textFieldView = TextFieldView()
    private let titleLabel = TextLabel()

    var viewStyle: NumberInputViewStyle = .horizontal {
        didSet { applyViewStyle() }
    }

    var title: String? {
        didSet {
            titleLabel.stringValue = title ?? ""
            // The title can be truncated or abbreviated to a single letter,
            // so keep the full name reachable on hover.
            titleLabel.toolTip = title?.isEmpty == false ? title : nil
            updateTitleLabelFontAndColor()
            needsLayout = true
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        textFieldView.applyDashboardValueStyle()
        let textField = textFieldView.textField
        textField.cell = NSTextFieldCell()
        textField.cell?.focusRingType = .none
        textField.cell?.usesSingleLineMode = true
        textField.cell?.lineBreakMode = .byTruncatingTail
        textField.cell?.isScrollable = true
        textField.cell?.isEditable = true
        textField.cell?.isSelectable = true
        textField.drawsBackground = false
        textField.textColor = NSColor(named: "DashboardCardValueColor")
        textField.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        addSubview(textFieldView)

        titleLabel.alignment = .center
        // The vertical style lays the title out under the field, inside a
        // column that can be narrower than the title. Truncate rather than
        // overflow — an unclamped title used to spill onto its neighbours.
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.usesSingleLineMode = true
        titleLabel.cell?.truncatesLastVisibleLine = true
        addSubview(titleLabel)
    }

    override func layout() {
        super.layout()
        textFieldView.frameLayout.fullWidth().height(NumberInputView.horizontalHeight).y(0)
        switch viewStyle {
        case .horizontal:
            var insets = textFieldView.insets
            if titleIsPrefix {
                titleLabel.frameLayout.sizeToFit().verAlign().x(7)
                insets.left = titleLabel.frame.maxX + 4
                insets.right = 5
            } else {
                titleLabel.frameLayout.sizeToFit().minWidth(15).verAlign().right(2)
                insets.left = 5
                insets.right = frame.width - titleLabel.frame.minX + 2
            }
            textFieldView.insets = insets
        case .vertical:
            // Clamped to the column width, so a title wider than its column
            // no longer overlaps whatever sits to its left and right.
            titleLabel.frameLayout.width(frame.width).heightToFit().x(0).y(textFieldView.frame.maxY + 3)
        case .verticalTitleAbove:
            titleLabel.frameLayout.width(frame.width).heightToFit().x(0).y(0)
            textFieldView.frameLayout.y(titleLabel.frame.maxY + 3)
        }
    }

    override func sizeThatFits(_ limitedSize: NSSize) -> NSSize {
        var size = limitedSize
        switch viewStyle {
        case .horizontal:
            size.height = NumberInputView.horizontalHeight
        case .vertical, .verticalTitleAbove:
            size.height = NumberInputView.verticalHeight
        }
        return size
    }

    private func applyViewStyle() {
        switch viewStyle {
        case .horizontal:
            textFieldView.textField.alignment = .left
            textFieldView.insets = NSEdgeInsets(top: 3, left: 3, bottom: 3, right: 3)
        case .vertical, .verticalTitleAbove:
            textFieldView.textField.alignment = .center
            textFieldView.insets = NSEdgeInsets(top: 2, left: 0, bottom: 2, right: 0)
        }
        updateTitleLabelFontAndColor()
        needsLayout = true
    }

    /// The value `string` parses to for `attrType` (an integer or a floating
    /// point type), or nil when it does not parse.
    static func parsedValue(with string: String, attrType: InspectedAttribute.ValueType) -> Any? {
        switch attrType {
        case .int, .long, .longLong:
            return Scanner(string: string).scanInt64().map { NSNumber(value: $0) }
        case .float, .double:
            return Scanner(string: string).scanDouble().map { NSNumber(value: $0) }
        default:
            assertionFailure("unsupported attribute type \(attrType.rawValue)")
            return nil
        }
    }

    /// A title of one or two characters in the horizontal style names the
    /// value's component (an axis such as X, or a transform's tx) and leads
    /// the field.
    private var titleIsPrefix: Bool {
        viewStyle == .horizontal && (1 ... 2).contains(((title ?? "") as NSString).length)
    }

    private func updateTitleLabelFontAndColor() {
        if viewStyle == .horizontal {
            if titleIsPrefix {
                titleLabel.textColor = NSColor(named: "DashboardInputAccessoryColor")
                titleLabel.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
            } else {
                titleLabel.textColor = NSColor(named: "DashboardCardValueColor")
                titleLabel.font = NSFont.systemFont(ofSize: 12)
            }
        } else {
            titleLabel.font = NSFont.systemFont(ofSize: 11)
            titleLabel.textColor = NSColor(named: "DashboardCardValueColor")
        }
        needsLayout = true
    }
}
