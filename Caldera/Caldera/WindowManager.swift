import AppKit
import SwiftUI

@MainActor
final class WindowManager: ObservableObject {
    private weak var window: NSWindow?
    private var previousMiniFrame: NSRect?
    private var previousMinimumSize: NSSize?
    private var previousStyleMask: NSWindow.StyleMask?
    private var previousCollectionBehavior: NSWindow.CollectionBehavior?
    private var observers: [NSObjectProtocol] = []
    private weak var model: AppModel?

    func attach(_ newWindow: NSWindow?, model: AppModel) {
        guard let newWindow, window !== newWindow else { return }
        window = newWindow
        self.model = model
        newWindow.title = model.activeService?.name ?? "Caldera"
        newWindow.appearance = NSAppearance(named: .darkAqua)
        newWindow.backgroundColor = .black
        newWindow.minSize = NSSize(width: 820, height: 560)
        newWindow.titlebarAppearsTransparent = true
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        if let active = model.activeService {
            restoreFrame(active.windowFrame)
            setAlwaysOnTop(active.alwaysOnTop)
        } else {
            restoreFrame(model.homeWindowFrame)
        }
        observers = [
            NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: newWindow, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.saveCurrentFrame() }
            },
            NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: newWindow, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.saveCurrentFrame() }
            }
        ]
    }

    func setWindowTitle(_ title: String) { window?.title = title }
    func setAlwaysOnTop(_ enabled: Bool) { window?.level = enabled ? .floating : .normal }

    func enterMiniPlayer(model: AppModel, controller: BrowserController) {
        guard let window else { return }
        if previousMiniFrame == nil {
            previousMiniFrame = window.frame
            previousMinimumSize = window.minSize
            previousStyleMask = window.styleMask
            previousCollectionBehavior = window.collectionBehavior
        }
        controller.setMiniPresentation(true)
        model.isMiniPlayer = true
        window.minSize = NSSize(width: 400, height: 225)
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.titleVisibility = .hidden
        var miniStyle = window.styleMask
        miniStyle.remove(.titled)
        window.styleMask = miniStyle
        let screen = window.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let desired = NSRect(x: visible.maxX - 432, y: visible.minY + 28, width: 400, height: 225)
        let saved = model.activeService?.miniFrame ?? model.miniWindowFrame
        window.setFrame(Self.clamp(saved.map(Self.rect(from:)) ?? desired, to: visible), display: true, animate: true)
    }

    func restore(model: AppModel, controller: BrowserController) {
        guard let window else { return }
        controller.setMiniPresentation(false)
        model.isMiniPlayer = false
        window.styleMask = previousStyleMask ?? [.titled, .closable, .miniaturizable, .resizable]
        window.minSize = previousMinimumSize ?? NSSize(width: 820, height: 560)
        window.collectionBehavior = previousCollectionBehavior ?? [.managed]
        window.titleVisibility = .visible
        window.standardWindowButton(.closeButton)?.isHidden = false
        window.standardWindowButton(.miniaturizeButton)?.isHidden = false
        window.standardWindowButton(.zoomButton)?.isHidden = false
        window.title = model.activeService?.name ?? "Caldera"
        window.level = model.activeService?.alwaysOnTop == true ? .floating : .normal
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
        if let frame = previousMiniFrame {
            window.setFrame(Self.clamp(frame, to: visible), display: true, animate: true)
        }
        previousMiniFrame = nil
        previousMinimumSize = nil
        previousStyleMask = nil
        previousCollectionBehavior = nil
    }

    func restoreFrame(_ saved: WindowFrame?) {
        guard let window, let saved else { return }
        let proposed = Self.rect(from: saved)
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(proposed) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? window.frame
        window.setFrame(Self.clamp(proposed, to: visible), display: true, animate: false)
    }

    func currentFrame() -> WindowFrame? {
        guard let frame = window?.frame else { return nil }
        return Self.modelFrame(from: frame)
    }

    func saveCurrentFrame() {
        guard let frame = currentFrame(), let model else { return }
        if model.isMiniPlayer { model.setMiniWindowFrame(frame) }
        else { model.setWindowFrame(frame, for: model.activeSiteID) }
    }

    private static func rect(from frame: WindowFrame) -> NSRect {
        NSRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
    }

    private static func modelFrame(from rect: NSRect) -> WindowFrame {
        WindowFrame(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }

    private static func clamp(_ frame: NSRect, to visible: NSRect) -> NSRect {
        var result = frame
        result.size.width = min(max(result.width, 400), visible.width)
        result.size.height = min(max(result.height, 225), visible.height)
        result.origin.x = min(max(result.origin.x, visible.minX), visible.maxX - result.width)
        result.origin.y = min(max(result.origin.y, visible.minY), visible.maxY - result.height)
        return result
    }
}

struct WindowAccessor: NSViewRepresentable {
    let onWindowChange: (NSWindow?) -> Void
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { onWindowChange(view.window) }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { onWindowChange(nsView.window) }
    }
}
