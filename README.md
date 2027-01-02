# Wakebook

Wakebook is a small, open source menu bar app for macOS. It keeps a MacBook awake with the lid closed, without an external display, and can hold the battery at a level such as 50%. It is meant for MacBooks that run closed on the power adapter, for example as a home server, and are reached over SSH, Screen Sharing or Chrome Remote Desktop.

[Website](https://desmondkr.github.io/wakebook/) · [Deutsch](README.de.md)

![Wakebook menu bar app on macOS: battery held at 50% with the lid closed, remote access check, and advanced settings](docs/overview.png)

> [!NOTE]
> This is an early version. I run it every day, but only on one MacBook Air M1 with macOS 27. The charge limit needs macOS 27 and Apple silicon. See [what has been tested](#compatibility).

## Do you need it?

Maybe not. Some of this is possible without Wakebook:

- **Only the lid:** `sudo pmset -a disablesleep 1` keeps a closed MacBook awake, and `0` turns it off again. It has no battery or heat cutoff, so don't forget it on battery power.
- **Only a charge limit of 80% or more:** it is [built into macOS](https://support.apple.com/102338) since 26.4 on Apple silicon.
- **More ways to control charging:** [batt](https://github.com/charlie0129/batt) and [AlDente](https://github.com/AppHouseKitchen/AlDente-Battery_Care_and_Monitoring) focus on that and support more macOS versions.
- **Flexible keep-awake rules:** [Amphetamine](https://apps.apple.com/app/amphetamine/id937984704) can also keep a closed MacBook awake, with timers and triggers.

Wakebook combines the parts I needed for a Mac that runs unattended: staying awake, a lower charge limit, and a check of what would cut off remote access.

## What it does

**Sleep**
- Keeps the Mac awake with the lid closed, only while the lid is open, or not at all.
- Sets the sleep switch again if another program changes it.
- On battery, allows sleep after 30 minutes, below 20%, or when the battery gets very warm. The limits can be changed.
- Turns the backlight off while the lid is closed, without locking the Mac.

**Battery** (macOS 27, Apple silicon)
- Holds a level from 20 to 95%, or moves between two values.
- Charges to 100% once and then returns to your level.
- Pauses charging when the battery gets warm.

**Remote access**
- Shows whether the Mac stays reachable, and what a restart, FileVault or a macOS update would change.
- Turns Wi-Fi off and on again after 3 minutes offline, then less and less often. It does nothing if you switched Wi-Fi off or the Mac runs on battery.
- Keeps a 30-day history of battery level, power cuts, network drops and heat.

By default, Wakebook keeps the Mac awake with the lid closed and holds the battery at 50%. It sends no data anywhere; the history stays on your Mac. The app is available in 27 languages.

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

If you try it on another MacBook, [a short report](https://github.com/desmondkr/wakebook/issues) helps, also if it does not work.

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

## FAQ

### Why not `caffeinate`?

`caffeinate` keeps an idle Mac awake, but a MacBook without an external display still goes to sleep when you close the lid. Wakebook uses the same switch as `pmset disablesleep`.

### Why does the battery drain while the Mac is plugged in?

If the battery is above your level, macOS runs the Mac on battery until the level is reached, even with the adapter connected. After that it stays there.

### Can I unlock FileVault remotely after a restart?

Yes, on Apple silicon since macOS 26, if **Remote Login** is on. This is a macOS feature: connect over SSH with your password, the connection closes, and the Mac finishes starting (see `man apple_ssh_and_filevault`). From outside your home, use a VPN rather than opening the SSH port to the internet.

With the lid closed the Mac falls asleep while it waits for the password. On my M1 Air with macOS 27.3.1 on the power adapter, the incoming SSH connection woke it. The first attempt can time out, so try again. I tested this once, after about a minute of sleep, not after hours.

### Does the display stay on with the lid closed?

Wakebook turns the backlight off with the lid closed and restores it when you open the Mac. The menu bar app has to be running for this, so turn on **Open at login**. The screen stays usable for remote control.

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

Bug reports, compatibility reports and pull requests are welcome. Run the tests with `./scripts/test.sh`. Changes are listed in the [changelog](CHANGELOG.md), security problems go through [these steps](SECURITY.md). For a compatibility report, please include the output of `wakebook diagnose`, or use **Copy diagnostics** in the advanced settings.

**Translations** were created with AI assistance and have not yet been reviewed by native speakers. Corrections are welcome in `Sources/WakebookCore/Languages`.

## License

Copyright © 2026 desmondkr

[GPL-3.0-or-later](LICENSE). You may use, change and share Wakebook. If you pass on a modified version, its source code has to stay open under the same license.
