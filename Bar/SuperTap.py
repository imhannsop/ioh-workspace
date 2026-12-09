#!/usr/bin/env python3
"""Report a standalone tap of the Super key (niri has no modifier-only binds).

Reads keyboards and pointers through evdev without grabbing them, so niri and
every app still get all input. Prints the focused niri output's name on stdout
when Super is released after being pressed on its own:

  - any other key, mouse button or scroll while Super is down cancels the tap
    (Mod+Q, Mod+drag, Mod+wheel ... never toggle the dock)
  - holding Super longer than HOLD_LIMIT also cancels it

Needs read access to /dev/input/event* (the `input` group).
"""
import json
import selectors
import subprocess
import sys
import time

import evdev
from evdev import ecodes

HOLD_LIMIT = 0.5            # seconds
RESCAN_INTERVAL = 3.0       # pick up hot-plugged keyboards and mice
SUPER = {ecodes.KEY_LEFTMETA, ecodes.KEY_RIGHTMETA}


def is_relevant(dev):
    caps = dev.capabilities()
    keys = set(caps.get(ecodes.EV_KEY, []))
    return bool(keys & SUPER) or ecodes.BTN_LEFT in keys or ecodes.EV_REL in caps


def focused_output():
    try:
        out = subprocess.run(["niri", "msg", "-j", "focused-output"],
                             capture_output=True, text=True, timeout=1).stdout
        return (json.loads(out) or {}).get("name", "")
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return ""


def main():
    sel = selectors.DefaultSelector()
    open_paths = {}
    super_down = set()      # which Super keys are held
    pressed_at = 0.0
    clean = False           # still a standalone tap?
    last_scan = 0.0

    def rescan():
        for path in evdev.list_devices():
            if path in open_paths:
                continue
            try:
                dev = evdev.InputDevice(path)
            except OSError:
                continue
            if is_relevant(dev):
                open_paths[path] = dev
                sel.register(dev, selectors.EVENT_READ)
            else:
                dev.close()

    while True:
        now = time.monotonic()
        if now - last_scan > RESCAN_INTERVAL:
            rescan()
            last_scan = now

        for key, _ in sel.select(timeout=RESCAN_INTERVAL):
            dev = key.fileobj
            try:
                events = list(dev.read())
            except OSError:         # unplugged
                sel.unregister(dev)
                open_paths.pop(dev.path, None)
                continue

            for ev in events:
                if ev.type == ecodes.EV_KEY:
                    if ev.code in SUPER:
                        if ev.value == 1:               # press
                            if not super_down:
                                pressed_at = time.monotonic()
                                clean = True
                            else:
                                clean = False           # both Supers: not a tap
                            super_down.add(ev.code)
                        elif ev.value == 0:             # release
                            super_down.discard(ev.code)
                            if not super_down and clean \
                                    and time.monotonic() - pressed_at <= HOLD_LIMIT:
                                print(focused_output(), flush=True)
                            if not super_down:
                                clean = False
                    elif super_down and ev.value == 1:
                        clean = False                   # Super + another key/button
                elif ev.type == ecodes.EV_REL and super_down and ev.code in (
                        ecodes.REL_WHEEL, ecodes.REL_HWHEEL,
                        getattr(ecodes, "REL_WHEEL_HI_RES", -1),
                        getattr(ecodes, "REL_HWHEEL_HI_RES", -1)):
                    clean = False                       # Super + scroll


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(0)
