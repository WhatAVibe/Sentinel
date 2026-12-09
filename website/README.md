# Sentinel website

Source for **https://sentinel2fa.xyz** and the public relay at
**https://relay.sentinel2fa.xyz**.

The site is a static, dependency-free set of HTML, CSS and JS files. It uses
the same dark surface, blue primary and green live state as the Windows agent
and phone app, and the real app screenshots in `assets/screens/`.

---

## Layout

```text
website/
  index.html              main product page
  404.html
  site.webmanifest
  assets/
    css/site.css          shared site + main page
    css/docs.css          documentation layout and components
    js/site.js            nav, copy buttons, relay health, docs search
    img/
      logo-tight.png      cropped Sentinel mark (transparent)
      favicon.ico         app icon
      favicon-32.png
      favicon-192.png
      favicon-512.png
      apple-touch-icon.png
      og.png              1200x630 social card
    screens/              real screenshots from docs/images/
  docs/
    index.html
    getting-started.html
    relay.html
    api.html
    security.html
    phone.html
    watch.html
    flipper.html
    usb-key.html
    remote-launch.html
    faq.html
```

`logo-tight.png` is a crop of the repository `Logo.png`; the original has a
large transparent margin, which made the mark look tiny in the header tile.

---

## Domains

| Host | Purpose |
|---|---|
| `sentinel2fa.xyz` | landing page and documentation |
| `relay.sentinel2fa.xyz` | public relay (API + WebSocket) |
| `sentinel.whatavibe.net` | legacy relay alias (kept for existing pairings) |

> **Live:** `sentinel2fa.xyz` and `relay.sentinel2fa.xyz` resolve through
> Cloudflare to the tunnel. Verified 200 for the landing page, all docs pages,
> the OG image and relay health; `www` 301s to the apex, and unknown paths
> return the branded 404. The accidental `*.flopware.club` records were
> removed. The server's `cloudflared` cert remains scoped to `flopware.club`;
> future DNS changes for `sentinel2fa.xyz` need the dashboard or a
> zone-scoped cert.

The landing page fetches `/relay-health` as a same-origin proxy. Nginx proxies
that one path to `127.0.0.1:8765/api/v1/health`; the rest of the public relay
is only on `relay.sentinel2fa.xyz`.

---

## Local preview

The site uses root-relative paths. Serve the `website/` folder as the web root:

```powershell
python -m http.server 8772 --bind 127.0.0.1 --directory D:\Projects\Sentinel\website
```

Open `http://127.0.0.1:8772/` and `http://127.0.0.1:8772/docs/`.

The `/relay-health` fetch returns 404 locally because there is no relay proxy;
the page will show "Relay unreachable" in the footer. That is expected.

---

## Deploy

`deploy.ps1` uploads the web files individually with `vault-runner`, verifies
the SHA-256 hash, stages the new tree, backs up the old one, and swaps it in.

```powershell
.\deploy.ps1 -DryRun
.\deploy.ps1
```

The script only updates `/home/vibe/Websites/sentinel`. Nginx, cloudflared and
the relay config are one-time infrastructure changes documented below and in
the repository `BUILD.md`.

Live checks:

```powershell
curl.exe -s -o NUL -w "%{http_code}`n" https://sentinel2fa.xyz/
curl.exe -s -o NUL -w "%{http_code}`n" https://sentinel2fa.xyz/docs/
curl.exe -s -o NUL -w "%{http_code}`n" https://sentinel2fa.xyz/assets/img/og.png
curl.exe -s -o NUL -w "%{http_code}`n" https://relay.sentinel2fa.xyz/api/v1/health
```

---

## Infrastructure reference

### Nginx

`/etc/nginx/sites-available/sentinel` serves the static site at
`sentinel2fa.xyz`, redirects `www.sentinel2fa.xyz` to the apex, proxies
`/relay-health`, and reverses `relay.sentinel2fa.xyz` to the Flask relay on
`127.0.0.1:8765` with WebSocket upgrade headers.

### Cloudflared

`/etc/cloudflared/config.yml` routes `sentinel2fa.xyz`, `www.sentinel2fa.xyz`
and `relay.sentinel2fa.xyz` to nginx on `127.0.0.1:80`. The existing
`sentinel.whatavibe.net` and `sentinel.flopware.club` routes still point
directly at the relay on `8765`.

### DNS

`sentinel2fa.xyz`, `www.sentinel2fa.xyz` and `relay.sentinel2fa.xyz` are
proxied CNAMEs to the tunnel and are live. The server's default `cloudflared`
cert is scoped to `flopware.club`; if a zone-scoped cert is ever placed at
`/home/vibe/.cloudflared/cert.pem`, recreate the records with:

```bash
bash website/infra/create-sentinel2fa-dns.sh
```

### Relay config

`/opt/sentinel/server/config.json` uses:

```json
{
  "server_name": "Sentinel Relay",
  "public_url": "https://relay.sentinel2fa.xyz"
}
```

Restart the service after changing it:

```powershell
vault-runner run "systemctl restart sentinel"
vault-runner run "curl http://127.0.0.1:8765/api/v1/health"
```

---

## Visual checks

- 1366x900 and 390x844 full-page screenshots of every page under `docs/` and
  the main page.
- No horizontal overflow, broken images, or bad same-page anchors.
- Docs sidebar collapses behind the "Docs menu" button on mobile.
- The relay health pill shows "Relay online / v2.1.0" when the proxy is live.
- Favicon, apple touch icon, manifest and 1200x630 OG card are present.

The OG card is generated from `og-source.html` with headless Chrome. Keep that
source if the card needs to be regenerated; it is not deployed.
