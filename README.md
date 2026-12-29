<img src="App/Assets.xcassets/AppIcon.appiconset/icon_1024.png" width="64" height="64" alt="BetterCam App-Icon">

# BetterCam

[Website & Dokumentation](https://frankhildebrandt.github.io/better-cam-filter/) ·
[Download & Installation](https://frankhildebrandt.github.io/better-cam-filter/docs/build/) ·
[Media Kit](https://frankhildebrandt.github.io/better-cam-filter/marketing/)

Die Astro-Website liegt unter [`website/`](website/README.md). Der
[Pages-Workflow](.github/workflows/pages.yml) prüft Pull Requests und veröffentlicht
Änderungen auf `main`; die technische Web-Dokumentation wird aus dieser README übernommen.

GitHub-Releases werden mit dem Workflow **Release macOS** gebaut, signiert und
notarisiert. Einmaliges Secret-Setup und Release-Ablauf: [docs/releases.md](docs/releases.md).

BetterCam ist eine native SwiftUI-App für macOS. Wähle eine Kamera, ersetze auf Wunsch den
Hintergrund mit Apple Vision oder Core ML und nutze **BetterCam** als virtuelle Kamera
in deinen Video-Apps. Die Ausgabe reicht von HD (1280 × 720) bis 4K (3840 × 2160) mit
15 bis 60 FPS. Standard ist Full HD mit 30 FPS. Die Kameraverarbeitung läuft lokal.
Optional lassen sich neue Hintergrundbilder über einen lokalen Codex App Server erzeugen.

Im **aktuellen Quellstand** kannst du [Szenen speichern](#szenen-speichern-und-wechseln),
[Modelle mit einem Videoclip vergleichen](#modelle-mit-einem-videoclip-vergleichen),
[Modellkopien verwalten](#installierte-modelle-verwalten) und
[Hintergründe als PNG exportieren](#mediathek-und-speicherung). Außerdem kannst du
[Gesten lokal üben](#gesten-reactions), bei Abwesenheit das
[Bild verdecken](#automatische-privatsphäre) und [adaptiv Energie sparen](#adaptiv-energie-sparen).

Für die Arbeit am Quellcode fasst [AGENTS.md](AGENTS.md) die Zuständigkeiten der
Targets, die lokalen Tests und die Grenzen beim Umgang mit Kameradaten zusammen.

Das App-Icon liegt in `App/Assets.xcassets/AppIcon.appiconset` mit allen macOS-Größen
von 16 bis 1024 Pixeln. Xcode erzeugt daraus das Dock-/Finder-Icon; der App-Kopf nutzt
dasselbe Icon. Der Entwurf wurde mit dem integrierten Imagegen-Werkzeug erstellt;
der vollständige Prompt steht in [`assets/bettercam-icon-prompt.txt`](assets/bettercam-icon-prompt.txt).

## Lizenz

BetterCam steht unter der [MIT-Lizenz](LICENSE), Copyright © 2026 Frank Hildebrandt.

Das Projekt bindet keine externen Bibliotheken ein; es verwendet die mit macOS
gelieferten Apple-Frameworks. Für diese gelten weiterhin Apples Lizenzbedingungen.

Die optional herunterladbaren **U²-Net- und U²-NetP-Modelle** sind nicht im Repository
oder App-Bundle enthalten und behalten ihre eigene
[Apache-2.0-Lizenz](https://github.com/xuebinqin/U-2-Net/blob/master/LICENSE).
Die [Core-ML-Konvertierungen](https://github.com/john-rocky/CoreML-Models#u2net)
werden ebenfalls mit dieser Lizenz ausgewiesen. Sie erfordern keine Änderung der
MIT-Lizenz von BetterCam. Bei einer Weiterverteilung der Modelle müssen die
[Apache-2.0-Bedingungen](https://www.apache.org/licenses/LICENSE-2.0#redistribution)
eingehalten werden, insbesondere die Beigabe des Lizenztexts und die Beibehaltung
der einschlägigen Urheberrechts- und gegebenenfalls NOTICE-Hinweise. Für selbst
importierte Modelle gelten die jeweiligen Lizenzen ihrer Anbieter.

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

## Screenshots

Echte Aufnahmen aus **BetterCam 0.1.0** mit gestoppter Kamera. Die Seitenleiste im
Hauptfenster ist ausgeblendet; persönliche Hintergründe und Mediathek-Miniaturen
werden nicht gezeigt. Die Bilder zeigen die Bedienoberfläche, keine Freistellungs- oder Leistungsmessung.

![Hauptfenster mit gestoppter Kamera und ausgeblendeter Seitenleiste](website/public/media/screenshots/bettercam-0.1.0-preview.png)

![Einstellungen für Ausgabeformat und virtuelle Kamera](website/public/media/screenshots/bettercam-0.1.0-output.png)

![Bilderkennung mit U²-Net und Maskeneinstellungen](website/public/media/screenshots/bettercam-0.1.0-recognition.png)

Alle sechs Aufnahmen mit Kameraauswahl, Gesten und Modellkatalog findest du in der
[kompletten Screenshot-Galerie](https://frankhildebrandt.github.io/better-cam-filter/docs/screenshots/).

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

```xcconfig
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

Um ein vorhandenes **Developer ID Application**-Zertifikat für alle Targets zu
verwenden, zusätzlich in derselben Datei eintragen:

```xcconfig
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

## Hintergründe mit Codex erzeugen

> Diese Anleitung beschreibt den aktuellen Quellstand. Im Download 0.1.0 fehlen
> der Verbindungstest, die Anfragevorschau und die neuen Mediathekfunktionen.

Für die Kamera, die lokale Bilderkennung und den Import eigener Hintergründe
brauchst du kein Codex-Konto. Die optionale Bildgenerierung setzt eine aktuelle
Codex CLI auf **demselben Mac** voraus. Melde dich im Terminal mit einem Konto an,
das Bildgenerierung unterstützt.

```sh
codex login
```

Unter **Einstellungen → Hintergründe → Verbindung** kannst du mit **Verbindung prüfen**
testen, ob der lokale Codex App Server antwortet. Dafür ist kein Profil nötig.
BetterCam sendet nur die Protokollinitialisierung und trennt die Verbindung danach.
Nach spätestens 15 Sekunden endet die Prüfung. Sie startet keine Generierung, überträgt
keine Profilinhalte und prüft weder die Anmeldung noch das verfügbare Bildkontingent.

### Ein Bild gestalten

1. Im Hauptfenster **Hintergrund erzeugen …** öffnen. Mit **Ohne Profil** genügt eine
   Bildbeschreibung oder eine Szenenidee wie **Atelier**, **Alpen**, **Bibliothek** oder **Orbit**.
2. Bei Bedarf Stil und Licht auswählen. Die **Sitzposition** bestimmt, wo Codex Platz
   für Kopf und Schultern lassen soll. Die Silhouette zeigt den gewünschten Bereich.
3. **Anfrage prüfen …** zeigt die Bildbeschreibung und die Namen der Referenzbilder.
   Der optionale Name in der Mediathek bleibt lokal.
4. **Hintergrund erzeugen** speichert das fertige Bild in der Mediathek. Wer während eines
   Gesprächs experimentiert, kann **Nach dem Erzeugen aktivieren** ausschalten. BetterCam
   merkt sich die Wahl. Die Kamera muss zum Erzeugen eines Bildes nicht laufen.

Für wiederkehrende Vorgaben unter **Profile verwalten … → Neues Profil …** einen Namen
und den **Pre-Prompt** eintragen. Über **Bilder hinzufügen …** lassen sich Logos und
Stilvorlagen hinzufügen. BetterCam erstellt PNG-Kopien ohne EXIF- und GPS-Daten.
Fehlt eine Referenz, ist sie beschädigt oder sind die Kopien zusammen größer als
45 MiB, stoppt die Generierung vor dem Verbindungsaufbau.

Bei jeder Generierung gehen die Beschreibung und bei gewähltem Profil dessen Name,
Pre-Prompt und alle Referenzbilder über Codex an OpenAI. Kamerabilder bleiben lokal.
Profile lassen sich unter **Einstellungen → Hintergründe** bearbeiten und löschen.
Wechselst du während der Generierung das Bild oder schaltest du den Filter aus,
behält BetterCam deine neuere Auswahl bei.

### Mediathek und Speicherung

Im Hauptfenster zeigt **Schnellzugriff** bis zu vier Favoriten und füllt die übrigen
der acht Plätze mit den neuesten Bildern. Im Dropdown kannst du auch **Alle Bilder**,
**Favoriten**, **Generiert**, **Ohne Ordner**, einen Ordner oder einen Tag auswählen.
Bei mehr als acht Treffern blätterst du mit den Pfeilen. BetterCam merkt sich den Filter
und öffnet die Mediathek im gewählten Bereich. Ist ein Ordner ausgewählt, landen neue
Importe aus dem Hauptfenster dort.

Ein Klick auf die Miniatur aktiviert den Hintergrund sofort. Der Stern ändert nur den
Favoritenstatus. Mit Rechtsklick → **Bearbeiten …** änderst du Namen, Ordner und Tags,
während dein Kamerabild unverändert bleibt.

In der **Mediathek …** ändert die Auswahl allein den Kamera-Ausgang nicht. Mit
**Als Hintergrund verwenden** oder **⌘↩** wird das ausgewählte Bild aktiv.

- **Importieren …** kopiert ein oder mehrere Bilder in den geöffneten Ordner der Mediathek.
  Hochformatfotos berücksichtigen die hinterlegte Bildausrichtung.
- Über das Ordnersymbol einen Ordner anlegen. Das Menü daneben benennt ihn um oder
  entfernt ihn. Seine Bilder bleiben unter **Ohne Ordner** erhalten.
- **Bearbeiten …** ändert Name, Ordner und kommaseparierte Tags. Über den Stern
  markierst du Favoriten. Mit **⌘-Klick** oder den Auswahlkreisen lassen sich mehrere
  Bilder verschieben, mit Tags versehen oder als Favoriten markieren.
- Die Suche berücksichtigt Bildnamen, Ordner und Tags gleichzeitig. Sortiere nach
  Datum oder Name. **Generiert** zeigt die mit dieser Version erzeugten Bilder.
  Bei älteren Einträgen wurde die Herkunft noch nicht gespeichert.
- Im **Papierkorb** kannst du Bilder wiederherstellen oder endgültig löschen.
  Die ursprünglichen Dateien bleiben erhalten. Um den aktiven Hintergrund zu entfernen,
  wähle zuerst ein anderes Bild. Das gilt auch bei ausgeschaltetem Filter. Eine
  Szene mit einem Bild im Papierkorb lässt sich nach dem Wiederherstellen wieder laden.
- Die Mediathek zeigt den Speicherbedarf und fehlende Bilder an. **Als PNG …** exportiert
  das gespeicherte Bild unverändert. Dabei entsteht keine Aufnahme der Kamera.

Beim ersten Speichern werden alte Mediathek-Einträge um die neuen Verwaltungsdaten
ergänzt. Die Bilddateien behalten ihre bisherigen Namen und Speicherorte. Ein vorhandenes
`last-background.png` wird einmalig übernommen. Auch nach dem Löschen eines Profils
bleiben die damit erzeugten Bilder verfügbar.

Kann BetterCam die Mediathek nicht lesen, startet es keine Generierung. Scheitert
erst das Speichern, bleibt das fertige Bild bis zum Beenden der App im Arbeitsspeicher.
Im Hauptfenster kannst du es mit **Erneut speichern** ohne neue Anfrage in die
Mediathek übernehmen. Über **Ungespeichertes Bild … → Bild kopieren** kannst du
es auch in eine andere App einfügen. Beim Beenden warnt BetterCam vor einem
ungespeicherten Bild.

Profile, importierte Bilder und die Mediathek liegen im
Application-Support-Verzeichnis der App unter `BetterCam/Backgrounds`.
Das ausgewählte Profil und die Codex-Verbindungseinstellungen bleiben nach einem Neustart
erhalten. Den Kamerahintergrund aktivierst du pro Sitzung direkt oder über eine Szene.

### Automatischer Start und eigener Server

**Codex automatisch bei Bedarf starten** ist standardmäßig aktiviert. BetterCam
sucht Codex im `PATH`, in den üblichen Homebrew-Verzeichnissen, unter
`~/.npm-global/bin`, `~/.local/bin` und in der Codex-App unter `/Applications` oder
`~/Applications`. Für Prüfung und Generierung startet ein eingebetteter, separat signierter XPC-Dienst
`codex app-server --listen stdio://` und transportiert dessen JSON-RPC-Nachrichten
über Pipes. Nach Erfolg, Fehler, Abbruch oder beim Beenden der App wird der eigene
Prozess beendet. Der Hilfsdienst läuft außerhalb der App-Sandbox, damit Codex auf seine
bestehende Anmeldung und Konfiguration zugreifen kann. BetterCam selbst und die
Kameraerweiterung behalten ihre macOS-Sandbox. Die App darf über die Systemdialoge
ausgewählte Dateien lesen und schreiben (`com.apple.security.files.user-selected.read-write`).
So kannst du Bilder, Modelle und Videoclips öffnen und PNG-Kopien exportieren.
Die Kameraerweiterung erhält keinen Netzwerkzugriff. BetterCam speichert keinen API-Key.

Wer einen eigenen App Server verwenden möchte, deaktiviert den automatischen Start
und trägt eine lokale WebSocket-Adresse ein, beispielsweise `ws://127.0.0.1:4500`.
Diesen Server mit `codex app-server --listen ws://127.0.0.1:4500` selbst starten.
Die App akzeptiert ausschließlich lokale `ws://`-Adressen mit `127.0.0.1`, `localhost`
oder `[::1]`, ohne Anmeldedaten, Abfrageparameter oder Fragment. BetterCam lehnt
Weiterleitungen ab. Selbst gestartete Server bleiben nach der Nutzung aktiv.

Für jede Generierung wird ein eigener temporärer Thread mit `workspace-write` und
`approvalPolicy: never` angelegt. Interaktive Freigabeanfragen werden abgelehnt.
**Abbrechen** unterbricht den laufenden Turn. Für den Verbindungsaufbau gelten
15 Sekunden, für die anschließende Generierung 15 Minuten. Bei einem Fehler oder Abbruch bleibt das bisherige
Kamerahintergrundbild aktiv.

BetterCam zeigt Fehler des Servers an. Der optionale WebSocket-Transport des App Servers ist
experimentell. Protokollgrundlage: [offizielle OpenAI-Dokumentation zum Codex App Server](https://learn.chatgpt.com/docs/app-server).

## Einstellungen und Modellauswahl

Die Einstellungen öffnest du unten in der Seitenleiste oder über **BetterCam →
Einstellungen …** (`⌘,`). Im aktuellen Quellstand gibt es sechs Kategorien.

- **Kamera** · Quelle, Eingangsstatus, automatische Privatsphäre und Energiesparen
- **Ausgabe** · Auflösung, Bildrate und Aktivierung der virtuellen Kamera
- **Gesten** · Handerkennung, Reaction-Zuordnungen und lokale Vorschau
- **Bilderkennung** · Aktives Modell, Ausführungsparameter, Maskenoptimierung und Maskenvorschau
- **Modelle** · Videovergleich, Download, Import und Verwaltung lokaler Core-ML-Modelle
- **Hintergründe** · Generierungsprofile, Referenzbilder und Serververbindung

Im Hauptfenster bleiben Start/Stopp, Szenen, Raumprofile, Hintergrundauswahl und Schutzmarkierungen direkt erreichbar.
Ein aktives Raumprofil nutzt die Personenerkennung von Apple Vision. Mit **Ohne Profil**
gelten wieder das hier gewählte Modell und seine Maskeneinstellungen.

### Gesten-Reactions

Unter **Einstellungen → Gesten** lassen sich zwölf Handgesten konfigurieren. Die
Gestenerkennung ist zunächst ausgeschaltet und lässt sich dort aktivieren. Halte
eine Geste etwa 0,6 Sekunden ruhig und senke die Hand anschließend kurz, bevor du
erneut auslöst. Eine gehaltene Geste startet ihre Reaction nur einmal. Pro Slot
stehen **Keine Reaction** und die jeweils passenden Animationen zur Auswahl;
Zuordnungen und Aktivierung werden automatisch gespeichert.

Sechs eigene Animationen sind enthalten:

| Geste | Standard-Reaction |
| --- | --- |
| Peace-Zeichen | **Bunny Peek:** neugieriges Häschen mit wackelnden Ohren |
| Daumen hoch | **Good Bean:** hüpfender Buddy mit goldenen Sternen |
| Offene Hand | **Paw Five:** High Five von einer Katzenpfote |
| Herzhände | **Love Puff:** rosa Herz mit Gesicht und aufsteigenden Herzchen |
| Zwei offene Hände | **Rainbow Yay:** Pastellregenbogen mit Wolken hinter der Person |
| Fingerherz | **Tiny Love:** pulsierendes kleines Herz an den Fingern |

Zweimal Daumen hoch und doppeltes Peace unterstützen ebenfalls passende Reactions,
sind zunächst aber unbelegt. Daumen runter, zweimal Daumen runter, Faust und
Zeigefinger hoch werden erkannt und angezeigt, haben derzeit jedoch keine passende
Reaction. Die Einstellungsseite zeigt auch diese Slots ausdrücklich an.

**Im aktuellen Quellstand** kannst du oben unter **Gesten** die Kamera starten und
den Effekt in der kleinen Vorschau prüfen. Bei verdecktem Kamerabild sind Tests gesperrt.

- **Testen** spielt die zugeordnete Animation ausschließlich in dieser Vorschau ab,
  auch bei ausgeschalteter Gestenerkennung. **In Version 0.1.0 erscheint der Test
  direkt im Kamera-Ausgang.** Teste dort vor dem Anruf.
- **Handgesten nur hier testen** lässt dich auch die Erkennung üben. Halte etwa
  ein Peace-Zeichen, bis die Vorschau die Geste und die zugeordnete Reaction zeigt.
  Nur der Effekt bleibt privat. Dein Kamerabild samt Handbewegung läuft in einer
  verbundenen Video-App weiter. Der Testmodus endet beim Ausschalten oder Verlassen
  der Gestenseite. Senke eine noch gehaltene Hand, bevor du live erneut auslöst.
- **Gesten im Kamera-Ausgang aktivieren** zeigt außerhalb des Testmodus ausgelöste
  Reactions in der normalen Vorschau und in Video-Apps, die **BetterCam** verwenden.
  Ein Ersatzhintergrund ist optional. Die Personenmaske hält den Regenbogen hinter der
  Person. Die übrigen Animationen liegen vor dem Kamerabild.

Die Erkennung verwendet Apple Vision lokal und analysiert höchstens zwei Hände auf
verkleinerten Bildern mit maximal zehn Analysen pro Sekunde. Es gibt nur einen
gleichzeitig laufenden Analyseauftrag; Kamerabilder werden nicht hochgeladen.
Herzhände und Fingerherzen sind experimentell. Verdeckte Hände, Bewegungsunschärfe
und ungünstige Kamerawinkel können die Erkennung verhindern. Bei zwei sichtbaren
Händen lösen nur unterstützte Zwei-Hand-Gesten aus. Für erneutes Auslösen die Hände
kurz senken. Apples eigene Reactions können im macOS-Videomenü zusätzlich aktiv sein
und dort bei Bedarf ausgeschaltet werden.

### Bilderkennungsmodelle

Unter **Bilderkennung → Modell** stehen
**Apple Vision**, **Apple Vision · Vordergrundobjekte**, **U²-NetP**, **U²-Net** und eigene importierte Modelle zur Auswahl. Die Auswahl gilt für Vorschau
und virtuelle Kamera und bleibt nach einem Neustart erhalten.

Unter **Einstellungen → Bilderkennung → Aufnahme-Preset** lassen sich Modell,
Maske und Zubehör-Erkennung gemeinsam wählen. Für ein Mikrofon am Arm vor dem
Oberkörper empfiehlt sich **Person & Mikrofonaufbau**.

| Aufnahme-Preset | Modell | Zubehörbreite | Geeignet für |
| --- | --- | --- | --- |
| Stuhl & Mikrofon · Schnell | Apple Vision | 512 Pixel | Bei niedriger Bildrate mit Stuhl und Mikrofon |
| Person & Mikrofonaufbau | Apple Vision · Vordergrundobjekte | – | Person mit Mikrofon, Arm und Kabel als zusammenhängender Vordergrund, meist ohne Stuhl |
| Mikrofon · Feine Kabel | Apple Vision | 1024 Pixel | Dünne Kabel, feine Streben und reflektierende Stecker |
| Mikrofon · Ausgewogen | Apple Vision | 768 Pixel | Mikrofon und Arm, wenn die höchste Detailstufe die Bildrate zu stark senkt |
| Videocall · Standard | Apple Vision | 512 Pixel | Breite Arme und geringeren Rechenaufwand |

**Stuhl & Mikrofon · Schnell** nutzt die ausgewogene Vision-Qualität und reduziert
auch die Personenanalyse auf 512 Pixel Breite. Feine Haare und Kabel können dabei
verloren gehen. **Videocall · Standard**, **Mikrofon · Ausgewogen** und
**Mikrofon · Feine Kabel** verwenden die präzise Personenmaske bei bis zu
768 Pixeln Breite und ergänzen das Zubehör separat. **Person & Mikrofonaufbau** verwendet die Vordergrundmaske bei
1920 Pixeln Analysebreite ohne Ergänzungen und schneidet nur ihren weichen Rand enger.
In einer 32 Sekunden langen Schreibtischaufnahme (961 Bilder, 1080p, Apple M5 Pro)
brauchte diese Maske im Median 14 ms pro Bild. **Mikrofon · Feine Kabel** lag mit
derselben Aufnahme bei 53 ms und ließ Löcher am Mikrofonstecker. Das ist eine einzelne
Szene und keine Zusage für andere Räume. Einzelne Einstellungen lassen sich anschließend anpassen.
Passt die Kombination zu keinem Preset, zeigt die App **Benutzerdefiniert**.
Die Auswahl wird für den nächsten Start gespeichert.

Für freistehende Gegenstände steht auch **Apple Vision · Vordergrundobjekte** direkt auf
dem Mac zur Verfügung. Es übernimmt die auffälligen Objekte jedes Bildes. Dazu können
auch Gegenstände im Zimmer gehören. Voreingestellt ist **Scharfe Objektkante**:
Die Objektmaske bleibt unverändert, nur ihr weicher Rand wird enger. **Mikrofon, Arm & Kabel**
ergänzt sie mit der Personen- und Zubehörerkennung, falls Teile fehlen. Das kostet einen
zweiten Vision-Durchlauf und kann Stuhlreste zurückbringen. **Nur stabilisieren** zeigt die zeitlich gestützte Objektmaske allein.

**U²-NetP** ist die
empfohlene kleine Alternative für einen ersten Live-Versuch; **U²-Net** ist die größere
Variante für einen Qualitätsvergleich. Die Auswahl eines noch nicht installierten
Modells oder **Herunterladen und verwenden** startet den Download mit Fortschritt und
Abbruchmöglichkeit. Erst nach Größen-/SHA-256-Prüfung, Kompilierung und erfolgreicher
Testinferenz wird das neue Modell aktiviert. Währenddessen bleibt die bisherige
Auswahl erhalten. Fehler und Abbrechen ändern sie nicht. Bereits heruntergeladene
Modelle bleiben gespeichert und lassen sich ohne erneuten Download auswählen.

Die Core-ML-Konvertierungen stammen aus [john-rocky/CoreML-Models](https://github.com/john-rocky/CoreML-Models#u2net),
das von den [U²-Net-Autoren](https://github.com/xuebinqin/U-2-Net) verlinkt wird. Beide
Modelle stehen unter [Apache-2.0](https://github.com/xuebinqin/U-2-Net/blob/master/LICENSE).
Die Modellkarte zeigt Dateigröße, Lizenz und Quelle. Downloads erfolgen direkt vom
verlinkten Google-Drive-Host; Kamerabilder werden nicht hochgeladen. Der Katalog enthält
feste Dateigrößen und Prüfsummen in `SegmentationModelCatalog.swift`.

Beide Modelle segmentieren allgemeine Vordergrundobjekte bildweise und besitzen
keine Videoverfolgung. Auf dem bereitgestellten Testbild bleiben Person und Mikrofon
erhalten; Stuhl und Mikrofonarm werden teilweise entfernt. Eine vollständige Erhaltung
dieser Gegenstände oder flackerfreie Masken ist damit nicht zugesagt. Schutzmarkierungen
bleiben verfügbar. Die Ausgabeauflösung wird separat gewählt; die Modellanalyse erfolgt bei
320 × 320 Pixeln. Die Bildrate hängt vom Mac und der gesamten Verarbeitung ab.

**Modell importieren …**
übernimmt ein eigenes Core-ML-Modell (`.mlmodel`, `.mlpackage` oder `.mlmodelc`),
prüft seine Schnittstelle und aktiviert es nach erfolgreichem Import. Ohne importiertes
Modell öffnet die Auswahl **Eigenes Modell importieren …** den Importdialog. Abbrechen und
fehlgeschlagene Importe behalten die bisherige Auswahl bei. Ein bereits importiertes
Modell lässt sich jederzeit wieder auswählen; Apple Vision bleibt parallel verfügbar.

Das Custom-Modell muss genau einen Bildeingang und eine einzelne Vordergrundmaske
liefern: ein Graustufenbild oder ein einkanaliges Array mit Form `[H, W]`, `[1, H, W]`
oder `[1, 1, H, W]` und Werten von 0 bis 1. Weiß beziehungsweise 1 bedeutet behalten,
Schwarz beziehungsweise 0 bedeutet Hintergrund. Das gesamte Kamerabild wird auf den
Modelleingang skaliert; die Maske wird anschließend auf dieselben Bildkoordinaten
abgebildet. Modelle mit mehreren Klassen, Bildprompts oder zusätzlichen Zuständen
benötigen einen eigenen Adapter. Für die sieben bekannten U²-Net-Ausgänge wird gezielt
die kombinierte Maske `out_p0` verwendet. Beliebige SAM-/PyTorch-Gewichte können nicht direkt
importiert werden. Die App enthält keine Modellgewichte; Katalogmodelle werden auf Wunsch geladen.

Kompilierung und Prüfung laufen außerhalb des UI-Threads. BetterCam speichert eigene
kompilierte Modellkopien unter `Application Support/BetterCam/Segmentation`; die
ursprüngliche Datei muss danach nicht mehr verfügbar sein. Verweise aus der
kompilierten Kopie auf externe Dateien sind daher unzulässig. Vor dem Wechsel zu
einer installierten Kopie prüft BetterCam die Dateien und führt eine Testvorhersage
aus. Schlägt die Prüfung fehl, bleibt die bisherige Auswahl aktiv. Fehlt das ausgewählte
Modell beim Start, zeigt BetterCam in den Einstellungen einen Hinweis und verwendet
vorübergehend Apple Vision. Andere Modelle und ihre Einstellungen bleiben erhalten.
Bei einem Fehler im laufenden Kamerabetrieb erscheint die Fehlermeldung im
Kamerafenster. Das Modell wechselt dabei nicht.

Bei Apple Vision lassen sich unter **Bilderkennung** Qualität (schnell, ausgewogen, präzise),
Analysebreite (256 bis 3840 Pixel oder volle Ausgabeauflösung), unterstützte Vision-Version
und bevorzugte Hintergrundverarbeitung einstellen. Hinzu kommen Erkennungsmodus und
Zubehör-Ergänzung. Diese Einstellungen bleiben gespeichert. Die Apple-Parameter gelten
auch für die optionale zusätzliche Personenerkennung bei eigenen Modellen.

Bei Core-ML-Modellen stehen pro Modell Recheneinheiten (automatisch, CPU, CPU/GPU oder
CPU/Neural Engine) und Eingangs-Skalierung (strecken, einpassen, ausfüllen) zur Verfügung.
Die Eingangsgröße und die Maskenausgänge sind durch die jeweilige Modelldatei vorgegeben.
Einpassen verwendet schwarze Ränder; Ausfüllen beschneidet den Eingang. Die Maske wird
mit der passenden inversen Transformation auf das Kamerabild zurückgeführt.
Auch für U²-Net und importierte Modelle lässt sich die Vorgabe **Mikrofon, Arm & Kabel**
wählen. Sie behält die weichen Modellkanten bei und ergänzt lokal Person und Zubehör.
Bisherige Modellprofile bleiben gespeichert. Schutzmarkierungen gelten für alle Modelle.

### Modelle mit einem Videoclip vergleichen

1. Öffne **Einstellungen → Modelle → Modelle mit Videoclip vergleichen …** und
   **Videoclip wählen …**. Nimm eine lokale Datei mit mindestens drei verschiedenen
   Einzelbildern. Für den Vergleich eignet sich zum Beispiel eine Aufnahme, in der du
   vor einem ruhigen Hintergrund den Kopf drehst und eine Hand am Mikrofon vorbeiführst.
2. BetterCam prüft beide Vision-Verfahren und alle installierten Core-ML-Modelle mit
   ihren gespeicherten Einstellungen. Jedes Verfahren sieht dieselben bis zu 24 Bilder
   aus Anfang, Mitte und Ende des Clips, zugeschnitten auf 1280 × 720. Der Vergleich
   läuft lokal ohne Kamerazugriff, Upload oder Modelldownload. BetterCam speichert
   weder Clipkopien noch Masken.
3. Wechsle zwischen den drei Beispielzeitpunkten. Vergleiche die weißen Flächen der
   Masken mit dem Original. Bleibt das Kabel sichtbar? Ist der Zwischenraum am Arm frei?
   Erst **Übernehmen** wechselt das aktive Modell nach erfolgreicher Prüfung.
   **Abbrechen** beendet eine laufende Messung ohne Modellwechsel. Ändert sich
   inzwischen die Zielbildrate, ein verwendetes Modell oder dessen Profil, fordert
   BetterCam einen neuen Vergleich an.

Die Empfehlung gilt für diesen Clip. Die **geschätzte Qualität** zählt zu 50 % und
bewertet, wie eindeutig die Deckkraft ist und wie gut der Maskenrand zu Kontrastkanten
passt. Auch ein sauber umrandeter Gegenstand kann das falsche Motiv sein. Weitere
30 % entfallen auf die Stabilität in ruhigen Bildbereichen und 20 % auf den Durchsatz
bis zur gewählten Zielbildrate. Nur aufeinanderfolgende brauchbare Masken fließen
in die Messung des Flackerns ein. Vollständig schwarze oder weiße Masken senken auch
die Punkte für Stabilität und Geschwindigkeit. Durchsatz und Latenz
(Median) erfassen die Verarbeitung bis zur ausgelesenen Maske nach einem
Aufwärmbild. Videodekodierung und Kameraausgabe sind ausgenommen.

Fehlt die Empfehlung, versuche einen Clip mit gleichmäßiger Beleuchtung, sichtbarem
Hintergrund und wenig Kamerabewegung. Ist nur ein Modell fehlerhaft, bleiben die
anderen Ergebnisse sichtbar. Prüfe dann die betroffene Kopie.

### Installierte Modelle verwalten

Unter **Einstellungen → Modelle → Installierte Modelle** siehst du Status und
Speicherbedarf der lokalen Kopien. **Aktualisieren** liest die Liste neu ein.
**Prüfen** testet die Dateien und führt eine Vorhersage mit einem künstlichen Bild aus.
Das aktive Modell bleibt dabei ausgewählt.

Wechsle vor einer Reparatur oder dem Löschen eines aktiven Modells etwa zu Apple Vision.

- **Reparieren …** funktioniert auch bei einer fehlenden Kopie. Wähle für ein
  Katalogmodell **Erneut herunterladen** oder für einen Import **Modell erneut
  auswählen …** und öffne die Originaldatei. BetterCam prüft den Ersatz vor dem
  Austausch, bei Downloads zusätzlich Dateigröße und SHA-256-Prüfsumme. Kennung,
  Modellprofil und Verweise in Szenen bleiben erhalten. Bei einem Fehler bleiben
  vorhandene Kopien und die bisherige Auswahl unverändert.
- **Löschen …** entfernt nach Bestätigung die lokale Kopie und ihre Modelleinstellungen.
  Importierte Originale und andere Modellprofile bleiben erhalten. Speichere betroffene
  Szenen mit einem anderen Modell neu.

### Masken einstellen

Unter **Bilderkennung → Maske optimieren** gibt es gespeicherte Einstellungen pro
Modell, einschließlich Apple Vision. Das Apple-Personenmodell beginnt mit **Unverändert**, um das bisherige Verhalten beizubehalten. Bei U²-Net ist **Ausgewogen** voreingestellt; das kleine U²-NetP
nutzt **Mehr Vordergrund**, weil es auf dem lokalen Testbild andernfalls auch im
Pullover deutlich durchsichtige Bereiche erzeugt. Neu manuell importierte Modelle
beginnen mit **Unverändert**, damit fertige Matting-Modelle ihre eigenen weichen
Alpha-Werte behalten. **Unverändert** schaltet Nachbearbeitung, zusätzliche
Personenerkennung und Stabilisierung vollständig aus.

- **Erkennungsschwelle:** Niedriger behält mehr schwach erkannte Arme und Zubehör,
  kann aber auch Raumobjekte aufnehmen. Höher entfernt mehr unsichere Bereiche.
- **Übergangsbreite:** Schmaler setzt erkannte Flächen früher auf vollständig opak;
  breiter lässt weichere, durchsichtige Übergänge zu. Die Wahrscheinlichkeitswerte
  werden zwischen `Schwelle − Breite/2` und `Schwelle + Breite/2` auf 0 bis 1 abgebildet.
- **Kantenkorrektur:** Positive Werte verkleinern die Maske gegen helle Säume,
  negative erweitern sie. Die Pixelangabe bezieht sich auf 1080 Pixel Ausgabehöhe.
- **Flackern reduzieren:** Hält zuvor sicher erkannten Vordergrund kurz fest, wenn
  die Bildfarbe am gleichen Ort weiterhin passt. Die Haltezeit beträgt höchstens
  120 ms ab der letzten sicheren Erkennung bei 100 %. Neue Vordergrundflächen erscheinen sofort; eigene gehaltene
  Ausgaben verlängern die Historie nicht. Bei nachziehenden Konturen den Wert senken.
- **Person zusätzlich mit Apple erkennen:** Vereinigt die aktuelle Vision-Personenmaske
  mit der Objektmaske vor der Nachbearbeitung. Das kann fehlende Körperbereiche
  ergänzen und benötigt zusätzliche Rechenzeit. Es ist optional und standardmäßig aus.

**Maske nur in Vorschau anzeigen** zeigt Weiß für erhaltene Flächen, Schwarz für
Hintergrund und Grau für Durchsichtigkeit. Dafür muss die Hintergrundersetzung aktiv
sein. Die virtuelle Kamera bekommt weiterhin das gefilterte Farbbild. Der Schutzpinsel
zeigt beim Bearbeiten weiterhin das Original und hat Vorrang vor der Maskenvorschau.

Auf dem ursprünglichen, ungefilterten Testfoto reduzieren die neuen Vorgaben den
hellen Saum und durchsichtige Kleidungsbereiche; Mikrofon-Schaumstoff bleibt erhalten,
die geprüften Tür-/Whiteboardbereiche bleiben ausgeschlossen. Vollständig fehlende
Stuhl-/Arm-/Metallteile lassen sich durch Schwellwerte nicht zurückholen. Die
zusammengesetzte Bildschirmaufnahme liefert keinen Nachweis, dass schnelle Bewegungen
nun sauber freigestellt werden; dafür ist eine neue Live-Prüfung erforderlich.

## Vordergrund und Schutzbereiche

### Szenen speichern und wechseln

Im aktuellen Quellstand kannst du zum Beispiel eine Szene „Vortrag“ mit Studiohintergrund
und markiertem Mikrofon und eine zweite Szene „Gespräch“ mit anderen Gesten einrichten.

1. Stelle das gewünschte Bild ein. Klicke in der Seitenleiste auf **Als Szene speichern …**,
   gib einen eindeutigen Namen mit bis zu 80 Zeichen ein und wähle **Aktuell speichern**.
   Weitere Szenen legst du unter **Szenen verwalten …** an.
2. Lade eine Szene über **Szene wechseln**, das Menü **Szenen** oder das Kamerasymbol in
   der macOS-Menüleiste. Wenn BetterCam im Vordergrund ist, rufen **⌥⌘1** bis **⌥⌘9**
   die ersten neun Szenen auf. Unter **Szenen verwalten …** änderst du die Reihenfolge
   über **Nach oben** und **Nach unten** im Menü der jeweiligen Szene.
3. Änderungen an der laufenden Kamera speichert BetterCam erst mit **Mit aktueller
   Einstellung ersetzen …** in der Szene. Im selben Menü kannst du die Szene umbenennen
   oder löschen. Bilder und Modelle bleiben beim Löschen einer Szene erhalten.

Eine Szene merkt sich Kamera, Ausgabeauflösung und Bildrate, das gewählte Modell samt
Einstellungen, Gesten samt Zuordnungen und Schutzmarkierungen. Nur bei eingeschalteter
Hintergrundersetzung speichert sie die Kennung des Bilds in der Mediathek. Ohne Filter
zeigt die Szene den realen Hintergrund. Automatische Privatsphäre und Energiesparen
gelten für alle Szenen. Die Auswahl des Raumprofils bleibt an die jeweilige Kamera
gebunden. Die Datei `BetterCam/Scenes.json` im Application-Support-Ordner
der App enthält weder Bildkopien noch Modellgewichte.

Bei gleicher Kamera und gleichem Format läuft die Aufnahme weiter. BetterCam verwirft
während des Wechsels noch wartende Bilder der alten Szene. Ändert sich die Quelle oder
das Format, startet die laufende Kamera neu. Startet die neue Kamera nicht, versucht
BetterCam, die bisherige Sitzung mit ihren Einstellungen wiederherzustellen.
Eine gestoppte Kamera bleibt gestoppt.
Fehlt bei der Prüfung eine Kamera, ein Bild oder ein Modell, bleibt die bisherige
Auswahl bestehen. Schließe die Kamera wieder an, repariere das Modell oder ersetze die
Szene mit verfügbaren Einstellungen. Warte laufende Importe und Generierungen ab.

### Automatische Privatsphäre

Aktiviere unter **Einstellungen → Kamera** den Schalter **Bei Abwesenheit Bild verdecken**.
Er ist anfangs aus. Unter **Abwesenheitsbild einblenden** wählst du die erste erkannte
Abwesenheit oder eine Verzögerung von 1, 3 oder 5 Sekunden seit der letzten Erkennung.
Voreingestellt sind 3 Sekunden. Während der Verzögerung bleibt das Kamerabild sichtbar.

Bei aktivem Schutz startet die Kamera mit dem neutralen Bild **Kurz abwesend**.
BetterCam prüft lokal mit Vision, ob ein Gesicht oder Oberkörper sichtbar ist.
Nach zwei aufeinanderfolgenden Treffern wird das Kamerabild wieder sichtbar.
Bei Abwesenheit, einem Erkennungsfehler oder einer Änderung der Wartezeit verdeckt
BetterCam bis zur erneuten Bestätigung die Vorschau und den virtuellen
Ausgang. Das gilt auch beim Markieren, in der Maskenvorschau und bei Gestentests.
HyprAvatar erhält dann ein schwarzes Bild mit leerer Maske und keine neuen Gesichtsdaten.

**Die Webcam bleibt aktiv.** Die Erkennung kann sich irren. Auch eine andere Person im
Bild kann die Übertragung fortsetzen oder wieder auslösen. Wenn du die Webcam sicher
pausieren willst, wähle **Kamera stoppen**. Den Status siehst du unter **Kamera** und
über das Kamerasymbol in der Menüleiste.

### Adaptiv Energie sparen

Unter **Einstellungen → Kamera → Leistung** kannst du **Adaptiv Energie sparen**
einschalten. Der Schalter ist anfangs aus. Bei anhaltend hoher Verarbeitungszeit,
starker Erwärmung oder im macOS-Stromsparmodus senkt BetterCam vorübergehend die
Analyserate und die Vision-Qualität. Unter **Aktuelle Stufe** siehst du, was gerade gilt.

| Stufe | Neue Bilder pro Sekunde | Maximale Vision-Analysebreite |
| --- | --- | --- |
| Volle Qualität | Eingestellte Zielbildrate | Wie eingestellt |
| Reduzierte Last | Bis zu 24 | 640 Pixel |
| Sparbetrieb | Bis zu 15 | 384 Pixel |

Niedrigere Vorgaben bleiben wirksam. Feine Konturen können an Detail verlieren.
Sobald genug Leistung verfügbar ist, erhöht BetterCam die Qualität schrittweise.
Die Temperatur- und Stromspargrenzen gelten auch während des Abwesenheitsbilds.
Das Ausgabeformat und die gespeicherten Modellprofile bleiben unverändert. Die
virtuelle Kamera kann Bilder wiederholen. Prüfe bei niedriger Bildrate die aktuelle
Stufe und den macOS-Stromsparmodus.

### Raumprofile und bewegliches Zubehör

Für einen Drehstuhl oder schwenkbaren Mikrofonarm nutzt BetterCam ein Bild des leeren
Raums. Stuhl und Arm können sich danach bewegen. Leichtes Kamerawackeln und wechselndes
Licht gleicht BetterCam aus. Lege für jeden anderen Blickwinkel ein eigenes Profil an.

1. Öffne **Raumprofil → Lernmodus …** und gib dem Profil einen Namen. Ein bestehendes
   Profil änderst du über **Bearbeiten oder neu lernen …**.
2. Wähle **Mit Zubehör** und entferne Stuhl, Mikrofonarm und Personen aus dem Bild.
3. Über **Foto laden …** kannst du ein ungespiegeltes Foto aus demselben
   Kamerawinkel importieren. Das geht auch bei ausgeschalteter Kamera. BetterCam
   berücksichtigt die Bildausrichtung und schneidet das Foto mittig auf 16∶9 zu.
4. Für eine direkte Aufnahme aktiviere einen Ersatzhintergrund, starte die Kamera
   und wähle **Aufnehmen · 5 s Vorlauf**. Verlasse während des Countdowns den Ausschnitt.
   Anschließend richtet BetterCam zwölf Bilder aus etwa anderthalb Sekunden am ersten Bild aus
   und mittelt passende Bildbereiche. Bei erkannten Personen oder deutlicher Bewegung
   verwirft BetterCam die Aufnahme.
5. Vergleiche **Referenz** und **Livebild**. Wenn der Ausschnitt übereinstimmt, wähle
   **Profil speichern**. Die virtuelle Kamera erhält während des Lernens weiterhin das
   gefilterte Bild. Bei aktiver automatischer Privatsphäre verdeckt das Abwesenheitsbild
   die Ausgabe, sobald du den Raum verlässt. Die angeforderte Referenzaufnahme läuft
   lokal weiter.

Das Profil enthält eine verkleinerte Farbaufnahme des leeren Raums mit 512 × 288 Pixeln.
Sie bleibt lokal auf dem Mac. BetterCam übermittelt sie auch bei der Bildgenerierung
nicht an Codex. Ein Wechsel zu **Nur Person** entfernt die Referenz nach Bestätigung.
Diese Einstellung eignet sich auch für unterwegs, ganz ohne Aufnahme.

BetterCam richtet die Referenz für jedes Kamerabild an sichtbaren Raumkanten aus. Bei
512 × 288 Pixeln sucht die App bis zu fünf Pixel Versatz pro Achse. Neu sichtbare Ränder
außerhalb der Referenz bleiben unberücksichtigt. Das ausgegebene Video behält seinen
ursprünglichen Ausschnitt. Die App gleicht Belichtung, Weißabgleich und allmähliche
Helligkeitsunterschiede zwischen den Bildseiten aus. Zur Personenmaske kommen veränderte
Flächen, deren Form und Lage zu einer Lehne oder zu Mikrofonteilen passen. An der alten
Position verschwindet die Ergänzung, sobald der Raum dort wieder sichtbar ist.
Bei einer stark abweichenden Ansicht entfällt die Ergänzung. Für ältere Zubehörprofile
arbeitet die laufende Zubehörsuche, bis du ein leeres Referenzbild hinterlegst.

Auch Schatten, andere Personen und veränderte Gegenstände in Körpernähe können im
Video erscheinen. Ähnlich gefärbtes Zubehör kann fehlen. Prüfe die Vorschau vor
einem Anruf. Nach einem Kameraschwenk, automatischem Bildausschnitt oder stark
verändertem Licht solltest du die Referenz erneuern. Manuelle Schutzmarkierungen
bleiben ortsfest und werden beim Profilwechsel entfernt.

### Im Betrieb weiterlernen

Bei Profilen mit einem Leerraumfoto ist **Raumprofil → Im Betrieb weiterlernen**
standardmäßig eingeschaltet. Sobald Kamera und Ersatzhintergrund aktiv sind, lernt
BetterCam langsame lokale Helligkeitsänderungen, etwa das Licht einer Schreibtischlampe.
**Lernbereit** bedeutet, dass BetterCam auf genügend stabile Beobachtungen wartet.
Bei **Lernt weiter** werden geeignete Bereiche laufend ausgewertet.

Zweimal pro Sekunde prüft BetterCam 32 × 18 Bereiche der ausgerichteten Aufnahme.
Erkannte Personen, Zubehör und manuell geschützte Bereiche bleiben ausgespart.
Erst nach vier übereinstimmenden Beobachtungen ändert sich ein Wert schrittweise um
höchstens zwei Helligkeitsstufen. Insgesamt sind es maximal 16 Stufen je Richtung.
Bei einem unsicheren Raumtreffer oder während einer neuen Leerraumaufnahme pausiert
das Lernen. Ein grundlegend neuer Blickwinkel braucht weiterhin eine eigene Referenz.

Pro Referenz speichert BetterCam nur die 576 Korrekturwerte zusätzlich auf diesem Mac.
Leerraumfoto und Erkennungsmuster bleiben unverändert. Aus dem laufenden Video kommen
keine weiteren Fotos hinzu. Wenn du **Im Betrieb weiterlernen** ausschaltest, bleiben
die bisherigen Korrekturen aktiv. **Lernfortschritt zurücksetzen …** löscht sie für
dieses Profil. Bei eingeschaltetem Lernen beginnt die Anpassung anschließend von vorn.

### Automatische Profilwahl

Wähle **Raumprofil → Automatisch**. Bei laufender Kamera und aktivem Ersatzhintergrund
zeigt die Seitenleiste den erkannten Profilnamen. Die Einstellung bleibt pro Kamera
gespeichert. Ein Klick auf ein konkretes Profil oder **Ohne Profil** beendet die Automatik.

Für Zubehörprofile gewinnt BetterCam das Raummuster aus der leeren Referenz. Im Modus
**Nur Person** kannst du über **Blickwinkel merken** ein Muster ohne Raumfoto speichern.
Das Muster enthält 144 Byte relativer Helligkeitsvergleiche. Bei der Erkennung bleiben
erkannte Personen und angrenzende Bildbereiche ausgespart. Vor einer einfarbigen
Wand oder bei sehr ähnlichen Ansichten kann die Zuordnung offenbleiben.

BetterCam prüft die Raumstruktur zweimal pro Sekunde. Für Zubehörprofile muss zusätzlich
genug vom leeren Hintergrund übereinstimmen. Drei eindeutige Treffer bestätigen die
Auswahl. Kurz verdeckte Bereiche führen so nicht sofort zu einem Wechsel. Fehlt dauerhaft
ein eindeutiger Treffer, bleibt die stabilisierte Personenmaske aktiv.

### Person und Zubehör erkennen

Mit **Raumprofil → Ohne Profil** kannst du die Erkennung selbst konfigurieren.

**Einstellungen → Bilderkennung → Zubehör → Person + Zubehör** ist bei Apple Vision der Standard. Die genaue Vision-Personenmaske
bildet die Basis für die gezielte Zubehörerkennung. **Nur Person** verwendet
dieselbe Personenmaske ohne die automatische Zubehör-Ergänzung.

Für dünne Mikrofonkabel lässt sich die **Zubehör-Auflösung** von 512 Pixeln
(Standard) auf 768 oder 1024 Pixel Breite erhöhen. Bei feinen Kabeln zuerst
1024 ausprobieren und die Bildrate im Hauptfenster prüfen. Wenn sie zu stark
sinkt, ist 768 die Zwischenstufe. Die Auswahl gilt auch für die Zubehör-Ergänzung
bei anderen Modellen. In beiden höheren Stufen prüft BetterCam den Stecker zusätzlich
bei 512 Pixeln. Dadurch können graue Metallflächen und helle Reflexe erhalten
bleiben, wenn sie in der feineren Analyse mit der Wand verschmelzen.

**Stuhl & Mikrofon ergänzen** ist im Objektmodus standardmäßig aktiv. Ein lokaler
Algorithmus sucht zusammenhängende dunkle, wenig gesättigte Flächen nahe der bereits
erkannten Person. Verbindet ein dunkles Oberteil Stuhl und Mikrofon zu einer zu großen
Fläche, prüft BetterCam die sichtbaren Teile außerhalb der Person getrennt. Eine kompakte
graue Rückenlehne braucht über viele Bildzeilen Kontakt zu einer Körperseite. Ein langer
waagerechter Mikrofonarm kann auch auf Schulterhöhe anschließen.
Schmale farbige Komponenten ergänzen beispielsweise ein Kabel.
Schmale dunkle Strukturen können einen Mikrofonarm oder ein schwarzes Anschlusskabel bilden.
Die Suche folgt mehreren verbundenen Teilen. Helle Reflexe im Stecker brauchen einen
weitgehend erhaltenen Rand mit grauen Metallpixeln. Beim Vergrößern der Zubehörmaske
dienen die Helligkeitskanten des aktuellen Kamerabildes als Führung. Neue unabhängige Zubehörbereiche
benötigen mindestens drei aufeinanderfolgende Beobachtungen über mindestens 100 ms.
Bestätigtes Zubehör bleibt bei positiver Erkennung auch bei Farbsprüngen erhalten;
seine Farbreferenz folgt laufenden Belichtungsänderungen. Ausblenden benötigt mindestens
drei negative Beobachtungen über 200 ms. Bei deutlich anderem freigelegtem Hintergrund
reichen zwei negative Beobachtungen über mindestens 60 ms. Eine Wiedererkennung vor
der Freigabe gilt sofort. Diese Haltezeit gilt bis zur Spitze eines langen Arms. Die Personenmaske selbst wird weder verzögert noch mit alten
Kopfkonturen überblendet.

Bewegte Komponenten übernehmen die bestehende Bestätigung in einem
begrenzten Randbereich (2 % der Analysebreite), wenn mindestens 40 % der aktuellen
Komponente mit farblich passenden bestätigten Pixeln überlappen. Bei einem dünnen
verschobenen Kabel kann auch ein kurzer Versatz ohne Überlappung bestätigt werden.
Dafür müssen sich die alten Bildpunkte sichtbar geändert haben und mindestens drei
Viertel der verteilten Stichproben an der versetzten Position zu Form und Farbe passen.
Die bisherigen Kabelpixel werden im selben Bild freigegeben. Unabhängige neue
Bereiche durchlaufen weiterhin die anfängliche Mehrbildprüfung. Szenenwechsel werden
an Hintergrundpixeln außerhalb der aktuellen und vorherigen Personenmaske sowie des
Zubehörs gemessen, damit Personenbewegungen nicht die gesamte Zubehörhistorie löschen.

Die Zubehör-Bestätigung bleibt auch dann bestehen, wenn Vision
dasselbe Objekt zwischenzeitlich zur vollständig opaken Personenmaske zählt.
Die akzeptierten Objektkomponenten liefern dafür eigene Evidenz unabhängig vom
Personenalpha. Fällt etwa das Mikrofon später wieder aus der Personenmaske heraus,
ist seine Zubehörmaske bereits bestätigt. Personenalpha allein erzeugt dabei keine
Zubehörhistorie; bestätigte Gegenbelege, fehlender Personenanker und die Reset-Regeln bleiben wirksam.

Komponenten benötigen mehrere Stützpixel im Bereich des Oberkörpers. Kleine dunkle
Flecken und Striche werden nicht als eigenständiges Zubehör ergänzt. Bei zu großen
Erweiterungen werden einzelne Kandidaten abgelehnt, statt die gesamte Zubehörmaske
gleichzeitig aus- und wieder einzuschalten. Die Historie wird bei Stop/Start,
Modus-/Hintergrundwechsel, Zubehör-Umschaltung, neuer Quellgröße, Szenenwechsel,
Segmentierungsfehlern und längeren Frame-Pausen zurückgesetzt. Es werden keine
Koordinaten oder Farben aus dem Testfoto als feste Maske übernommen.

Die Ergänzung ist eine Erscheinungsheuristik, keine semantische Stuhl- oder
Mikrofonerkennung. Große zusätzliche Flächen und Verbindungen zum oberen Bildrand
werden verworfen; dennoch können kleine nahe dunkle Raumobjekte mit aufgenommen
werden. Bei dunklem Hintergrund den Schalter ausschalten oder auf **Nur Person**
mit gezielten Schutzmarkierungen wechseln.

Falls ein Gegenstand verschwindet: **Bereiche behalten** einschalten und im
Originalbild mit dem Pinsel darübermalen. **Pinselgröße**, **Rückgängig** und
**Löschen** korrigieren die Markierung. Anschließend den Bearbeitungsmodus ausschalten;
die Markierungen bleiben aktiv. Die virtuelle Kamera erhält auch während des Markierens
weiter das gefilterte Bild. Schutzbereiche sind feste Bildbereiche und folgen keinen
Objekten: Darin bleibt das gesamte Original sichtbar, einschließlich Raumhintergrund.
Korrigiere die Markierungen nach einem Kameraschwenk. Ein manueller Kamerawechsel
löscht sie. Beim Laden einer Szene gelten die dort gespeicherten Markierungen.

Die Statuszeile zeigt das gewählte Ausgabeformat, die tatsächliche Eingangsauflösung
und die gemessene Verarbeitungsbildrate getrennt an.

### Auflösung und FPS

Unter **Einstellungen → Ausgabe** stehen 1280 × 720, 1920 × 1080, 2560 × 1440 und
3840 × 2160 sowie 15, 24, 25, 30 und 60 FPS zur Auswahl. Stoppe die Kamera, um das
Format hier direkt zu ändern. Die Auswahl bleibt gespeichert. Die App wählt ein passendes
Hardwareformat. Bei geringerer Kameraauflösung skaliert sie das Bild auf das Ausgabeformat.
Die tatsächlich erreichbare Bildrate hängt von Kamera, Modell und Mac ab. Die UI-Vorschau
bleibt zur Entlastung auf höchstens 15 FPS begrenzt.

Die Kameraerweiterung meldet alle unterstützten Formate und Bildraten an Video-Apps.
Der Producer setzt das bevorzugte Format. Video-Apps können ihr eigenes Empfangsformat
aushandeln; die Erweiterung skaliert bei Bedarf. Nach einem Formatwechsel die Kamera
in der Video-App gegebenenfalls neu öffnen. Eine bereits installierte Erweiterung nach
diesem Update erneut aktivieren, damit sie die zusätzlichen Formate bereitstellt.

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

## Recherche zu Segmentierung und Matting (19. November 2026)

Für Mikrofon, Arm und Kabel sind die Kontur im Einzelbild und die Wiedererkennung
bei Bewegung zwei verschiedene Anforderungen. Drei Kandidaten für einen Vergleich:

- **EdgeTAM** verfolgt per Punkt oder Box markierte Objekte in Videos. Damit ließe sich
  der Mikrofonaufbau einmal markieren. Der offizielle Core-ML-Export dokumentiert
  Bildencoder, Promptencoder und Maskendecoder. Für BetterCam braucht es zusätzlich die
  Videozustandsverwaltung und eine Laufzeitmessung mit der Kamera. [Meta, EdgeTAM](https://github.com/facebookresearch/EdgeTAM)
- **BiRefNet-V2** untersucht hochauflösende Einzelbildmasken für dünne Strukturen und
  offene Zwischenräume. Als Referenz für Kabelkanten ist es interessant. Die publizierten
  Bildbenchmarks messen weder zeitliches Flackern noch die Live-Bildrate auf diesem Mac.
  [Originalarbeit, November 2026](https://arxiv.org/abs/2611.11272)
- **Cutie** übernimmt eine Startmaske und verfolgt das bezeichnete Objekt mit einem
  Gedächtnis über die Folgeframes. Ein sorgfältig markierter Arm samt Kabel könnte so
  auch beim Schwenken sichtbar bleiben. Die Qualität am lokalen Setup und eine native
  Integration sind offen. [Forschungsprojekt und Referenzcode](https://github.com/hkchengrex/Cutie)

Diese drei Modelle sind Recherchekandidaten. In der App verfügbar sind die beiden
Vision-Verfahren, die beiden U²-Net-Downloads und kompatible eigene Core-ML-Modelle.

### Weitere Ansätze

- [Apples Foreground Instance Masks](https://developer.apple.com/videos/play/wwdc2023/10176/):
  native Segmentierung allgemeiner Vordergrundobjekte ab macOS 14. Diese Version
  ist als **Apple Vision · Vordergrundobjekte** wählbar. Der Standard verwendet
  die Personenmaske als Anker, weil wechselnde allgemeine Instanzen auch Raumobjekte
  freigeben können. Keine zusätzlichen Gewichte und keine Server erforderlich.
- [Robust Video Matting (RVM)](https://github.com/PeterL1n/RobustVideoMatting):
  zeitliches Gedächtnis und Core-ML-Unterstützung sind für flackerarme Personenmasken
  interessant. Es ist ausdrücklich für Human Matting trainiert; ein Erhalt von
  Mikrofon und Stuhl folgt daraus nicht. Der offizielle Code steht unter GPL-3.0.
- [SAM 3 / SAM 3.1](https://github.com/facebookresearch/sam3):
  segmentiert und verfolgt Objekte mit Text- und Bildprompts. Damit ist es ein Kandidat
  für explizit ausgewählte Personen, Mikrofone und Stühle. Metas Referenzimplementierung
  setzt Python/PyTorch und CUDA voraus; Kantengüte und Kameraleistung müssen vor einer
  Integration gemessen werden.
- [SAM 3 mit Apples Core AI](https://developer.apple.com/videos/play/wwdc2026/326/):
  Apple bietet inzwischen auch eine native Swift-Integration für textgesteuerte
  SAM-3-Bildsegmentierung. Sie benötigt macOS 27; auf diesem Mac läuft aktuell
  macOS 26.6.2. Damit ist sie ein sinnvoller späterer Integrationskandidat, aber kein
  direkt nutzbarer Ersatz in diesem Build. Ein vollständiger Video-Tracker und
  garantierte 1080p/30 werden durch die Bildsegmentierungs-API nicht zugesagt.
- [SAM 2](https://ai.meta.com/research/sam2/):
  Objektauswahl per Klick und zeitliche Verfolgung passen zum Anwendungsfall.
  Der [Hugging-Face-Core-ML-Port](https://github.com/huggingface/segment-anything-2)
  unterstützt laut README bislang nur Bildsegmentierung, keinen vollständigen
  Video-Tracker. Ein Image-Encoder allein ersetzt keine zeitliche Video-Pipeline.
- [Background Matting V2](https://github.com/PeterL1n/BackgroundMattingV2):
  nutzt zusätzlich ein aufgenommenes Referenzbild des leeren Hintergrunds. Als
  alternative Kalibrierung für eine feste Kamera interessant; Eignung für beliebige
  Gegenstände und Laufzeit auf Apple Silicon sind damit noch nicht belegt.

Empfehlung: Für die aktuelle native App Vision plus Schutzbereiche verwenden.
Für eine spätere automatische Verfolgung explizit gewählter Gegenstände SAM evaluieren;
für bessere Personenränder RVM separat bewerten. Die publizierten NVIDIA-FPS sind
keine Leistungszusage für diesen Mac. Keines dieser externen Modelle ist eingebaut.

Technische Grundlage: [Apples Camera-Extension-Anleitung](https://developer.apple.com/documentation/coremediaio/creating-a-camera-extension-with-core-media-i-o)
und [WWDC22: Create camera extensions with Core Media IO](https://developer.apple.com/videos/play/wwdc2022/10022/).
