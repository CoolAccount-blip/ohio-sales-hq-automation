import AppKit
import SwiftUI

struct AddEditSiteView: View {
    let existing: StreamingService?
    let onSave: (StreamingService) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var address: String
    @State private var usesLogo: Bool
    @State private var symbol: String
    @State private var color: Color
    @State private var favorite: Bool

    private let symbols = [
        "play.rectangle.fill", "tv.fill", "film.fill", "sparkles", "star.fill", "bolt.fill",
        "music.note", "gamecontroller.fill", "globe", "antenna.radiowaves.left.and.right",
        "headphones", "display"
    ]
    private let quickColors: [(String, Color)] = [
        ("Red", Color(nsColor: .systemRed)),
        ("Orange", Color(nsColor: .systemOrange)),
        ("Yellow", Color(nsColor: .systemYellow)),
        ("Green", Color(nsColor: .systemGreen)),
        ("Mint", Color(nsColor: .systemMint)),
        ("Teal", Color(nsColor: .systemTeal)),
        ("Cyan", Color(nsColor: .systemCyan)),
        ("Blue", Color(nsColor: .systemBlue)),
        ("Indigo", Color(nsColor: .systemIndigo)),
        ("Purple", Color(nsColor: .systemPurple)),
        ("Pink", Color(nsColor: .systemPink)),
        ("Brown", Color(nsColor: .systemBrown))
    ]

    init(existing: StreamingService? = nil, onSave: @escaping (StreamingService) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "")
        _address = State(initialValue: existing?.domains.joined(separator: ", ") ?? "")
        _usesLogo = State(initialValue: existing?.usesSiteLogo ?? true)
        _symbol = State(initialValue: existing?.backupSymbol ?? "play.rectangle.fill")
        _color = State(initialValue: Color(hex: existing?.accentHex ?? "3B82F6"))
        _favorite = State(initialValue: existing?.isFavorite ?? false)
    }

    private var normalizedDomains: [String] {
        address.split(separator: ",").compactMap { SiteAddress.normalizeDomain(String($0)) }
    }

    private var validAddress: Bool {
        let parts = address.split(separator: ",").map(String.init)
        return !parts.isEmpty && parts.count == normalizedDomains.count
    }

    private var previewService: StreamingService {
        StreamingService(name: name.isEmpty ? "Site name" : name,
                         domains: normalizedDomains.isEmpty ? ["example.com"] : normalizedDomains,
                         isFavorite: favorite, usesSiteLogo: usesLogo,
                         backupSymbol: symbol, accentHex: color.hexRGB)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(existing == nil ? "Add Site" : "Edit Site").font(.title2.weight(.semibold))
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }.keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !validAddress)
            }
            .padding(20)

            Form {
                Section("Preview") {
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 20).fill(color.gradient)
                                IconBadge(service: previewService, size: 70)
                            }
                            .frame(width: 220, height: 124)
                            Text(name.isEmpty ? "Site name" : name).font(.headline)
                            Text(normalizedDomains.first ?? "website.com")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }

                Section("Website") {
                    TextField("Name", text: $name)
                    TextField("Address (example.com)", text: $address)
                    if !address.isEmpty && !validAddress {
                        Label("Enter a valid domain, such as netflix.com. Separate alternate domains with commas.",
                              systemImage: "exclamationmark.circle.fill")
                            .font(.caption).foregroundStyle(.red)
                    }
                }

                Section("Appearance") {
                    Toggle("Use the site's own logo", isOn: $usesLogo)
                    Picker("Backup symbol", selection: $symbol) {
                        ForEach(symbols, id: \.self) { value in
                            Label(value, systemImage: value).tag(value)
                        }
                    }
                    HStack(spacing: 12) {
                        Text("Accent color")
                        ForEach(Array(quickColors.enumerated()), id: \.offset) { item in
                            Button { color = item.element.1 } label: {
                                Circle().fill(item.element.1).frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(.white.opacity(color.hexRGB == item.element.1.hexRGB ? 0.95 : 0), lineWidth: 2))
                            }
                            .buttonStyle(.plain).help(item.element.0)
                        }
                        ColorPicker("Custom", selection: $color, supportsOpacity: false).labelsHidden()
                    }
                    Toggle("Show in Favorites", isOn: $favorite)
                }
            }
            .formStyle(.grouped)
            .padding(.horizontal, 14)
        }
        .frame(minWidth: 520, minHeight: 590)
        .preferredColorScheme(.dark)
    }

    private func save() {
        guard validAddress, !normalizedDomains.isEmpty else { return }
        let service = StreamingService(
            id: existing?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            domains: normalizedDomains,
            isFavorite: favorite,
            usesSiteLogo: usesLogo,
            backupSymbol: symbol,
            accentHex: color.hexRGB,
            lastURL: existing?.lastURL,
            lastPageTitle: existing?.lastPageTitle,
            lastWatchedAt: existing?.lastWatchedAt,
            videoSettings: existing?.videoSettings ?? .defaults,
            windowFrame: existing?.windowFrame,
            miniFrame: existing?.miniFrame,
            alwaysOnTop: existing?.alwaysOnTop ?? false
        )
        onSave(service)
        dismiss()
    }
}
