# Abfallkalender Börde

Abfallkalender Börde zeigt die nächsten Abholungen für eine Adresse auf iPhone und Apple Watch. Die App ist ein unabhängiges Privatprojekt, kein Angebot des Landkreises Börde oder des Kommunalservice Landkreis Börde AöR.

**Status:** Testphase. Keine offizielle Datenpartnerschaft. Bei Abweichungen bitte den [offiziellen Entsorgungskalender](https://www.ks-boerde.de/entsorgungstermine) prüfen.

## Funktionen

- Adresse schrittweise auswählen oder mit einem einmaligen Standortvorschlag vorausfüllen.
- Den nächsten Termin jeder Abfallart in der Liste sehen oder durch Wochen und Monate blättern. Breite Ansichten kombinieren Liste und Kalender.
- Abfallarten ausblenden und mehrere lokale Erinnerungen für den Vortag oder den Abholtag einstellen. Die App plant maximal 64 Mitteilungen voraus.
- Termine als Widgets auf dem Home- und Sperrbildschirm
- Watch-App mit zugehörigen Komplikationen, um die Infos auf einen schnellen Blick zu erhalten

## Erste Schritte

1. **Adresse einrichten** wählen, die vorgeschlagenen Felder prüfen und speichern.
2. Unter **Einstellungen → Anzeige** die Standardansicht und sichtbaren Abfallarten wählen.
3. Bei Bedarf unter **Erinnerungen** Uhrzeiten ergänzen und Mitteilungen erlauben.

Zum Aktualisieren die Terminansicht nach unten ziehen. Mit gespeicherter Adresse plant die App Hintergrundabrufe mit einem Zielintervall von zwölf Stunden. iOS entscheidet über die Ausführung. Termine und Benachrichtigungen können ausfallen oder veraltet sein.

## Lokal entwickeln

Voraussetzungen: macOS, Xcode mit iOS 26.2 SDK oder neuer, für die Watch watchOS 26.2 oder neuer.

```sh
git clone https://github.com/thieren/abfallkalender-boerde.git
cd abfallkalender-boerde
```

1. Abfallkalender.xcodeproj öffnen.
2. Das Scheme **Abfallkalender - Debug** und einen iPhone-Simulator wählen, dann mit Cmd+R starten. Für die Watch einen gekoppelten Simulator verwenden.

Für eigene Geräte die lokale Signierkonfiguration anlegen, sofern sie noch nicht existiert:

```sh
cp -n Config/Local.xcconfig.example Config/Local.xcconfig
```

Team und Basis-Bundle-ID anpassen und die abgeleitete App Group für alle vier Targets beim eigenen Team einrichten. Die lokale Konfiguration nicht einchecken. Bei bestehenden Installationen die bisherigen IDs beibehalten.

### Tests

Im Repository-Stamm nach jeder Änderung ausführen:

```sh
swift test
xcodebuild -project Abfallkalender.xcodeproj -scheme Abfallkalender \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Die Core-Tests verwenden simulierte Antworten und prüfen keine Live-Verfügbarkeit. GPS, Hintergrundausführung, Watch-Synchronisierung und Zustellung der Erinnerungen zusätzlich auf echten Geräten testen. Für [Fehlerberichte auf GitHub](https://github.com/thieren/abfallkalender-boerde/issues) bitte keine privaten Adressen, Gerätekennungen oder ungefilterten Logs veröffentlichen.

## Daten und Datenschutz

Das iPhone ruft den Kalender direkt beim Kommunalservice ab. Der Parser liest die nach Jahren gegliederten HTML-Daten. Änderungen der Website können den Import beeinträchtigen. Widgets nutzen lokale Daten, die Watch erhält Adresse und Termine über WatchConnectivity. Für die optionale Standortsuche nutzt die App Apple Karten.

## Lizenz

Der eigene Quellcode und die zugehörige Dokumentation stehen unter der [MIT-Lizenz](LICENSE). Damit werden keine Rechte an Kalenderdaten, Inhalten der Quellwebsite, fremden Marken oder Apple-Symbolen eingeräumt. Wer eine eigene Version betreibt, muss deren Datenzugriff und Datenschutzhinweise selbst prüfen.
