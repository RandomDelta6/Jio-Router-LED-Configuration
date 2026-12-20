# Jio AX6000 ARGB Status LED Control

A lightweight, automated system service for JIDU AX6000 (6J01/6J11 family) Jio AirFiber AX6000 routers. It monitors Ethernet WAN, USB tethering, and USB mass storage, supports multi-router status mirroring over UDP, and enforces a scheduled night-mode blackout.

## Features

- **Main & Wireless AP Roles:**
  - **Main unit:** Monitors link/internet states and broadcasts state over UDP
  - **Wireless AP mirror mode:** Listens for UDP broadcasts from the main unit and mirrors LED status
- **Numbered Interactive Setup:** Uses 0-indexed menus (Enter selects the default), fixed 7-color numbering (`0=red`, `1=green`, `2=blue`, `3=cyan`, `4=yellow`, `5=purple`, `6=white`), per-state `solid` or `blink` (1s on / 1s off) selection, and guards against reusing a color already assigned to a blink state.
- **Default Status Mapping (Configurable in UCI):**
  - 🔵 **Blue (`solid`):** USB tethering online.
  - 🟢 **Green (`solid`):** Primary WAN online.
  - 🩵 **Cyan (`solid`):** Both WAN and USB tethering online.
  - 🟣 **Purple (`blink`, 1s on / 1s off):** USB mass storage connected.
  - 🔴 **Red (`blink`, 1s on / 1s off):** WAN/USB link up, no internet.
  - 🔴 **Red (`solid`):** Neither WAN nor USB tethering connected.
- **Synchronized Night Mode:** Turns off status LEDs during configured night mode window

## Installation

Openwrt 25.12+ expected. Run the following command in your OpenWrt SSH terminal to download, configure, and start the service automatically:

```sh
wget -qO- '[https://raw.githubusercontent.com/RandomDelta6/Jio-Router-LED-Configuration/refs/heads/main/installerscript.sh](https://raw.githubusercontent.com/RandomDelta6/Jio-Router-LED-Configuration/refs/heads/main/installerscript.sh)' | sh
```
