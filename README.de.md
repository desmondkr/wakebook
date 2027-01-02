# Wakebook

Wakebook ist eine kleine Open-Source-App für die Menüleiste von macOS. Sie hält ein MacBook mit geschlossenem Deckel wach, ohne externen Bildschirm, und kann den Akku auf einem Stand wie 50 % halten. Gedacht ist sie für MacBooks, die zugeklappt am Netzteil laufen, zum Beispiel als Heimserver, und per SSH, Bildschirmfreigabe oder Chrome Remote Desktop erreichbar sein sollen.

[Webseite](https://desmondkr.github.io/wakebook/de/) · [English](README.md)

![Wakebook in der Menüleiste von macOS: Akku bei 50 % mit geschlossenem Deckel, Fernzugriff-Check und erweiterte Einstellungen (englische Oberfläche)](docs/overview.png)

> [!NOTE]
> Das ist eine frühe Version. Ich nutze sie jeden Tag, aber nur auf einem MacBook Air M1 mit macOS 27. Das Ladelimit braucht macOS 27 und einen Apple-Chip. Siehe [was getestet ist](#kompatibilität).

## Brauchst du das?

Vielleicht nicht. Einiges geht auch ohne Wakebook:

- **Nur der Deckel:** `sudo pmset -a disablesleep 1` hält ein zugeklapptes MacBook wach, mit `0` schaltest du es wieder aus. Eine Abschaltung bei leerem oder heißem Akku gibt es dabei nicht, also im Akkubetrieb nicht vergessen.
- **Nur ein Ladelimit ab 80 %:** Das ist mit Apple-Chip seit macOS 26.4 [eingebaut](https://support.apple.com/102338).
- **Mehr Möglichkeiten beim Laden:** [batt](https://github.com/charlie0129/batt) und [AlDente](https://github.com/AppHouseKitchen/AlDente-Battery_Care_and_Monitoring) sind darauf spezialisiert und unterstützen mehr macOS-Versionen.
- **Flexible Regeln zum Wachhalten:** [Amphetamine](https://apps.apple.com/app/amphetamine/id937984704) kann ein MacBook auch zugeklappt wach halten, mit Zeitplänen und Auslösern.

Wakebook verbindet die Teile, die ich für einen unbeaufsichtigten Mac gebraucht habe: wach bleiben, ein niedrigeres Ladelimit und eine Prüfung, was den Fernzugriff unterbrechen würde.

## Was es kann

**Schlaf**
- Hält den Mac auch zugeklappt wach, nur bei offenem Deckel oder gar nicht.
- Setzt den Schlafschalter neu, wenn ein anderes Programm ihn ändert.
- Erlaubt im Akkubetrieb den Schlaf nach 30 Minuten, unter 20 % oder bei sehr warmem Akku. Die Grenzen lassen sich ändern.
- Schaltet zugeklappt die Beleuchtung aus, ohne den Mac zu sperren.

**Akku** (macOS 27, Apple-Chip)
- Hält einen Stand von 20 bis 95 % oder pendelt zwischen zwei Werten.
- Lädt einmal auf 100 % und kehrt dann zu deinem Wert zurück.
- Pausiert das Laden, wenn der Akku warm wird.

**Fernzugriff**
- Zeigt, ob der Mac erreichbar bleibt und was Neustart, FileVault oder ein macOS-Update ändern würden.
- Schaltet das WLAN nach 3 Minuten ohne Verbindung aus und wieder ein, danach in immer größeren Abständen. Hast du es selbst ausgeschaltet oder läuft der Mac auf Akku, passiert nichts.
- Speichert 30 Tage lang Akkustand, Stromausfälle, Netzwerkabbrüche und Hitze.

Voreingestellt hält Wakebook den Mac zugeklappt wach und den Akku bei 50 %. Es sendet keine Daten, der Verlauf bleibt auf deinem Mac. Die App gibt es in 27 Sprachen.

## Kompatibilität

Wakebook läuft ab macOS 14 auf Apple-Chips und Intel.

| Getestet | Mit |
|---|---|
| Installation, Dienst und App | macOS 15, 26 und 27 mit Apple-Chip, macOS 15 und 26 mit Intel, macOS 14 mit Apple-Chip in einer virtuellen Maschine |
| Zugeklappt im echten Einsatz | MacBook Air M1 mit macOS 27.2 und 27.3.1 |
| Ladelimit | MacBook Air M1 mit macOS 27.2 und 27.3.1 |

Die erste Zeile ist eine echte Installation mit anschließender Prüfung, die für jede Version auf Rechnern von GitHub läuft. Ein Paket erscheint nur, wenn es besteht. macOS 14 wurde mit Version 0.2.0 geprüft.

Das Ladelimit nutzt eine private Schnittstelle von macOS, die nur mit macOS 27 geprüft ist. Auf anderen Versionen blendet Wakebook es aus.

<details>
<summary>Was noch offen ist</summary>

- Zugeklappt auf anderen MacBooks und mit macOS 14 bis 26. Die Rechner von GitHub haben weder Deckel noch Akku.
- macOS 14 auf Intel.
- WLAN-Wiederherstellung bei einem echten Ausfall und Hitzeschutz bei heißem Akku. Beides ist bisher nur simuliert getestet.

Wenn du es auf einem anderen MacBook ausprobierst, hilft [ein kurzer Bericht](https://github.com/desmondkr/wakebook/issues), auch wenn es nicht klappt.

</details>

## Installation

1. Lade die `.pkg`-Datei aus der [neuesten Version](https://github.com/desmondkr/wakebook/releases/latest). Sie läuft auf Apple-Chips und Intel.
2. Öffne sie. macOS blockiert sie zuerst, weil Wakebook nicht mit einem kostenpflichtigen Apple-Entwicklerkonto signiert ist.
3. Öffne **Systemeinstellungen > Datenschutz & Sicherheit**, scrolle nach unten und klicke auf **Dennoch öffnen**. Folge dann dem Installationsprogramm.

Es richtet den Hintergrunddienst und die Menüleisten-App ein, dazu eine sudo-Regel, mit der dein Benutzer nur die Wakebook-Einstellungen ohne Passwort ändern kann. Jedes Paket wird auf Rechnern von GitHub aus diesem Quellcode gebaut.

Beende vorher andere Programme, die Laden oder Schlaf steuern. App, Dienst und alle aufgezeichneten Daten entfernen:

```bash
sudo "/Library/Application Support/Wakebook/uninstall.sh"
```

### Selbst bauen

Nötig sind die Xcode Command Line Tools mit Swift 6 oder neuer (`xcode-select --install`).

```bash
git clone https://github.com/desmondkr/wakebook.git
cd wakebook
swift build -c release
sudo ./scripts/install.sh
./scripts/install-app.sh
```

## Häufige Fragen

### Warum nicht `caffeinate`?

`caffeinate` hält einen unbenutzten Mac wach, beim Zuklappen schläft ein MacBook ohne externen Bildschirm aber trotzdem ein. Wakebook nutzt denselben Schalter wie `pmset disablesleep`.

### Warum leert sich der Akku, obwohl das Netzteil angeschlossen ist?

Liegt der Akku über deinem Wert, lässt macOS den Mac so lange auf Akku laufen, bis der Wert erreicht ist. Danach bleibt er dort.

### Kann ich FileVault nach einem Neustart aus der Ferne entsperren?

Ja, mit Apple-Chip seit macOS 26, wenn **Entfernte Anmeldung** eingeschaltet ist. Das ist eine Funktion von macOS: per SSH mit deinem Passwort verbinden, die Verbindung endet, und der Mac startet fertig. Nutze von unterwegs ein VPN, statt den SSH-Port ins Internet zu öffnen.

Zugeklappt schläft der Mac ein, während er auf das Passwort wartet. Mein M1 Air mit macOS 27.3.1 wurde am Netzteil durch die SSH-Verbindung geweckt. Der erste Versuch kann zu lange dauern, dann hilft ein zweiter. Getestet habe ich das einmal nach rund einer Minute Schlaf, nicht nach Stunden.

## Sicherheit

- **Den laufenden Mac nie in die Tasche stecken.** Im Akkubetrieb erlaubt Wakebook den Schlaf standardmäßig nach 30 Minuten, unter 20 % oder bei sehr warmem Akku. Bis dahin läuft der Mac weiter und wird warm.
- **Neustart.** Mit FileVault muss der Mac danach entsperrt werden. Mit Apple-Chip geht das seit macOS 26 auch per SSH, wenn „Entfernte Anmeldung“ an ist. Teste das zuerst zu Hause.
- Die Nutzung erfolgt ohne Gewähr.

Befehle, Aufbau und Hinweise zum Mitmachen stehen in der [englischen Fassung](README.md).

## Lizenz

Copyright © 2026 desmondkr

[GPL-3.0-or-later](LICENSE). Du darfst Wakebook nutzen, verändern und weitergeben. Gibst du eine veränderte Version weiter, muss ihr Quellcode unter derselben Lizenz offen bleiben.
