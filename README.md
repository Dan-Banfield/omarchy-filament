<p align="center">
  <img src="assets/filament.svg" width="100%" alt="Filament — local light controls for Omarchy. Illustrated panel with a warm white studio light at 68%." />
</p>

<p align="center">
  <a href="#install"><b>Install</b></a> ·
  <a href="#connect-your-lights">Connect your lights</a> ·
  <a href="#terminal">Terminal</a> ·
  <a href="#troubleshooting">Troubleshooting</a>
</p>

**Filament** puts your Xiaomi and Yeelight Wi-Fi bulbs in the [Omarchy](https://omarchy.org/) bar. Click the bulb to dim the room, warm up the white light or pick a colour. Right-click for a quick power toggle.

The lit icon shows brightness in 10% steps. Open **…** to add lights or refresh.

The panel follows your desktop theme. It reads the selected light when you open it, sends commands over your LAN and goes quiet when you close it.

## Install

For Omarchy with the Quickshell bar and `omarchy plugin` support. Developed on Omarchy 4.6.1.

```bash
sudo pacman -S --needed python-cryptography
omarchy plugin add https://github.com/Dan-Banfield/omarchy-filament.git --enable
```

Choose a bar section when prompted. The controller ships inside the plugin. The terminal shortcut below is optional.

## Connect your lights

1. Pair your bulbs in Xiaomi Home and connect your computer to the same local network.
2. Click the bulb in the bar, choose **Xiaomi sign-in** and select the region used in Xiaomi Home.
3. Scan the QR code with Xiaomi Home and approve on your phone. Keep the panel open until your lights appear.
4. Tick the bulbs you want, then click **Import selected**. Filament checks each bulb locally before saving it.

Already have the device token? Run `~/.config/omarchy/plugins/dbanfi.filament/bin/filament add` and enter the bulb’s IPv4 address and 32-character hex token. Open **…** and choose **Refresh** (or click **Refresh** directly during setup).

| Gesture | Action |
| --- | --- |
| Click the bar icon | Open the panel and read the current state |
| Right-click the icon | Toggle the selected light |
| Click the light name | Choose a bulb when you have several |
| Drag or scroll a slider | Adjust brightness or white temperature |
| Click a swatch | Apply an RGB preset |

Controls depend on what the bulb reports. Filament supports direct Wi-Fi bulbs that speak Xiaomi miIO, including legacy Yeelight commands and MIoT light properties. Bluetooth mesh and Zigbee lights require a gateway and are outside the scope of this plugin.

## Terminal

For a keyboard menu and a command you can use in scripts, install the optional terminal dependencies and link the bundled executable into `~/.local/bin`.

```bash
sudo pacman -S --needed gum qrencode
~/.config/omarchy/plugins/dbanfi.filament/install.sh
filament
```

```bash
filament list
filament --light "Studio" toggle
filament status
filament on
filament bright 68
filament ct 3200
filament rgb ff912c
filament off
```

Commands use the selected bulb unless you pass `--light`. Brightness uses percentages, white temperature uses kelvin, and RGB takes six hex digits. Use `filament login` for QR import, `filament add` for manual entry, or **Remove light** in the terminal menu to forget a bulb.

## How it works

Xiaomi sign-in fetches the device list once per import. Session credentials stay in memory. During setup, Filament can query [miot-spec.org](https://miot-spec.org/) for a model’s property IDs. Everyday controls use encrypted miIO packets over UDP port 54321. There is no background polling.

**Keep your config private.** Filament stores names, IPs, local tokens and device metadata in `~/.config/filament/lights.json` with owner-only permissions. Tokens are stored in plaintext. Existing Lumen installations reuse `~/.config/lumen/lights.json` if the new file is absent.

## Troubleshooting

<details>
<summary>The icon is missing</summary>

Run `omarchy bar put dbanfi.filament --section right`. If your installation uses Waybar, you’ll need an Omarchy version with the Quickshell plugin system.

</details>

<details>
<summary>The QR code expired or my lights are missing</summary>

Open sign-in again to get a fresh code. Check the region in Xiaomi Home. Only Wi-Fi lights with a local address and token appear in the list.

</details>

<details>
<summary>The bulb stopped responding</summary>

Check mains power, the current IP address and Wi-Fi client isolation. A router may reassign the address, and re-pairing can change the token. Import the bulb again or use manual setup under the same name. A DHCP reservation keeps the address stable.

</details>

## Update or remove

```bash
omarchy plugin update dbanfi.filament
```

To uninstall, run `omarchy plugin remove dbanfi.filament`. The saved light configuration stays in your home directory. If you installed the optional CLI link, remove it with `unlink ~/.local/bin/filament`.

---

Local control adapted from [Lumen for iOS](https://github.com/Dan-Banfield/Xiaomi-Light-Controller). The bar interaction was inspired by [Tesla for Omarchy](https://github.com/jankeesvw/omarchy-tesla).
