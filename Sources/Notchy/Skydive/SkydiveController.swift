import AppKit
import IOKit.pwr_mgt
import NotchyCore

/// When an agent finishes something long while the notch is closed, its pet jumps out of the notch
/// and parachutes down with the news. A click on it opens the chat; left alone, it goes away.
///
/// Its window exists only for the length of a jump, never takes the keyboard, and lets every click
/// through except on the pet and its tag.
@MainActor
final class SkydiveController {
    /// How long it stands there once landed.
    private static let stays = 4.5
    private static let staysWithNext = 1.6

    private let chat: ChatController
    private let settings: NotchSettings
    private weak var notch: NotchWindowController?
    private var panel: NotchPanel?
    private var flight: Task<Void, Never>?

    private struct Jump {
        let agentID: String
        let text: String
        let onClick: () -> Void
    }
    /// Agents that finished while another's pet was out: one at a time, in turn.
    private var waiting: [Jump] = []
    /// Any more than this would be a queue of old news.
    private static let mostWaiting = 3

    init(chat: ChatController, settings: NotchSettings, notch: NotchWindowController) {
        self.chat = chat
        self.settings = settings
        self.notch = notch
    }

    func turnFinished(_ finished: ChatController.FinishedTurn) {
        guard settings.skydive, Skydive.isWorthIt(finished.phase, took: finished.took), let took = finished.took,
              chat.call == nil, // In a call the news is said aloud.
              !Self.isWatchingFullScreen else { return }
        jump(Jump(agentID: finished.agentID, text: Skydive.tag(took: took)) { [weak self] in
            self?.chat.open(finished)
            self?.notch?.openOnChat()
        })
    }

    /// Shows what a jump looks like: when it's switched on in Settings, and as a development aid.
    /// - Parameter agentIDs: who jumps, one after another; the agent in use if none are given.
    func sample(_ agentIDs: [String] = []) {
        for id in agentIDs.isEmpty ? [chat.agent?.id ?? "claude-code"] : agentIDs {
            jump(Jump(agentID: id, text: Skydive.tag(took: 134)) { [weak self] in self?.notch?.openOnChat() })
        }
    }

    /// The notch opened, or Perch is quitting: whatever is in the air goes at once.
    func end() {
        waiting = []
        flight?.cancel()
        flight = nil
        close()
    }

    private func jump(_ jump: Jump) {
        guard notch?.isOpen == false else { return }
        guard flight == nil else {
            waiting = (waiting + [jump]).suffix(Self.mostWaiting)
            return
        }
        flight = Task { [weak self] in
            var next: Jump? = jump
            while let jump = next, let self, !Task.isCancelled {
                if let art = await PetLibrary.shared.jumper(for: jump.agentID, agent: self.chat.detectedAgent(id: jump.agentID)),
                   !Task.isCancelled, let notch = self.notch, !notch.isOpen {
                    await self.fly(art, jump, from: notch.petExit(of: jump.agentID))
                }
                guard !Task.isCancelled else { return }
                self.close()
                next = self.waiting.isEmpty ? nil : self.waiting.removeFirst()
            }
            if !Task.isCancelled { self?.flight = nil }
        }
    }

    private func fly(_ art: PetArt, _ jump: Jump, from exit: CGPoint) async {
        let size = SkydiveView.Layout.size
        let panel = NotchPanel(frame: CGRect(x: (exit.x - size.width / 2).rounded(), y: exit.y - size.height, width: size.width, height: size.height))
        panel.becomesKeyOnlyIfNeeded = true
        let view = SkydiveView(art: art, text: jump.text, scale: panel.backingScaleFactor)
        view.onClick = { [weak self] in
            self?.end()
            jump.onClick()
        }
        panel.contentView = view
        self.panel = panel

        let isStill = NotchMotion.isReduced
        let start = CACurrentMediaTime() - (isStill ? SkydiveFlight.rests : 0)
        var mood: PetMood?
        if isStill {
            view.settle()
            panel.alphaValue = 0
        } else {
            view.fly()
            chat.skydivingAgentID = jump.agentID // It left its place in the notch.
        }
        panel.orderFrontRegardless()
        if isStill { Self.fade(panel, to: 1) }
        if ProcessInfo.processInfo.environment["NOTCHY_SKYDIVE"] != nil { print("skydive window \(panel.windowNumber)"); fflush(stdout) }

        // The mouse is only looked at while something is in the air, a few times a second.
        var hoveredUntil = 0.0
        while !Task.isCancelled {
            let time = CACurrentMediaTime() - start
            // Legs going while it hangs and falls; calm under the parachute; pleased to have landed.
            let now: PetMood = time < SkydiveFlight.opens ? .working : time < SkydiveFlight.lands + 0.1 ? .idle : .happy
            if now != mood {
                mood = now
                view.show(now)
            }
            let pointer = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
            let hovered = view.target(at: time).contains(pointer)
            if panel.ignoresMouseEvents == hovered { panel.ignoresMouseEvents = !hovered }
            view.isHovered = hovered
            if hovered { hoveredUntil = time + 1.5 } // Not from under the pointer.
            // Sooner when another is waiting to jump.
            if time > max(SkydiveFlight.rests + (waiting.isEmpty ? Self.stays : Self.staysWithNext), hoveredUntil) { break }
            try? await Task.sleep(for: .milliseconds(40))
        }
        guard !Task.isCancelled else { return }
        Self.fade(panel, to: 0)
        try? await Task.sleep(for: .milliseconds(320))
    }

    private func close() {
        panel?.orderOut(nil)
        panel = nil
        if chat.skydivingAgentID != nil { chat.skydivingAgentID = nil }
    }

    private static func fade(_ panel: NSPanel, to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            panel.animator().alphaValue = alpha
        }
    }

    /// A film or a presentation: the app in use fills a screen, and something is keeping the display
    /// awake. (An editor in full screen does only the first.) Only the app in use counts: utilities lay
    /// invisible windows over the whole screen.
    private static var isWatchingFullScreen: Bool {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let held = status?.takeRetainedValue() as? [String: Int],
              [kIOPMAssertPreventUserIdleDisplaySleep, kIOPMAssertionTypeNoDisplaySleep].contains(where: { held[$0] ?? 0 > 0 }),
              let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        else { return false }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let screens = NSScreen.screens.map { CGSize(width: $0.frame.width, height: $0.frame.height - $0.safeAreaInsets.top) }
        return windows.contains { window in
            guard window[kCGWindowLayer as String] as? Int == 0, window[kCGWindowOwnerPID as String] as? pid_t == front,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
                  let width = bounds["Width"], let height = bounds["Height"] else { return false }
            return screens.contains { width >= $0.width && height >= $0.height - 1 }
        }
    }
}
