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

Native macOS-Webcam-App in SwiftUI mit Kameraauswahl, verarbeiteter Live-Vorschau
und einer CoreMediaIO Camera Extension als virtuelle Kamera **BetterCam**.
Optional ersetzt Apple Vision oder ein importiertes Core-ML-Modell den Hintergrund
durch ein eigenes Bild. Die Ausgabe lässt sich von HD (1280 × 720) bis 4K (3840 × 2160) und mit 15 bis 60 FPS konfigurieren; Standard ist Full HD mit 30 FPS.
Die Kameraverarbeitung läuft lokal. Optional lassen sich neue Hintergrundbilder
über einen lokalen Codex App Server erzeugen.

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
3. Unter **Einstellungen → Kamera** deine Quelle wählen. In deiner Video-App
   **BetterCam** auswählen und BetterCam beim ersten Start der Webcam den Kamerazugriff erlauben.
   Bereits geöffnete Video-Apps gegebenenfalls neu starten.

Optional ZIP und `SHA256SUMS.txt` in denselben Ordner laden und dort prüfen:

```sh
shasum -a 256 -c SHA256SUMS.txt
```

Persönliche Hintergrundbilder und Modellgewichte sind nicht im App-Paket enthalten.
Eigene Bilder lassen sich importieren, optionale Modelle direkt in den Einstellungen laden.
Die Vorschau funktioniert auch ohne aktivierte virtuelle Kamera.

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
5. Unter **Einstellungen → Kamera** die Quelle auswählen.
6. In der Video-App **BetterCam** als Kamera wählen. Bereits geöffnete Video-Apps
   gegebenenfalls neu starten, damit sie das neue Gerät entdecken. Beim ersten Start
   der Webcam den Kamerazugriff erlauben.

### Menüleiste und Kamerastart

Beim Schließen des Fensters bleibt BetterCam in der macOS-Menüleiste erreichbar.
Über das Kamerasymbol lässt sich das Fenster wieder öffnen, die laufende Kamera stoppen
oder BetterCam beenden.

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
Der Schalter stellt auf das unveränderte Kamerabild zurück. Der aktive Hintergrund wird pro Sitzung gesetzt.

### HyprAvatar-Bühne

[HyprAvatar](https://github.com/frankhildebrandt/hyprmac/blob/main/Docs/HyprAvatar.md) kann dich live auf
seiner Bühne zeigen. BetterCam liefert dafür dein Kamerabild und die Personenmaske, ein ausgewählter
Hintergrund ist nicht nötig. In HyprAvatar **Figur → Aussehen → Live-Kamera** wählen.
BetterCam muss laufen und eine Kamera ausgewählt haben, startet die Webcam dann selbst
und gibt sie wieder frei, wenn die Figur die Bühne verlässt. Solange die Bühne verbunden ist, steht im Menü der
Menüleiste **Auf der HyprAvatar-Bühne**. **Kamera stoppen** gilt auch für die Bühne.

- Übertragen werden die Farben des ganzen Kamerabilds und die Maske. Das Zimmer blendet erst HyprAvatar aus.
- Die Bilder verlassen den Mac nicht. BetterCam gibt sie nur an ein HyprAvatar mit gültiger Signatur
  und Hardened Runtime aus demselben Developer-Team.
- Ersatzhintergrund und Reactions erscheinen nur in Vorschau und virtueller Kamera, nicht auf der Bühne.
- Videokonferenzen bekommen die Bühne über die Fensterfreigabe von HyprAvatar. Die virtuelle Kamera
  **BetterCam** zeigt weiterhin das normale Bild.

Eine Figur in HyprAvatar kann dich auch nachmachen: Kopf, Blinzeln und Lächeln. In HyprAvatar **Figur → Mach mich
nach** wählen und in der ersten Sekunde geradeaus schauen, damit BetterCam deine normale Haltung lernt. Für die
Kamera gilt dasselbe wie oben, im Menü steht dann **Eine Figur in HyprAvatar macht dich nach**. HyprAvatar bekommt
dafür kein Bild, sondern je Bild nur fünf Zahlen: drei Winkel, Augen und Lächeln. Bei mehreren Menschen zählt das
größte Gesicht.

## Hintergründe mit Codex erzeugen

Voraussetzung ist eine aktuelle Codex CLI auf **demselben Mac** mit angemeldetem
Konto und verfügbarer Bildgenerierung. Einmalig im Terminal anmelden:

```sh
codex login
```

BetterCam startet den App Server beim Klick auf **Hintergrund erzeugen** automatisch
und beendet den eigenen Prozess nach Erfolg, Fehler, Abbruch oder beim Beenden der
App. Ein offenes Terminal oder ein vorab gestarteter Server ist nicht erforderlich.
Die App sucht Codex im `PATH`, in den üblichen Homebrew-Verzeichnissen, unter
`~/.npm-global/bin` und `~/.local/bin` sowie im installierten Codex-App-Bundle.

1. Unter **Einstellungen → Hintergründe** auf **Neues Profil …** klicken; der Generator verlinkt diesen Bereich über **Profile verwalten …**.
2. Einen Profilnamen und den **Pre-Prompt** mit den festen Vorgaben eintragen,
   beispielsweise Raumstil, Farben oder Markenregeln.
3. Optional über **Bilder hinzufügen …** Logos, Stilvorlagen und andere
   Referenzbilder importieren. BetterCam speichert eigene PNG-Kopien; die
   ursprünglichen Dateien müssen anschließend nicht mehr verfügbar sein.
4. **Profil speichern**, im Hauptfenster **Hintergrund erzeugen …** öffnen, das Profil auswählen und bei Bedarf im Feld
   **Zusätzlicher Kontext** die Wünsche für dieses einzelne Bild ergänzen.
5. **Hintergrund erzeugen** klicken. Das fertige Bild wird als Kamerahintergrund
   aktiviert. Die Kamera muss zum Generieren nicht laufen.

Pre-Prompt und **alle** Profilbilder werden bei jeder Generierung erneut
übergeben. Der Zusatzkontext kann leer bleiben. Profile können unter
**Einstellungen → Hintergründe** bearbeitet oder gelöscht werden.
Die Sidebar zeigt die acht neuesten Mediathek-Bilder als Miniaturen. Über **Alle Bilder …**
oder **Mediathek öffnen …** im Generator lassen sich alle importierten und erzeugten Bilder auswählen. Ein Klick aktiviert
das Bild als Kamerahintergrund; das aktive Bild ist markiert. Neue Bilder werden
automatisch dauerhaft gespeichert, die neuesten stehen zuerst. Sie bleiben auch
nach einem App-Neustart und nach dem Löschen des zugehörigen Profils verfügbar.
Ein bereits vorhandenes `last-background.png` wird einmalig in die Mediathek übernommen.

Profile, importierte Bilder und die Mediathek liegen im
Application-Support-Verzeichnis der App unter `BetterCam/Backgrounds`.
Das ausgewählte Profil und die Codex-Verbindungseinstellungen bleiben nach einem Neustart erhalten;
der aktive Kamerahintergrund wird weiterhin pro Sitzung gesetzt.

Unter **Einstellungen → Hintergründe → Verbindung** ist **Codex automatisch bei Bedarf starten** standardmäßig
aktiviert. Ein eingebetteter, separat signierter XPC-Dienst startet
`codex app-server --listen stdio://` und transportiert dessen JSON-RPC-Nachrichten
über Pipes. Der Hilfsdienst läuft außerhalb der App-Sandbox, damit Codex auf seine
bestehende Anmeldung und Konfiguration zugreifen kann. BetterCam selbst und die
Kameraerweiterung behalten ihre macOS-Sandbox; die Kameraerweiterung erhält keinen
Netzwerkzugriff. Es wird kein API-Key in BetterCam gespeichert.

Wer einen eigenen App Server verwenden möchte, deaktiviert den automatischen Start
und trägt eine lokale WebSocket-Adresse ein, beispielsweise `ws://127.0.0.1:4500`.
Diesen Server mit `codex app-server --listen ws://127.0.0.1:4500` selbst starten.
Die App akzeptiert ausschließlich Loopback-Adressen und beendet extern gestartete
Server nicht.
Für jede Generierung wird ein eigener temporärer Thread mit `workspace-write` und
`approvalPolicy: never` angelegt. Interaktive Freigabeanfragen werden abgelehnt.
**Abbrechen** unterbricht den laufenden Turn. Bei Fehlern bleibt das bisherige
Kamerahintergrundbild aktiv.

Zur Bildgenerierung werden Pre-Prompt, Zusatzkontext und Profilbilder über Codex
an OpenAI übertragen. Die laufenden Kamerabilder werden dafür nicht verwendet.
Bildgenerierung muss vom verwendeten Codex-Konto unterstützt werden; BetterCam
zeigt Fehler des Servers an. Der optionale WebSocket-Transport des App Servers ist
experimentell. Protokollgrundlage: [offizielle OpenAI-Dokumentation zum Codex App Server](https://learn.chatgpt.com/docs/app-server).

## Einstellungen und Modellauswahl

**Einstellungen …** unten in der Seitenleiste oder **BetterCam → Einstellungen …** (`⌘,`)
öffnet ein Fenster im Stil der macOS-Systemeinstellungen mit Kategorien und gruppierten Formularen:

- **Kamera:** gespeicherte Kameraquelle und aktueller Eingangsstatus.
- **Ausgabe:** Auflösung, Bildrate und Aktivierung der virtuellen Kamera.
- **Gesten:** lokale Handerkennung, gespeicherte Reaction-Zuordnungen und Live-Tests.
- **Bilderkennung:** aktives Modell, Ausführungsparameter, Maskenoptimierung und Maskenvorschau.
- **Modelle:** Download-Katalog und Import eigener Core-ML-Modelle.
- **Hintergründe:** Generierungsprofile, Referenzbilder und Server-Verbindung.

Im Hauptfenster bleiben Start/Stopp, Hintergrundauswahl und Schutzmarkierungen direkt erreichbar.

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

Starte die Kamera für die Live-Erkennung und die **Testen**-Buttons. Testbuttons
spielen die zugeordnete Animation auch bei ausgeschalteter Gestenerkennung direkt
im Kamera-Ausgang ab. Reactions erscheinen in der normalen Vorschau und in allen
Video-Apps, die **BetterCam** als Kamera verwenden. Ein Ersatzhintergrund ist nicht
erforderlich. Die vorhandene Vordergrundmaske hält den Regenbogen hinter der Person;
die übrigen Animationen liegen vor dem Kamerabild. Original- und Maskenvorschau
behalten ihren jeweiligen Vorschauzweck bei.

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
| Person & Mikrofonaufbau | Apple Vision · Vordergrundobjekte | – | Person mit Mikrofon, Arm und Kabel als zusammenhängender Vordergrund, meist ohne Stuhl |
| Mikrofon · Feine Kabel | Apple Vision | 1024 Pixel | Dünne Kabel, feine Streben und reflektierende Stecker |
| Mikrofon · Ausgewogen | Apple Vision | 768 Pixel | Mikrofon und Arm, wenn die höchste Detailstufe die Bildrate zu stark senkt |
| Videocall · Standard | Apple Vision | 512 Pixel | Breite Arme und geringeren Rechenaufwand |

Die drei Presets für Apple Vision verwenden die präzise Personenmaske und ergänzen
das Zubehör separat. **Person & Mikrofonaufbau** verwendet die Vordergrundmaske bei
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
ursprüngliche Datei muss danach nicht mehr verfügbar sein. Die Verarbeitung läuft
lokal. Bei einem Fehler während der Modellanwendung erscheint die Fehlermeldung im
Kamerafenster; es erfolgt kein stiller Wechsel zu Apple Vision.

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
erkannten Person. Schmale farbige Komponenten ergänzen beispielsweise ein Kabel;
schmale dunkle Strukturen können einen Mikrofonarm oder ein schwarzes Anschlusskabel bilden.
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
Nach einem Kameraschwenk die Markierungen korrigieren; ein Wechsel der Kamera löscht sie.

Die Statuszeile zeigt das gewählte Ausgabeformat, die tatsächliche Eingangsauflösung
und die gemessene Verarbeitungsbildrate getrennt an.

### Auflösung und FPS

Unter **Einstellungen → Ausgabe** stehen 1280 × 720, 1920 × 1080, 2560 × 1440 und
3840 × 2160 sowie 15, 24, 25, 30 und 60 FPS zur Auswahl. Änderungen sind bei gestoppter
Kamera möglich und bleiben gespeichert. Die App wählt ein passendes Hardwareformat;
bei einer kleineren Kamera wird das Bild auf das gewählte Ausgabeformat skaliert.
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
  → FrameProcessor (Core Image, Vision-Vordergrundmaske + Schutzbereiche)
  ├─ verarbeitete SwiftUI-Vorschau (bis zu 15 FPS)
  ├─ StageFeed (H.264 über Unix-Socket) → HyprAvatar-Bühne
  ├─ FaceFeed (Kopfhaltung, Augen, Lächeln als JSON-Zeilen) → Figur in HyprAvatar
  └─ CoreMediaIO Sink-Queue → Camera Extension → Source-Stream
                                              → Video-Apps / Browser
```

- **App/Camera:** Capture und Verarbeitung auf einer seriellen Queue, veraltete
  Eingangsframes werden verworfen. Ausgabe in konfigurierbarem BGRA-Format bis 4K und 60 FPS,
  mit IOSurface-Puffern und begrenztem Pool. Die Extension wird bei Bedarf alle
  zwei Sekunden erneut gesucht, sodass die Vorschau auch ohne Installation läuft.
- **CameraExtension:** stabiles Geräte-/Stream-UUID-Paar und Source-/Sink-Streams.
  Ein Producer gleichzeitig, auf die gültige Apple-Signatur von `de.bettercam.app`
  aus demselben Developer-Team wie die Erweiterung beschränkt. Die Prüfung nutzt
  den laufenden Prozess, weil CoreMediaIO die Client-Kennung auch als `unknown`
  liefern kann. Security.framework prüft die vom Kernel gehaltene Signatur ohne
  Dateizugriff auf das App-Bundle des Producers.
  Die Extension
  konsumiert auch ohne Zuschauer und sendet an alle Kamera-Clients. Ohne aktuelle
  Frames spätestens nach 500 ms Schwarz; beim regulären Stop wird das letzte Bild
  sofort verworfen. Die Kamera gibt keine eigenen Hardware-Captures in Auftrag.
- **Shared:** Ausgabeformat, Seitenverhältnis, Vision-Segmentierung, Schutzmaske,
  Masken-Compositing und Sample-Puffer. Masken werden in normalisierten Koordinaten
  auf das bereits zugeschnittene Kamerabild abgebildet, ohne erneuten Aspect-Fill-Crop.
  `AccessoryMaskRefiner` begrenzt die Analysebreite auf die gewählte Zubehör-Auflösung.
  `AccessoryRegions` ergänzt begrenzt verbundene Komponenten. `AccessoryTemporalFilter`
  bestätigt nur zusätzliche Zubehörpixel; die aktuelle hochauflösende Personenmaske
  und explizite Schutzbereiche bleiben davon unabhängig.
  Weitere Filter werden vor dem Rendern in `FrameProcessor` ergänzt und gelten
  damit gleichzeitig für Vorschau und virtuelle Kamera.
- **Shared/Stage:** Bild für die HyprAvatar-Bühne mit 1920 × 2160 Pixeln, oben die Farben,
  unten die Maske. VideoToolbox komprimiert es mit niedriger Latenz. `StageListener` öffnet
  `stage.sock` im App-Group-Ordner, `StageAuthorization` prüft den verbundenen Prozess. Eine bestehende
  Verbindung zählt als Kamerabedarf. Ist ein Empfänger zu langsam, entfallen Bilder für ihn, ohne die
  virtuelle Kamera aufzuhalten.
- **Shared/Face:** `FaceReader` misst mit Vision das größte Gesicht im Kamerabild, `FaceTracker` macht daraus ruhige
  Werte relativ zur Haltung der ersten Sekunde, `FaceFeed` sendet sie über `face.sock`. Verbindung und Prüfung
  des Empfängers teilt es sich mit `Shared/Stage`. Kommt ein Bild an, bevor das letzte gemessen ist, entfällt es.

1080p/30 ist das Ausgabeformat, keine garantierte Verarbeitungsleistung. Vision und
Kamerahardware bestimmen die effektive Bildrate; die Extension wiederholt bei kurzen
Lücken den letzten Frame. Die Vision-Analyse arbeitet auf einem verkleinerten Bild
standardmäßig mit maximal 768 Pixeln Breite; Analysebreite und Ausgabeformat sind einstellbar. Segmentierung kann
an Haaren, schnellen Bewegungen oder bei schlechtem Licht sichtbare Kanten erzeugen.
Audio und Aufnahme sind nicht Teil dieses Bootstraps. Für die Aktivierung eines
Developer-ID-Builds der virtuellen Kamera ist der oben beschriebene Notarisierungsweg erforderlich.

## Prüfen

```sh
# Kompiliert App, eingebettete Extension und Codex-XPC-Dienst ohne Apple-Signierung:
xcodebuild -project BetterCam.xcodeproj -scheme BetterCam \
  -configuration Debug -derivedDataPath build CODE_SIGNING_ALLOWED=NO build

# Tests für Bildverarbeitung, Profile, Mediathek, Codex-JSON-RPC und Prozesslebenszyklus:
swift test

# Echter Kamera-Controller: SwiftUI-Ausgabewahl, 60 FPS und Speicherung ohne Kamera:
python3 Tools/verify_camera_settings.py

# Virtuellen Ausgang als separater Client prüfen (aktivierte Extension und laufende Kamera erforderlich):
swiftc -swift-version 6 -parse-as-library Shared/CameraConfiguration.swift Shared/VideoBuffers.swift App/Camera/CMIOProperties.swift Tools/VerifyVirtualCamera.swift -o /tmp/verify-virtual-camera
/tmp/verify-virtual-camera

# Vergleich aus einem lokalen Kamerabild (optional: Screenshot-Crop in Pixeln ab links oben):
swiftc -O -swift-version 6 Shared/*.swift Shared/Segmentation/*.swift Shared/Gestures/*.swift Shared/Reactions/*.swift Tools/InspectMask.swift -o /tmp/inspect-mask
/tmp/inspect-mask /path/to/camera.png build/mask-evaluation
# /tmp/inspect-mask /path/to/window.png build/mask-evaluation 336 136 681 383

# Optionaler echter Netzwerk-/Modelltest (lädt beide Katalogmodelle, etwa 181 MB):
swiftc -O -swift-version 6 Shared/*.swift Shared/Segmentation/*.swift Shared/Gestures/*.swift Shared/Reactions/*.swift Tools/VerifyModelCatalog.swift -o /tmp/verify-model-catalog
/tmp/verify-model-catalog build/catalog-verification --all
```

Das Diagnosewerkzeug erzeugt `before.png`, `after.png` und `mask.png` lokal und
schaltet keine Kamera ein. Eigene Kamerabilder gehören nicht ins Git-Repository;
der Ausgabeordner `build/` ist ignoriert. Die Tests decken unter anderem Stuhl,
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
