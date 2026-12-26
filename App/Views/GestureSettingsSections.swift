import SwiftUI

struct GestureSettingsSections: View {
    @ObservedObject var camera: CameraModel

    var body: some View {
        Section {
            Toggle("Gesten im Kamera-Ausgang aktivieren", isOn: $camera.gestureConfiguration.enabled)
            Text("Halte eine Geste etwa 0,6 Sekunden. Löse die Geste, bevor du sie wiederholst. Erkennung und Animationen laufen lokal auf deinem Mac.")
                .font(.caption).foregroundStyle(.secondary)
        } header: {
            Text("Gesten-Reactions")
        } footer: {
            Text("Die Zuordnungen werden automatisch gespeichert. Apples eigene Reactions lassen sich im macOS-Videomenü ausschalten, falls beide Effekte gleichzeitig erscheinen.")
        }

        Section {
            ForEach(GestureKind.allCases) { gesture in
                GestureSlotRow(gesture: gesture, reaction: reaction(for: gesture),
                               detected: camera.detectedGesture == gesture, canTest: camera.isRunning && !camera.privacy.coversCamera) {
                    camera.previewReaction(for: gesture)
                }
            }
        } header: {
            Text("Gesten und Zuordnungen · \(GestureKind.allCases.count)")
        } footer: {
            Text("Für jeden Slot stehen nur passende Reactions zur Auswahl. Unbelegte Gesten werden ebenfalls erkannt und hier angezeigt. Fingerherz und Herzhände sind experimentell: Halte beide Hände vollständig im Bild und möglichst frei von Verdeckungen.")
        }
    }

    private func reaction(for gesture: GestureKind) -> Binding<ReactionKind?> {
        Binding(get: { camera.gestureConfiguration.reaction(for: gesture) },
                set: { camera.assignReaction($0, to: gesture) })
    }
}

/// Keep the test image in view even when the last gesture in the list is selected.
struct GestureTestPreview: View {
    @ObservedObject var camera: CameraModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 16) {
                PreviewView(image: camera.outputPreview, isRunning: camera.isRunning, compact: true)
                    .frame(width: 240, height: 135)
                    .accessibilityLabel("Lokale Gestenvorschau")
                VStack(alignment: .leading, spacing: 9) {
                    Toggle("Handgesten nur hier testen", isOn: $camera.rehearsingGestures)
                        .toggleStyle(.switch).controlSize(.small)
                    Label(status, systemImage: camera.detectedGesture == nil ? "hand.raised" : "checkmark.circle.fill")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(camera.detectedGesture == nil ? Color.secondary : .green)
                    Text(camera.rehearsingGestures
                         ? "Die Effekte siehst nur du. Deine Handbewegungen sind im Anruf sichtbar. Beim Verlassen dieser Seite endet der Testmodus."
                         : "„Testen“ zeigt die Animation nur hier. Im Testmodus gilt das auch für Effekte, die du mit einer Handgeste auslöst.")
                        .font(.caption).foregroundStyle(.secondary)
                    if !camera.isRunning {
                        Button("Kamera starten", systemImage: "play.fill") { camera.startPreview(.gestures) }
                            .disabled(camera.isBusy || camera.selectedCameraID.isEmpty)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let error = camera.gestureError ?? camera.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange).textSelection(.enabled).lineLimit(3).help(error)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }

    private var status: String {
        guard camera.isRunning else { return "Kamera ist gestoppt" }
        if camera.privacy.coversCamera { return camera.privacy.title }
        guard camera.gestureConfiguration.enabled || camera.rehearsingGestures else { return "Gestenerkennung ist ausgeschaltet" }
        guard let gesture = camera.detectedGesture else { return "Zeige eine Handgeste" }
        let assigned = camera.gestureConfiguration.reaction(for: gesture)?.title ?? "Keine Reaction zugeordnet"
        return "\(gesture.title) · \(assigned)"
    }

}

private struct GestureSlotRow: View {
    let gesture: GestureKind
    @Binding var reaction: ReactionKind?
    let detected: Bool
    let canTest: Bool
    let test: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Text(gesture.emoji).font(.system(size: 30))
                    .frame(width: 40).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(gesture.title).font(.headline)
                        if detected {
                            Text("Erkannt").font(.caption.weight(.medium)).foregroundStyle(.green)
                        }
                    }
                    Text(gesture.instruction).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack {
                Picker("Reaction", selection: $reaction) {
                    Text("Keine Reaction").tag(ReactionKind?.none)
                    ForEach(gesture.availableReactions) { available in
                        Text(available.title).tag(Optional(available))
                    }
                }
                .disabled(gesture.availableReactions.isEmpty)
                .accessibilityLabel("Reaction für \(gesture.title)")
                .accessibilityIdentifier("gesture-reaction-\(gesture.rawValue)")
                Button("Testen", systemImage: "play.fill", action: test)
                    .disabled(!canTest || reaction == nil)
                    .help("Reaction nur in dieser Vorschau abspielen")
                    .accessibilityLabel("\(gesture.title): Reaction testen")
            }
            if let reaction {
                Text(reaction.description).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(gesture.availableReactions.isEmpty
                     ? "Erkennbar · Noch keine passende Reaction verfügbar"
                     : "Erkennbar · Keine Reaction zugeordnet")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }
}
