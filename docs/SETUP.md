# Setup guide

## 0. Get the binaries

Every component is published on **[Releases](https://github.com/WhatAVibe/Sentinel/releases/latest)**:

| Component | Asset |
|---|---|
| Windows agent + installer | `Sentinel-Setup-3.2.1.exe` |
| Windows agent only | `Sentinel-Agent-2.2.1-win-x64.exe` |
| Phone (Android 8+) | `Sentinel-Phone-2.1.0.apk` |
| Wear OS 3+ | `Sentinel-Watch-2.0.1.apk` |
| Relay | `Sentinel-Relay-2.1.0.zip` |
| Checksums | `SHA256SUMS.txt` |

The relay is the only piece that has to be reachable from the internet; the PC and phone connect outbound
to it. Build from source only if you are changing something — the steps below cover both paths.

> Hosted docs and the public relay: **https://sentinel2fa.xyz/docs/** and **https://relay.sentinel2fa.xyz**.
> The old `sentinel.whatavibe.net` hostname remains an alias for existing pairings.

## 1. Relay server

### Windows (home server / always-on PC)

```powershell
cd server
python -m pip install -r requirements.txt
python server.py
```

To run it as a service, use [NSSM](https://nssm.cc/):

```powershell
nssm install SentinelRelay "C:\Python313\python.exe" "C:\Sentinel\server\server.py"
nssm set SentinelRelay AppDirectory "C:\Sentinel\server"
nssm start SentinelRelay
```

Or register a Task Scheduler job at logon with **Run whether user is logged on or not**.

### Linux

```bash
sudo apt install python3-venv -y
cd /opt/sentinel/server
python3 -m venv /opt/sentinel/venv
/opt/sentinel/venv/bin/pip install -r requirements.txt
```

`/etc/systemd/system/sentinel.service`:

```ini
[Unit]
Description=Sentinel relay
After=network-online.target

[Service]
WorkingDirectory=/opt/sentinel/server
ExecStart=/opt/sentinel/venv/bin/python /opt/sentinel/server/server.py
Restart=always
RestartSec=5
User=sentinel
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
```

```bash
sudo useradd -r -s /bin/false sentinel
sudo chown -R sentinel /opt/sentinel/server
sudo systemctl enable --now sentinel
```

### Docker

From the repository root:

```bash
docker compose up -d --build
```

`docker-compose.yml` publishes `8765`, keeps everything in the `sentinel-data` volume (`/data/config.json`,
`/data/storage`) and defines a healthcheck. To change config, edit
`/var/lib/docker/volumes/sentinel_sentinel-data/_data/config.json` (or mount a host directory instead) and
`docker compose restart`.

### Backups

`storage/` holds the SQLite database, all pairing state and the screenshots. Back up while it runs with the
included tool (SQLite online backup, WAL-safe):

```bash
python server/tools/backup.py --config server/config.json --out /var/backups/sentinel --keep-days 14
```

Add it to cron or a systemd timer and copy the archive off the host. Restoring: stop the relay, replace
`storage/sentinel.db` and `storage/shots/` from the archive, start it. With Docker, restore into the
`sentinel-data` volume. Losing `sentinel.db` means every PC has to be paired again.

### Reachability

The PC and phone must reach the relay. Options, easiest first:

**Tailscale** (recommended)

```powershell
tailscale up
```

Use the machine's `100.x.y.z` address: `http://100.64.1.20:8765`. Traffic is WireGuard-encrypted, no ports
are exposed. Set `"public_url": "http://100.64.1.20:8765"`.

**Reverse proxy with real TLS** (Caddy)

```caddy
sentinel.example.com {
    reverse_proxy 127.0.0.1:8765
}
```

`"public_url": "https://sentinel.example.com"`. Caddy handles WebSockets automatically. For nginx add:

```nginx
proxy_http_version 1.1;
proxy_set_header Upgrade $http_upgrade;
proxy_set_header Connection "upgrade";
proxy_read_timeout 300s;
```

**ngrok / Cloudflare Tunnel**

```powershell
ngrok http 8765
```

Copy the HTTPS URL into `public_url`.

**Plain LAN** — allow TCP 8765 through Windows Firewall; use `http://<lan-ip>:8765`.
Do **not** forward that port on your router without TLS.

## 2. Agent

Build (VS 2026 Release x64 or CLI):

```powershell
cd agent
.\build.bat Release
```

Start `agent\Sentinel\bin\Release\net10.0-windows\Sentinel.exe`.

- Enter the relay URL, press **Connect**, and pair with the phone.
- **Autostart:** Settings → *Start with Windows* (writes `HKCU\...\Run` with `--tray`).
- Closing the window minimizes to tray; exit from the tray menu.
- The agent does not need admin rights for lock/screenshot/monitoring. `shutdown` works as the current user.

Agent data: `%LOCALAPPDATA%\Sentinel`.

To move the PC to a new server later: Settings → edit the address → Save & reconnect. If the tokens were
wiped server-side, use *Unpair this PC* and pair again.

## 3. Phone app

```powershell
cd mobile
.\flutter.ps1 pub get
.\flutter.ps1 build apk --release
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

Debug on a device/emulator:

```powershell
.\flutter.ps1 run
```

Release signing: follow Flutter's standard `android/key.properties` setup; until then release APKs are
signed with the debug key (fine for personal use, not for stores).

Windows test build:

```powershell
.\flutter.ps1 run -d windows
```

Note: `flutter.ps1` exists because the Flutter tool rejects paths containing `!`. It creates a junction
at `C:\Users\<you>\pcm-link` and runs Flutter there. Only needed if the checkout path contains `!`; a
normal path such as `Documents\GitHub\Sentinel` can use `flutter` directly.

## 4. Pairing

3.0.0 encrypts events, messages and screenshots with a key that is delivered only by QR, so **scan the QR**.

1. PC: pairing window → server URL → **Connect**. A v2 QR appears (it contains the data key) plus the
   6-character code.
2. Phone: **Scan QR**. The phone stores the key and approves the request.
3. The PC asks for the 6-digit code shown on the phone; entering it confirms the device. The key never goes
   through the relay.
4. Extra phone: PC *Settings → Pair another phone* and scan the new QR.
5. Watch: phone *Settings → Pair a Wear OS watch*. The phone asks the relay for a companion token and sends
   the URL, token, TOTP secret and data key over the Wear OS Data Layer. No typing on the watch; it opens on
   the dashboard once the message lands.

Typing a URL + 6-character code cannot carry the key, so the phone refuses that path for encrypted PCs. ADB
direct mode is loopback-only and stays plaintext.

## 5. ADB direct link (optional)

On the phone:

1. Settings → About phone → tap Build number 7× → Developer options.
2. Enable **USB debugging**; connect USB; accept the RSA prompt.
   *Or* enable **Wireless debugging** and note the `ip:port` + pairing code.

On the PC:

- Settings → **Direct link** → Enable → **Refresh**. The phone should be listed.
- Wireless only: paste the wireless `ip:port` and code into the Pair field → **Wireless pair**, then
  **Connect** with the `ip:port` that wireless debugging shows after pairing.
- The agent automatically runs `adb reverse tcp:8790 tcp:8790` for every usable device.

On the phone: Pair → **Direct** → enter the code shown in PC Settings → **Pair direct**.

Reference CLI equivalent:

```powershell
adb pair 192.168.1.50:37123 123456
adb connect 192.168.1.50:5555
adb reverse tcp:8790 tcp:8790
```

Security settings from the PC control the direct mode; server-side toggles are read-only there.

### Power and boot alerts

The relay raises `power` events when the PC disappears and when it returns:

```json
"offline_alert_seconds": 300,
"power_check_seconds": 20,
"boot_notify": true
```

`offline_alert_seconds` is the silence window before "went offline" (default five minutes). A hard power-off,
power-button shutdown, sleep or network drop is caught this way. On return you get "back online" with the
downtime, and a quicker reboot is reported as "restarted" when system uptime resets. These events notify the
phone like any other warning and are pushed through ntfy when configured.

## 6. Flipper Zero bridge (optional)

A Flipper Zero can act as a pocket remote. It has no network stack of its own, so it talks to your phone
over Bluetooth and the phone relays its commands to the relay — the token and TOTP secret stay on the
phone.

```powershell
cd flipper
ufbt            # build dist/sentinel_flipper.fap
ufbt launch     # install and start over USB
```

Or copy `Sentinel-Flipper-1.1.0.fap` from the release to `/ext/apps/GPIO/`.

1. **Flipper:** Applications → GPIO → **Sentinel Bridge**; leave it on **Link: Bluetooth**.
2. **Phone:** Settings → **Flipper** → **Set up** → **Scan for Flipper**, pick the Flipper (watch icon) and
   accept the pairing prompt. If the Flipper shows a PIN, type it on the phone.
3. The app performs a `PING`/`PONG` handshake and the status screen fills in with the PC name, the live
   2FA code and the countdown.

Close qFlipper while the bridge is in use: it owns the same BLE serial profile. If the phone says
*"No answer from the Flipper"*, the Flipper app is not open — open it and tap Reconnect.

Protocol, the optional ESP32 WiFi board for standalone use, and troubleshooting are documented in
[flipper/README.md](../flipper/README.md).

## 7. Push notifications (optional)
The phone raises local notifications while the app is running. For alerts when it is closed, point the relay
at an ntfy topic (ntfy.sh or self-hosted):

```json
"ntfy_url": "https://ntfy.sh",
"ntfy_topic": "sentinel-your-secret-topic"
```

Install the ntfy app on the phone and subscribe to the same topic. Away mode, security events, messages and
PC replies are pushed. Leave both empty to disable.

## 8. Verification

```powershell
# API contract
python server\tests\smoke.py http://127.0.0.1:8765

# Agent internals (TOTP RFC vectors, multi-monitor capture, local API, adb)
Sentinel.exe --selftest "%TEMP%\sentinel.json"
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| Phone says "Cannot reach the server" | Same subnet? Firewall? Use `http://` for LAN, `https://` only with a real cert. |
| Agent shows **Re-pair** | Server token rejected (DB reset or device removed). Unpair and pair again. |
| Pair code fails | Codes expire in 10 minutes and are single-use. Generate a new one. |
| 2FA codes rejected | Clock drift. Phone/PC must be within ±30 s. Sync time. |
| Screenshots are black | Display off, secure desktop (UAC/lock) or protected content. Wake the display first. |
| Disarm says phone not present | Presence is required; connect ADB or disable the requirement on the PC. |
| `adb` not found | Settings → Direct link → Browse to `adb.exe` (usually `%LOCALAPPDATA%\Android\Sdk\platform-tools`). |
| Port 8790 in use | Change Local port in Settings; the reverse tunnel updates on the next ADB refresh. |
| Flutter rejects the path | Use `mobile\flutter.ps1`. |
| Biometrics missing on Windows | Expected: `local_auth` is Android/iOS. The app falls back to the PIN. |
| Agent won't start twice | It enforces a single instance; the second launch focuses the first. |
| Can't exit the agent | Exit needs your 2FA code. Use the tray menu and enter the phone code, or send "Quit PC agent" from Settings on the phone. |
| Agent restarts after being closed | That is the watchdog. Exit with authorization (code) to stop both. |
| Client gets `http_500` in bursts, server log shows `Too many open files` | The relay process hit its fd limit. Add `LimitNOFILE=65536` to the systemd unit, `daemon-reload`, restart. Server 1.2.2 also caps its SQLite connections (fixes the leak itself). |
| Updating the agent | Stop the watchdog process, then the agent, rebuild, and launch. An unauthorized kill alone will be relaunched from the old binary. |
