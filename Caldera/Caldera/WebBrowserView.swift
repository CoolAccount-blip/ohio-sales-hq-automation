import AppKit
import SwiftUI
import WebKit

struct WebBrowserView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var controller: BrowserController
    @State private var showFallbackNotice = true

    var body: some View {
        ZStack {
            BrowserWebView(model: model, controller: controller).background(Color.black)
            if let error = controller.errorMessage {
                VStack(spacing: 14) {
                    Image(systemName: "wifi.exclamationmark").font(.system(size: 36))
                    Text("This page couldn't be loaded").font(.title2.weight(.semibold))
                    Text(error).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
                    Button("Try Again") { controller.errorMessage = nil; controller.reload() }
                        .buttonStyle(.borderedProminent)
                }
                .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
            }
            if model.isShowingDRMNotice && showFallbackNotice {
                VStack {
                    HStack(spacing: 12) {
                        Image(systemName: "info.circle.fill")
                        VStack(alignment: .leading, spacing: 3) {
                            Text("This service may require Safari or Chrome for protected video.")
                                .font(.callout.weight(.semibold))
                            Text("Caldera does not bypass copy protection. Video quality or playback may differ from those browsers.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button("Open in Safari") { controller.externalURL(.safari) }
                        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") != nil {
                            Button("Open in Chrome") { controller.externalURL(.chrome) }
                        }
                        Button { model.dismissDRMNotice() } label: {
                            Image(systemName: "xmark").font(.caption.weight(.bold))
                        }.buttonStyle(.plain).help("Dismiss")
                    }
                    .padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    Spacer()
                }
                .padding(12)
            }
        }
        .accessibilityLabel("Website content")
        .onChange(of: model.activeSiteID) { _, _ in showFallbackNotice = true }
    }
}

private struct BrowserWebView: NSViewRepresentable {
    @ObservedObject var model: AppModel
    @ObservedObject var controller: BrowserController

    func makeCoordinator() -> Coordinator { Coordinator(model: model, controller: controller) }

    func makeNSView(context: Context) -> WKWebView {
        let content = WKUserContentController()
        content.add(context.coordinator, name: "calderaVideo")
        content.addUserScript(WKUserScript(source: Self.videoScript, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = content
        configuration.websiteDataStore = .default()
        configuration.allowsPictureInPictureMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        context.coordinator.webView = webView
        controller.attach(webView)
        context.coordinator.loadPendingRequestIfNeeded()
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        controller.attach(webView)
        context.coordinator.loadPendingRequestIfNeeded()
        if let service = model.activeService { controller.apply(service.videoSettings) }
    }

    static let videoScript = """
    (() => {
      if (window.__calderaVideoObserver) return;
      let settings = {playbackRate:1, brightness:100, contrast:100, saturation:100, aspect:'Fit', zoom:100};
      const report = () => {
        const videos = [...document.querySelectorAll('video')];
        const playing = videos.some(v => !v.paused && !v.ended);
        try { window.webkit.messageHandlers.calderaVideo.postMessage({
          hasVideo:videos.length > 0, playing, url:location.href, title:document.title
        }); } catch (_) {}
      };
      const applyOne = v => {
        try {
          v.playbackRate = settings.playbackRate;
          v.style.filter = 'brightness('+(settings.brightness/100)+') contrast('+(settings.contrast/100)+') saturate('+(settings.saturation/100)+')';
          v.style.objectFit = settings.aspect === 'Fill' ? 'cover' : 'contain';
          if (settings.aspect === '16:9') v.style.aspectRatio = '16 / 9';
          else if (settings.aspect === '21:9') v.style.aspectRatio = '21 / 9';
          else v.style.aspectRatio = '';
          v.style.transform = 'scale('+(settings.zoom/100)+')';
          v.style.transformOrigin = 'center center';
        } catch (_) {}
      };
      const scan = () => { document.querySelectorAll('video').forEach(applyOne); report(); };
      window.__calderaApply = next => { settings = {...settings, ...next}; scan(); };
      let scanQueued = false;
      const queueScan = () => {
        if (scanQueued) return;
        scanQueued = true;
        setTimeout(() => { scanQueued = false; scan(); }, 350);
      };
      const observer = new MutationObserver(queueScan);
      observer.observe(document.documentElement, {childList:true, subtree:true});
      document.addEventListener('play', e => { if (e.target instanceof HTMLVideoElement) applyOne(e.target); report(); }, true);
      document.addEventListener('pause', report, true);
      document.addEventListener('loadedmetadata', e => { if (e.target instanceof HTMLVideoElement) applyOne(e.target); report(); }, true);
      window.addEventListener('popstate', report);
      window.addEventListener('hashchange', report);
      setInterval(report, 1500);
      window.__calderaVideoObserver = observer;
      scan();
      const style = document.createElement('style');
      style.textContent = 'html.caldera-mini-mode,html.caldera-mini-mode body{overflow:hidden!important;background:#000!important}html.caldera-mini-mode body>*{visibility:hidden!important}html.caldera-mini-mode video{visibility:visible!important;position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important;object-fit:contain!important;z-index:2147483647!important;margin:0!important}';
      (document.head || document.documentElement).appendChild(style);
    })();
    """

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let model: AppModel
        let controller: BrowserController
        weak var webView: WKWebView?
        private var lastRequestID: UUID?

        init(model: AppModel, controller: BrowserController) {
            self.model = model; self.controller = controller
        }

        func loadPendingRequestIfNeeded() {
            guard let request = model.navigationRequest, request.id != lastRequestID else { return }
            lastRequestID = request.id
            controller.errorMessage = nil
            controller.resetVideoState()
            controller.load(request.url)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let payload = message.body as? [String: Any] else { return }
            let hasVideo = payload["hasVideo"] as? Bool ?? false
            let isPlaying = payload["playing"] as? Bool ?? false
            controller.updateVideoState(hasVideo: hasVideo, isPlaying: isPlaying)
            if isPlaying { model.dismissDRMNotice() }
            if let rawURL = payload["url"] as? String, let url = URL(string: rawURL),
               let siteID = model.activeSiteID {
                model.navigationCommitted(siteID: siteID, url: url, title: payload["title"] as? String)
                controller.navigationDidFinish(url: url, title: payload["title"] as? String)
            }
            if let service = model.activeService { controller.apply(service.videoSettings) }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            controller.errorMessage = nil; controller.setLoading(true)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            controller.setLoading(false)
            controller.navigationDidFinish(url: webView.url, title: webView.title)
            if let id = model.activeSiteID, let url = webView.url {
                model.navigationCommitted(siteID: id, url: url, title: webView.title)
            }
            if let service = model.activeService { controller.apply(service.videoSettings) }
            model.dismissDRMNotice()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error, url: webView.url)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handle(error, url: webView.url)
        }

        private func handle(_ error: Error, url: URL?) {
            let nsError = error as NSError
            if nsError.code == NSURLErrorCancelled { return }
            controller.setLoading(false)
            controller.errorMessage = error.localizedDescription
            if let host = url?.host?.lowercased(),
               ["netflix.com", "disneyplus.com", "max.com", "hbomax.com", "primevideo.com", "hulu.com"]
                .contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
                model.showDRMNotice()
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            if let scheme = url.scheme?.lowercased(), ["mailto", "tel", "sms", "facetime"].contains(scheme) {
                NSWorkspace.shared.open(url); decisionHandler(.cancel); return
            }
            if let scheme = url.scheme?.lowercased(), !["http", "https", "about", "blob", "data"].contains(scheme) {
                NSWorkspace.shared.open(url); decisionHandler(.cancel); return
            }
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request); decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            guard let url = navigationResponse.response.url else { decisionHandler(.allow); return }
            if !navigationResponse.canShowMIMEType {
                NSWorkspace.shared.open(url); decisionHandler(.cancel)
            } else { decisionHandler(.allow) }
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }
    }
}
