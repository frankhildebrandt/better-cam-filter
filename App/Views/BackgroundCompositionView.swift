import SwiftUI

/// Illustrates the requested quiet area without accessing the camera feed.
struct BackgroundCompositionView: View {
    @Binding var position: BackgroundDesign.Position
    let result: NSImage?
    @State private var showPerson = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(result == nil ? "Bildausschnitt" : "Letztes Ergebnis").font(.headline)
                Spacer()
                if result != nil {
                    Toggle("Silhouette", isOn: $showPerson).controlSize(.small)
                }
            }
            Color.accentColor.opacity(0.12)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if let result {
                        Image(nsImage: result).resizable().scaledToFill()
                    }
                }
                .overlay(alignment: alignment) {
                    if result == nil || showPerson {
                        Image(systemName: "person.fill").resizable().scaledToFit()
                            .foregroundStyle(result == nil ? Color.accentColor : Color.black.opacity(0.7))
                            .padding(.top, 30)
                            .padding(.horizontal, 6)
                            .offset(y: 5)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            Picker("Sitzposition", selection: $position) {
                ForEach(BackgroundDesign.Position.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .onChange(of: position) { showPerson = true }
            Text("Hier bleibt im nächsten Bild Platz für Kopf und Schultern.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var alignment: Alignment {
        switch position {
        case .left: .bottomLeading
        case .center: .bottom
        case .right: .bottomTrailing
        }
    }
}
