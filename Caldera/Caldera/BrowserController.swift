import AppKit
import Combine
import Foundation
import WebKit

@MainActor
final class BrowserController: ObservableObject {
    weak var webView: WKWebView?
    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var hasVideo = false
    @Published private(set) var isVideoPlaying = false
    @Published private(set) var pageTitle = ""
    @Published private(set) var currentURL: URL?
    @Published var errorMessage: String?

    func attach(_ view: WKWebView) { webView = view; synchronizeNavigationState() }

    func synchronizeNavigationState() {
        guard let webView else { return }
        isLoading = webView.isLoading; canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward; pageTitle = webView.title ?? ""; currentURL = webView.url
    }

    func back() { if webView?.canGoBack == true { webView?.goBack() } }
    func forward() { if webView?.canGoForward == true { webView?.goForward() } }
    func reload() { webView?.reload() }
    func stop() { webView?.stopLoading() }
    func load(_ url: URL) {
        webView?.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 45))
    }

    func resetVideoState() { hasVideo = false; isVideoPlaying = false }

    func navigationDidFinish(url: URL?, title: String?) {
        currentURL = url
        pageTitle = title ?? ""
    }

    func apply(_ settings: VideoSettings) {
        guard hasVideo, let webView,
              let data = try? JSONSerialization.data(withJSONObject: settings.javascriptObject),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__calderaApply && window.__calderaApply(\(json));")
    }

    func setMiniPresentation(_ enabled: Bool) {
        let script = enabled ? "document.documentElement.classList.add('caldera-mini-mode')" :
            "document.documentElement.classList.remove('caldera-mini-mode')"
        webView?.evaluateJavaScript(script)
    }

    func togglePlayback() {
        webView?.evaluateJavaScript("""
        (() => { const v = document.querySelector('video'); if (!v) return false;
        if (v.paused) { const p = v.play(); if (p && p.catch) p.catch(() => {}); }
        else { v.pause(); } return true; })();
        """)
    }

    func requestPictureInPicture(completion: @escaping (Bool) -> Void) {
        guard let webView else { completion(false); return }
        webView.evaluateJavaScript("""
        (async () => {
          const v = document.querySelector('video');
          if (!v || !document.pictureInPictureEnabled || !v.requestPictureInPicture) return false;
          try { await v.requestPictureInPicture(); return true; } catch (_) { return false; }
        })();
        """) { value, error in completion(error == nil && (value as? Bool == true)) }
    }

    func externalURL(_ browser: ExternalBrowser) {
        guard let url = currentURL ?? webView?.url else { return }
        switch browser {
        case .system: NSWorkspace.shared.open(url)
        case .safari:
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") {
                NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            }
        case .chrome:
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") {
                NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            }
        }
    }

    func copyPageAddress() {
        guard let url = currentURL ?? webView?.url else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func clearWebsiteData(completion: @escaping () -> Void) {
        let store = WKWebsiteDataStore.default()
        store.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
            store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: records) {
                DispatchQueue.main.async(execute: completion)
            }
        }
    }

    func updateVideoState(hasVideo: Bool, isPlaying: Bool) {
        self.hasVideo = hasVideo; isVideoPlaying = isPlaying
    }

    func setLoading(_ value: Bool) {
        isLoading = value
        if !value { synchronizeNavigationState() }
    }
}

enum ExternalBrowser {
    case system
    case safari
    case chrome
}
