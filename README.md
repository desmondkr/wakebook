# Wakebook: keep your MacBook awake with the lid closed

**Wakebook is a free, open source menu bar app for macOS that keeps a MacBook awake with the lid closed, without an external display.** It also holds the battery at a level such as 50% and shows what could cut off your remote access. Made for MacBooks that work as a home server or that you reach over SSH, Screen Sharing or Chrome Remote Desktop.

**[Website](https://desmondkr.github.io/wakebook/)** · *[Deutsche Fassung](README.de.md)*

![Wakebook menu bar app on macOS: battery held at 50% with the lid closed, remote access check, and advanced settings](docs/overview.png)

> **Early version.** In everyday use so far on a MacBook Air M1 with macOS 27. The charge limit needs macOS 27 and Apple silicon. See [what has been tested](#compatibility).

[Features](#features) · [Compatibility](#compatibility) · [Install](#install) · [Questions and answers](#questions-and-answers) · [Command line](#command-line) · [Safety](#safety)

## Why

A MacBook on a shelf makes a good home server or a machine to reach from anywhere. macOS puts it to sleep when the lid closes, though, and a battery that stays at 100% ages faster. Wakebook handles both in one small background service.

| | macOS alone | With Wakebook |
|---|---|---|
| Lid closed, no external display | goes to sleep | stays awake |
| Charge limit | [80–100%](https://support.apple.com/102338), macOS 26.4 or later on Apple silicon | 20–95%, macOS 27 on Apple silicon |
| Wi-Fi stays down after an outage | no extra restart | switches Wi-Fi off and on again |
| What would cut off remote access? | spread over several settings | one check |

## Features

- **Awake with the lid closed.** If another program switches sleep back on, Wakebook corrects it right away.
- **Remote access check.** Shows whether the Mac stays reachable, and what a restart, FileVault or a macOS update would change.
- **Wi-Fi recovery.** Restarts Wi-Fi when the Mac has been offline for 3 minutes, then less and less often. It leaves Wi-Fi alone if you switched it off or the Mac runs on battery.
- **Battery level.** Holds 20–95%, or lets the battery move between two values.
- **Charge fully once.** Goes back to your level after you unplug.
- **Heat protection.** Pauses charging when the battery gets warm.
- **History.** Battery level, power cuts, network drops and heat for the last 30 days, stored only on your Mac.
- **Three levels of keep awake.** Also with the lid closed (default), only while the lid is open, or off.
- **Ready to use.** The defaults keep a plugged-in Mac reachable and hold the battery at 50%. Everything else is under **Advanced settings**, and one click restores the defaults.
- **Dark display.** Turns the backlight off with the lid closed, without locking the Mac.
- **27 languages.** Follows your system language.
- **Diagnostics.** One click copies a report for bug reports, without names, addresses or network names.

Wakebook sends no data anywhere.

## Compatibility

Wakebook runs on macOS 14 or later, on Apple silicon and Intel.

| Tested | On |
|---|---|
| Installation, service and app | macOS 15, 26 and 27 on Apple silicon, macOS 15 and 26 on Intel, macOS 14 on Apple silicon in a virtual machine |
| Lid closed, in real use | MacBook Air M1 with macOS 27.2 and 27.3.1 |
| Charge limit | MacBook Air M1 with macOS 27.2 and 27.3.1 |

The first row is a real installation on GitHub's machines that runs for every release: it has to block sleep, undo changes by other programs, restart after a crash, start the app and remove itself cleanly. A package is only published if it passes. The macOS 14 test was done with version 0.2.0.

The charge limit relies on a private macOS interface that has only been verified on macOS 27. On other versions Wakebook hides it.

<details>
<summary>What is still open</summary>

- Lid closed on other MacBooks and on macOS 14 to 26. GitHub's machines have no lid and no battery.
- macOS 14 on Intel.
- Wi-Fi recovery in a real outage and heat protection with a hot battery. Both have only been tested in simulation.

Does it work on your MacBook? [Let us know](https://github.com/desmondkr/wakebook/issues).

</details>

## Install

1. Download the `.pkg` file from the [latest release](https://github.com/desmondkr/wakebook/releases/latest). It runs on Apple silicon and Intel.
2. Open it. macOS blocks it at first, because Wakebook is not signed with a paid Apple developer account.
3. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. Then follow the installer.

The installer sets up the background service and the menu bar app. It also adds a sudo rule so that your user can change the Wakebook settings, and nothing else, without a password. Every package is built from this source code on GitHub's machines. If you would rather not run an unsigned package, build Wakebook yourself.

Quit other tools that control charging or sleep first. They would work against each other.

To remove the app, the service and all recorded data, and return to the macOS defaults:

```bash
sudo "/Library/Application Support/Wakebook/uninstall.sh"
```

### Build it yourself

You need the Xcode command line tools with Swift 6 or later (`xcode-select --install`).

```bash
git clone https://github.com/desmondkr/wakebook.git
cd wakebook
swift build -c release
sudo ./scripts/install.sh
./scripts/install-app.sh
```

`install.sh` sets up the background service and the sudo rule, `install-app.sh` adds the menu bar app. `./scripts/package.sh` builds the installer package.

## Questions and answers

### How do I keep my MacBook awake with the lid closed and no external display?

Install Wakebook and leave **Keep awake** on **Also with the lid closed**, the default. The Mac then keeps running on the power adapter with the lid closed. No display, keyboard or dummy plug is needed.

### Why is `caffeinate` not enough?

`caffeinate` keeps an idle Mac awake. Closing the lid still puts a MacBook without an external display to sleep. Wakebook sets the system's sleep switch instead, the same one as `pmset disablesleep`, and sets it again if another program changes it.

### Can I limit the battery to 50% or 60%?

Yes, on macOS 27 with Apple silicon: any level from 20 to 95%. The limit built into macOS starts at 80%. If the battery is above your level, the Mac runs on it until the level is reached, even with the adapter connected.

### Can I use a MacBook as a home server?

Yes, that is what Wakebook is made for. Keep it on the power adapter and in a place where air can reach it. The remote access check shows whether SSH, Screen Sharing and similar tools are available, and what a restart or a macOS update would change.

### Can I unlock FileVault remotely after a restart?

Yes, on Apple silicon since macOS 26, if **Remote Login** is on. This is a macOS feature: connect over SSH with your password, the connection closes, and the Mac finishes starting (see `man apple_ssh_and_filevault`). From outside your home, use a VPN rather than opening the SSH port to the internet.

With the lid closed the Mac falls asleep while it waits for the password. On our M1 Air with macOS 27.3.1 on the power adapter, the incoming SSH connection woke it. The first attempt can time out, so try again. We tested this once, after about a minute of sleep, not after hours.

### Does the display stay on with the lid closed?

Wakebook turns the backlight off with the lid closed and restores it when you open the Mac. The menu bar app has to be running for this, so turn on **Open at login**. The screen stays usable for remote control.

### Does Wakebook collect data?

No. It sends nothing anywhere. The history stays on your Mac for 30 days.

## Command line

```
wakebook status            show the current state
wakebook check             check whether this Mac stays reachable remotely
wakebook report [days]     summarize the history (default: 3 days)
wakebook awake on|open|off keep awake: also with the lid closed, only while it is open, or not at all
wakebook hold 50           hold the battery at 50%
wakebook cycle 40 60       let the battery move between 40 and 60%
wakebook full              charge fully once, then return to the hold level
wakebook charge-off        remove the charge limit
wakebook heat 43|off       pause charging from this battery temperature (°C)
wakebook battery 30 20     without power: stay awake up to 30 minutes and above 20%
wakebook display on|off    keep the display on, which also prevents locking
wakebook wifi on|off       restart Wi-Fi after an outage
wakebook defaults          restore the default settings
wakebook diagnose          print a report for bug reports, without personal data
```

## Safety

- **Never put a running Mac in a bag.** On battery, Wakebook by default allows sleep after 30 minutes, below 20% charge, or when the battery gets very warm (5 °C above the heat limit). Until then the Mac keeps running and produces heat.
- **Restarts.** With FileVault on, someone has to unlock the Mac after a restart, and Wakebook only runs after that. On Apple silicon, this can also be done over SSH since macOS 26, see [above](#can-i-unlock-filevault-remotely-after-a-restart). Try it at home before you rely on it.
- **macOS updates** can change the private interface behind the charge limit. If that happens, Wakebook reports an error and keeps the Mac awake as before.
- The software comes without any warranty.

## How it works

A small root service watches power, lid and settings. It sets the same sleep switch as `pmset disablesleep` and hands the charge limit to macOS, which does the actual charging. The menu bar app only reads the state and calls the command line tool. There are no dependencies.

```
Sources/WakebookCore   decisions, history, checks and translations
Sources/wakebook       background service and command line tool
Sources/WakebookApp    menu bar app
```

## Contributing

Run the tests with `./scripts/test.sh`. Changes are listed in the [changelog](CHANGELOG.md), security problems go through [these steps](SECURITY.md). For a compatibility report, please include the output of `wakebook diagnose`, or use **Copy diagnostics** in the advanced settings.

**Translations** were created with AI assistance and have not yet been reviewed by native speakers. Corrections are welcome in `Sources/WakebookCore/Languages`.

## License

Copyright © 2026 desmondkr

[GPL-3.0-or-later](LICENSE). You may use, change and share Wakebook. If you pass on a modified version, its source code has to stay open under the same license.
