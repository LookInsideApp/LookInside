//
//  NumberInputViewTests.swift
//  LookInsideAppTests
//
//  Where a number field puts its title: leading the value for a component
//  symbol, after it for a name, over it as a column heading, under it in the
//  vertical style.
//

import AppKit
@testable import LookInside
import Testing

extension HostAppTests {
    @MainActor
    struct NumberInputViewTests {
        /// A field of `style` titled `title`, laid out at `size`, with the
        /// frames of its title and of its text field in the field's
        /// coordinates.
        private func layOutField(style: NumberInputViewStyle, title: String, size: NSSize) throws -> (title: NSRect, text: NSRect) {
            let field = NumberInputView(frame: NSRect(origin: .zero, size: size))
            field.viewStyle = style
            field.title = title
            field.textFieldView.textField.stringValue = "0.5"
            field.layoutSubtreeIfNeeded()
            field.textFieldView.layoutSubtreeIfNeeded()
            let titleLabel = try #require(field.subviews.compactMap { $0 as? TextLabel }.first)
            let textField = field.textFieldView.textField
            return (titleLabel.frame, field.convert(textField.bounds, from: textField))
        }

        @Test("a title of one or two characters leads a horizontal field", arguments: ["X", "tx"])
        func shortTitlesLeadAHorizontalField(title: String) throws {
            let frames = try layOutField(style: .horizontal, title: title, size: NSSize(width: 110, height: NumberInputView.horizontalHeight))
            #expect(frames.title.maxX <= frames.text.minX, "the value starts after the title")
        }

        @Test("a longer title follows the value in a horizontal field")
        func longerTitlesFollowTheValue() throws {
            let frames = try layOutField(style: .horizontal, title: "Rows", size: NSSize(width: 110, height: NumberInputView.horizontalHeight))
            #expect(frames.text.maxX <= frames.title.minX, "the value ends before the title")
        }

        @Test("the title-above style heads the field with its title, at the vertical style's height")
        func verticalTitleAboveHeadsTheField() throws {
            let size = NSSize(width: 50, height: NumberInputView.verticalHeight)
            let frames = try layOutField(style: .verticalTitleAbove, title: "m11", size: size)
            #expect(frames.title.minY >= 0)
            #expect(frames.title.maxY <= frames.text.minY, "the title sits over the value")
            #expect(frames.text.maxY <= size.height, "the value stays within the field")
            let sizingField = NumberInputView(frame: .zero)
            sizingField.viewStyle = .verticalTitleAbove
            #expect(sizingField.sizeThatFits(size).height == NumberInputView.verticalHeight)
        }

        @Test("the vertical style keeps its title under the field")
        func verticalStyleKeepsItsTitleUnderTheField() throws {
            let frames = try layOutField(style: .vertical, title: "Radius", size: NSSize(width: 50, height: NumberInputView.verticalHeight))
            #expect(frames.text.maxY <= frames.title.minY, "the title sits under the value")
        }
    }
}
