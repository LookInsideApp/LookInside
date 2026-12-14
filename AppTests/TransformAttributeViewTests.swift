//
//  TransformAttributeViewTests.swift
//  LookInsideAppTests
//
//  The transform attributes' own views: the line of text the Server sends
//  read back into components, which view each transform attribute gets, the
//  fields those views show, and the text value they fall back to.
//

import AppKit
@testable import LookInside
import Testing

extension HostAppTests {
    @MainActor
    struct TransformAttributeViewTests {
        private static let identityMatrix = [
            "1", "0", "0", "0",
            "0", "1", "0", "0",
            "0", "0", "1", "0",
            "0", "0", "0", "1",
        ]

        // MARK: - Reading the text back

        @Test("a 2D transform's text gives a, b, c, d, tx, ty in order")
        func affineTextGivesSixValuesInOrder() {
            #expect(DashboardTransformText.affineValues(from: "[0.707, 0.707, -0.707, 0.707, 10, -2.5]") == ["0.707", "0.707", "-0.707", "0.707", "10", "-2.5"])
        }

        @Test("identity expands to the identity matrix")
        func identityExpandsToTheIdentityMatrix() {
            #expect(DashboardTransformText.transform3DValues(from: "identity") == Self.identityMatrix)
        }

        @Test(
            "translate and scale fill their elements of an otherwise identity matrix",
            arguments: [
                ("translate(10, 20, 0)", ["1", "0", "0", "0", "0", "1", "0", "0", "0", "0", "1", "0", "10", "20", "0", "1"]),
                ("scale(2, 3, 1)", ["2", "0", "0", "0", "0", "3", "0", "0", "0", "0", "1", "0", "0", "0", "0", "1"]),
                ("translate(1, 2, 3) scale(4, 5, 6)", ["4", "0", "0", "0", "0", "5", "0", "0", "0", "0", "6", "0", "1", "2", "3", "1"]),
            ]
        )
        func translateAndScaleFillTheirElements(text: String, matrix: [String]) {
            #expect(DashboardTransformText.transform3DValues(from: text) == matrix)
        }

        @Test("a general matrix gives its sixteen values row by row")
        func generalMatrixGivesSixteenValuesRowByRow() {
            let text = "[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]"
            #expect(DashboardTransformText.transform3DValues(from: text) == (1 ... 16).map(String.init))
        }

        @Test(
            "text that is not a transform gives nothing",
            arguments: [
                "",
                "[1, 0, 0, 1, 0]",
                "1, 0, 0, 1, 0, 0",
                "[1, 0, 0, 1, 0, x]",
                "[1, 0, 0, , 0, 0]",
                "identity matrix",
                "translate(1, 2)",
                "rotate(1, 0, 0)",
                "scale(2, 3, 1) translate(1, 2, 3)",
                "translate(1, 2, 3)scale(4, 5, 6)",
                "translate(1, 2, 3) translate(4, 5, 6)",
            ]
        )
        func malformedTransformTextGivesNothing(text: String) {
            #expect(DashboardTransformText.affineValues(from: text) == nil)
            #expect(DashboardTransformText.transform3DValues(from: text) == nil)
        }

        @Test("not-a-number and infinite components stay values, as the Server wrote them")
        func notANumberAndInfinityStayValues() {
            #expect(DashboardTransformText.affineValues(from: "[nan, 0, 0, inf, -inf, 0]") == ["nan", "0", "0", "inf", "-inf", "0"])
        }

        // MARK: - The views

        private func attribute(_ identifier: InspectedAttribute.Identifier, text: String) -> InspectedAttribute {
            let attribute = InspectedAttribute()
            attribute.identifier = identifier
            attribute.attrType = .nsString
            attribute.value = text
            return attribute
        }

        /// Gives `view` the attribute, then lays it out at `width` and the
        /// height it asks for, as a section does.
        private func render(_ view: DashboardAttributeView, _ attribute: InspectedAttribute, width: CGFloat = 232) {
            view.attribute = attribute
            view.setFrameSize(view.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)))
            view.layoutSubtreeIfNeeded()
        }

        /// The short title shown above the fields, if any.
        private func shownTitle(of view: NSView) -> String? {
            view.subviews.compactMap { $0 as? TextLabel }.first { !$0.isHidden }?.stringValue
        }

        /// The view's shown fields, in reading order.
        private func shownFields(of view: NSView) -> [NumberInputView] {
            view.subviews.compactMap { $0 as? NumberInputView }
                .filter { !$0.isHidden }
                .sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
        }

        @Test("a 2D transform shows each value in a read-only field under its title, two to a row")
        func affineTransformViewShowsEachValueUnderItsTitle() {
            let view = DashboardAttributeAffineTransformView(frame: .zero)
            render(view, attribute(.UIView.Transform.transform, text: "[1, 0, 0, 1, 10, 20]"))

            let fields = shownFields(of: view)
            #expect(fields.map(\.title) == ["a", "b", "c", "d", "tx", "ty"])
            #expect(fields.map(\.textFieldView.textField.stringValue) == ["1", "0", "0", "1", "10", "20"])
            #expect(fields.map(\.textFieldView.textField.toolTip) == ["1", "0", "0", "1", "10", "20"], "a value cut short shows whole on hover")
            #expect(Set(fields.map(\.frame.minY)).count == 3, "three rows of two")
            #expect(shownTitle(of: view) == "Transform")
            #expect(fields.allSatisfy { $0.frame.minY > 0 }, "the fields sit under the short title")
            #expect(fields.allSatisfy { !$0.textFieldView.textField.isEditable })
        }

        @Test("a 3D transform lays its matrix out four by four, each element titled above")
        func transform3DViewLaysOutFourByFour() {
            // The replicator's transform shares its section with eight other
            // attributes: the short title says which one it is.
            let view = DashboardAttributeTransform3DView(frame: .zero)
            render(view, attribute(.CALayer.CAReplicatorLayer.instanceTransform, text: "translate(1, 2, 3)"))

            let fields = shownFields(of: view)
            #expect(fields.map(\.title) == ["m11", "m12", "m13", "m14", "m21", "m22", "m23", "m24", "m31", "m32", "m33", "m34", "m41", "m42", "m43", "m44"])
            #expect(fields.map(\.textFieldView.textField.stringValue) == ["1", "0", "0", "0", "0", "1", "0", "0", "0", "0", "1", "0", "1", "2", "3", "1"])
            #expect(Set(fields.map(\.frame.minY)).count == 4)
            #expect(Set(fields.map(\.frame.minX)).count == 4)
            #expect(fields.allSatisfy { $0.viewStyle == .verticalTitleAbove })
            #expect(shownTitle(of: view) == "InstanceTransform")
        }

        @Test("text that cannot be read back shows as the plain text value")
        func unreadableTransformTextFallsBackToTheTextValue() throws {
            let view = DashboardAttributeTransform3DView(frame: .zero)
            render(view, attribute(.CALayer.Transform.transform, text: "perspective(500)"))

            #expect(shownFields(of: view).isEmpty)
            #expect(shownTitle(of: view) == nil, "the text value carries the short title itself")
            let textView = try #require(view.subviews.compactMap { $0 as? DashboardAttributeTextView }.first { !$0.isHidden })
            #expect(textView.attribute?.value as? String == "perspective(500)")
            #expect(textView.frame.height == view.frame.height, "the view is as tall as the text value")
        }

        @Test("a view that fell back to the text value shows the fields again for a readable transform")
        func reusedViewLeavesTheTextValueForReadableText() throws {
            // A section reuses its value views by class from one node to the next.
            let view = DashboardAttributeTransform3DView(frame: .zero)
            render(view, attribute(.CALayer.Transform.transform, text: "perspective(500)"))
            try #require(shownFields(of: view).isEmpty)

            render(view, attribute(.CALayer.Transform.transform, text: "identity"))

            #expect(shownFields(of: view).map(\.textFieldView.textField.stringValue) == Self.identityMatrix)
            #expect(shownTitle(of: view) == "Transform")
            #expect(!view.subviews.contains { $0 is DashboardAttributeTextView && !$0.isHidden })
            #expect(view.frame.height == view.sizeThatFits(NSSize(width: 232, height: CGFloat.greatestFiniteMagnitude)).height)
        }

        @Test(
            "a transform's fields stay within the narrowest card, wide enough for a signed fraction",
            arguments: [false, true]
        )
        func transformViewsStayWithinTheNarrowestCard(isThreeDimensional: Bool) throws {
            // A 260 pt card less its 14 pt padding on each side.
            let width: CGFloat = 232
            let view: DashboardAttributeView = isThreeDimensional ? DashboardAttributeTransform3DView(frame: .zero) : DashboardAttributeAffineTransformView(frame: .zero)
            render(
                view,
                isThreeDimensional
                    ? attribute(.CALayer.Transform.transform, text: "[-0.707, -0.707, 0, 0, -0.707, -0.707, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]")
                    : attribute(.UIView.Transform.transform, text: "[-0.707, -0.707, -0.707, -0.707, 0, 0]"),
                width: width
            )

            let fields = shownFields(of: view)
            try #require(!fields.isEmpty)
            #expect(fields.allSatisfy { $0.frame.minX >= 0 && $0.frame.maxX <= width + 0.5 }, "the card does not clip")
            #expect(fields.allSatisfy { $0.frame.maxY <= view.frame.height + 0.5 }, "the section stacks the next value under the view's height")
            let firstField = try #require(fields.first?.textFieldView.textField)
            let neededWidth = try #require(firstField.cell?.cellSize.width)
            #expect(neededWidth <= firstField.frame.width, "-0.707 would be cut short")
        }

        // MARK: - Which view a value gets

        /// The view class a section picks for a string attribute.
        private func viewClass(forStringAttribute identifier: InspectedAttribute.Identifier?) -> ObjectIdentifier? {
            DashboardSectionView.attrViewClass(for: .nsString, identifier: identifier).map(ObjectIdentifier.init)
        }

        @Test("each transform attribute gets the view for its kind of transform")
        func transformAttributesGetTheirOwnViews() {
            #expect(viewClass(forStringAttribute: .UIView.Transform.transform) == ObjectIdentifier(DashboardAttributeAffineTransformView.self))
            let threeDimensionalAttributes: [InspectedAttribute.Identifier] = [
                .UIView.Transform3D.transform3D,
                .CALayer.Transform.transform,
                .CALayer.SublayerTransform.sublayerTransform,
                .CALayer.CAReplicatorLayer.instanceTransform,
            ]
            for identifier in threeDimensionalAttributes {
                #expect(viewClass(forStringAttribute: identifier) == ObjectIdentifier(DashboardAttributeTransform3DView.self), "\(identifier.rawValue)")
            }
        }

        @Test("every other string keeps the text value")
        func otherStringAttributesKeepTheTextView() {
            #expect(viewClass(forStringAttribute: nil) == ObjectIdentifier(DashboardAttributeTextView.self))
            #expect(viewClass(forStringAttribute: .CALayer.CATextLayer.alignmentMode) == ObjectIdentifier(DashboardAttributeTextView.self))
        }
    }
}
