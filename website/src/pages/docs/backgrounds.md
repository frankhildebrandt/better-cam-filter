---
layout: ../../layouts/DocsLayout.astro
title: "Hintergründe & Codex"
description: "Profile, Referenzbilder, Mediathek und die optionale Bildgenerierung."
generated: true
---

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
Stilvorlagen als PNG-Kopien hinterlegen. Bei Verwendung des Profils überträgt BetterCam
den Pre-Prompt und alle Referenzbilder zusammen mit der aktuellen Bildbeschreibung an
Codex. Profile lassen sich unter **Einstellungen → Hintergründe** bearbeiten und löschen.

### Mediathek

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
  zuerst ein anderes Bild wählen oder den Filter deaktivieren.

Beim ersten Speichern werden alte Mediathek-Einträge um die neuen Verwaltungsdaten
ergänzt. Die Bilddateien behalten ihre bisherigen Namen und Speicherorte. Ein vorhandenes
`last-background.png` wird einmalig übernommen. Auch nach dem Löschen eines Profils
bleiben die damit erzeugten Bilder verfügbar.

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
