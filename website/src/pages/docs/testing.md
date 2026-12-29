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

# Tests für Bildverarbeitung, Profile, Mediathek, Codex-JSON-RPC und Prozesslebenszyklus:
swift test

# Kamera-Controller, SwiftUI-Ausgabewahl und Mediathek ohne Kamera prüfen
python3 Tools/verify_camera_settings.py

# Virtuellen Ausgang als separater Client prüfen (aktivierte Extension und laufende Kamera erforderlich):
swiftc -swift-version 6 -parse-as-library Shared/CameraConfiguration.swift Shared/VideoBuffers.swift App/Camera/CMIOProperties.swift Tools/VerifyVirtualCamera.swift -o /tmp/verify-virtual-camera
/tmp/verify-virtual-camera

# Zubehörverarbeitung mit synthetischen 1080p-Bildern messen
swiftc -O -whole-module-optimization -swift-version 6 Shared/*.swift Shared/Segmentation/*.swift Shared/Gestures/*.swift Shared/Reactions/*.swift Tools/BenchmarkAccessories.swift -o /tmp/benchmark-accessories
/tmp/benchmark-accessories

# Vergleich aus einem lokalen Kamerabild (optional: Screenshot-Crop in Pixeln ab links oben):
swiftc -O -swift-version 6 Shared/*.swift Shared/Segmentation/*.swift Shared/Gestures/*.swift Shared/Reactions/*.swift Tools/InspectMask.swift -o /tmp/inspect-mask
/tmp/inspect-mask /path/to/camera.png build/mask-evaluation
# /tmp/inspect-mask /path/to/window.png build/mask-evaluation 336 136 681 383

# Optionaler echter Netzwerk-/Modelltest (lädt beide Katalogmodelle, etwa 181 MB):
swiftc -O -swift-version 6 Shared/*.swift Shared/Segmentation/*.swift Shared/Gestures/*.swift Shared/Reactions/*.swift Tools/VerifyModelCatalog.swift -o /tmp/verify-model-catalog
/tmp/verify-model-catalog build/catalog-verification --all
```

Der Benchmark misst nach zehn Aufwärmbildern den Median und das 95. Perzentil von
60 Bildern pro Zubehör-Auflösung. Er umfasst das Auslesen der Bilddaten, die Suche
nach Stuhl und bewegtem Mikrofon und die Ausgabe der fertigen Maske. Die Laufzeit
von Vision und der virtuellen Kamera kommt im Live-Betrieb hinzu.

Das Diagnosewerkzeug erzeugt `before.png`, `after.png` und `mask.png` lokal und
schaltet keine Kamera ein. Eigene Kamerabilder gehören nicht ins Git-Repository;
der Ausgabeordner `build/` ist ignoriert. Die Profiltests prüfen unter anderem eine hohe Lehne, einen schrägen Mikrofonarm,
wechselnde Helligkeit, verdecktes oder entferntes Zubehör und getrennte Kameraauswahlen.
Der Controller-Test prüft auch Fotoimport, Leerraumaufnahme, die bewegte Zubehörmaske
und das Verwerfen verspäteter Ergebnisse abgebrochener Lernläufe. Die Tests decken unter anderem Stuhl,
Arm, farbiges Kabel, kurze Verbinder, unveränderte weiche Personenränder und
abgelehnte dunkle Hintergrundflächen ab. Zeitliche Regressionstests prüfen positive
Erkennung bei Farbdrift, kurze Erkennungslücken, bestätigte Entfernung, bewegte
Mikrofonkanten und den Wechsel zwischen Personen- und Zubehörmaske. Eine Sequenz
prüft beide Schienen eines Mikrofonarms, den reflektierenden Stecker und ein dünnes
schwarzes Kabel. Die Zwischenräume und der Hintergrund neben dem Kabel werden separat geprüft.

Ein erfolgreicher Build und diese Tests ersetzen keinen Installationstest. Für den
End-to-End-Test auf einem Mac: signieren und installieren, BetterCam beispielsweise
in QuickTime auswählen, Quelle und Bildfilter prüfen, Stop/Start, USB-Abziehen und
App-Beenden testen. Hauptfenster schließen und über das Kamerasymbol wieder öffnen.
Bei geschlossenem Hauptfenster den virtuellen Stream öffnen und schließen und prüfen,
ob die Webcam startet und wieder freigegeben wird. Kopfkontur, Mikrofon, Stuhl und
Schutzbereiche bei Bewegung prüfen.
Beim Markieren muss der virtuelle Ausgang weiter gefiltert bleiben. Nach spätestens
500 ms ohne Producer muss Schwarz erscheinen;
die eigene virtuelle Kamera darf nicht als Eingangsquelle angeboten werden.

Das Xcode-Projekt und generierte Plists/Entitlements werden mitgeliefert; `project.yml`
ist die Quelle für Änderungen an Targets, Build-Einstellungen und Capabilities.
