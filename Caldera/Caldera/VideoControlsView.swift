import SwiftUI

struct VideoControlsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var controller: BrowserController

    private var settings: Binding<VideoSettings> {
        Binding(
            get: { model.activeService?.videoSettings ?? .defaults },
            set: { value in
                guard let id = model.activeSiteID else { return }
                model.updateVideoSettings(for: id, value)
                controller.apply(value)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Video Controls").font(.headline)
                Spacer()
                Button("Reset") { settings.wrappedValue = .defaults }.disabled(!controller.hasVideo)
            }
            if !controller.hasVideo {
                Label("Controls become available when a video is detected on this page.",
                      systemImage: "video.slash")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
            }
            Group {
                sliderRow("Speed", value: field(\.playbackRate), range: 0.5...2.5, step: 0.25,
                          valueText: String(format: "%.2f×", settings.wrappedValue.playbackRate))
                sliderRow("Brightness", value: field(\.brightness), range: 50...150, step: 1,
                          valueText: "\(Int(settings.wrappedValue.brightness))%")
                sliderRow("Contrast", value: field(\.contrast), range: 50...150, step: 1,
                          valueText: "\(Int(settings.wrappedValue.contrast))%")
                sliderRow("Saturation", value: field(\.saturation), range: 0...200, step: 1,
                          valueText: "\(Int(settings.wrappedValue.saturation))%")
            }.disabled(!controller.hasVideo)

            Divider()
            HStack {
                Text("Aspect Ratio")
                Spacer()
                Picker("Aspect Ratio", selection: field(\.aspect)) {
                    ForEach(VideoAspect.allCases) { aspect in Text(aspect.rawValue).tag(aspect) }
                }.labelsHidden().frame(width: 115)
            }.disabled(!controller.hasVideo)

            sliderRow("Zoom", value: field(\.zoom), range: 100...200, step: 1,
                      valueText: "\(Int(settings.wrappedValue.zoom))%")
                .disabled(!controller.hasVideo)

            HStack {
                Button("Picture in Picture") {
                    controller.requestPictureInPicture { success in
                        if !success { NotificationCenter.default.post(name: .calderaEnterMiniPlayer, object: nil) }
                    }
                }.disabled(!controller.hasVideo)
                Spacer()
                Button("Mini Player") {
                    NotificationCenter.default.post(name: .calderaEnterMiniPlayer, object: nil)
                }.disabled(!controller.hasVideo)
            }
        }
        .padding(18).frame(width: 340)
    }

    private func field<Value>(_ keyPath: WritableKeyPath<VideoSettings, Value>) -> Binding<Value> {
        Binding(
            get: { settings.wrappedValue[keyPath: keyPath] },
            set: { newValue in
                var updated = settings.wrappedValue
                updated[keyPath: keyPath] = newValue
                settings.wrappedValue = updated
            }
        )
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                           step: Double, valueText: String) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(title).font(.callout)
                Spacer()
                Text(valueText).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: step)
        }
    }
}
