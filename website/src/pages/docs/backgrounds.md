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

### Erstes Bild erzeugen

1. Unter **Einstellungen → Hintergründe** auf **Neues Profil …** klicken. Über **Profile verwalten …** im Generator gelangst du ebenfalls dorthin.
2. Einen Profilnamen und bei Bedarf den **Pre-Prompt** mit den festen Vorgaben eintragen,
   beispielsweise Raumstil, Farben oder Markenregeln.
3. Optional über **Bilder hinzufügen …** Logos, Stilvorlagen und andere
   Referenzbilder importieren. BetterCam erstellt PNG-Kopien ohne die EXIF- oder
   GPS-Daten der Originaldateien. Die Kopien eines Profils dürfen für die Übertragung
   zusammen höchstens 45 MiB groß sein. Fehlt ein Bild, ist es beschädigt oder wird das Limit überschritten,
   hält BetterCam die Generierung vor dem Verbindungsaufbau an.
4. **Profil speichern**, im Hauptfenster **Hintergrund erzeugen …** öffnen und das Profil auswählen.
   Unter **Zusätzlicher Kontext** kannst du deine Wünsche für dieses Bild ergänzen.
   Ein Profilwechsel leert dieses Feld.
5. Unter **Anfrage und Referenzbilder ansehen** kannst du vor dem Senden den
   vollständigen Text und die ausgewählten Referenzen prüfen.
6. **Hintergrund erzeugen** klicken. Das fertige Bild wird in der Mediathek gespeichert
   und als Kamerahintergrund aktiviert. Wenn du zwischenzeitlich das Bild wechselst oder
   den Filter ausschaltest, behält BetterCam deine neuere Auswahl bei. Die Kamera muss
   zum Generieren nicht laufen.

Bei jeder Generierung werden Profilname, Pre-Prompt, Zusatzkontext und **alle**
Referenzbilder des Profils über Codex an OpenAI übergeben. Laufende Kamerabilder
bleiben auf dem Mac. Unter **Einstellungen → Hintergründe** kannst du Profile und
ihre Referenzen bearbeiten oder löschen.

### Mediathek und Speicherung

Die Seitenleiste zeigt die acht neuesten Bilder. Öffne **Alle Bilder …** oder im Generator
**Mediathek öffnen …**. Ein Klick auf eine Miniatur aktiviert den Hintergrund. Für
importierte Bilder und die folgenden Aktionen brauchst du weder Codex noch eine laufende Kamera.

- Such nach dem Bildnamen und grenze die Treffer mit **Favoriten** ein. Der Stern unter
  einem Bild setzt oder entfernt die Markierung. **Alle Bilder anzeigen** setzt eine
  erfolglose Suche samt Filter zurück.
- Die Mediathek zeigt den Speicherbedarf insgesamt und pro Bild. **Als PNG …** exportiert
  die gespeicherte Hintergrunddatei unverändert an den von dir gewählten Ort. Dabei
  entsteht keine Aufnahme der Kamera.
- Zum Löschen eines ausgewählten Bildes wähle zuerst ein anderes aus. Das gilt auch
  bei ausgeschaltetem Filter. Der Papierkorb entfernt nach Bestätigung die lokale
  Kopie. Die importierte Originaldatei bleibt erhalten. Steht am Bild **Fehlt**,
  importiere es erneut und aktualisiere die betroffenen Szenen mit dem neuen Bild.

Bilder und Favoriten bleiben nach einem Neustart und nach dem Löschen des zugehörigen
Profils verfügbar. Ein vorhandenes `last-background.png` übernimmt BetterCam einmalig.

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
