---
layout: ../../layouts/DocsLayout.astro
title: "Überblick"
description: "BetterCam herunterladen, einrichten und verstehen. Hier beginnt dein Weg zur eigenen virtuellen Kamera."
---

BetterCam ist eine native macOS-Webcam-App in SwiftUI. Du wählst eine Kamera, ersetzt auf Wunsch den Hintergrund und gibst das verarbeitete Bild über die virtuelle Kamera **BetterCam** an eine Video-App weiter. Die erste veröffentlichte Version ist **0.1.0**.

**[BetterCam 0.1.0 herunterladen](https://github.com/frankhildebrandt/better-cam-filter/releases/download/v0.1.0/BetterCam-v0.1.0-macos-universal.zip)** · [Release-Notizen](https://github.com/frankhildebrandt/better-cam-filter/releases/tag/v0.1.0) · [Prüfsumme](https://github.com/frankhildebrandt/better-cam-filter/releases/download/v0.1.0/SHA256SUMS.txt)

Signierte und notarisierte Universal-App für macOS 14+, Apple Silicon und Intel. [Screenshots aus Version 0.1.0](./screenshots/).

## In drei Schritten zum Kamerabild

1. **Herunterladen und installieren.** ZIP entpacken und die App nach `/Applications` kopieren. Das fertige Paket benötigt kein Xcode oder eigenes Developer-Konto. [Installation, Prüfsumme und optionaler Selbstbau](./build/).
2. **Kamera aktivieren.** Unter **Einstellungen → Ausgabe** die virtuelle Kamera aktivieren und die Erweiterung in macOS erlauben. Unter **Einstellungen → Kamera** eine Quelle auswählen, im Hauptfenster **Kamera starten** und Kamerazugriff zulassen.
3. **Bild gestalten.** Über **Importieren …** einen Hintergrund in der Mediathek speichern und aktivieren. In deiner Video-App **BetterCam** als Kamera wählen. Bereits offene Video-Apps gegebenenfalls neu starten.

Die lokale Vorschau funktioniert auch ohne aktivierte virtuelle Kamera. Ein unsignierter Prüf-Build kann die Systemerweiterung nicht aktivieren.

Für die Freistellung kannst du [Apple Vision, U²-Net oder eigene Core-ML-Modelle](./models/#bilderkennungsmodelle) verwenden. Der [Schutzpinsel](./camera/#person-und-zubehör-erkennen) hält feste Bildbereiche sichtbar. Wie du optional [Hintergründe mit Codex erzeugst](./backgrounds/), zeigt die Anleitung zu Profilen und Referenzbildern.

## Neu im Quellstand

Für die folgenden Funktionen brauchst du einen [eigenen Build aus dem aktuellen Quellcode](./build/#bauen-und-starten). Der Download und die Screenshots zeigen Version 0.1.0.

- **[Szenen](./camera/#szenen-speichern-und-wechseln)** speichern Kamera, Ausgabe, Bildauswahl, Modell, Gesten und Schutzmarkierungen. In BetterCam wechselst du mit **⌥⌘1** bis **⌥⌘9** zwischen den ersten neun Szenen.
- **[Videovergleich](./models/#modelle-mit-einem-videoclip-vergleichen)** zeigt dir an einem lokalen Clip, welche Masken Apple Vision und installierte Core-ML-Modelle liefern. Prüfe die geschätzte Qualität am Original und entscheide selbst, welches Modell du übernimmst.
- **[Modellverwaltung](./models/#installierte-modelle-verwalten) und [Mediathek](./backgrounds/#mediathek-und-speicherung)** zeigen den Speicherbedarf. Prüfe oder repariere Modellkopien, finde Hintergründe über Namen und Favoriten und exportiere sie als PNG.
- **[Gestentests](./models/#gesten-reactions)** zeigen Probeeffekte nur in den Einstellungen. Deine Handbewegungen bleiben im Videoanruf sichtbar. In Version 0.1.0 erscheint auch der Testeffekt im Anruf.
- **[Automatische Privatsphäre](./camera/#automatische-privatsphäre)** blendet auf Wunsch bei Abwesenheit „Kurz abwesend“ ein. Die Webcam bleibt aktiv. Auch andere Personen können die Rückkehr auslösen.
- **[Adaptives Energiesparen](./camera/#adaptiv-energie-sparen)** reduziert bei Bedarf die Verarbeitung. Die gewählte Ausgabeauflösung und deine Modellprofile bleiben erhalten.

## Lokal verarbeitet, optional erweitert

Die laufenden Kamerabilder werden lokal auf deinem Mac verarbeitet. Apple Vision ist standardmäßig verfügbar. Für optionale Modelle werden Modelldateien heruntergeladen; dafür werden keine Kamerabilder hochgeladen.

Bei der optionalen Bildgenerierung überträgt Codex den Profilnamen, deine Vorgaben, den Zusatzkontext und die Referenzbilder an OpenAI. Laufende Kamerabilder werden dafür nicht verwendet. Ein angemeldetes Codex-Konto mit Bildgenerierung ist erforderlich.

## Ausgabe und Grenzen

Unter **Einstellungen → Ausgabe** wählst du bei gestoppter Kamera **HD, Full HD, QHD oder 4K** und **15, 24, 25, 30 oder 60 FPS**. Standard ist Full HD bei 30 FPS. Die tatsächliche Verarbeitungsbildrate hängt von Kamera, Mac und ausgewähltem Modell ab. Haare, schnelle Bewegungen und schlechtes Licht können sichtbare Maskenkanten verursachen. [Schutzbereiche](./camera/#person-und-zubehör-erkennen) sind ortsfest und folgen keinen Objekten.

Audio und Videoaufzeichnung gehören nicht zum aktuellen Funktionsumfang. Das App-Paket enthält keine persönlichen Hintergrundbilder und keine zusätzlichen Modellgewichte.

## Für die Entwicklung

Die [Architektur](./architecture/) beschreibt den Weg vom Kameraframe zur Camera Extension. Unter [Tests & Diagnose](./testing/) findest du den unsignierten Build-Check, `swift test` und Werkzeuge zur Maskenprüfung. Der [Pages-Leitfaden](./pages/) erklärt diese Astro-Website und ihre Veröffentlichung.
