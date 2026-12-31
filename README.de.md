# Wakebook: MacBook zugeklappt wach halten

**Wakebook ist eine kostenlose Open-Source-App für die Menüleiste von macOS. Sie hält ein MacBook mit geschlossenem Deckel wach, ohne externen Bildschirm.** Außerdem hält sie den Akku auf einem Stand wie 50 % und zeigt, was den Fernzugriff unterbrechen könnte. Gedacht für MacBooks, die als Heimserver laufen oder per SSH, Bildschirmfreigabe oder Chrome Remote Desktop erreichbar sein sollen.

**[Webseite](https://desmondkr.github.io/wakebook/de/)** · *[English version](README.md)*

![Wakebook in der Menüleiste von macOS: Akku bei 50 % mit geschlossenem Deckel, Fernzugriff-Check und erweiterte Einstellungen (englische Oberfläche)](docs/overview.png)

> **Frühe Version.** Im Alltag bisher auf einem MacBook Air M1 mit macOS 27 im Einsatz. Das Ladelimit braucht macOS 27 und einen Apple-Chip. Siehe [was getestet ist](#kompatibilität).

## Warum

| | macOS allein | Mit Wakebook |
|---|---|---|
| Zugeklappt ohne externen Bildschirm | schläft ein | bleibt wach |
| Ladelimit | [80–100 %](https://support.apple.com/102338), ab macOS 26.4 mit Apple-Chip | 20–95 %, macOS 27 mit Apple-Chip |
| WLAN bleibt nach einer Störung weg | kein zusätzlicher Neustart | schaltet das WLAN aus und wieder ein |
| Was würde den Fernzugriff unterbrechen? | auf mehrere Einstellungen verteilt | eine Prüfung |

## Funktionen

- **Wach mit geschlossenem Deckel.** Schaltet ein anderes Programm den Schlaf wieder ein, korrigiert Wakebook das sofort.
- **Fernzugriff-Check.** Zeigt, ob der Mac erreichbar bleibt und was Neustart, FileVault oder ein macOS-Update ändern würden.
- **WLAN-Wiederherstellung.** Startet das WLAN neu, wenn der Mac 3 Minuten offline ist, danach in immer größeren Abständen. Hast du es selbst ausgeschaltet oder läuft der Mac auf Akku, passiert nichts.
- **Akkustand.** Hält 20–95 % oder pendelt zwischen zwei Werten.
- **Einmal voll laden.** Kehrt nach dem Abstecken zum eingestellten Wert zurück.
- **Hitzeschutz.** Pausiert das Laden, wenn der Akku warm wird.
- **Verlauf.** Akkustand, Stromausfälle, Netzwerkabbrüche und Hitze der letzten 30 Tage, nur auf deinem Mac gespeichert.
- **Drei Stufen beim Wachhalten.** Auch zugeklappt (Standard), nur bei offenem Deckel oder aus.
- **Sofort nutzbar.** Die Voreinstellungen halten den Mac am Netzteil erreichbar und den Akku bei 50 %. Alles Weitere steht unter **Erweiterte Einstellungen**, ein Klick stellt die Voreinstellungen wieder her.
- **Dunkles Display.** Schaltet zugeklappt die Beleuchtung aus, ohne den Mac zu sperren.
- **27 Sprachen.** Richtet sich nach der Systemsprache.
- **Diagnose.** Ein Klick kopiert einen Bericht für Fehlermeldungen, ohne Namen, Adressen oder Netzwerknamen.

Wakebook sendet keine Daten.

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

Läuft es auf deinem MacBook? [Sag uns Bescheid](https://github.com/desmondkr/wakebook/issues).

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

## Fragen und Antworten

### Wie bleibt mein MacBook zugeklappt an, ohne externen Bildschirm?

Installiere Wakebook und lass **Wach halten** auf **Auch zugeklappt**, der Voreinstellung. Am Netzteil läuft der Mac dann mit geschlossenem Deckel weiter. Bildschirm, Tastatur oder Adapter-Attrappe sind nicht nötig.

### Warum reicht `caffeinate` nicht?

`caffeinate` hält einen unbenutzten Mac wach. Beim Zuklappen schläft ein MacBook ohne externen Bildschirm trotzdem ein. Wakebook nutzt stattdessen denselben Schalter wie `pmset disablesleep` und stellt ihn wieder her, wenn ein anderes Programm ihn ändert.

### Kann ich den Akku auf 50 % oder 60 % begrenzen?

Ja, mit macOS 27 und Apple-Chip auf jeden Wert von 20 bis 95 %. Das eingebaute Limit von macOS beginnt bei 80 %.

### Kann ich ein MacBook als Heimserver nutzen?

Ja, genau dafür ist Wakebook gedacht. Lass es am Netzteil und stell es so auf, dass Luft herankommt.

### Kann ich FileVault nach einem Neustart aus der Ferne entsperren?

Ja, mit Apple-Chip seit macOS 26, wenn **Entfernte Anmeldung** eingeschaltet ist. Das ist eine Funktion von macOS: per SSH mit deinem Passwort verbinden, die Verbindung endet, und der Mac startet fertig. Nutze von unterwegs ein VPN, statt den SSH-Port ins Internet zu öffnen.

Zugeklappt schläft der Mac ein, während er auf das Passwort wartet. Unser M1 Air mit macOS 27.3.1 wurde am Netzteil durch die SSH-Verbindung geweckt. Der erste Versuch kann zu lange dauern, dann hilft ein zweiter. Getestet haben wir das einmal nach rund einer Minute Schlaf, nicht nach Stunden.

### Sammelt Wakebook Daten?

Nein. Der Verlauf bleibt 30 Tage auf deinem Mac.

## Sicherheit

- **Den laufenden Mac nie in die Tasche stecken.** Im Akkubetrieb erlaubt Wakebook den Schlaf standardmäßig nach 30 Minuten, unter 20 % oder bei sehr warmem Akku. Bis dahin läuft der Mac weiter und wird warm.
- **Neustart.** Mit FileVault muss der Mac danach entsperrt werden. Mit Apple-Chip geht das seit macOS 26 auch per SSH, wenn „Entfernte Anmeldung“ an ist. Teste das zuerst zu Hause.
- Die Nutzung erfolgt ohne Gewähr.

Befehle, Aufbau und Hinweise zum Mitmachen stehen in der [englischen Fassung](README.md).

## Lizenz

Copyright © 2026 desmondkr

[GPL-3.0-or-later](LICENSE). Du darfst Wakebook nutzen, verändern und weitergeben. Gibst du eine veränderte Version weiter, muss ihr Quellcode unter derselben Lizenz offen bleiben.
