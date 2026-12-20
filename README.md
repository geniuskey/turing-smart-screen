# Turing Smart Screen dashboard

[한국어](README.ko.md) · [Website and live demo](https://pages.euiyun.com/turing-smart-screen/)

A small Swift app that shows your Mac's status, and optionally your AI account usage, on a 3.5" USB-C display (Turing / UsbMonitor, revision A, 320×480). It has no third-party packages and uses about 8 MB of memory, not counting [macmon](https://github.com/vladkens/macmon), which reads the sensors.

<img src="docs/screenshot.png" width="320" alt="The dashboard: CPU, GPU, power, memory, disk and network on top, and the usage of four AI accounts below">

(Made-up data from `--demo 4`.)

| Area | What it shows |
|---|---|
| CPU | Use, temperature, a bar per core, the last 60 seconds, and the app using the most CPU |
| Six tiles | GPU, power, memory, disk, download and upload |
| AI used % (optional) | 5-hour and weekly use per account, and when it was last collected |

The layout adapts to the number of accounts. Without AI usage, the Mac part fills the screen.

## Requirements

- A Mac with Apple silicon and macOS 13 or later
- Swift: `xcode-select --install`
- macmon: `brew install macmon` (tested with 0.8.2)

Tested on a Mac Studio (M4 Max) with a display whose USB serial number is `USB35INCHIPSV2`.

## Install

```sh
git clone https://github.com/geniuskey/turing-smart-screen
cd turing-smart-screen
./install.sh
```

This builds the app and registers a LaunchAgent, so the dashboard starts at login and restarts if it crashes. Run it again after changing the code or the plist, or after moving the folder. The app runs from `.build/`, so if you delete that folder, install again.

Set the direction and brightness with `--rotate` (90 or 270) and `--brightness` (0–100) in `com.geniuskey.turing-dashboard.plist`.

## Settings

Settings live outside the repository, in `~/.config/turing-dashboard/config.json`. Without that file, only the Mac part is shown.

```sh
mkdir -p ~/.config/turing-dashboard
cp config.example.json ~/.config/turing-dashboard/config.json
```

| Key | Meaning |
|---|---|
| `title` | Name at the top left. Default: your Mac model |
| `language` | Screen language, `"en"` or `"ko"`. Default: the system language |
| `usageURL` | Address that returns AI usage. Leave it out to hide the AI section |
| `accounts` | Accounts to show, in order. Leave it out to show all of them |
| `accounts[].label` | Name to show instead of the ID. About 4 Latin letters fit |

Restart the dashboard after a change.

### AI usage format

This app doesn't handle logins or collect usage. Every 30 seconds it reads `usageURL`, which must return this JSON from a service you provide:

```json
{
  "updated_at": "2026-01-01T09:37:00+09:00",
  "accounts": [
    {
      "id": "cl1",
      "provider": "Claude",
      "five_hour": { "remaining": 88, "reset": "2026-01-01T14:00:00+09:00" },
      "weekly": { "remaining": 66, "reset": "2026-01-05T09:00:00+09:00" },
      "stale": false
    }
  ]
}
```

- `remaining` is the percentage **left** (0–100). The screen shows the percentage used. Use `null` or leave it out if unknown.
- `provider` sets the color: orange for `Claude`, teal for `Codex`, purple for anything else.
- Cards turn gray when `stale` is `true`, when `updated_at` is missing or over 30 minutes old, or when the service can't be reached.
- Bars turn yellow at 80% and red at 95%.
- `reset` (optional, ISO 8601) is when the window starts over. A white mark on the bar shows how much of the window has passed: use left of the mark is on pace.
- A card turns red when either window is used up, and for each provider the account with the most room in its tighter window turns green: that is the one to use next. No card turns green if even that one is at 80 % or more.

## Manage

```sh
# Restart
launchctl kickstart -k gui/$(id -u)/com.geniuskey.turing-dashboard

# Stop (starts again at the next login)
launchctl bootout gui/$(id -u)/com.geniuskey.turing-dashboard

# Remove: stop it, then
rm ~/Library/LaunchAgents/com.geniuskey.turing-dashboard.plist
```

The log is `dashboard.log` in the repository folder.

## Development

You can render the screen to an image without a display. `--demo` uses made-up data, so it's also safe for screenshots you share.

```sh
swift run -c release turing-dashboard --demo 4 --language en --preview preview.png
```

| File (`Sources/TuringDashboard/`) | Role |
|---|---|
| `main.swift` | Options, update loop, reconnecting |
| `Config.swift` | Settings file, Mac model name |
| `Strings.swift` | English and Korean screen text |
| `Layout.swift` | Layout for each number of accounts |
| `Dashboard.swift` | Drawing, partial updates, rotation |
| `Canvas.swift` | Text and graph tools |
| `Display.swift` | Serial driver for the display |
| `Metrics.swift` | Readings from macmon, the kernel and `ps` |
| `Usage.swift` | Reads AI usage |
| `Demo.swift` | Made-up data |

The website is plain HTML in `docs/`. macmon's power reading can spike for one sample every 10 seconds or so, so the app shows the median of the last five.

## License

[GPL-3.0](LICENSE). The display protocol follows the revision A driver of [turing-smart-screen-python](https://github.com/mathoudebine/turing-smart-screen-python) (GPL-3.0).
