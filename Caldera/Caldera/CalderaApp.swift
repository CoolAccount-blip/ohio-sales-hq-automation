import AppKit
import SwiftUI

@main
struct CalderaApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var controller = BrowserController()
    @StateObject private var iconStore = IconStore()

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(model)
                .environmentObject(controller)
                .environmentObject(iconStore)
                .frame(minWidth: 820, minHeight: 560)
                .background(Color.black)
                .preferredColorScheme(.dark)
        }
        .commands {
            CommandGroup(replacing: .printItem) { }
            CommandMenu("Caldera") {
                Button("Home") { model.openHome() }
                    .keyboardShortcut("h", modifiers: [.shift, .command])
                Button("Back") { controller.back() }.keyboardShortcut("[", modifiers: [.command])
                Button("Forward") { controller.forward() }.keyboardShortcut("]", modifiers: [.command])
                Button(controller.isLoading ? "Stop" : "Reload") {
                    controller.isLoading ? controller.stop() : controller.reload()
                }.keyboardShortcut("r", modifiers: [.command])
                Divider()
                Button("Copy Page Address") { controller.copyPageAddress() }
                    .keyboardShortcut("c", modifiers: [.shift, .command])
                Button("Open in Default Browser") { controller.externalURL(.system) }
                    .keyboardShortcut("o", modifiers: [.shift, .command])
            }
            CommandMenu("Playback") {
                Button("Always on Top") {
                    guard let service = model.activeService else { return }
                    let next = !service.alwaysOnTop
                    model.setAlwaysOnTop(next, for: service.id)
                    NSApp.keyWindow?.level = next ? .floating : .normal
                }.keyboardShortcut("t", modifiers: [.command])
                Button("Mini Player") {
                    NotificationCenter.default.post(name: .calderaEnterMiniPlayer, object: nil)
                }.keyboardShortcut("m", modifiers: [.command])
                Button("Picture in Picture") {
                    controller.requestPictureInPicture { success in
                        if !success { NotificationCenter.default.post(name: .calderaEnterMiniPlayer, object: nil) }
                    }
                }.keyboardShortcut("p", modifiers: [.command])
            }
            CommandGroup(replacing: .windowArrangement) {
                Button("Minimize") { NSApp.keyWindow?.miniaturize(nil) }
                    .keyboardShortcut("m", modifiers: [.option, .command])
            }
        }
    }
}
