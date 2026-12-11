# Linux Remote

A self-hosted remote control for Linux that lets me control my laptop from my phone over a local network.

I originally built this for my personal Niri and Quickshell setup because I wanted a remote that works with my desktop environment without relying on external services.

## Features

- Brightness, volume, and media controls
- Full 75% virtual keyboard with multi-touch support
- Floating trackpad with mouse and scroll gestures
- Expandable keyboard shortcuts
- Live typing preview
- Portrait and landscape layouts
- Niri workspace switching
- Quickshell notch and dock controls
- Six-digit device pairing
- Real-time connection status and latency monitoring

## Tech Stack

- React and TypeScript
- Vite
- Tailwind CSS
- Node.js and Express
- WebSocket
- Linux uinput
- Niri and Quickshell

## Requirements

- Linux
- Node.js
- pnpm
- brightnessctl
- playerctl
- PipeWire / WirePlumber
- ydotool or a compatible uinput handler

Niri and Quickshell are required for their respective desktop integrations.

## Getting Started

Install the dependencies:

```bash
pnpm install
```

Start the frontend:

```bash
pnpm dev --host 0.0.0.0
```

Start the backend using the server script defined in `package.json`.

Find your laptop's local IP address:

```bash
ip -4 -br addr
```

Connect your phone to the same network and open:

```text
http://<local-ip>:47300
```

Request a pairing code and enter the code displayed on your laptop.

## How It Works

The frontend communicates with a local Node.js server through a persistent WebSocket connection. The server translates incoming events into native Linux commands and keyboard or mouse input.

Everything runs locally. No cloud services, external accounts, or databases are required.

## Quickshell Integration

The project is designed to integrate with my custom Quickshell configuration, including a Remote toggle for starting and stopping the server and a centered pairing dialog.

## Security

Linux Remote is intended for trusted local networks. Device pairing is required before accessing remote controls.

Do not expose the server directly to the public internet. Use HTTPS for regular use, especially when transmitting keyboard input.

## Project Status

This is an ongoing personal project built around my own desktop setup. Compatibility with other Linux desktop environments may vary.