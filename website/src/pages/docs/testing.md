---
layout: ../../layouts/DocsLayout.astro
title: "Tests & Diagnose"
description: "Build-Prüfung, Swift-Tests, Maskendiagnose und manuelle Installationstests."
generated: true
---

## Prüfen

```sh
# Kompiliert App, eingebettete Extension und Codex-XPC-Dienst ohne Apple-Signierung:
xcodebuild -project BetterCam.xcodeproj -scheme BetterCam \
  -configuration Debug -derivedDataPath build CODE_SIGNING_ALLOWED=NO build

# Bildverarbeitung, Videovergleich, Modellverwaltung, Szenen, Mediathek und Codex
swift test

# Controller und SwiftUI-Bindings samt Raumprofilen, Mediathek, Szenenwechsel, Gestentest, Privatsphäre und Energiesparen
python3 Tools/verify_camera_settings.py

# Tests der Release-Skripte ohne Signiermaterial
python3 -m unittest discover -s Tools/ci -p 'test_*.py'

# Unsignierter Universal-Build und Prüfung des App-Pakets
xcodebuild -project BetterCam.xcodeproj -scheme BetterCam -configuration Release \
  -derivedDataPath build/ci -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build
bash Tools/ci/verify_bundle.sh build/ci/Build/Products/Release/BetterCam.app

# Synthetische Messung der Maskenverarbeitung ohne Kamera und Modell-Download
mkdir -p build
swiftc -O -whole-module-optimization -swift-version 6 -parse-as-library Shared/*.swift Shared/*/*.swift Tools/BenchmarkMasks.swift -o build/benchmark-masks
build/benchmark-masks

# Virtuellen Ausgang als separater Client prüfen (aktivierte Extension und laufende Kamera erforderlich):
swiftc -swift-version 6 -parse-as-library Shared/CameraConfiguration.swift Shared/VideoBuffers.swift App/Camera/CMIOProperties.swift Tools/VerifyVirtualCamera.swift -o /tmp/verify-virtual-camera
/tmp/verify-virtual-camera

# Zubehörverarbeitung mit synthetischen 1080p-Bildern messen
swiftc -O -whole-module-optimization -swift-version 6 Shared/*.swift Shared/*/*.swift Tools/BenchmarkAccessories.swift -o /tmp/benchmark-accessories
/tmp/benchmark-accessories

# Vergleich aus einem lokalen Kamerabild (optional: Screenshot-Crop in Pixeln ab links oben):
swiftc -O -swift-version 6 Shared/*.swift Shared/*/*.swift Tools/InspectMask.swift -o /tmp/inspect-mask
/tmp/inspect-mask /path/to/camera.png build/mask-evaluation
# /tmp/inspect-mask /path/to/window.png build/mask-evaluation 336 136 681 383

# Optionaler echter Netzwerk-/Modelltest (lädt beide Katalogmodelle, etwa 181 MB):
swiftc -O -swift-version 6 Shared/*.swift Shared/*/*.swift Tools/VerifyModelCatalog.swift -o /tmp/verify-model-catalog
/tmp/verify-model-catalog build/catalog-verification --all
```

Die automatischen Tests verwenden künstliche Bilder und Videoclips, temporäre
Bibliotheken und simulierte Verbindungen. Sie brauchen keine Webcam, Codex-Anmeldung
oder heruntergeladenen Modellgewichte. Der separate Client für die virtuelle Kamera
und der optionale Netzwerk-/Modelltest haben eigene Voraussetzungen.

Das Werkzeug `benchmark-masks` misst den Median und das 95. Perzentil in Millisekunden.
Es prüft das Dekodieren einer Float32-Maske mit 320 × 320 Werten und die Zubehörerkennung
für vier synthetische 1080p-Szenen mit 512, 768 und 1024 Pixeln Analysebreite. Die
Zubehörmessung umfasst das Rendern und Auslesen der Maske. Kamera, Modellvorhersage
und virtueller Ausgang sind ausgenommen. Für Vergleiche denselben Mac mit ähnlicher
Systemlast verwenden.

Das Werkzeug `benchmark-accessories` misst die Verarbeitung einer Szene mit Stuhl
und bewegtem Mikrofon. Es wertet je Auflösung 60 Bilder nach zehn Aufwärmbildern aus.

Das Diagnosewerkzeug `inspect-mask` erzeugt `before.png`, `after.png` und `mask.png` lokal und
schaltet keine Kamera ein. Eigene Kamerabilder gehören nicht ins Git-Repository.
Der Ausgabeordner `build/` ist ignoriert.

Die Profiltests prüfen unter anderem eine hohe Lehne, einen schrägen Mikrofonarm,
wechselnde Helligkeit, verdecktes oder entferntes Zubehör und getrennte Kameraauswahlen.
Der Controller-Test prüft auch Fotoimport, Leerraumaufnahme, die bewegte Zubehörmaske
und das Verwerfen verspäteter Ergebnisse abgebrochener Lernläufe. Die Tests decken unter anderem Stuhl,
Arm, farbiges Kabel, kurze Verbinder, unveränderte weiche Personenränder und
abgelehnte dunkle Hintergrundflächen ab. Zeitliche Regressionstests prüfen positive
Erkennung bei Farbdrift, kurze Erkennungslücken, bestätigte Entfernung, bewegte
Mikrofonkanten und den Wechsel zwischen Personen- und Zubehörmaske. Eine Sequenz
prüft beide Schienen eines Mikrofonarms, den reflektierenden Stecker und ein dünnes
schwarzes Kabel. Die Zwischenräume und der Hintergrund neben dem Kabel werden separat geprüft.

### Manuelle Prüfung auf dem Mac

Signiere und installiere die App mit der passenden Kameraerweiterung. Öffne
**BetterCam** zum Beispiel in QuickTime als zweite Ansicht des virtuellen Ausgangs.
Verwende für Löschtests ausschließlich entbehrliche Testkopien.

1. **Kamera und Ausgabe.** Prüfe Quelle, Start und Stopp, USB-Trennung und Beenden.
   BetterCam darf sich selbst nicht als Eingangsquelle anbieten. Schließe das
   Hauptfenster. Öffne und schließe den virtuellen Stream und prüfe, ob die Webcam
   startet und wieder freigegeben wird. Öffne das Fenster über das Kamerasymbol.
   Spätestens 500 ms ohne neue Bilder vom Producer muss der Ausgang schwarz sein.
2. **Maske und Modellvergleich.** Prüfe Haare, Mikrofon und Stuhl in Bewegung.
   Beim Markieren und in der Maskenvorschau muss der Ausgang gefiltert bleiben.
   Vergleiche einen lokalen Testclip, brich ab und prüfe die bisherige Auswahl.
   Wiederhole den Vergleich und kontrolliere alle drei Beispielbilder sowie den
   Modellwechsel nach **Übernehmen**.
3. **Modellverwaltung und Mediathek.** Prüfe eine Modellkopie und repariere sie nach
   dem Wechsel zu Apple Vision. Kontrolliere das erhaltene Profil. Markiere einen
   Hintergrund als Favoriten, suche ihn nach einem Neustart und öffne das exportierte
   PNG. Prüfe, dass aktive Modelle und ausgewählte Bilder vor dem Löschen geschützt sind.
4. **Szenen.** Wechsle zwischen zwei Hintergründen derselben Kamera über Menü und
   Tastenkürzel. Prüfe Gesten und Markierungen, danach den Neustart bei geändertem
   Ausgabeformat. Eine Szene mit abgesteckter Kamera muss ohne Wechsel abgewiesen werden.
5. **Gesten.** Teste eine Reaction per Schaltfläche und eine Handgeste im Testmodus.
   Nur die Gestenvorschau darf die Testeffekte zeigen. Verlasse die Seite mit
   gehaltener Geste. Bei aktivierten Live-Gesten soll die Reaction im Ausgang erst
   nach Loslassen und erneutem Auslösen erscheinen.
6. **Abwesenheit.** Prüfe den verdeckten Start, die gewählte Wartezeit und die
   Rückkehr mit und ohne Hintergrund. Prüfe beide Vorschauen und den virtuellen
   Ausgang auch während des Markierens. Bei verbundenem HyprAvatar müssen die
   Live-Figur verschwinden und neue Gesichtsbewegungen ausbleiben.
   Schalte in einem Videogespräch **HyprAvatar-Bühne als Kamera** ein und schließe danach das Fenster von HyprAvatar.
   Die Video-App muss erst die Bühne und dann das Abwesenheitsbild zeigen, nie dein Kamerabild.
7. **Energiesparen.** Vergleiche bei gleichem Ausgabeformat die Verarbeitungsrate
   und die Stufe mit und ohne macOS-Stromsparmodus. Kontrolliere nach Entlastung
   die Rückkehr zur vollen Qualität und die unveränderten Modellvorgaben.

Das Xcode-Projekt und generierte Plists/Entitlements werden mitgeliefert; `project.yml`
ist die Quelle für Änderungen an Targets, Build-Einstellungen und Capabilities.
