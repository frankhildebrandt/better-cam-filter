import Foundation

/// Per-image choices. The library name stays local and is never part of the prompt.
struct BackgroundDesign: Sendable {
    enum Scene: String, CaseIterable, Sendable {
        case atelier = "Atelier"
        case alps = "Alpen"
        case library = "Bibliothek"
        case orbit = "Orbit"

        var description: String {
            switch self {
            case .atelier: "Atelier mit hellem Holz, Leinen, Keramik und einer großen Pflanze am Fenster."
            case .alps: "Panoramafenster mit Blick auf die Alpen, gestaffelten Bergketten und Nebel im Tal."
            case .library: "Bibliothek mit warmem Nussbaumholz, einer Leselampe und alten Buchrücken ohne Schrift."
            case .orbit: "Observatorium im Erdorbit mit gebogenen Fensterstreben und schmaler blauer Erdsichel."
            }
        }
    }

    enum Style: String, CaseIterable, Sendable {
        case automatic = "Automatisch"
        case photo = "Fotografie"
        case watercolor = "Aquarell"
        case paper = "Papierschnitt"
        case miniature = "Miniaturwelt"
    }

    enum Light: String, CaseIterable, Sendable {
        case automatic = "Automatisch"
        case daylight = "Tageslicht"
        case evening = "Abendlicht"
        case dusk = "Blaue Stunde"
        case studio = "Studiolicht"
    }

    enum Position: String, CaseIterable, Sendable {
        case left = "Links"
        case center = "Mitte"
        case right = "Rechts"

        var area: String {
            switch self {
            case .left: "im linken Bilddrittel"
            case .center: "in der Bildmitte"
            case .right: "im rechten Bilddrittel"
            }
        }
    }

    var scene: Scene?
    var style = Style.automatic
    var light = Light.automatic
    var position = Position.center
    var name = ""

    func canGenerate(notes: String, profile: BackgroundProfile?) -> Bool {
        scene != nil || profile != nil || !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func context(notes: String) -> String {
        var lines = [String]()
        if let scene { lines.append(scene.description) }
        let details = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !details.isEmpty { lines.append(details) }
        if style != .automatic { lines.append("Bildstil: \(style.rawValue).") }
        if light != .automatic { lines.append("Licht: \(light.rawValue).") }
        lines.append("Halte den Bereich \(position.area) für Kopf und Schultern ruhig und kontrastarm. Platziere markante Details außerhalb dieses Bereichs.")
        return lines.joined(separator: "\n")
    }
}
