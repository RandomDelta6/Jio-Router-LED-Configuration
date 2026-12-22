# Jio AX6000 ARGB Status LED Control

A lightweight, automated system service for JIDU AX6000 (6J01/6J11 family) Jio AirFiber AX6000 routers. It monitors Ethernet WAN, USB tethering, and USB mass storage, supports multi-router status mirroring over UDP, and enforces a scheduled night-mode blackout.

## Features

- **Main & Wireless AP Roles:**
  - **Main unit:** Monitors link/internet states and broadcasts state over UDP
  - **Wireless AP mirror mode:** Listens for UDP broadcasts from the main unit and mirrors LED status

- **Default Status Mapping (Configurable in UCI):**
  - 🔵 **Blue (`solid`):** USB tethering online.
  - 🟢 **Green (`solid`):** Primary WAN online.
  - 🩵 **Cyan (`solid`):** Both WAN and USB tethering online.
  - 🟣 **Purple (`blink`, 1s on / 1s off):** USB mass storage connected.
  - 🔴 **Red (`blink`, 1s on / 1s off):** WAN/USB link up, no internet.
  - 🔴 **Red (`solid`):** Neither WAN nor USB tethering connected.
- **Night Mode:** Turns off status LEDs during configured night mode window

## Installation

Openwrt 25.12+ expected. Run the following command in your OpenWrt SSH terminal to download, configure, and start the service automatically:

```sh
wget -qO- '[https://raw.githubusercontent.com/RandomDelta6/Jio-Router-LED-Configuration/refs/heads/main/installerscript.sh](https://raw.githubusercontent.com/RandomDelta6/Jio-Router-LED-Configuration/refs/heads/main/installerscript.sh)' | sh
```

Alternatively, you can run the following:
```sh
wget -O /tmp/installerscript.sh 'https://raw.githubusercontent.com/RandomDelta6/Jio-Router-LED-Configuration/refs/heads/main/installerscript.sh'

sh -n /tmp/installerscript.sh && sh /tmp/installerscript.sh

```


