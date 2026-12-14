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
        private func withScratchLayoutAsync(_ body: (FloatingInspectorPanelLayout) async throws -> Void) async throws {
            let suiteName = "FloatingInspectorTests-\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: suiteName))
            defer { defaults.removePersistentDomain(forName: suiteName) }
            try await body(FloatingInspectorPanelLayout(defaults: defaults))
        }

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

                layout.resize(by: 1000, containerWidth: 1600, leadingCover: 0)
                #expect(layout.width == 640, "never wider than the maximum")

                layout.resize(by: -1000, containerWidth: 1600, leadingCover: 0)
                #expect(layout.width == 260, "never narrower than the minimum")

                // 700 wide: 320 stay for the preview and 20 for the margins.
                layout.resize(by: 1000, containerWidth: 700, leadingCover: 0)
                #expect(layout.width == 360)

                #expect(FloatingInspectorPanelLayout(defaults: defaults).width == 360, "the width is remembered")
            }
        }

        @Test("the card column keeps 10 pt from the trailing edge and the title bar and reaches the bottom")
        func panelFrameKeepsMarginsAndReachesBottom() throws {
            try withScratchLayout { layout, _ in
                let frame = layout.panelFrame(inBounds: CGRect(x: 0, y: 0, width: 1200, height: 800), topInset: 52, leadingCover: 0)
                #expect(frame == CGRect(x: 850, y: 62, width: 350, height: 738))
                #expect(layout.trailingObstructionWidth(containerWidth: 1200, leadingCover: 0) == 360)
            }
        }

        @Test("a hidden card column sits past the trailing edge and covers nothing")
        func hiddenPanelSitsPastTrailingEdge() throws {
            try withScratchLayout { layout, defaults in
                layout.toggleVisibility()

                let frame = layout.panelFrame(inBounds: CGRect(x: 0, y: 0, width: 1200, height: 800), topInset: 52, leadingCover: 0)
                #expect(frame.minX == 1210)
                #expect(layout.trailingObstructionWidth(containerWidth: 1200, leadingCover: 0) == 0)
                #expect(FloatingInspectorPanelLayout(defaults: defaults).isVisible == false, "the choice is remembered")
            }
        }

        @Test("dragging leaves the preview its room beside the sidebar")
        func resizeLeavesThePreviewItsRoomBesideTheSidebar() throws {
            try withScratchLayout { layout, _ in
                // 1200 wide, 350 under the sidebar: 320 for the preview and
                // 20 for the margins leave 510.
                layout.resize(by: 1000, containerWidth: 1200, leadingCover: 350)
                #expect(layout.width == 510)
            }
        }

        @Test("too little room narrows the cards for now and keeps their width for later")
        func shrinkingRoomNarrowsTheCardsWithoutForgettingTheirWidth() throws {
            try withScratchLayout { layout, _ in
                layout.resize(by: 1000, containerWidth: 2000, leadingCover: 0)
                #expect(layout.width == 640)

                // 1000 wide, 350 under the sidebar: 310 left for the cards.
                let narrowBounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
                #expect(layout.panelFrame(inBounds: narrowBounds, topInset: 52, leadingCover: 350) == CGRect(x: 680, y: 62, width: 320, height: 738))
                #expect(layout.trailingObstructionWidth(containerWidth: 1000, leadingCover: 350) == 330)
                #expect(layout.width == 640, "the remembered width stays")

                let wideBounds = CGRect(x: 0, y: 0, width: 2000, height: 800)
                #expect(layout.panelFrame(inBounds: wideBounds, topInset: 52, leadingCover: 0).width == 650)
            }
        }

        @Test("dragging wider while the cards are narrowed for now keeps their remembered width")
        func draggingWiderWhileNarrowedKeepsTheRememberedWidth() throws {
            try withScratchLayout { layout, _ in
                layout.resize(by: 1000, containerWidth: 2000, leadingCover: 0)
                #expect(layout.width == 640)

                // Shown at 310 beside a 350 sidebar in 1000: already as wide
                // as the room allows.
                layout.resize(by: 50, containerWidth: 1000, leadingCover: 350)
                #expect(layout.width == 640, "a drag that changes nothing on screen keeps the width")

                layout.resize(by: -20, containerWidth: 1000, leadingCover: 350)
                #expect(layout.width == 290, "a narrower drag starts from what is shown")
            }
        }

        @Test("hiding the cards takes the keys from a field inside them")
        func hidingTheCardsTakesTheKeysFromTheirSearchField() throws {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
            let cardsView = NSView(frame: CGRect(x: 200, y: 0, width: 200, height: 300))
            let searchField = NSSearchField(frame: CGRect(x: 10, y: 10, width: 180, height: 22))
            cardsView.addSubview(searchField)
            let otherField = NSTextField(frame: CGRect(x: 10, y: 10, width: 180, height: 22))
            let contentView = try #require(window.contentView)
            contentView.addSubview(cardsView)
            contentView.addSubview(otherField)

            window.makeFirstResponder(otherField)
            window.resignFirstResponder(ifWithin: cardsView)
            #expect((window.firstResponder as? NSView)?.isDescendant(of: otherField) == true, "a field elsewhere keeps the keys")

            window.makeFirstResponder(searchField)
            #expect((window.firstResponder as? NSView)?.isDescendant(of: cardsView) == true)
            window.resignFirstResponder(ifWithin: cardsView)
            #expect(window.firstResponder === window)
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

        @Test(
            "a property other than a controller's view is shown as a member",
            arguments: [
                ("(NSButton *).cell", "NSButton", "cell"),
                ("(NSWindowController *).window", "NSWindowController", "window"),
            ]
        )
        func relationParseTreatsOtherPropertiesAsMembers(text: String, hostClassName: String, memberName: String) {
            let relation = DashboardAttributeRelationView.parse(text)
            #expect(relation.hostClassName == hostClassName)
            #expect(relation.memberName == memberName)
            #expect(relation.isControllerView == false, "only `.view` makes the object the host's view")
        }

        @Test("text in no known form is kept whole as the host")
        func relationParseKeepsUnknownTextWhole() {
            let relation = DashboardAttributeRelationView.parse("retained by an autorelease pool")
            #expect(relation.hostClassName == "retained by an autorelease pool")
            #expect(relation.memberName.isEmpty)
            #expect(relation.isControllerView == false)
        }

        // MARK: - Dashboard

        private func layerItem(oid: UInt) -> DisplayItem {
            let layerObject = InspectedObject()
            layerObject.oid = oid
            layerObject.classChainList = ["CALayer", "NSObject"]
            let item = DisplayItem()
            item.nodeKind = .layer
            item.layerObject = layerObject
            item.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
            item.bounds = item.frame
            item.alpha = 1
            let group = AttributesGroup()
            group.identifier = AttributesGroup.Identifier.class
            group.attrSections = []
            item.attributesGroupList = [group]
            return item
        }

        /// A read-mode data source over `items`, with preferences of its own.
        private func readDataSource(_ items: [DisplayItem]) -> ReadHierarchyDataSource {
            let hierarchyInfo = HierarchyInfo()
            hierarchyInfo.displayItems = items
            let file = HierarchyFile()
            file.hierarchyInfo = hierarchyInfo
            return ReadHierarchyDataSource(file: file, preferenceManager: PreferenceManager())
        }

        private func firstSubview<ViewType: NSView>(of type: ViewType.Type, in view: NSView) -> ViewType? {
            for subview in view.subviews {
                if let match = subview as? ViewType {
                    return match
                }
                if let match = firstSubview(of: type, in: subview) {
                    return match
                }
            }
            return nil
        }

        private func labelTexts(in view: NSView) -> [String] {
            view.subviews.flatMap { subview -> [String] in
                guard !subview.isHidden else { return [] }
                let own = (subview as? NSTextField).map { [$0.stringValue] } ?? []
                return own + labelTexts(in: subview)
            }
        }

        @Test("the object card stays hidden while the attribute search shows its results")
        func objectCardStaysHiddenWhileSearchingAttributes() async throws {
            let item = layerItem(oid: 1)
            let dataSource = readDataSource([item])
            let dashboard = DashboardViewController(readDataSource: dataSource)
            dashboard.view.frame = CGRect(x: 0, y: 0, width: 360, height: 800)
            dataSource.selectedItem = item
            let objectCard = try #require(firstSubview(of: DashboardObjectCardView.self, in: dashboard.view))
            // The selection renders on a later main-queue turn.
            #expect(await waitUntil { !objectCard.isHidden && labelTexts(in: objectCard).contains("CALayer") })

            let header = try #require(firstSubview(of: DashboardHeaderView.self, in: dashboard.view))
            header.isActive = true
            #expect(objectCard.isHidden)

            // A refresh or a section shown elsewhere reloads the cards.
            dashboard.reloadCurrentDisplayItem()
            #expect(objectCard.isHidden, "the card would cover the first search results")
            header.isActive = false
            #expect(!objectCard.isHidden)
            withExtendedLifetime(dataSource) {}
        }

        @Test("the object card follows a node taken out of the preview elsewhere")
        func objectCardFollowsPreviewRemovalMadeElsewhere() async throws {
            let item = layerItem(oid: 1)
            let dataSource = readDataSource([item])
            let dashboard = DashboardViewController(readDataSource: dataSource)
            dashboard.view.frame = CGRect(x: 0, y: 0, width: 360, height: 800)
            dataSource.selectedItem = item
            let objectCard = try #require(firstSubview(of: DashboardObjectCardView.self, in: dashboard.view))
            // The selection renders on a later main-queue turn.
            #expect(await waitUntil { !objectCard.isHidden && labelTexts(in: objectCard).contains("CALayer") })
            let notInPreview = NSLocalizedString("Not in Preview", comment: "")
            let wasOutOfPreview = item.noPreview
            #expect(labelTexts(in: objectCard).contains(notInPreview) == wasOutOfPreview)

            // As the hierarchy's and the preview's context menus do.
            item.noPreview = !wasOutOfPreview
            dataSource.itemDidChangeNoPreview.send()
            #expect(await waitUntil { labelTexts(in: objectCard).contains(notInPreview) == !wasOutOfPreview })
            withExtendedLifetime(dataSource) {}
        }

        @Test("the object card shows for a node that has no attribute groups yet")
        func objectCardShowsForANodeWithoutAttributeGroups() async throws {
            let item = layerItem(oid: 1)
            item.attributesGroupList = nil
            let dataSource = readDataSource([item])
            let dashboard = DashboardViewController(readDataSource: dataSource)
            dashboard.view.frame = CGRect(x: 0, y: 0, width: 360, height: 800)
            dataSource.selectedItem = item
            let objectCard = try #require(firstSubview(of: DashboardObjectCardView.self, in: dashboard.view))
            #expect(await waitUntil { labelTexts(in: objectCard).contains("CALayer") })
            #expect(!objectCard.isHiddenOrHasHiddenAncestor, "the card does not depend on the attribute groups")
            withExtendedLifetime(dataSource) {}
        }

        @Test("deleting the last character of the attribute search keeps the field's keys")
        func deletingTheLastCharacterKeepsTheSearchFieldFocused() async throws {
            let item = layerItem(oid: 1)
            let dataSource = readDataSource([item])
            let dashboard = DashboardViewController(readDataSource: dataSource)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 360, height: 800), styleMask: [.titled], backing: .buffered, defer: true)
            window.contentViewController = dashboard
            dataSource.selectedItem = item
            let header = try #require(firstSubview(of: DashboardHeaderView.self, in: dashboard.view))
            let searchField = try #require(firstSubview(of: NSSearchField.self, in: header))
            window.makeFirstResponder(searchField)
            let fieldEditor = try #require(searchField.currentEditor() as? NSTextView)

            fieldEditor.insertText("fra", replacementRange: NSRange(location: NSNotFound, length: 0))
            #expect(header.isActive)
            for _ in 0 ..< 3 {
                fieldEditor.deleteBackward(nil)
            }
            #expect(searchField.stringValue.isEmpty)
            #expect((window.firstResponder as? NSView)?.isDescendant(of: searchField) == true, "the next key would go to the window")

            fieldEditor.insertText("b", replacementRange: NSRange(location: NSNotFound, length: 0))
            #expect(header.isActive, "typing again searches again")
            withExtendedLifetime(dataSource) {}
        }

        @Test("the object card shows unusable geometry without crashing")
        func objectCardSurvivesUnusableGeometry() async throws {
            let item = layerItem(oid: 1)
            // A malformed or imported file can carry these; the Server
            // filters them, a file need not.
            item.frame = CGRect(x: CGFloat.infinity, y: 1e300, width: CGFloat.infinity, height: 12)
            item.alpha = Float.nan
            let dataSource = readDataSource([item])
            let dashboard = DashboardViewController(readDataSource: dataSource)
            dashboard.view.frame = CGRect(x: 0, y: 0, width: 360, height: 800)
            dataSource.selectedItem = item
            let objectCard = try #require(firstSubview(of: DashboardObjectCardView.self, in: dashboard.view))
            #expect(await waitUntil { labelTexts(in: objectCard).contains("CALayer") })
            #expect(labelTexts(in: objectCard).contains("— × 12"))
            withExtendedLifetime(dataSource) {}
        }

        @Test("the object card's Preview button works in a read window")
        func previewButtonWorksInReadWindows() async throws {
            let item = layerItem(oid: 1)
            let dataSource = readDataSource([item])
            let dashboard = DashboardViewController(readDataSource: dataSource)
            dashboard.view.frame = CGRect(x: 0, y: 0, width: 360, height: 800)
            dataSource.selectedItem = item
            let objectCard = try #require(firstSubview(of: DashboardObjectCardView.self, in: dashboard.view))
            #expect(await waitUntil { labelTexts(in: objectCard).contains("CALayer") })
            let previewTitle = NSLocalizedString("Preview", comment: "")
            let previewButton = try #require(buttons(in: objectCard).first { $0.title == previewTitle })
            // The hierarchy's context menu takes a node out of a file's
            // preview too.
            #expect(previewButton.isEnabled)
            withExtendedLifetime(dataSource) {}
        }

        private func buttons(in view: NSView) -> [NSButton] {
            view.subviews.flatMap { subview -> [NSButton] in
                ((subview as? NSButton).map { [$0] } ?? []) + buttons(in: subview)
            }
        }

        @Test("leaving the attribute search field ends the search, so the preview takes clicks again")
        func leavingTheSearchFieldEndsTheAttributeSearch() async throws {
            let item = layerItem(oid: 1)
            let dataSource = readDataSource([item])
            let dashboard = DashboardViewController(readDataSource: dataSource)
            dashboard.view.frame = CGRect(x: 0, y: 0, width: 360, height: 800)
            dataSource.selectedItem = item
            let header = try #require(firstSubview(of: DashboardHeaderView.self, in: dashboard.view))
            let searchField = try #require(firstSubview(of: NSSearchField.self, in: header))

            searchField.stringValue = "frame"
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: searchField)
            #expect(header.isActive)
            #expect(dataSource.shouldAvoidChangingPreviewSelectionDueToDashboardSearch)

            // A click in the preview takes the focus from the field.
            NotificationCenter.default.post(name: NSControl.textDidEndEditingNotification, object: searchField)
            #expect(!header.isActive)
            #expect(await waitUntil { !dataSource.shouldAvoidChangingPreviewSelectionDueToDashboardSearch }, "the preview would ignore every click")
            withExtendedLifetime(dataSource) {}
        }

        @Test("a collapsed card hides its sections instead of drawing them over the cards below")
        func collapsedCardHidesItsSections() throws {
            // Read only: a section the user's settings show on the card.
            let shownSections = DashboardBlueprint.groupIdentifiers.compactMap { group -> (AttributesGroup.Identifier, AttributesSection.Identifier)? in
                guard let section = DashboardBlueprint.sectionIdentifiers(in: group)?.first(where: { PreferenceManager.shared.isSectionShowing($0) }) else {
                    return nil
                }
                return (group, section)
            }
            let (groupIdentifier, sectionIdentifier) = try #require(shownSections.first)
            let attribute = InspectedAttribute()
            attribute.identifier = DashboardBlueprint.attributeIdentifiers(in: sectionIdentifier)?.first
            attribute.attrType = .double
            attribute.value = NSNumber(value: 1)
            let section = AttributesSection()
            section.identifier = sectionIdentifier
            section.attributes = [attribute]
            let group = AttributesGroup()
            group.identifier = groupIdentifier
            group.attrSections = [section]

            let card = DashboardCardView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
            card.attrGroup = group
            card.render()
            card.layoutSubtreeIfNeeded()
            let sectionViews = card.subviews.compactMap { $0 as? DashboardSectionView }
            try #require(!sectionViews.isEmpty)
            #expect(sectionViews.allSatisfy { !$0.isHidden })

            card.isCollapsed = true
            card.setFrameSize(card.sizeThatFits(NSSize(width: 320, height: CGFloat.greatestFiniteMagnitude)))
            card.layoutSubtreeIfNeeded()
            #expect(card.frame.height == 44)
            #expect(sectionViews.allSatisfy { $0.isHidden }, "the card does not clip, so its sections would show below it")

            card.isCollapsed = false
            card.setFrameSize(card.sizeThatFits(NSSize(width: 320, height: CGFloat.greatestFiniteMagnitude)))
            card.layoutSubtreeIfNeeded()
            #expect(sectionViews.allSatisfy { !$0.isHidden })
        }

        @Test("showing the remove buttons lays the cards out again at once, as they can wrap a row")
        func showingRemoveButtonsRelaysTheCards() async throws {
            // A section of two attributes, shown as two checkboxes. Read only:
            // the card shows a section only when the user's settings do.
            let specialGroups: Set<AttributesGroup.Identifier> = [.class, .relation]
            let candidates = DashboardBlueprint.groupIdentifiers.filter { !specialGroups.contains($0) }.flatMap { group in
                (DashboardBlueprint.sectionIdentifiers(in: group) ?? []).map { (group, $0) }
            }
            let (groupIdentifier, sectionIdentifier) = try #require(candidates.first { _, section in
                DashboardBlueprint.attributeIdentifiers(in: section)?.count == 2 && PreferenceManager.shared.isSectionShowing(section)
            })
            let attributes = (DashboardBlueprint.attributeIdentifiers(in: sectionIdentifier) ?? []).map { identifier in
                let attribute = InspectedAttribute()
                attribute.identifier = identifier
                attribute.attrType = .bool
                attribute.value = NSNumber(value: true)
                return attribute
            }
            let section = AttributesSection()
            section.identifier = sectionIdentifier
            section.attributes = attributes
            let group = AttributesGroup()
            group.identifier = groupIdentifier
            group.attrSections = [section]
            let item = layerItem(oid: 1)
            item.attributesGroupList = [group]
            let dataSource = readDataSource([item])
            let dashboard = DashboardViewController(readDataSource: dataSource)
            // In a window, as in the app: outside one, AppKit lays out every
            // view whether or not it was asked to.
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 900), styleMask: [.titled, .resizable], backing: .buffered, defer: true)
            window.contentViewController = dashboard
            dataSource.selectedItem = item
            let card = try #require(await waitForCard(of: groupIdentifier, in: dashboard))
            dashboard.view.layoutSubtreeIfNeeded()

            // Just wide enough for the two checkboxes side by side.
            let sectionView = try #require(card.subviews.compactMap { $0 as? DashboardSectionView }.first)
            let checkboxes = sectionView.subviews.compactMap { $0 as? DashboardAttributeView }.filter { !$0.isHidden }
            try #require(checkboxes.count == 2, "\(sectionIdentifier.rawValue): \(sectionView.subviews.map { String(describing: type(of: $0)) + ($0.isHidden ? "(hidden)" : "") })")
            let rowWidth = checkboxes.map { $0.sizeThatFits(DashboardMetrics.maxSize).width }.reduce(0, +) + DashboardMetrics.attrItemHorInterspace
            window.setContentSize(NSSize(width: rowWidth + 4 + 14 * 2 + FloatingInspectorPanelLayout.margin, height: 900))
            window.layoutIfNeeded()
            try #require(checkboxes[0].frame.minY == checkboxes[1].frame.minY, "the checkboxes share a row without the buttons")
            let heightBefore = card.frame.height

            card.setSectionManageButtonsVisible(true)
            window.layoutIfNeeded()

            let fittingHeight = card.sizeThatFits(NSSize(width: card.frame.width, height: CGFloat.greatestFiniteMagnitude)).height
            #expect(fittingHeight > heightBefore, "the buttons wrap the checkboxes onto two rows")
            #expect(card.frame.height == fittingHeight, "a card left at its old height overlaps its own rows")
            withExtendedLifetime((dataSource, window)) {}
        }

        private func waitForCard(of group: AttributesGroup.Identifier, in dashboard: DashboardViewController) async -> DashboardCardView? {
            var card: DashboardCardView?
            _ = await waitUntil {
                card = allSubviews(of: dashboard.view).compactMap { $0 as? DashboardCardView }.first { $0.attrGroup?.identifier == group && !$0.isHidden }
                return card != nil
            }
            return card
        }

        private func allSubviews(of view: NSView) -> [NSView] {
            view.subviews + view.subviews.flatMap(allSubviews(of:))
        }

        /// A live data source over `items`, with preferences of its own.
        private func staticDataSource(_ items: [DisplayItem]) -> StaticHierarchyDataSource {
            let dataSource = StaticHierarchyDataSource(preferenceManager: PreferenceManager())
            let info = HierarchyInfo()
            info.appInfo = InspectedAppInfo()
            info.appInfo?.screenScale = 2
            info.displayItems = items
            dataSource.reload(with: info, keepState: false)
            return dataSource
        }

        /// A Class group holding one string attribute; a layer node gets
        /// its blueprint groups in one of these.
        private func classGroup(value: String) -> AttributesGroup {
            let attribute = InspectedAttribute()
            attribute.identifier = InspectedAttribute.Identifier.Class.Class.class
            attribute.attrType = .nsString
            attribute.value = value
            let section = AttributesSection()
            section.identifier = AttributesSection.Identifier.Class.class
            section.attributes = [attribute]
            let group = AttributesGroup()
            group.identifier = AttributesGroup.Identifier.class
            group.attrSections = [section]
            return group
        }

        @Test("selecting a node whose details are on their way keeps the cards until they arrive")
        func newSelectionKeepsTheCardsUntilItsDetailsArrive() async throws {
            let first = layerItem(oid: 1)
            first.attributesGroupList = [classGroup(value: "First")]
            // A refresh brings a displayed row no blueprint groups; selecting
            // it asks for them.
            let second = layerItem(oid: 2)
            second.layerObject?.classChainList = ["CAShapeLayer", "CALayer", "NSObject"]
            second.attributesGroupList = []
            let dataSource = staticDataSource([first, second])
            let dashboard = DashboardViewController(staticDataSource: dataSource)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 900), styleMask: [.titled, .resizable], backing: .buffered, defer: true)
            window.contentViewController = dashboard
            dataSource.selectedItem = first
            let card = try #require(await waitForCard(of: .class, in: dashboard))
            let objectCard = try #require(firstSubview(of: DashboardObjectCardView.self, in: dashboard.view))
            dashboard.view.layoutSubtreeIfNeeded()
            let heightBefore = card.frame.height

            dataSource.selectedItem = second
            // The object card follows the selection at once.
            #expect(await waitUntil { labelTexts(in: objectCard).contains("CAShapeLayer") })
            try await Task.sleep(for: .milliseconds(100))
            dashboard.view.layoutSubtreeIfNeeded()
            #expect(!card.isHidden, "the cards would vanish and come back once the details arrive")
            #expect(card.frame.height == heightBefore)
            // The values are the previous node's: they take no clicks.
            let container = try #require(card.superview)
            let cardCentre = container.convert(NSPoint(x: card.frame.midX, y: card.frame.midY), to: container.superview)
            #expect(container.hitTest(cardCentre) == nil)

            let detail = DisplayItemDetail()
            detail.displayItemOid = 2
            detail.attributesGroupList = [classGroup(value: "Second")]
            dataSource.modify(with: detail)
            #expect(await waitUntil { card.attrGroup === second.attributesGroupList?.first })
            dashboard.view.layoutSubtreeIfNeeded()
            #expect(!card.isHidden)
            #expect(container.hitTest(cardCentre) != nil, "the new node's values take clicks again")
            withExtendedLifetime((dataSource, window)) {}
        }

        @Test("the kept cards go once the details are late")
        func keptCardsGoWhenTheDetailsAreLate() async throws {
            let first = layerItem(oid: 1)
            first.attributesGroupList = [classGroup(value: "First")]
            let second = layerItem(oid: 2)
            second.attributesGroupList = []
            let dataSource = staticDataSource([first, second])
            let dashboard = DashboardViewController(staticDataSource: dataSource)
            dashboard.attributeGroupsWaitLimit = .milliseconds(50)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 900), styleMask: [.titled, .resizable], backing: .buffered, defer: true)
            window.contentViewController = dashboard
            dataSource.selectedItem = first
            let card = try #require(await waitForCard(of: .class, in: dashboard))

            dataSource.selectedItem = second
            #expect(await waitUntil { card.isHidden }, "the previous node's values would stay under the new node")
            withExtendedLifetime((dataSource, window)) {}
        }

        // MARK: - More Sections button

        /// A card of a group with several sections, so it offers the hidden
        /// ones, filling a window placed off every screen: the drawer opens
        /// beside that window, so off screen too. Read only: the card shows a
        /// section only when the user's settings do.
        private func cardOfferingHiddenSections() throws -> (card: DashboardCardView, moreButton: NSButton, window: NSWindow) {
            let specialGroups: Set<AttributesGroup.Identifier> = [.class, .relation, .userCustom]
            let groupIdentifier = try #require(DashboardBlueprint.groupIdentifiers.first { group in
                !specialGroups.contains(group) && (DashboardBlueprint.sectionIdentifiers(in: group)?.count ?? 0) >= 2
            })
            let group = AttributesGroup()
            group.identifier = groupIdentifier
            group.attrSections = (DashboardBlueprint.sectionIdentifiers(in: groupIdentifier) ?? []).map { sectionIdentifier in
                let attribute = InspectedAttribute()
                attribute.identifier = DashboardBlueprint.attributeIdentifiers(in: sectionIdentifier)?.first
                attribute.attrType = .double
                attribute.value = NSNumber(value: 1)
                let section = AttributesSection()
                section.identifier = sectionIdentifier
                section.attributes = [attribute]
                return section
            }
            let window = NSWindow(contentRect: CGRect(x: -30000, y: -30000, width: 400, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
            let card = DashboardCardView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
            window.contentView = card
            card.attrGroup = group
            card.render()
            card.layoutSubtreeIfNeeded()
            let moreButtonDescription = NSLocalizedString("More Sections", comment: "Floating inspector: offers the card's hidden sections")
            let moreButton = try #require(buttons(in: card).first { $0.image?.accessibilityDescription == moreButtonDescription && !$0.isHidden })
            return (card, moreButton, window)
        }

        /// What the card's tracking area sends when the pointer crosses its
        /// edge.
        private func pointerCrossing(_ type: NSEvent.EventType, into window: NSWindow) throws -> NSEvent {
            try #require(NSEvent.enterExitEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        }

        /// Opens the card's drawer with its More Sections button and waits
        /// for the drawer to slide out.
        private func openDrawer(of card: DashboardCardView, with moreButton: NSButton) async throws {
            moreButton.performClick(nil)
            try #require(card.subviews.contains { ($0 as? DashboardSectionView)?.manageState == .canRemove }, "an open drawer puts remove buttons on the card")
            try await Task.sleep(for: .milliseconds(400))
        }

        /// Waits for the card's drawer to have closed, then for the button's
        /// fade.
        private func waitForDrawerToClose(of card: DashboardCardView) async throws {
            try #require(await waitUntil { !card.subviews.contains { ($0 as? DashboardSectionView)?.manageState == .canRemove } })
            try await Task.sleep(for: .milliseconds(300))
        }

        @Test("closing the drawer with the More Sections button keeps the button while the pointer is still on the card")
        func moreButtonStaysAfterItsDrawerClosesUnderThePointer() async throws {
            let (card, moreButton, window) = try cardOfferingHiddenSections()
            try card.mouseEntered(with: pointerCrossing(.mouseEntered, into: window))
            try #require(await waitUntil { moreButton.alphaValue == 1 }, "the button fades in under the pointer")

            try await openDrawer(of: card, with: moreButton)
            moreButton.performClick(nil)
            try await waitForDrawerToClose(of: card)

            #expect(moreButton.alphaValue == 1, "an invisible button would still open the drawer where it sits")
            withExtendedLifetime(window) {}
        }

        @Test("the More Sections button goes with its drawer once the pointer has left the card")
        func moreButtonGoesWithItsDrawerOnceThePointerHasLeft() async throws {
            let (card, moreButton, window) = try cardOfferingHiddenSections()
            try card.mouseEntered(with: pointerCrossing(.mouseEntered, into: window))
            try await openDrawer(of: card, with: moreButton)

            try card.mouseExited(with: pointerCrossing(.mouseExited, into: window))
            try await Task.sleep(for: .milliseconds(300))
            #expect(moreButton.alphaValue == 1, "the button closes the open drawer again")

            // A click on the preview closes the drawer.
            UserActionManager.sharedInstance().send(.previewOperation)
            try await waitForDrawerToClose(of: card)

            #expect(moreButton.alphaValue == 0)
            withExtendedLifetime(window) {}
        }

        // MARK: - Scrolling

        /// A scroll view that counts the scroll events reaching it instead of
        /// scrolling.
        private final class ScrollEventCountingScrollView: NSScrollView {
            var receivedEventCount = 0

            override func scrollWheel(with _: NSEvent) {
                receivedEventCount += 1
            }
        }

        @Test(
            "scrolling over a value that has nothing more to scroll scrolls the cards",
            arguments: [InspectedAttribute.ValueType.nsString, .json]
        )
        func scrollingOverAValueScrollsTheCards(valueType: InspectedAttribute.ValueType) throws {
            let attribute = InspectedAttribute()
            attribute.attrType = valueType
            attribute.value = valueType == .json ? "{\"key\": 1}" : "identity"
            let attributeViewClass = try #require(DashboardSectionView.attrViewClass(for: valueType, identifier: nil))
            let attributeView = attributeViewClass.init(frame: CGRect(x: 20, y: 20, width: 300, height: 40))
            attributeView.attribute = attribute

            // In a window that is never shown, inside a scroll view standing
            // in for the cards'.
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: .borderless, backing: .buffered, defer: false)
            let cardsScrollView = ScrollEventCountingScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
            let documentView = BaseView(frame: CGRect(x: 0, y: 0, width: 400, height: 2000))
            cardsScrollView.documentView = documentView
            documentView.addSubview(attributeView)
            window.contentView = cardsScrollView
            attributeView.layoutSubtreeIfNeeded()

            let pointedView = try #require(attributeView.hitTest(NSPoint(x: attributeView.frame.midX, y: attributeView.frame.midY)))
            // One notch of a mouse wheel, scrolling down.
            let wheelEvent = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: -1, wheel2: 0, wheel3: 0).flatMap(NSEvent.init(cgEvent:)))
            pointedView.scrollWheel(with: wheelEvent)

            #expect(cardsScrollView.receivedEventCount == 1, "\(type(of: pointedView)) kept the event")
            withExtendedLifetime(window) {}
        }

        // MARK: - Windows

        /// A read window over one node, in a window that is never ordered in.
        private func readWindow(panelLayout: FloatingInspectorPanelLayout) -> (window: NSWindow, viewController: ReadViewController) {
            let hierarchyInfo = HierarchyInfo()
            hierarchyInfo.displayItems = [layerItem(oid: 1)]
            let file = HierarchyFile()
            file.hierarchyInfo = hierarchyInfo
            let viewController = ReadViewController(file: file, preferenceManager: PreferenceManager(), panelLayout: panelLayout)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1200, height: 800), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
            window.contentViewController = viewController
            window.layoutIfNeeded()
            return (window, viewController)
        }

        @Test("hiding the cards in one window takes the keys from the cards in every window")
        func hidingTheCardsTakesTheKeysInEveryWindow() async throws {
            try await withScratchLayoutAsync { panelLayout in
                let first = readWindow(panelLayout: panelLayout)
                let second = readWindow(panelLayout: panelLayout)
                let secondSearchField = try #require(firstSubview(of: DashboardHeaderView.self, in: second.viewController.view).flatMap { firstSubview(of: NSSearchField.self, in: $0) })
                second.window.makeFirstResponder(secondSearchField)
                #expect((second.window.firstResponder as? NSView)?.isDescendant(of: secondSearchField) == true)

                first.viewController.toggleInspectorPanel()
                #expect(!panelLayout.isVisible)
                #expect(await waitUntil { (second.window.firstResponder as? NSView)?.isDescendant(of: secondSearchField) != true })
                withExtendedLifetime((first, second)) {}
            }
        }

        // MARK: - Sidebar

        @available(macOS 26, *)
        @Test("focusing a node clears and disables the sidebar's filter field")
        func focusingClearsAndDisablesTheSidebarFilter() async throws {
            let child = layerItem(oid: 2)
            let root = layerItem(oid: 1)
            root.subitems = [child]
            let dataSource = readDataSource([root])
            let hierarchyController = ReadHierarchyController(dataSource: dataSource)
            let splitViewController = InspectorSplitViewController(hierarchyController: hierarchyController, contentView: NSView())
            // Never ordered in: the split view controller stores the sidebar
            // width only after it appears.
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
            window.contentViewController = splitViewController
            window.layoutIfNeeded()
            let accessory = try #require(splitViewController.splitViewItems.first?.bottomAlignedAccessoryViewControllers.first)
            let searchField = try #require(firstSubview(of: NSSearchField.self, in: accessory.view) ?? (accessory.view as? NSSearchField))

            searchField.stringValue = "CALayer"
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: searchField)
            dataSource.focus(child)
            #expect(dataSource.state == .focus)

            #expect(searchField.stringValue.isEmpty, "the filter text would end the focus once cleared")
            #expect(!searchField.isEnabled, "typing would switch from focus to search")
            // The filter runs 0.5 s after the last change.
            try await Task.sleep(for: .milliseconds(700))
            #expect(dataSource.state == .focus, "clearing the field must not end the focus")
            withExtendedLifetime((window, hierarchyController)) {}
        }

        @available(macOS 26, *)
        @Test("the Filter command shows a collapsed sidebar and its filter field")
        func filterCommandRevealsACollapsedSidebar() async throws {
            let dataSource = readDataSource([layerItem(oid: 1)])
            let hierarchyController = ReadHierarchyController(dataSource: dataSource)
            let splitViewController = InspectorSplitViewController(hierarchyController: hierarchyController, contentView: NSView())
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
            window.contentViewController = splitViewController
            window.layoutIfNeeded()
            let sidebarItem = try #require(splitViewController.splitViewItems.first)
            let accessory = try #require(sidebarItem.bottomAlignedAccessoryViewControllers.first)
            let searchField = try #require(firstSubview(of: NSSearchField.self, in: accessory.view) ?? (accessory.view as? NSSearchField))
            sidebarItem.isCollapsed = true

            hierarchyController.hierarchyView.activateSearchBar()
            #expect(!sidebarItem.isCollapsed)
            #expect((window.firstResponder as? NSView)?.isDescendant(of: searchField) == true)
            withExtendedLifetime((window, hierarchyController)) {}
        }

        @available(macOS 26, *)
        @Test("the focus tip centres on the content once the sidebar is collapsed")
        func focusTipIgnoresACollapsedSidebar() async throws {
            let child = layerItem(oid: 2)
            let root = layerItem(oid: 1)
            root.subitems = [child]
            let hierarchyInfo = HierarchyInfo()
            hierarchyInfo.displayItems = [root]
            let file = HierarchyFile()
            file.hierarchyInfo = hierarchyInfo
            let readViewController = ReadViewController(file: file, preferenceManager: PreferenceManager())
            // Never ordered in, so nothing stores the sidebar width.
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1200, height: 800), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
            window.contentViewController = readViewController
            window.layoutIfNeeded()
            let splitViewController = try #require(readViewController.children.compactMap { $0 as? InspectorSplitViewController }.first)
            let sidebarItem = try #require(splitViewController.splitViewItems.first)

            // A collapsed sidebar's view keeps its width.
            sidebarItem.isCollapsed = true
            readViewController.hierarchyDataSource.focus(child)
            let focusTip = try #require(firstSubview(of: YellowTipsView.self, in: readViewController.view))
            #expect(await waitUntil { !focusTip.isHidden })
            readViewController.view.needsLayout = true
            readViewController.view.layoutSubtreeIfNeeded()

            let contentWidth = readViewController.view.bounds.width
            let cardsWidth = FloatingInspectorPanelLayout.shared.trailingObstructionWidth(containerWidth: contentWidth, leadingCover: 0)
            #expect(abs(focusTip.frame.midX - (contentWidth - cardsWidth) / 2) < 1)
            withExtendedLifetime(window) {}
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
