---
layout: ../../layouts/DocsLayout.astro
title: "Download & Installation"
description: "BetterCam herunterladen, die virtuelle Kamera aktivieren oder die App selbst bauen."
generated: true
---

## Download und Installation

**[BetterCam 0.1.0 für macOS herunterladen](https://github.com/frankhildebrandt/better-cam-filter/releases/download/v0.1.0/BetterCam-v0.1.0-macos-universal.zip)** ·
[Release-Notizen](https://github.com/frankhildebrandt/better-cam-filter/releases/tag/v0.1.0) ·
[SHA-256-Prüfsumme](https://github.com/frankhildebrandt/better-cam-filter/releases/download/v0.1.0/SHA256SUMS.txt)

Für **macOS 14 oder neuer**, als Universal-App für Apple Silicon und Intel.
App, Kameraerweiterung und Hilfsdienst sind mit Developer ID signiert und von Apple
notarisiert. Für die Nutzung des fertigen Pakets sind kein Xcode und kein eigenes
Apple-Developer-Konto erforderlich. Der Download ist über das öffentliche GitHub-Release verfügbar.

1. ZIP entpacken und **BetterCam.app nach /Applications (Programme)** kopieren.
2. App dort öffnen. Unter **Einstellungen → Ausgabe → Virtuelle Kamera aktivieren**
   die Erweiterung installieren und in den macOS-Systemeinstellungen erlauben.
   Je nach macOS-Version unter **Allgemein → Anmeldeobjekte & Erweiterungen →
   Kameraerweiterungen** oder **Datenschutz & Sicherheit**. macOS kann einen Neustart verlangen.
3. Unter **Einstellungen → Kamera** deine Quelle wählen. Im Hauptfenster
   **Kamera starten** und den Kamerazugriff erlauben. In deiner Video-App
   **BetterCam** auswählen. Bereits geöffnete Video-Apps gegebenenfalls neu starten.

Optional ZIP und `SHA256SUMS.txt` in denselben Ordner laden und dort prüfen:

```sh
shasum -a 256 -c SHA256SUMS.txt
```

Persönliche Hintergrundbilder und Modellgewichte sind nicht im App-Paket enthalten.
Eigene Bilder lassen sich importieren, optionale Modelle direkt in den Einstellungen laden.
Die Vorschau funktioniert auch ohne aktivierte virtuelle Kamera.

> **Versionshinweis** · Download und Screenshots zeigen 0.1.0. Szenen, Videovergleich,
> Modellreparatur, Mediathek mit Favoriten und PNG-Export, lokale Gestentests,
> automatische Privatsphäre und adaptives Energiesparen sind im aktuellen Quellstand
> enthalten. Für diese Funktionen die App wie unten beschrieben selbst bauen.

## Voraussetzungen

Die folgenden Voraussetzungen gelten nur für den Selbstbau.

- macOS 14+, Xcode mit Swift 6 und Command Line Tools.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) zum Neuerzeugen des mitgelieferten Xcode-Projekts (`brew install xcodegen`).
- Für die Installation der virtuellen Kamera: ein Apple Developer Team mit passenden
  Signierungsprofilen für App Groups und System Extensions. Ein unsignierter Build
  kann die Extension nicht aktivieren.

## Bauen und starten

```sh
xcodegen generate
open BetterCam.xcodeproj
```

In Xcode für **alle Targets** dasselbe Development Team wählen. Alternativ eine
nicht eingecheckte `Config/Local.xcconfig` anlegen:

```ini
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

Um ein vorhandenes **Developer ID Application**-Zertifikat für alle Targets zu
verwenden, zusätzlich in derselben Datei eintragen:

```ini
CODE_SIGN_STYLE = Manual
CODE_SIGN_IDENTITY = Developer ID Application
CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO
BETTERCAM_APP_PROFILE = BetterCam Developer ID
BETTERCAM_CAMERA_PROFILE = BetterCam Camera Developer ID
```

Die lokale Konfiguration gilt für Debug und Release und bleibt beim Neuerzeugen
des Projekts erhalten. Die beiden Profilnamen müssen zu den lokal installierten
Developer-ID-Profilen passen. Für die App ist **System Extension** erforderlich; die Profile
müssen zu Team, Bundle IDs, Zertifikat und aktivierten Capabilities passen.
Das Zertifikat allein ersetzt diese Berechtigungen nicht. Mit
`xcodebuild -allowProvisioningUpdates` kann Xcode bei manueller Signierung bereits
vorhandene Profile aus dem angemeldeten Konto laden.
Developer-ID-Builds enthalten keine Debugger-Berechtigung (`get-task-allow`). Für
eine Debugger-Sitzung stattdessen ein Development-Zertifikat und Development-Profile
verwenden und die lokale Einstellung `CODE_SIGN_INJECT_BASE_ENTITLEMENTS` entfernen.

Die Bundle IDs sind `de.bettercam.app`, `de.bettercam.camera` und
`de.bettercam.CodexServer` (eingebetteter XPC-Dienst). Der XPC-Dienst benötigt kein
eigenes Provisioning-Profil. Falls die App- oder Kamera-ID im
Developer Account nicht verfügbar sind, in `project.yml` ändern und die IDs in
`CameraConfiguration.swift`, `ProducerAuthorization.swift`, der App Group und
`CMIOExtensionMachServiceName` entsprechend angleichen. Die gemeinsame App Group
`$(TeamIdentifierPrefix)de.bettercam.camera` muss für beide Targets freigegeben sein.

### Developer-ID-Build für die virtuelle Kamera notarisieren

Eine gültige Developer-ID-Signatur allein reicht für die Systemerweiterung nicht.
Apple verlangt zusätzlich eine Notarisierung. Andernfalls kann die Aktivierung mit
**code signature invalid** scheitern, obwohl `codesign --verify` erfolgreich ist.
Die lokale Vorschau kann dabei weiterhin funktionieren.

Mit dem in Xcode angemeldeten Apple-Developer-Konto:

```sh
xcodebuild -project BetterCam.xcodeproj -scheme BetterCam -configuration Release \
  -archivePath build/notarization/BetterCam.xcarchive archive
xcodebuild -exportArchive -archivePath build/notarization/BetterCam.xcarchive \
  -exportOptionsPlist Config/DeveloperID-Export.plist \
  -exportPath build/notarization/upload -allowProvisioningUpdates
# Nach erfolgreicher Notarisierung:
xcodebuild -exportNotarizedApp -archivePath build/notarization/BetterCam.xcarchive \
  -exportPath build/notarization/release
codesign --verify --deep --strict build/notarization/release/BetterCam.app
codesign --verify --strict build/notarization/release/BetterCam.app/Contents/Library/SystemExtensions/de.bettercam.camera.systemextension
xcrun stapler validate build/notarization/release/BetterCam.app
spctl --assess --type execute --verbose=4 build/notarization/release/BetterCam.app
```

`Config/DeveloperID-Export.plist` verwendet die oben beschriebenen manuellen
Profilnamen und lädt ausschließlich zu Apples Notarisierungsdienst hoch. Es ist
keine Veröffentlichung im App Store. Bei anderen Profilnamen die Zuordnung anpassen.
Erst den erfolgreich notarisierten Export nach `/Applications` kopieren. Für eine
Aktivierungsfreigabe müssen Signaturprüfung, Ticketprüfung und Gatekeeper-Prüfung
erfolgreich sein; `spctl` sollte **Notarized Developer ID** ausgeben. Nach Änderungen
am signierten Programm muss der neue Build erneut notarisiert werden.

Grundlage: [Apple: System Extensions and DriverKit](https://developer.apple.com/videos/play/wwdc2019/702/?time=144),
[Apple: macOS-App zur Notarisierung hochladen](https://help.apple.com/xcode/mac/current/en.lproj/dev88332a81e.html).

1. Schema **BetterCam**, Ziel **My Mac**, bauen.
2. `BetterCam.app` aus dem Build-Verzeichnis nach **/Applications** kopieren.
3. App von dort öffnen und unter **Einstellungen → Ausgabe** auf **Virtuelle Kamera aktivieren** klicken.
4. Die Kameraerweiterung in den Systemeinstellungen erlauben. Je nach macOS-Version
   unter **Allgemein → Anmeldeobjekte & Erweiterungen → Kameraerweiterungen** oder
   **Datenschutz & Sicherheit**. macOS kann einen Neustart verlangen.
   Danach unter **Ausgabe** auf **BetterCam neu starten** klicken. Vorher bleibt das Bild in Video-Apps schwarz.
5. Unter **Einstellungen → Kamera** die Quelle auswählen.
6. In der Video-App **BetterCam** als Kamera wählen. Bereits geöffnete Video-Apps
   gegebenenfalls neu starten, damit sie das neue Gerät entdecken. Beim ersten Start
   der Webcam den Kamerazugriff erlauben.

### Menüleiste und Kamerastart

Beim Schließen des Fensters bleibt BetterCam in der macOS-Menüleiste erreichbar.
Über das Kamerasymbol kannst du im aktuellen Quellstand das Fenster wieder öffnen, eine gespeicherte Szene
laden, die laufende Kamera stoppen oder BetterCam beenden.

Sobald eine Video-App den virtuellen Kamerastream **BetterCam** öffnet, startet
die ausgewählte Webcam. Wenn die letzte Video-App den Stream schließt, gibt
BetterCam die Webcam frei, sofern keine manuell gestartete Vorschau geöffnet ist.
Für eine lokale Vorschau **Kamera starten** wählen. Beim Schließen der Vorschau
endet der lokale Kamerabedarf. Läuft BetterCam nur für eine Video-App, entfallen
die zusätzlichen Vorschaubilder für das Hauptfenster und die Gesteneinstellungen.

**Kamera stoppen** gibt die Webcam frei und pausiert einen laufenden Zugriff über
die virtuelle Kamera. Sobald alle Video-Apps den Stream geschlossen haben, ist
der automatische Start für den nächsten Zugriff wieder bereit.
Für den automatischen Start mit einer älteren Installation unter **Einstellungen →
Ausgabe** die mitgelieferte Kameraerweiterung erneut aktivieren.

**Importieren …** speichert einen Hintergrund in der Mediathek und aktiviert den Filter.
BetterCam richtet neu importierte Fotos nach ihrer gespeicherten Orientierung aus.
Die PNG-Kopien für Hintergründe und Referenzbilder haben maximal 4096 Pixel an der
längsten Seite. Die Originaldateien bleiben unverändert.
Der Schalter **Hintergrund ersetzen** schaltet die Ersetzung aus und wieder ein.
Nach einem Neustart wählst du ein Bild oder lädst eine Szene.

### HyprAvatar-Bühne

[HyprAvatar](https://github.com/frankhildebrandt/hyprmac/blob/main/Docs/HyprAvatar.md) kann dich live auf
seiner Bühne zeigen. BetterCam liefert dafür dein Kamerabild und die Personenmaske, ein ausgewählter
Hintergrund ist nicht nötig. In HyprAvatar **Figur → Aussehen → Live-Kamera** wählen.
BetterCam muss laufen und eine Kamera ausgewählt haben, startet die Webcam dann selbst
und gibt sie wieder frei, wenn die Figur die Bühne verlässt. Solange die Bühne verbunden ist, steht im Menü der
Menüleiste **Auf der HyprAvatar-Bühne**. **Kamera stoppen** gilt auch für die Bühne.

- Bei sichtbarem Kamerabild erhält HyprAvatar die Farben des ganzen Bilds und die Maske.
  Das Zimmer blendet erst HyprAvatar aus. Wenn die automatische Privatsphäre das Bild
  verdeckt, schickt BetterCam der Bühne nur Schwarz mit leerer Maske und setzt das
  Gesichtstracking aus.
- Die Bilder verlassen den Mac nicht. BetterCam gibt sie nur an ein HyprAvatar mit gültiger Signatur
  und Hardened Runtime aus demselben Developer-Team.
- Ersatzhintergrund und Reactions erscheinen nur in Vorschau und virtueller Kamera, nicht auf der Bühne.

Video-Apps können auch die ganze Bühne sehen, mit dir oder einer anderen Figur. Schalte dafür im Hauptfenster,
im Menü der Menüleiste oder unter **Einstellungen → Ausgabe** die **HyprAvatar-Bühne als Kamera** ein.
In der Video-App bleibt **BetterCam** die Kamera, umschalten kannst du auch während eines Gesprächs.

- Das Fenster von HyprAvatar muss offen sein, es darf aber verdeckt sein. Fehlt die Bühne, erscheint das
  Abwesenheitsbild. Dein Kamerabild geht in dieser Einstellung nie direkt an die Video-App.
- Die Webcam läuft dann nur, wenn die Figur auf der Bühne sie braucht oder du eine Vorschau offen hast.
- Die Vorschau in BetterCam zeigt weiterhin dein Kamerabild, nicht die Bühne.
- Übertragen wird nur das Bild. Ton und Stimme der Figur gehören nicht dazu.
- HyprAvatar zeichnet mit 1920 × 1080 Pixeln und bis zu 60 FPS. Bei einem anderen Ausgabeformat skaliert BetterCam.

Eine Figur in HyprAvatar kann dich auch nachmachen: Kopf, Blinzeln und Lächeln. In HyprAvatar **Figur → Mach mich
nach** wählen und in der ersten Sekunde geradeaus schauen, damit BetterCam deine normale Haltung lernt. Für die
Kamera gilt dasselbe wie oben, im Menü steht dann **Eine Figur in HyprAvatar macht dich nach**. HyprAvatar bekommt
dafür kein Bild, sondern je Bild nur fünf Zahlen: drei Winkel, Augen und Lächeln. Bei mehreren Menschen zählt das
größte Gesicht. Die Bühne und das Gesichtstracking verbinden sich unabhängig voneinander.
Ist einer der beiden lokalen Anschlüsse belegt, kann der andere weiterhin arbeiten.
