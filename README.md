# Bild-Atelier

Nativer Bild- und Videobetrachter für **macOS 13 oder neuer**, für Intel und Apple Silicon. Aktueller Stand: **1.10.0**.

## Funktionen

- Ordnerbrowser mit angepinnten Ordnern und aufklappbarem Ordnerbaum.
- Thumbnail- und Tabellenansicht mit konfigurierbaren Metadaten.
- Vollbild, Zoom, Vorschauband und Anzeige auf einem zweiten Monitor.
- Rekursive Suche nach Dateinamen und EXIF-/IPTC-/XMP-Metadaten.
- RAM-Suchindex für schnelle Folgesuchen; Aktualisieren mit ⌘R.
- Mehrfachauswahl und Dateiaktionen einschließlich zugehöriger XMP-Dateien.
- Experimentelle Unterstützung einfacher Nitro-Beschnitte.

## Erstellen und starten

Repository klonen oder über **Code → Download ZIP** herunterladen und entpacken.

- `App-erstellen-und-starten.command`: App für den aktuellen Mac erstellen, Selbsttests ausführen und starten.
- `Universal-App-erstellen.command`: App für Intel und Apple Silicon erstellen.

Erforderlich sind Apples Command Line Tools mit Swift 5.7 oder neuer und einem passenden macOS-SDK, alternativ Xcode. Fehlende Werkzeuge installieren:

```sh
xcode-select --install
```

Das Ergebnis liegt unter `Build/Bild-Atelier.app`. Die Skripte verwenden relative Pfade und erkennen Compiler, SDK und Architektur automatisch. Es sind keine externen Swift-Pakete, Python oder Homebrew erforderlich. Die App ist lokal signiert, nicht von Apple notarisiert.

## Entwicklung auf mehreren Macs

Dieses Repository ist der gemeinsame Projektstand. Vor Änderungen den aktuellen Stand abrufen; Änderungen anschließend committen und pushen. Lokale Build-Ausgaben, Caches und Einstellungen werden nicht versioniert.

## Quellcode und Tests

Der Swift-Quellcode und die Testprogramme liegen in `Quellcode/Sources`, das Manifest in `Quellcode/Info.plist`. Ein Build ohne automatischen App-Start ist möglich mit:

```sh
bash Quellcode/build.sh --universal --output "$PWD/Build"
```

Die Startskripte führen Selbsttests mit temporären Testbildern aus. Für einen separaten Prüflauf das Programm aus dem Bundle kopieren, damit keine grafische LaunchServices-Sitzung benötigt wird:

```sh
TASK_CHECK_DIR="$(mktemp -d)"
cp Build/Bild-Atelier.app/Contents/MacOS/BildAtelier "$TASK_CHECK_DIR/BildAtelier-Check"
"$TASK_CHECK_DIR/BildAtelier-Check" --self-test --skip-video --demo
"$TASK_CHECK_DIR/BildAtelier-Check" --performance-test --demo
rm -rf "$TASK_CHECK_DIR"
```

Stand 1.10.0: Universal-Build sowie 99 Funktionsprüfungen und neun Leistungsprüfungen auf Apple Silicon erfolgreich. Intel-Code wurde kompiliert, nicht auf Intel-Hardware ausgeführt.

Ausführliche Bedienung und Grenzen: [Anleitung](Anleitung.md), [Build-Hinweise](BITTE-ZUERST-LESEN.txt).

## Metadaten-Editor (1.10.0)

In den Einstellungen können bis zu fünf Thumbnail-Zeilen gewählt werden.
Ein Klick auf eine bearbeitbare Zeile öffnet den Editor. IPTC-Felder, Bewertung,
Farbmarkierung sowie Aufnahmedatum, Kamera, Objektiv und numerische Aufnahmeparameter
sind bearbeitbar. Technische Dateiangaben, GPS, Blitz und Farbprofil bleiben schreibgeschützt.

Stichwortlisten werden in den App-Einstellungen dauerhaft gespeichert. Listen lassen
sich aufklappen; ausgewählte Stichwörter sind farbig markiert. Beim Schließen wird
übernommen, „Abbrechen“ verwirft die Auswahl. Bei mehreren ausgewählten Fotos werden
nur ausgewählte Begriffe hinzugefügt; vorhandene individuelle Stichwörter bleiben erhalten.
Bei einem einzelnen Foto lassen sich vorhandene Begriffe auch abwählen.

JPEG/JPG: Metadaten direkt in der Datei, ohne Neukompression der Bilddaten.
Andere Formate: dateispezifische XMP-Begleitdatei (z. B. Foto.orf.xmp).
Vorhandene Nitro-Begleitdateien bleiben erhalten; bei Bedarf wird eine dateispezifische
Kopie mit aktualisierten Metadaten angelegt. Die App bevorzugt diese beim Lesen.
Schreibfehler werden pro Datei gemeldet; Suchindex und Browser werden aktualisiert.

## Leistung und Beenden (1.10.1)

Beim Schließen des Browserfensters wird die App vollständig beendet, auch wenn
Einstellungen oder ein zweites Bildfenster offen sind. Leseaufgaben, Ordnerüberwachung,
Vorschauaufträge und verzögerte Such-/Filteraufgaben werden gestoppt. Bereits gestartete
Datei- und Metadatenänderungen dürfen vor dem Beenden sicher fertig werden.
Der lokale Tastaturmonitor wird entfernt, Videos werden angehalten und Dateizugriffe freigegeben.

Vorschau- und Metadaten-Decodierung laufen mit höchstens jeweils zwei parallelen Jobs.
Der Vorschaucache hat ein Zielbudget von 64 MiB. Die längste decodierte Bildkante ist
auf 6144 Pixel begrenzt, auch bei Nitro-Beschnitten. Bei größeren Originalen ist die
maximale Zoom-Detailauflösung dadurch begrenzt; Originaldateien bleiben unverändert.

Die App installiert keine Hintergrunddienste und verwendet keine globalen Eingabe-Hooks.
Der separat eingerichtete GitHub Actions Runner ist unabhängig von der App: Während
eines Builds benötigt der Swift-Compiler CPU und RAM, auch wenn Bild-Atelier geschlossen ist.
