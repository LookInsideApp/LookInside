//
//  DashboardAttributeTextView.swift
//  LookInside
//
//  Created by Li Kai on 2019/9/16.
//  https://lookin.work
//

import AppKit
import FoundationToolbox

/// A string attribute in an editable text view. SwiftUI attributes that
/// name another node get a button that jumps to it.
@Loggable(subsystem: "com.lookinside.app")
final class DashboardAttributeTextView: DashboardAttributeView, NSTextViewDelegate {
    private let titleLabel = TextLabel()
    private let scrollView: NSScrollView
    private let textView: NSTextView
    private lazy var jumpButton = NSButton(image: DashboardStyle.image("Icon_JumpDisclosure") ?? NSImage(), target: self, action: #selector(handleJumpButton(_:)))

    private var initialText = ""

    required init(frame frameRect: NSRect) {
        scrollView = AppHelper.scrollableTextView()
        textView = scrollView.documentView as! NSTextView
        super.init(frame: frameRect)

        layer?.cornerRadius = DashboardMetrics.cardControlCornerRadius

        titleLabel.textColor = NSColor(named: "DashboardInputAccessoryColor")
        titleLabel.font = DashboardStyle.font(10)
        titleLabel.maximumNumberOfLines = 1
        titleLabel.isHidden = true
        addSubview(titleLabel)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        // A scroll the text cannot take scrolls the cards.
        scrollView.forwardsScrollEventsAtEdges = true
        textView.font = DashboardStyle.font(12)
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 2, height: 4)
        textView.delegate = self
        addSubview(scrollView)

        jumpButton.bezelStyle = .roundRect
        jumpButton.isBordered = false
        jumpButton.toolTip = NSLocalizedString("Jump in hierarchy", comment: "")
        jumpButton.isHidden = true
        addSubview(jumpButton)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        let jumpButtonWidth: CGFloat = jumpButton.isHidden ? 0 : 24
        if titleLabel.isHidden {
            scrollView.dashboardLayout.fullFrame().toRight(jumpButtonWidth)
        } else {
            let titleHeight = titleLabel.sizeThatFits(DashboardMetrics.maxSize).height
            titleLabel.dashboardLayout.x(7).toRight(7).heightToFit().y(4)
            scrollView.dashboardLayout.x(0).toRight(jumpButtonWidth).y(4 + titleHeight + 1).toBottom(0)
        }
        if !jumpButton.isHidden {
            jumpButton.dashboardLayout.width(20).height(20).right(2).midY(scrollView.frame.midY)
        }
    }

    override func renderWithAttribute() {
        guard let attribute else { return }
        // Known attributes show their short title above the value.
        if !attribute.isUserCustom(), let briefTitle = attribute.identifier.flatMap(DashboardBlueprint.briefTitle(of:)), !briefTitle.isEmpty {
            titleLabel.stringValue = briefTitle
            titleLabel.isHidden = false
        } else {
            titleLabel.isHidden = true
        }

        initialText = attribute.value as? String ?? ""
        textView.string = initialText
        textView.isEditable = canEdit()
        jumpButton.isHidden = jumpTargetItem() == nil
        needsLayout = true
    }

    override func sizeThatFits(_ limitedSize: NSSize) -> NSSize {
        var size = limitedSize
        size.width -= textView.textContainerInset.width * 2

        let attributes: [NSAttributedString.Key: Any] = textView.font.map { [.font: $0] } ?? [:]
        let attributedString = NSAttributedString(string: textView.string, attributes: attributes)
        let rect = attributedString.boundingRect(with: size, options: .usesLineFragmentOrigin, context: nil)
        let contentHeight = rect.size.height + textView.textContainerInset.height * 2
        var textHeight = min(max(contentHeight, 24), 80)

        if !titleLabel.isHidden {
            let titleHeight = titleLabel.sizeThatFits(DashboardMetrics.maxSize).height
            textHeight += 3 + titleHeight + 1
        }

        size.height = textHeight
        return size
    }

    override func dashboardViewControllerDidChange() {
        applyDashboardValueStyle()
    }

    private func jumpTargetItem() -> DisplayItem? {
        dashboardViewController?.currentDataSource()?.swiftUIJumpTarget(for: attribute)
    }

    @objc private func handleJumpButton(_: NSButton) {
        dashboardViewController?.currentDataSource()?.selectAndRevealItem(jumpTargetItem())
    }

    // MARK: - NSTextViewDelegate

    func textView(_: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            window?.makeFirstResponder(nil)
            return true
        }
        return false
    }

    func textDidEndEditing(_: Notification) {
        let expectedValue = textView.string
        if expectedValue == initialText {
            #log(.default, "修改没有变化，不做任何提交")
            renderWithAttribute()
            return
        }
        submitRenderingOnFailure(expectedValue)
    }
}
