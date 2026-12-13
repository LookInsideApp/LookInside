//
//  FloatingInspectorTests.swift
//  LookInsideAppTests
//
//  The floating inspector's geometry and text: the card column's width
//  limits and frame, where the preview centres between the sidebar and the
//  cards, how a Relation line splits into host and member, and where long
//  class names may break. Every layout reads and writes its own defaults
//  suite, never the user's settings.
//

import AppKit
import Foundation
@testable import LookInside
import Testing

extension HostAppTests {
    @MainActor
    struct FloatingInspectorTests {
        /// Runs `body` with a layout over an empty defaults suite that is
        /// removed afterwards.
        private func withScratchLayout(_ body: (FloatingInspectorPanelLayout, UserDefaults) throws -> Void) throws {
            let suiteName = "FloatingInspectorTests-\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: suiteName))
            defer { defaults.removePersistentDomain(forName: suiteName) }
            try body(FloatingInspectorPanelLayout(defaults: defaults), defaults)
        }

        // MARK: - Card column

        @Test("dragging keeps the cards between 260 and the room the preview leaves")
        func resizeClampsBetweenMinimumAndRoomLeft() throws {
            try withScratchLayout { layout, defaults in
                #expect(layout.width == 340)

                layout.resize(by: 1000, containerWidth: 1600)
                #expect(layout.width == 640, "never wider than the maximum")

                layout.resize(by: -1000, containerWidth: 1600)
                #expect(layout.width == 260, "never narrower than the minimum")

                // 700 wide: 320 stay for the preview and 20 for the margins.
                layout.resize(by: 1000, containerWidth: 700)
                #expect(layout.width == 360)

                #expect(FloatingInspectorPanelLayout(defaults: defaults).width == 360, "the width is remembered")
            }
        }

        @Test("the card column keeps 10 pt from the trailing edge and the title bar and reaches the bottom")
        func panelFrameKeepsMarginsAndReachesBottom() throws {
            try withScratchLayout { layout, _ in
                let frame = layout.panelFrame(inBounds: CGRect(x: 0, y: 0, width: 1200, height: 800), topInset: 52)
                #expect(frame == CGRect(x: 850, y: 62, width: 350, height: 738))
                #expect(layout.trailingObstructionWidth == 360)
            }
        }

        @Test("a hidden card column sits past the trailing edge and covers nothing")
        func hiddenPanelSitsPastTrailingEdge() throws {
            try withScratchLayout { layout, defaults in
                layout.toggleVisibility()

                let frame = layout.panelFrame(inBounds: CGRect(x: 0, y: 0, width: 1200, height: 800), topInset: 52)
                #expect(frame.minX == 1210)
                #expect(layout.trailingObstructionWidth == 0)
                #expect(FloatingInspectorPanelLayout(defaults: defaults).isVisible == false, "the choice is remembered")
            }
        }

        // MARK: - Preview

        @Test("with no sidebar the preview spans as before the floating cards")
        func previewSpanMatchesOldFormulaWithoutSidebar() {
            // Before: right-aligned, as wide as the content view plus the
            // 230 the 260-wide dashboard covered less its inset and 20.
            let span = PreviewController.previewSpan(contentWidth: 1000, leadingCover: 0, trailingCover: 230)
            #expect(span.originX == -230)
            #expect(span.width == 1230)
        }

        @Test("the preview centres between the sidebar and the cards and still covers the whole view")
        func previewSpanCentresBetweenSidebarAndCards() {
            // Visible between 300 and 1200 - 330 = 870, so centred on 585.
            let span = PreviewController.previewSpan(contentWidth: 1200, leadingCover: 300, trailingCover: 330)
            #expect(span.originX + span.width / 2 == 585)
            #expect(span.originX <= 0)
            #expect(span.originX + span.width >= 1200)
        }

        // MARK: - Relation

        @Test("an ivar reference splits into the host class and the member")
        func relationParseSplitsHostAndMember() {
            let relation = DashboardAttributeRelationView.parse("(MyApp.SettingsViewController *) -> _saveButton")
            #expect(relation.hostClassName == "MyApp.SettingsViewController")
            #expect(relation.memberName == "_saveButton")
            #expect(relation.isControllerView == false)
        }

        @Test("a controller's view reference is marked as such")
        func relationParseMarksControllerView() {
            let relation = DashboardAttributeRelationView.parse("(UINavigationController *).view")
            #expect(relation.hostClassName == "UINavigationController")
            #expect(relation.memberName == "view")
            #expect(relation.isControllerView)
        }

        @Test("text in no known form is kept whole as the host")
        func relationParseKeepsUnknownTextWhole() {
            let relation = DashboardAttributeRelationView.parse("retained by an autorelease pool")
            #expect(relation.hostClassName == "retained by an autorelease pool")
            #expect(relation.memberName.isEmpty)
            #expect(relation.isControllerView == false)
        }

        // MARK: - Class names

        @Test("a class name may break only after a dot, an angle bracket or a comma")
        func classNameBreaksOnlyAfterDotAngleComma() {
            let formatted = ClassNameFormatter.attributedString(for: "Swift.Array<MyApp.Item, Swift.Int>", fontSize: 12, isEmphasized: true)
            #expect(formatted.string == "Swift.\u{200B}Array<\u{200B}MyApp.\u{200B}Item,\u{200B} Swift.\u{200B}Int>")
        }

        @Test("a title too long for one line at 18 pt drops to 15 pt")
        func longTitleUsesCompactFont() {
            let shortTitle = DashboardObjectCardView.fittingTitleFont(for: "UIView", availableWidth: 200)
            let longTitle = DashboardObjectCardView.fittingTitleFont(for: "UIEditingOverlayGestureView", availableWidth: 200)
            #expect(shortTitle.pointSize == 18)
            #expect(longTitle.pointSize == 15)
        }
    }
}
