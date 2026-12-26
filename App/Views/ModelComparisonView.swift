import SwiftUI
import UniformTypeIdentifiers

struct ModelComparisonView: View {
    @ObservedObject var settings: SegmentationSettingsModel
    @Binding var targetFrameRate: Int32
    @Environment(\.dismiss) private var dismiss
    @State private var choosingClip = false
    @State private var task: Task<Void, Never>?
    @State private var cancelling = false
    @State private var stage = ""
    @State private var fraction = 0.0
    @State private var clipName = ""
    @State private var error: String?
    @State private var inputs: ModelComparison.Inputs?
    @State private var report: ModelComparison?
    @State private var example = 0
    @State private var attemptingSelection = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Modelle vergleichen").font(.title2.bold())
                    Text(clipName.isEmpty ? "Apple Vision und installierte Modelle" : clipName)
                        .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Videoclip wählen …") { choosingClip = true }
                    .disabled(task != nil || settings.isBusy)
            }.padding()
            Divider()
            if task != nil {
                VStack(spacing: 14) {
                    Text(cancelling ? "Vergleich wird beendet …" : stage)
                    ProgressView(value: fraction)
                    Button("Abbrechen") { cancel() }.disabled(cancelling)
                }.frame(width: 420).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let report {
                results(report)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "film").font(.system(size: 38)).foregroundStyle(.secondary)
                    Text("Wie gut wird dein Motiv freigestellt?").font(.title3.bold())
                    Text("Wähle ein lokales Video mit typischen Bewegungen und einem ruhigen Hintergrund. BetterCam prüft bis zu 24 Bilder vom Anfang, aus der Mitte und vom Ende des Clips mit deinen gespeicherten Modelleinstellungen.")
                    Text("Du siehst die Masken im direkten Vergleich. Erst mit „Übernehmen“ wechselst du das aktive Modell.")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center).frame(width: 460).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let message = error ?? (attemptingSelection ? settings.error : nil) {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red).textSelection(.enabled).padding()
            }
            Divider()
            HStack {
                Label("Video und Masken bleiben auf diesem Mac und werden nicht gespeichert.", systemImage: "lock")
                    .foregroundStyle(.secondary).font(.caption)
                Spacer()
                if attemptingSelection && settings.isBusy {
                    ProgressView().controlSize(.small)
                    Text("Prüfe Modell …").font(.caption)
                }
                Button("Schließen") {
                    cancel()
                    dismiss()
                }.keyboardShortcut(.cancelAction)
            }.padding()
        }
        .frame(width: 794, height: 610)
        .onDisappear { cancel() }
        .onChange(of: targetFrameRate) { checkInputs() }
        .onChange(of: settings.configuration) { checkInputs() }
        .onChange(of: settings.installedModels) { checkInputs() }
        .onChange(of: settings.isBusy) {
            // A repair may have replaced the package while keeping its name and URL.
            if !settings.isBusy { checkInputs() }
        }
        .fileImporter(isPresented: $choosingClip, allowedContentTypes: [.movie, .video]) { result in
            do { compare(try result.get()) }
            catch let failure as CocoaError where failure.code == .userCancelled { return }
            catch { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder
    private func results(_ report: ModelComparison) -> some View {
        let winner = report.recommendation
        HStack(spacing: 16) {
            preview(report.examples[example].image, label: "Original")
            VStack(alignment: .leading, spacing: 6) {
                if let winner {
                    Label("Empfehlung für diesen Clip · \(winner.name)", systemImage: "star.fill")
                        .font(.headline).foregroundStyle(.tint)
                } else {
                    Text("Keine verlässliche Empfehlung für diesen Clip").font(.headline)
                }
                Text("\(report.sampleCount) Bilder · 1280 × 720 · Ziel \(report.targetFrameRate) FPS")
                    .font(.callout).foregroundStyle(.secondary)
                Picker("Beispiel", selection: $example) {
                    ForEach(report.examples.indices, id: \.self) { index in
                        Text("\(report.examples[index].time, format: .number.precision(.fractionLength(2))) s")
                            .tag(index)
                    }
                }.pickerStyle(.segmented).frame(maxWidth: 380)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding([.horizontal, .top])
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Weiß zeigt den erkannten Vordergrund. Prüfe am Originalbild, ob die Maske dein Motiv trifft. Das kann die Schätzung nicht beurteilen.")
                    .font(.callout).foregroundStyle(.secondary)
                DisclosureGroup("So wird die Empfehlung berechnet") {
                    explanation
                }
                ForEach(report.entries) { entry in
                    Divider()
                    HStack(spacing: 16) {
                        switch entry.result {
                        case .failure(let failure):
                            Text(entry.candidate.name).font(.headline).frame(width: 160, alignment: .leading)
                            Label(failure.localizedDescription, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.secondary).textSelection(.enabled)
                        case .success(let result):
                            preview(result.masks[example], label: "Maske von \(entry.candidate.name)")
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(entry.candidate.name).font(.headline)
                                    if winner == entry.candidate {
                                        Image(systemName: "star.fill").foregroundStyle(.tint).accessibilityLabel("Empfohlen")
                                    }
                                    Spacer()
                                    if isActive(entry.candidate) {
                                        Label("Aktiv", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                                    } else {
                                        Button("Übernehmen") { apply(entry.candidate) }
                                            .disabled(settings.isBusy || settings.comparisonStore == nil)
                                    }
                                }
                                metrics(result.metrics, target: report.targetFrameRate)
                            }
                        }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
        }
    }

    private func preview(_ image: CGImage, label: String) -> some View {
        Image(image, scale: 1, label: Text(label))
            .resizable().frame(width: 160, height: 90).clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func metrics(_ metrics: ModelComparisonMetrics, target: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 18) {
                metric("Gesamt", metrics.score(targetFrameRate: target), "/100")
                metric("Qualität (geschätzt)", metrics.quality, "/100")
                metric("Flackern ↓", metrics.flicker, " %")
                metric("Durchsatz", metrics.framesPerSecond, " FPS")
                metric("Latenz (Median)", metrics.latencyMilliseconds, " ms")
            }
            if metrics.usableFrames * 2 < metrics.frames {
                Text("Zu wenige Masken trennen Vorder- und Hintergrund.").font(.caption).foregroundStyle(.secondary)
            } else if metrics.flicker == nil {
                Text("Zu wenige ruhige Bildbereiche mit zwei aufeinanderfolgenden brauchbaren Masken.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if metrics.usableFrames < metrics.frames {
                Text("Nur \(metrics.usableFrames) von \(metrics.frames) Masken trennen Vorder- und Hintergrund. Das senkt die Gesamtpunktzahl.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func metric(_ label: String, _ value: Double?, _ unit: String) -> some View {
        VStack(alignment: .leading) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            if let value { Text("\(value, format: .number.precision(.fractionLength(1)))\(unit)").monospacedDigit() }
            else { Text("–").accessibilityLabel("Nicht bewertbar") }
        }
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("50 % Qualität. Der Wert schätzt ohne Referenzmaske zu gleichen Teilen, wie gut Maskenränder auf Kontrastkanten liegen und wie eindeutig die Deckkraft ist. Bilder mit weniger als je 2 % klarem Vorder- und Hintergrund zählen null. Mindestens die Hälfte der Bilder muss diese Schwelle erreichen.")
            Text("30 % Stabilität. Wir vergleichen nur aufeinanderfolgende brauchbare Masken mit höchstens 0,2 Sekunden Abstand. Flackern ist die mittlere absolute Änderung der Deckkraft in Bildbereichen mit fast unveränderter Farbe. Ab 5 % Flackern gibt es hier keine Punkte. Sind weniger als 10 % der Messpunkte vergleichbar, entfällt die Empfehlung.")
            Text("20 % Geschwindigkeit. Der Durchsatz zählt bis zur Zielbildrate. FPS und Median-Latenz messen die Verarbeitung bis zur ausgelesenen Maske nach einem Aufwärmbild. Videodekodierung und Kameraausgabe sind ausgeschlossen. Andere laufende Apps können die Zeiten beeinflussen.")
            Text("Auch die Punkte für Stabilität und Geschwindigkeit werden mit dem Anteil brauchbarer Masken gewichtet. Bei 18 von 24 brauchbaren Masken sind insgesamt höchstens 75 Punkte möglich.")
        }.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
    }

    private func isActive(_ candidate: ModelComparison.Candidate) -> Bool {
        let current = settings.configuration
        switch candidate {
        case .person: return current.provider == .apple
        case .objects: return current.provider == .appleObjects
        case .installed(let model): return settings.isActive(model)
        }
    }

    private func apply(_ candidate: ModelComparison.Candidate) {
        guard !settings.isBusy, checkInputs() else { return }
        attemptingSelection = true
        error = nil
        switch candidate {
        case .person: settings.select(.apple)
        case .objects: settings.select(.appleObjects)
        case .installed(let model):
            guard settings.installedModels.contains(model) else {
                error = ModelComparisonError.unavailableModel.localizedDescription
                return
            }
            settings.select(model)
        }
    }

    /// Also check at completion and at the click, in case the SwiftUI change callbacks are still pending.
    @discardableResult
    private func checkInputs() -> Bool {
        guard let inputs else { return false }
        guard inputs == ModelComparison.Inputs(configuration: settings.configuration,
                                              models: settings.installedModels, targetFrameRate: Int(targetFrameRate)) else {
            if task != nil { cancel() }
            self.inputs = nil
            report = nil
            clipName = ""
            attemptingSelection = false
            error = "Die Zielbildrate, ein Modellprofil oder die installierten Modelle haben sich geändert. Bitte wähle den Clip erneut."
            return false
        }
        return true
    }

    private func compare(_ url: URL) {
        guard task == nil else { return }
        report = nil
        error = nil
        cancelling = false
        attemptingSelection = false
        fraction = 0
        stage = "Öffne Videoclip …"
        clipName = url.lastPathComponent
        let config = settings.configuration, models = settings.installedModels, store = settings.comparisonStore
        let captured = ModelComparison.Inputs(configuration: config, models: models, targetFrameRate: Int(targetFrameRate))
        inputs = captured
        task = Task {
            defer { task = nil }
            do {
                let result = try await ModelComparisonRunner().compare(clip: url, configuration: config,
                    models: models, store: store, targetFrameRate: captured.targetFrameRate) { progress, label in
                        fraction = progress
                        stage = label
                    }
                try Task.checkCancellation()
                guard checkInputs() else { return }
                example = 0
                report = result
            } catch {
                inputs = nil
                if Task.isCancelled { clipName = "" }
                else { self.error = error.localizedDescription }
            }
        }
    }

    private func cancel() {
        cancelling = true
        task?.cancel()
    }
}
