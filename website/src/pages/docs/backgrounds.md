---
layout: ../../layouts/DocsLayout.astro
title: "Hintergründe & Codex"
description: "Profile, Referenzbilder, Mediathek und die optionale Bildgenerierung."
generated: true
---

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
