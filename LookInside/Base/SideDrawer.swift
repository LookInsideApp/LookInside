//
//  SideDrawer.swift
//  LookInside
//
//  A drawer that slides out of a window's trailing edge, ported to Swift
//  from NSModernDrawer in AppKitPlus (by the same author) and kept to what
//  the dashboard uses: the trailing edge, the slide out from behind the
//  window, a Liquid Glass background from macOS 26 (the inspector material
//  before), following the window as it moves and resizes, and a callback
//  once it has closed. It floats beside the window like the inspector's
//  cards: a gap from the window, margins above and below, every corner
//  round.
//

import AppKit

@MainActor
final class SideDrawer {
    enum State {
        case closed
        case opening
        case open
        case closing
    }

    private static let animationDuration: TimeInterval = 0.25
    /// As round as the inspector's cards.
    private static let cornerRadius: CGFloat = 20
    /// Between the window's trailing edge and the drawer.
    static let gap: CGFloat = 8
    /// Below the window's title bar, as the cards start, and above its
    /// bottom edge.
    static let verticalMargin: CGFloat = 10

    private let drawerWindow = DrawerWindow()
    /// Holds the content above the background.
    private let contentHolder = NSView()
    private let contentWidth: CGFloat
    private weak var parentWindow: NSWindow?
    private var parentObservers: [NSObjectProtocol] = []
    /// Bumped by every open and close, so a superseded animation's
    /// completion does nothing.
    private var transitionGeneration = 0

    private(set) var state: State = .closed

    /// Called once the drawer has closed, however it closed.
    var onClose: (() -> Void)?

    /// The view the drawer shows; the drawer sizes it to fill.
    var contentView: NSView? {
        didSet {
            oldValue?.removeFromSuperview()
            guard let contentView else { return }
            contentView.frame = contentHolder.bounds
            contentView.autoresizingMask = [.width, .height]
            contentHolder.addSubview(contentView)
        }
    }

    var isOpen: Bool {
        state == .open || state == .opening
    }

    init(contentWidth: CGFloat) {
        self.contentWidth = contentWidth

        let roundedView = NSView(frame: NSRect(x: 0, y: 0, width: contentWidth, height: 400))
        roundedView.wantsLayer = true
        roundedView.layer?.cornerRadius = Self.cornerRadius
        roundedView.layer?.cornerCurve = .continuous
        roundedView.layer?.masksToBounds = true

        let backgroundView: NSView
        if #available(macOS 26, *) {
            let glassView = NSGlassEffectView(frame: roundedView.bounds)
            glassView.cornerRadius = Self.cornerRadius
            glassView.contentView = contentHolder
            backgroundView = glassView
        } else {
            let materialView = NSVisualEffectView(frame: roundedView.bounds)
            materialView.material = .contentBackground
            materialView.blendingMode = .behindWindow
            materialView.state = .followsWindowActiveState
            contentHolder.frame = materialView.bounds
            contentHolder.autoresizingMask = [.width, .height]
            materialView.addSubview(contentHolder)
            backgroundView = materialView
        }
        backgroundView.autoresizingMask = [.width, .height]
        roundedView.addSubview(backgroundView)
        drawerWindow.contentView = roundedView
    }

    // MARK: - Geometry

    /// Where the drawer sits open: `gap` beyond `parentFrame`'s trailing
    /// edge, `topInset` below its top and `bottomInset` above its bottom,
    /// kept within the screen's visible frame.
    static func openFrame(
        parentFrame: NSRect,
        contentWidth: CGFloat,
        topInset: CGFloat,
        bottomInset: CGFloat,
        screenVisibleFrame: NSRect
    ) -> NSRect {
        var frame = NSRect(
            x: parentFrame.maxX + gap,
            y: parentFrame.minY + bottomInset,
            width: max(1, contentWidth),
            height: max(1, parentFrame.height - topInset - bottomInset)
        )
        if !screenVisibleFrame.isEmpty {
            let clipped = frame.intersection(screenVisibleFrame)
            if !clipped.isEmpty {
                frame = clipped
            }
        }
        return frame
    }

    /// Where the drawer sits closed: behind the parent, from where it
    /// slides out.
    static func closedFrame(forOpenFrame openFrame: NSRect) -> NSRect {
        openFrame.offsetBy(dx: -(openFrame.width + gap), dy: 0)
    }

    private func currentOpenFrame() -> NSRect {
        guard let parentWindow else { return drawerWindow.frame }
        // The content layout rect excludes the title bar and toolbar.
        let titleBarHeight = max(parentWindow.frame.height - parentWindow.contentLayoutRect.height, 0)
        return Self.openFrame(
            parentFrame: parentWindow.frame,
            contentWidth: contentWidth,
            topInset: titleBarHeight + Self.verticalMargin,
            bottomInset: Self.verticalMargin,
            screenVisibleFrame: parentWindow.screen?.visibleFrame ?? .zero
        )
    }

    // MARK: - Opening and closing

    /// Opens the drawer beside `parent`'s trailing edge.
    func open(beside parent: NSWindow) {
        guard state != .open, state != .opening else { return }
        if parentWindow !== parent {
            attach(to: parent)
        }
        let openFrame = currentOpenFrame()
        if state == .closed {
            drawerWindow.setFrame(Self.closedFrame(forOpenFrame: openFrame), display: false)
            parent.addChildWindow(drawerWindow, ordered: .below)
            // The first frame of a newly shown glass or material is expensive
            // (the effect builds its surface once the window is visible);
            // starting the slide at once can let it jump straight to its end.
            drawerWindow.display()
        }
        state = .opening
        transitionGeneration += 1
        let generation = transitionGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, generation == self.transitionGeneration else { return }
                self.animate(to: self.currentOpenFrame()) {
                    guard generation == self.transitionGeneration else { return }
                    self.state = .open
                    // The window may have moved or resized during the slide.
                    self.relayout()
                }
            }
        }
    }

    func close() {
        guard state == .open || state == .opening else { return }
        state = .closing
        transitionGeneration += 1
        let generation = transitionGeneration
        animate(to: Self.closedFrame(forOpenFrame: currentOpenFrame())) { [weak self] in
            guard let self, generation == self.transitionGeneration else { return }
            self.finishClosing()
        }
    }

    private func finishClosing() {
        drawerWindow.parent?.removeChildWindow(drawerWindow)
        drawerWindow.orderOut(nil)
        detach()
        state = .closed
        onClose?()
    }

    private func animate(to frame: NSRect, completion: @escaping @MainActor () -> Void) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.animationDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            drawerWindow.animator().setFrame(frame, display: true)
        } completionHandler: {
            MainActor.assumeIsolated {
                completion()
            }
        }
    }

    // MARK: - Following the parent window

    private func attach(to parent: NSWindow) {
        detach()
        parentWindow = parent
        let center = NotificationCenter.default
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification] {
            parentObservers.append(center.addObserver(forName: name, object: parent, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.relayout()
                }
            })
        }
        parentObservers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: parent, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.state != .closed else { return }
                self.transitionGeneration += 1
                self.finishClosing()
            }
        })
    }

    private func detach() {
        parentObservers.forEach(NotificationCenter.default.removeObserver)
        parentObservers.removeAll()
        parentWindow = nil
    }

    private func relayout() {
        guard state == .open else { return }
        drawerWindow.setFrame(currentOpenFrame(), display: true)
        drawerWindow.invalidateShadow()
    }
}

/// A borderless window that draws only its content's rounded shape, with
/// the window shadow following it. It takes key events for the fields it
/// holds but never becomes the main window.
private final class DrawerWindow: NSWindow {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: .borderless, backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovable = false
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        collectionBehavior = [.transient, .moveToActiveSpace]
        acceptsMouseMovedEvents = true
    }

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }
}
