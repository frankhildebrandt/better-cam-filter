---
layout: ../../layouts/DocsLayout.astro
title: "Modelle & Masken"
description: "Apple Vision, U²-Net, eigene Core-ML-Modelle und Maskenkorrekturen."
generated: true
---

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
