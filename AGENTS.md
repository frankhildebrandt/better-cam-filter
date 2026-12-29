# BetterCam

BetterCam ist eine deutschsprachige SwiftUI-App für macOS 14 und neuer. Swift 6 mit strikter Nebenläufigkeitsprüfung gilt für alle drei Xcode-Targets. Die App verwendet Apple-Frameworks. Die Astro-Website hat eine eigene Node-Umgebung.

## Einstieg

- `App/` enthält UI und Controller auf dem MainActor. `App/Camera/` trennt Bildanalyse und Komposition auf zwei seriellen Queues. Die virtuelle Kamera lebt im separaten Target `CameraExtension/`.
- `Shared/` enthält die Bildverarbeitung, Gesten, Reactions und die lokale HyprAvatar-Anbindung. Die Extension kompiliert nur einen Teil davon. Prüfe bei neuen Dateien die Target-Zuordnung in `project.yml`.
- `Backgrounds/` enthält Profile, Mediathek und den Codex-Client. `CodexServer/` und `CodexServerKit/` betreiben den optionalen XPC-Hilfsdienst. Lokale Segmentierung unter `Shared/Segmentation/` funktioniert unabhängig von Codex.
- `project.yml` ist die Quelle für das Xcode-Projekt, Plists und Entitlements. Nach Änderungen an Targets oder Quelldateilisten mit `xcodegen generate` regenerieren und den generierten Diff prüfen. Lokale Signierung gehört nach `Config/Local.xcconfig`.
- Die technischen Website-Seiten mit `generated: true` kommen aus `README.md`. Dort bearbeiten und mit `npm --prefix website run docs:sync` synchronisieren.

## Lokal prüfen

Wähle die zum geänderten Bereich passenden Prüfungen. Die folgenden Tests kommen ohne echte Kamera, Codex-Anmeldung oder Modell-Downloads aus.

```sh
swift test
python3 Tools/verify_camera_settings.py
python3 -m unittest discover -s Tools/ci -p 'test_*.py'
xcodebuild -project BetterCam.xcodeproj -scheme BetterCam -configuration Release \
  -derivedDataPath build/ci -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build
bash Tools/ci/verify_bundle.sh build/ci/Build/Products/Release/BetterCam.app
```

SwiftPM testet `Shared/`, `Backgrounds/` und `CodexServerKit/`. Das Python-Skript kompiliert zusätzlich die App-Controller mit SwiftUI-Bindings und einem simulierten Codex-Server. Der Xcode-Build prüft die vollständige App einschließlich Kameraerweiterung und XPC-Dienst. Für die Website mit der Node-Version aus `website/.nvmrc` in `website/` die Befehle `npm ci`, `npm run docs:sync`, `npm run check` und `npm run build` ausführen.

## Bei Änderungen erhalten

- Kamera- und Gesichtsdaten bleiben lokal. Bei aktiver Hintergrundersetzung Bilder ohne passende Maske verwerfen. Markier- und Maskenvorschau dürfen den virtuellen Ausgang nicht verändern. Halte die Zahl wartender Frames begrenzt.
- Codex erhält erst bei expliziter Generierung den Profilnamen, die Profilvorgaben, den Zusatzkontext und die Referenzbilder. Für Tests synthetische Bilder, temporäre Verzeichnisse und simulierte Verbindungen verwenden. Der Verbindungstest darf weder einen Thread noch eine Generierung starten.
- Für Performancevergleiche der Maskenverarbeitung gibt es `Tools/BenchmarkMasks.swift`. Die Anleitung unter „Prüfen“ in der README nennt den optimierten Build und den Umfang der Messungen.
- Modellwechsel erst nach erfolgreicher Prüfung speichern. Bei fehlgeschlagenen Downloads oder Importen die bisherige Auswahl und vorhandene Modellprofile erhalten.
- Persönliche Bilder, Modellgewichte, Zugangsdaten und Signiermaterial aus dem Repository heraushalten. Die getrennten manuellen Prüfungen für Hardware und Installation stehen in der README unter „Prüfen“. Der Release-Ablauf ist in `docs/releases.md` dokumentiert.
