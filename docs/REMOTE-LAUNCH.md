# Remote Launch

Remote Launch lets the phone start applications on the PC without exposing a shell or an arbitrary command
surface. It is an **allowlist**, not a remote-execution API.

## Security model

The phone and relay can only send:

```json
{
  "type": "remote_launch",
  "code": "123456",
  "args": { "entry_id": "a1b2c3..." }
}
```

They cannot send a path, arguments, a working directory, a URL, or a new entry.

The relay:

1. requires the mobile bearer token,
2. requires a valid 6-digit TOTP code even if the device has 2FA toggled off,
3. checks `entry_id` exists in `launch_entries` for that device,
4. replaces the incoming args with exactly `{ "entry_id": ... }` plus the code,
5. queues the command and audits it.

The agent:

1. re-verifies the TOTP code locally,
2. looks `entry_id` up in `%APPDATA%\Sentinel\config.json`,
3. validates the path is a real file and ends in `.exe` or `.lnk`,
4. starts it with `Process.Start` / ShellExecute, using only locally stored arguments,
5. logs a `launch` activity event and a local log line.

There is no `cmd.exe /c`, no PowerShell interpolation, no shell execution of relay data, and no way for the
phone to create or edit an entry.

## Add apps on the PC

Sentinel -> Settings -> Security -> **Remote Launch** -> **Manage apps**:

- **New** creates an entry.
- **Browse** accepts `.exe` and `.lnk` only.
- **Name** is what the phone shows.
- **Arguments** are optional and never leave the PC.
- **Test locally** starts the entry without the remote path.
- **Remove** deletes it from the local list and the relay.

Up to 50 entries are supported. The icon is extracted locally, resized to 64x64 PNG and uploaded with the
name. The relay never receives the path or arguments.

## Phone

The phone has a **Apps** tab / **Remote Launch** page. Each entry shows the extracted icon and the configured
name. Tapping it asks for confirmation, then the 6-digit code, then sends only the entry ID.

If the PC is offline, the card is marked **PC offline** and cannot be tapped.

## Activity and logs

- Category: `launch`
- Success: `Remote launch: <name>` with `entry_id`, `name`, `source`
- Failure: `Remote launch failed` or `Remote launch rejected`
- Local agent log: entry ID, name, full path and PID (never sent to the relay)

Paths stay in `%APPDATA%\Sentinel\logs\agent-*.log`; the phone receives only the name and icon.

## Rollout order

1. Relay 2.1.0 (adds the `launch_entries` table and endpoints).
2. Agent 2.2.0 (syncs the allowlist, enforces TOTP, launches).
3. Phone 2.1.0 (shows the Apps tab).

A new phone against an old relay treats a missing endpoint as an empty list. A new agent against an old
relay logs a sync warning and keeps retrying every two minutes; it never falls back to remote commands.

## Tests

The relay smoke test covers:

- allowlist sync and phone listing,
- missing-code rejection,
- unknown-entry rejection,
- path stripping from command args,
- agent delivery with only `entry_id` and `code`.

The agent probe covers:

- bad code -> `bad_code`,
- unknown ID -> `unknown_entry`,
- allowlisted entry -> launched with PID,
- injected `path` -> ignored,
- `launch` activity events.

## Limitations

- A user who adds `cmd.exe`, PowerShell or a script host to the allowlist has intentionally added a shell.
  Add real applications or shortcuts, not command interpreters.
- Local malware that can edit `config.json` is outside this feature's threat model.
- The app starts in the logged-in user's session; it cannot elevate silently.
- The icon extraction depends on the file's associated icon. Some `.lnk` files show the shortcut icon.
