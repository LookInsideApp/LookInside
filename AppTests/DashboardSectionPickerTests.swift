//
//  DashboardSectionPickerTests.swift
//  LookInsideAppTests
//
//  The list a card's More Sections button opens: every section in the
//  card's order with a switch for whether the card shows it, a line of its
//  values, and a fixed height that scrolls. The visibility is a stand-in,
//  never the user's preferences.
//

import AppKit
@testable import LookInside
import Testing

extension HostAppTests {
    @MainActor
    struct DashboardSectionPickerTests {
        /// Section visibility kept in memory.
        private final class VisibilityRecorder {
            var showing: Set<AttributesSection.Identifier>

            init(showing: Set<AttributesSection.Identifier>) {
                self.showing = showing
            }

            /// Holds the recorder, so a picker can outlive the test's
            /// reference to it.
            var visibility: DashboardSectionVisibility {
                DashboardSectionVisibility(
                    isShowing: { self.showing.contains($0) },
                    setShowing: { identifier, isShowing in
                        if isShowing {
                            self.showing.insert(identifier)
                        } else {
                            self.showing.remove(identifier)
                        }
                    }
                )
            }
        }

        private func attribute(_ type: InspectedAttribute.ValueType, _ value: Any?) -> InspectedAttribute {
            let attribute = InspectedAttribute()
            attribute.attrType = type
            attribute.value = value
            return attribute
        }

        /// The blueprint group with the most sections, its sections handed
        /// in reverse so the list has to put them in order.
        private func largestGroup() throws -> (group: AttributesGroup, sectionIdentifiers: [AttributesSection.Identifier]) {
            let groupIdentifier = try #require(DashboardBlueprint.groupIdentifiers.max { first, second in
                (DashboardBlueprint.sectionIdentifiers(in: first)?.count ?? 0) < (DashboardBlueprint.sectionIdentifiers(in: second)?.count ?? 0)
            })
            let sectionIdentifiers = try #require(DashboardBlueprint.sectionIdentifiers(in: groupIdentifier))
            let group = AttributesGroup()
            group.identifier = groupIdentifier
            group.attrSections = sectionIdentifiers.reversed().map { sectionIdentifier in
                let section = AttributesSection()
                section.identifier = sectionIdentifier
                section.attributes = [attribute(.double, NSNumber(value: 2))]
                return section
            }
            return (group, sectionIdentifiers)
        }

        @Test("the list shows every section in the card's order with whether the card shows it")
        func listsEverySectionInTheCardsOrderWithItsState() throws {
            let (group, sectionIdentifiers) = try largestGroup()
            let first = try #require(sectionIdentifiers.first)
            let second = try #require(sectionIdentifiers.dropFirst().first)
            let recorder = VisibilityRecorder(showing: [first])
            let picker = DashboardSectionPickerViewController(group: group, visibility: recorder.visibility)
            _ = picker.view

            #expect(picker.sections.compactMap(\.identifier) == sectionIdentifiers)
            #expect(picker.sectionSwitch(for: first)?.state == .on)
            #expect(picker.sectionSwitch(for: second)?.state == .off)
        }

        @Test("turning a switch on or off shows or hides that section")
        func switchingShowsAndHidesASection() throws {
            let (group, sectionIdentifiers) = try largestGroup()
            let second = try #require(sectionIdentifiers.dropFirst().first)
            let recorder = VisibilityRecorder(showing: [])
            let picker = DashboardSectionPickerViewController(group: group, visibility: recorder.visibility)
            _ = picker.view
            let toggle = try #require(picker.sectionSwitch(for: second))

            toggle.performClick(nil)
            #expect(recorder.showing == [second])
            #expect(toggle.state == .on)

            toggle.performClick(nil)
            #expect(recorder.showing.isEmpty)
            #expect(toggle.state == .off)
        }

        @Test("a long list keeps a fixed height and scrolls")
        func aLongListScrollsWithinAFixedHeight() throws {
            let (group, sectionIdentifiers) = try largestGroup()
            try #require(sectionIdentifiers.count >= 12, "the largest group is long enough to overflow")
            let picker = DashboardSectionPickerViewController(group: group, visibility: VisibilityRecorder(showing: []).visibility)
            let scrollView = try #require(picker.view as? NSScrollView)
            scrollView.layoutSubtreeIfNeeded()

            #expect(picker.preferredContentSize.height == 440)
            let documentHeight = try #require(scrollView.documentView?.fittingSize.height)
            #expect(documentHeight > scrollView.contentView.bounds.height)
        }

        @Test("a row's summary puts the section's values on one line and skips what text cannot show")
        func summaryJoinsTheValuesOnOneLine() {
            let section = AttributesSection()
            section.attributes = [
                attribute(.bool, NSNumber(value: true)),
                attribute(.customObject, NSArray()),
                attribute(.double, NSNumber(value: 2)),
            ]
            #expect(DashboardSectionPickerViewController.summary(of: section) == "YES · 2")
        }
    }
}
