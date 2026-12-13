//
//  DashboardSectionDrawerTests.swift
//  LookInsideAppTests
//
//  The drawer a card's More Sections button opens: the sections the card
//  hides, in the card's order, each with an add button; a list taller than
//  a window; a note when the card hides none. Nothing here opens the drawer
//  or changes the user's preferences.
//

import AppKit
@testable import LookInside
import Testing

extension HostAppTests {
    @MainActor
    struct DashboardSectionDrawerTests {
        /// The blueprint group with the most sections, each with one value.
        private func largestGroup() throws -> (identifier: AttributesGroup.Identifier, sections: [AttributesSection]) {
            let groupIdentifier = try #require(DashboardBlueprint.groupIdentifiers.max { first, second in
                (DashboardBlueprint.sectionIdentifiers(in: first)?.count ?? 0) < (DashboardBlueprint.sectionIdentifiers(in: second)?.count ?? 0)
            })
            let sections = try #require(DashboardBlueprint.sectionIdentifiers(in: groupIdentifier)).map { sectionIdentifier in
                let attribute = InspectedAttribute()
                attribute.identifier = DashboardBlueprint.attributeIdentifiers(in: sectionIdentifier)?.first
                attribute.attrType = .double
                attribute.value = NSNumber(value: 2)
                let section = AttributesSection()
                section.identifier = sectionIdentifier
                section.attributes = [attribute]
                return section
            }
            return (groupIdentifier, sections)
        }

        @Test("an open drawer floats beside the window's trailing edge, with margins above and below")
        func openDrawerFloatsBesideTheTrailingEdge() {
            let frame = SideDrawer.openFrame(
                parentFrame: NSRect(x: 100, y: 50, width: 1200, height: 800),
                contentWidth: 300,
                topInset: 62,
                bottomInset: 10,
                screenVisibleFrame: NSRect(x: 0, y: 0, width: 2560, height: 1400)
            )
            // 8 pt from the window; 62 below its top, 10 above its bottom.
            #expect(frame == NSRect(x: 1308, y: 60, width: 300, height: 728))
        }

        @Test("an open drawer stays within the screen's visible frame")
        func openDrawerStaysOnScreen() {
            // The window reaches to 38 pt from the screen's right edge.
            let frame = SideDrawer.openFrame(
                parentFrame: NSRect(x: 1322, y: 50, width: 1200, height: 800),
                contentWidth: 300,
                topInset: 62,
                bottomInset: 10,
                screenVisibleFrame: NSRect(x: 0, y: 0, width: 2560, height: 1400)
            )
            #expect(frame == NSRect(x: 2530, y: 60, width: 30, height: 728))
        }

        @Test("a closed drawer hides behind the window, from where it slides out")
        func closedDrawerHidesBehindTheWindow() {
            let closed = SideDrawer.closedFrame(forOpenFrame: NSRect(x: 1308, y: 60, width: 300, height: 728))
            #expect(closed == NSRect(x: 1000, y: 60, width: 300, height: 728), "its trailing edge meets the window's")
        }

        @Test(
            "a section with an add or remove button keeps its fields within its width",
            arguments: [DashboardSectionManageState.canAdd, .canRemove]
        )
        func sectionWithManageButtonStaysWithinItsWidth(state: DashboardSectionManageState) throws {
            let (_, sections) = try largestGroup()
            let section = try #require(sections.first)
            // A text field takes the whole row.
            let attribute = try #require(section.attributes?.first)
            attribute.attrType = .nsString
            attribute.value = "a value"
            let sectionView = DashboardSectionView(frame: CGRect(x: 0, y: 0, width: 272, height: 200))
            sectionView.attrSection = section
            sectionView.manageState = state
            sectionView.setFrameSize(sectionView.sizeThatFits(NSSize(width: 272, height: CGFloat.greatestFiniteMagnitude)))
            sectionView.layoutSubtreeIfNeeded()

            let fields = sectionView.subviews.compactMap { $0 as? DashboardAttributeView }.filter { !$0.isHidden }
            try #require(!fields.isEmpty)
            #expect(fields.allSatisfy { $0.frame.maxX <= sectionView.bounds.width + 0.5 }, "the card does not clip, so a field past its edge shows through")
        }

        @Test("the drawer lists the hidden sections in the card's order, each with an add button")
        func listsTheHiddenSectionsInTheCardsOrderWithAddButtons() throws {
            let (groupIdentifier, sections) = try largestGroup()
            try #require(sections.count >= 3)
            let controller = DashboardSectionDrawerController(dashboardController: nil, group: groupIdentifier, title: "Group")

            // Handed out of order, as the card's hidden list may be.
            controller.render(hiddenSections: [sections[2], sections[0]])

            let listed = controller.listedSectionViews
            #expect(listed.compactMap { $0.attrSection?.identifier } == [sections[0].identifier, sections[2].identifier])
            #expect(listed.allSatisfy { $0.manageState == .canAdd })
            #expect(!controller.showsEmptyState)
        }

        @Test("a long list of hidden sections is taller than a window, so the drawer scrolls it")
        func aLongListIsTallerThanAWindow() throws {
            let (groupIdentifier, sections) = try largestGroup()
            try #require(sections.count >= 12, "the largest group is long enough to overflow")
            let controller = DashboardSectionDrawerController(dashboardController: nil, group: groupIdentifier, title: "Group")

            controller.render(hiddenSections: sections)

            #expect(controller.listedSectionViews.count == sections.count)
            #expect(controller.documentHeight > 800)
        }

        @Test("a card that hides no section says so instead of showing an empty drawer")
        func aCardThatHidesNothingSaysSo() throws {
            let (groupIdentifier, sections) = try largestGroup()
            let controller = DashboardSectionDrawerController(dashboardController: nil, group: groupIdentifier, title: "Group")
            controller.render(hiddenSections: Array(sections.prefix(2)))

            // The user added the last two back.
            controller.render(hiddenSections: [])

            #expect(controller.listedSectionViews.isEmpty)
            #expect(controller.showsEmptyState)
        }
    }
}
