//
//  DashboardHeaderView.swift
//  LookInside
//
//  Created by Li Kai on 2019/9/5.
//  https://lookin.work
//

import AppKit

protocol DashboardHeaderViewDelegate: AnyObject {
    func dashboardHeaderView(_ view: DashboardHeaderView, didToggleActive isActive: Bool)
    func dashboardHeaderView(_ view: DashboardHeaderView, didInputString string: String)
}

/// The search pinned above the cards. Starting to edit activates the
/// search; typing reports the text 0.3 s after the last keystroke; leaving
/// the field, pressing Escape or clicking its clear button deactivates it.
final class DashboardHeaderView: BaseView, NSSearchFieldDelegate {
    private static let inputDebounceInterval: TimeInterval = 0.3

    private let searchField = NSSearchField()
    private var pendingInput: DispatchWorkItem?

    weak var delegate: DashboardHeaderViewDelegate?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        searchField.placeholderString = NSLocalizedString("Search attributes and methods", comment: "Floating inspector: placeholder of the attribute and method search")
        searchField.delegate = self
        searchField.sendsSearchStringImmediately = false
        addSubview(searchField)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var isActive = false {
        didSet {
            guard isActive != oldValue else { return }
            if !isActive {
                pendingInput?.cancel()
                searchField.stringValue = ""
                if window?.firstResponder == searchField.currentEditor() {
                    window?.makeFirstResponder(nil)
                }
            }
            delegate?.dashboardHeaderView(self, didToggleActive: isActive)
        }
    }

    var currentInputString: String {
        searchField.stringValue
    }

    override func layout() {
        super.layout()
        let height = searchField.intrinsicContentSize.height
        searchField.frame = NSRect(x: 0, y: (bounds.height - height) / 2, width: bounds.width, height: height)
    }

    // MARK: - NSSearchFieldDelegate

    func controlTextDidBeginEditing(_: Notification) {
        isActive = true
    }

    func controlTextDidChange(_: Notification) {
        isActive = true
        // The text as typed now; only the last one within the interval is
        // reported.
        let text = searchField.stringValue
        pendingInput?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.delegate?.dashboardHeaderView(self, didInputString: text)
        }
        pendingInput = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.inputDebounceInterval, execute: workItem)
    }

    /// Leaving the field ends the search, whatever it holds: while the
    /// search is active the preview ignores clicks.
    func controlTextDidEndEditing(_: Notification) {
        isActive = false
    }

    func searchFieldDidEndSearching(_: NSSearchField) {
        isActive = false
    }

    func control(_: NSControl, textView _: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            // Escape
            isActive = false
            return true
        }
        return false
    }
}
