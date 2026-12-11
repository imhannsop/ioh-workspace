# Bar

My Quickshell config for [niri](https://github.com/YaLTeR/niri): a macOS-style menu bar with a notch that expands into a control center, an auto-hiding dock, app search, and the desktop side of [Linux Remote](#linux-remote).

![Desktop](images/screen.jpg)

It's built around my own setup (one laptop screen, niri, Arch), so expect to change a few paths and app names if you use it.

## Features

### Menu bar

- Workspaces for the current output, a system tray, battery, and the date and time.
- The bar is a tinted glass strip over the wallpaper. Each time the wallpaper changes, the bar reads the strip behind it once and works out how opaque the glass needs to be for the text to stay readable. The glass also takes on the wallpaper's average colour, so it doesn't turn into a flat grey.
- Light and dark modes follow the system `color-scheme`: frosted light glass with dark text, or smoked charcoal glass with light text. If one mode can't reach readable contrast over the current wallpaper, the bar switches to the other.
- Background blur comes from the compositor (`ext-background-effect`, niri 26.04+). Without it, the bar is just the translucent tint.
- The wallpaper colour is read from awww (or swww). With any other wallpaper tool, the bar falls back to the system theme.
- An optional fully transparent bar and a screen border, both toggled from the control center.

![Adaptive bar, light and dark](images/placeholder-adaptive-bar.jpg)

### Notch

- Stays solid black in every mode. When collapsed, it shows a small CAVA audio visualizer while something is playing.
- New notifications peek out of the notch. Clicking a peek opens the notification list.
- Shows a recording indicator while OBS is recording.
- Click the notch (or the clock or battery) to expand it into the control center.

### Control center

Three pages, switched by swiping, dragging, scrolling, clicking the page dots, or `Super+1` to `Super+3`. Pages slide with niri's own easing and have a small gap between them, so they never look attached mid-swipe.

| Controls | System | Notifications |
| --- | --- | --- |
| ![Page 1](images/p1_expanded_bar.jpg) | ![Page 2](images/p2_expanded_bar.jpg) | ![Page 3](images/p3_notif.jpg) |

1. **Controls**: Wi-Fi, Bluetooth, Remote, Focus (Do Not Disturb), dark mode, OBS recording, brightness and volume sliders, and the current MPRIS player.
2. **System**: calendar, CPU and RAM usage, and the transparent bar and screen border toggles.
3. **Notifications**: the bar is the notification server, so everything ends up here. Dismiss one at a time or clear all.

### App search

A launcher that opens out of the notch, with four modes:

- **Applications**: desktop entries, ranked by how often you launch them.
- **Files**: searches `$HOME` with `fd`, or falls back to `find`.
- **Actions**: lock, suspend, restart and shut down.
- **Clipboard**: `cliphist` history.

![App search](images/search_bar.jpg)

### Dock

Bottom-centre, shaped like the notch mirrored onto the bottom edge. It opens when you rest the pointer on the bottom edge, or with `Super+E`, and stays hidden while a window is fullscreen. It shows pinned apps first, then anything else that's running, and dots mark open windows. Left click focuses or launches an app, middle click opens a new instance, and right click pins or unpins it. App icons come from the Conflux icon theme if it's installed, otherwise from your global icon theme.

![Dock](images/placeholder-dock.jpg)

### Linux Remote

Linux Remote is a separate project (its own repo): a phone remote served from this laptop. This config is the desktop side of it:

- The **Remote** toggle on page 1 starts and stops the `linux-remote.service` user unit. `RemoteStatus.sh` reports whether the server is actually up, and the toggle shows the URL to open on the phone.
- A pairing dialog shows the code when a phone asks to pair, and Cancel invalidates it.
- A Unix socket at `$XDG_RUNTIME_DIR/quickshell-remote.sock` lets the backend open and close the dock and notch, and receive their state as they change.

### Extras

- `ObsRecordingMonitor.py` talks to OBS over its WebSocket, which drives the record toggle and the notch indicator. It starts OBS minimized to the tray if it isn't running.
- `ai-notify.py` is a hook for AI coding agents (Claude Code, Codex, Gemini, Antigravity) that sends a desktop notification when a turn finishes or the agent needs input.

## Dependencies

Required:

- `quickshell` (0.3+) and `niri`
- Fonts: Ubuntu, Font Awesome 6 Free, Symbols Nerd Font

Used by specific features, each optional:

| Package | Used for |
| --- | --- |
| `awww` or `swww` | Wallpaper-adaptive bar colours |
| `brightnessctl` | Brightness slider |
| `networkmanager` (`nmcli`) | Wi-Fi toggle |
| `bluez-utils` (`bluetoothctl`) | Bluetooth toggle |
| `cava` | Notch audio visualizer |
| `cliphist`, `wl-clipboard` | Clipboard mode in app search |
| `fd` | Faster file search |
| `python3`, `obs-studio` | Recording toggle (enable the OBS WebSocket server and set a password) |
| `jq` | Dock keybinding below (finds the focused output) |

Bluetooth is switched off when the shell starts.

## Installation

Clone into your Quickshell config directory. The config itself lives in `Bar/`:

```sh
git clone https://github.com/imhannsop/ioh-workspace.git ~/.config/quickshell
qs -c Bar
```

To start it with niri, add to `~/.config/niri/config.kdl`:

```kdl
spawn-at-startup "quickshell" "-c" "Bar"
```

## Keybindings

Everything goes through Quickshell IPC, so bind these in the `binds` block of the niri config. Replace `eDP-1` with your output name (`niri msg outputs`):

```kdl
Mod+D { spawn "qs" "ipc" "--config" "Bar" "call" "app-search" "toggle" "eDP-1"; }
Mod+E repeat=false { spawn-sh "qs ipc --config Bar call dock toggle \"$(niri msg -j focused-output | jq -r .name)\""; }

// Switch control center pages while the notch is open, workspaces otherwise
Mod+1 { spawn-sh "qs ipc --config Bar call notch pageOrWorkspace 1 || niri msg action focus-workspace 1"; }
Mod+2 { spawn-sh "qs ipc --config Bar call notch pageOrWorkspace 2 || niri msg action focus-workspace 2"; }
Mod+3 { spawn-sh "qs ipc --config Bar call notch pageOrWorkspace 3 || niri msg action focus-workspace 3"; }
```

All IPC targets:

| Target | Functions |
| --- | --- |
| `app-search` | `toggle <screen>` |
| `dock` | `toggle <screen>` |
| `notch` | `pageOrWorkspace <index>` |
| `remote` | `dock <screen> <open\|close\|toggle>`, `notch <screen> <open\|close\|toggle>`, `state <screen>` |
| `pairing` | `dismiss`, `cancel`, `isOpen` |

## Configuration

| What | Where |
| --- | --- |
| Menu bar glass colours, opacity, contrast and timing | `Bar/Theme.qml` (`menuBarLight`, `menuBarDark`, `menuBar*`) |
| Fonts and menu bar text sizes | `Bar/Theme.qml` |
| Default pinned dock apps (desktop entry ids) | `pinnedApps` in `Bar/BarSettings.qml` |
| Visualizer bars and sensitivity | `Bar/cava.conf` |
| Remote service unit and port | `Bar/RemoteStatus.sh`, `remoteUnit` in `Bar/TopBar.qml` |

Settings changed at runtime (transparent bar, screen border, Focus, and pins set from the dock) are saved to `~/.local/state/quickshell/bar-settings.json`, which overrides the defaults. App launch counts go to `app-launch-counts.json` in the same directory.

## Layout

```text
Bar/
  shell.qml                 entry point: per-screen bars and docks, IPC, remote socket
  TopBar.qml                menu bar, notch, control center pager, notifications
  ControlCenter*.qml        the three control center pages
  AppSearch.qml             launcher
  Dock.qml, DockIcons.qml   dock and its icon lookup
  WallpaperTone.qml         samples the wallpaper behind the bar
  Theme.qml, BarSettings.qml
  PairingDialog.qml         Linux Remote pairing code
  AudioSpectrum.qml         CAVA process (cava.conf)
  RemoteStatus.sh, ObsRecordingMonitor.py, ai-notify.py
```
