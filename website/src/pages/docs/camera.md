---
layout: ../../layouts/DocsLayout.astro
title: "Kamera & Schutzbereiche"
description: "Vordergrund, Zubehör, Schutzpinsel und die Grenzen der Erkennung."
generated: true
---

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
