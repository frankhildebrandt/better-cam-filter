---
layout: ../../layouts/DocsLayout.astro
title: "Architektur"
description: "Capture, lokale Bildverarbeitung und die CoreMediaIO Camera Extension."
generated: true
---

## Architektur

```text
AVCaptureDevice → AVCaptureVideoDataOutput
  └─ FrameAnalysisStage (Bildrate, optionale Anwesenheitsprüfung, Vision oder Core ML)
     └─ FrameProcessor (Core Image, Masken, Schutzbereiche, Reactions oder Abwesenheitsbild)
        ├─ Hauptvorschau und separate Gestenvorschau (bis zu 15 FPS)
        ├─ FaceFeed (nur bei sichtbarem Bild) → Figur in HyprAvatar
        ├─ StageFeed (H.264 über Unix-Socket) → HyprAvatar-Bühne
        └─ CoreMediaIO Sink-Queue → Camera Extension → Source-Stream → Video-Apps / Browser

HyprAvatar-Bühne → StageReceiver (H.264 über Unix-Socket) → StageCamera → dieselbe Sink-Queue

Lokaler Videoclip → ModelComparisonRunner → Masken und Messwerte im Vergleichsfenster
```

- **App/Camera:** Zwei serielle Queues überlappen die Analyse des nächsten Bilds mit
  der Komposition des aktuellen Bilds. Es wartet höchstens ein analysiertes Bild auf die
  Verarbeitung. Die Maske gehört immer zum selben Bild. Bei aktiver Hintergrundersetzung
  werden Bilder ohne Maske verworfen. Wartet die Oberfläche, bleibt nur das neueste
  Vorschau-Update erhalten. Ausgabe in konfigurierbarem BGRA-Format bis 4K und 60 FPS,
  mit IOSurface-Puffern und begrenztem Pool. Die Extension wird bei Bedarf alle
  zwei Sekunden erneut gesucht, sodass die Vorschau auch ohne Installation läuft.
  `PersonPresence` prüft optional vor der Segmentierung auf Gesichter und Oberkörper.
  Bei verdecktem Bild ersetzt `AwayPicture` das gesamte Motiv. Nur die Gestenvorschau
  mischt Testeffekte ein. Der optionale `CaptureLoadGovernor` wertet die Laufzeit
  von der Bildannahme bis zum Ende der Komposition, den thermischen Zustand und den
  Stromsparmodus aus. Die Analyse und die Maskennachbearbeitung verwenden für jedes
  Bild dieselbe Qualitätsstufe.
- **CameraExtension:** stabiles Geräte-/Stream-UUID-Paar und Source-/Sink-Streams.
  Ein Producer gleichzeitig, auf die gültige Apple-Signatur von `de.bettercam.app`
  aus demselben Developer-Team wie die Erweiterung beschränkt. Die Prüfung nutzt
  den laufenden Prozess, weil CoreMediaIO die Client-Kennung auch als `unknown`
  liefern kann. Security.framework prüft die vom Kernel gehaltene Signatur ohne
  Dateizugriff auf das App-Bundle des Producers.
  Die Extension liest wartende Bilder auch bei niedrigerer Ausgabebildrate direkt
  nach. Bei Bildwiederholungen verwendet sie die bereits skalierte Ausgabe erneut. Ohne aktuelle
  Frames spätestens nach 500 ms Schwarz; beim regulären Stop wird das letzte Bild
  sofort verworfen. Die Kamera gibt keine eigenen Hardware-Captures in Auftrag.
- **Shared:** Ausgabeformat, Seitenverhältnis, Vision-Segmentierung, Schutzmaske,
  Masken-Compositing und Sample-Puffer. Masken werden in normalisierten Koordinaten
  auf das bereits zugeschnittene Kamerabild abgebildet, ohne erneuten Aspect-Fill-Crop.
  `AccessoryMaskRefiner` begrenzt die Analysebreite auf die gewählte Zubehör-Auflösung.
  Für die Suche nach Zubehör liest BetterCam die ursprüngliche Vision-Maske, sofern
  keine Maskenkorrektur vorliegt. Die Kantenverfeinerung der Personenmaske läuft so
  erst für die Ausgabe. `AccessoryRegions` ergänzt begrenzt verbundene Komponenten. `AccessoryTemporalFilter`
  bestätigt nur zusätzliche Zubehörpixel; die aktuelle hochauflösende Personenmaske
  und explizite Schutzbereiche bleiben davon unabhängig.
  Weitere Filter werden vor dem Rendern in `FrameProcessor` ergänzt und gelten
  damit gleichzeitig für Vorschau und virtuelle Kamera.
- **Shared/Scenes** enthält `CameraSceneStore` zum Prüfen und Speichern lokaler
  Szenen. `CameraSceneModel` in der App validiert die Verweise auf Kamera, Mediathek
  und Modell vor dem Wechsel.
- **Shared/Segmentation** enthält auch den `ModelComparisonRunner`. Er verarbeitet
  Videodateien getrennt vom Kamerastream mit eigenen Modellinstanzen und eigenem
  Core-Image-Kontext.
- **Shared/Stage:** Bild für die HyprAvatar-Bühne mit 1920 × 2160 Pixeln, oben die Farben,
  unten die Maske. VideoToolbox komprimiert es mit niedriger Latenz. `StageListener` öffnet
  `stage.sock` im App-Group-Ordner, `StageAuthorization` prüft den verbundenen Prozess. Eine bestehende
  Verbindung zählt als Kamerabedarf. Ist ein Empfänger zu langsam, entfallen Bilder für ihn, ohne die
  virtuelle Kamera aufzuhalten. Bei verdecktem Kamerabild sind beide Bildhälften schwarz.
  Beim Wechsel zwischen Livebild und Abwesenheitsbild verwirft BetterCam ausstehende
  Übertragungen und beginnt die nächste Bildfolge mit einem vollständigen Schlüsselbild.
- **Bühne als Kamera:** Ist die Bühne als Kamera eingeschaltet und nutzt eine Video-App die virtuelle Kamera,
  öffnet `StageReceiver` zusätzlich `output.sock`. HyprAvatar verbindet sich, erhält ein Byte mit der
  gewünschten Bildrate und schickt H.264 im selben Paketformat wie `stage.sock`, nur in der Gegenrichtung.
  `StageCamera` gibt immer nur das neueste Bild an die virtuelle Kamera weiter und überbrückt Lücken mit
  `AwayPicture`. Weil die Erweiterung nur einen Producer annimmt, gibt `CaptureEngine` sie vor dem Wechsel frei.
- **Shared/Face:** `FaceReader` misst mit Vision das größte Gesicht im Kamerabild, `FaceTracker` macht daraus ruhige
  Werte relativ zur Haltung der ersten Sekunde, `FaceFeed` sendet sie über `face.sock`. Verbindung und Prüfung
  des Empfängers teilt es sich mit `Shared/Stage`. Kommt ein Bild an, bevor das letzte gemessen ist, entfällt es.
  Während das Abwesenheitsbild aktiv ist, erhält `FaceFeed` keine neuen Kamerabilder.

1080p/30 ist das Ausgabeformat, keine garantierte Verarbeitungsleistung. Vision und
Kamerahardware bestimmen die effektive Bildrate; die Extension wiederholt bei kurzen
Lücken den letzten Frame. Die Vision-Analyse arbeitet auf einem verkleinerten Bild
standardmäßig mit maximal 768 Pixeln Breite; Analysebreite und Ausgabeformat sind einstellbar. Segmentierung kann
an Haaren, schnellen Bewegungen oder bei schlechtem Licht sichtbare Kanten erzeugen.
BetterCam zeichnet weder Video noch Ton auf. Für die Aktivierung eines
Developer-ID-Builds der virtuellen Kamera ist der oben beschriebene Notarisierungsweg erforderlich.
