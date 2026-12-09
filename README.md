# Bar

my bar for [niri](https://github.com/YaLTeR/niri), made with [quickshell](https://quickshell.org). still messing with it

![Desktop](images/screen.jpg)

## Screenshots

| Control center | System | Notifications |
| --- | --- | --- |
| ![Page 1](images/p1_expanded_bar.jpg) | ![Page 2](images/p2_expanded_bar.jpg) | ![Page 3](images/p3_notif.jpg) |

| App search | Transparent bar |
| --- | --- |
| ![App search](images/search_bar.jpg) | ![Transparent bar](images/p2_expanded_bar_wtransparentbar.jpg) |

## What it does

- workspaces, clock, media, volume, battery, brightness
- click the bar and it opens a control center (3 pages, super+1 / super+2 to switch)
- app search, also does clipboard history and lock/suspend/shutdown
- record with obs straight from the bar
- colors follow the wallpaper
- transparent bar, screen border and dnd toggles

## Needs

- quickshell, niri
- python3 (for the obs stuff, websocket has to be on)
- brightnessctl, cliphist, wl-clipboard
- cava (notch audio visualizer)
- Fonts: Ubuntu, Font Awesome 6 Free, Symbols Nerd Font

## Run it

```sh
qs -p ~/.config/quickshell/Bar
```

bind these in niri:

```sh
qs ipc call app-search toggle <screen>
qs ipc call notch pageOrWorkspace <index>
```

settings get saved in `~/.local/state/quickshell/bar-settings.json`.
