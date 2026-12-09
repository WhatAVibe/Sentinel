#!/usr/bin/env bash
# Run this on the server after /home/vibe/.cloudflared/cert.pem has been
# authorized for the sentinel2fa.xyz zone.
set -euo pipefail

TUNNEL_ID="5dffc833-1a38-4e9c-a0e2-3aa3bfedbfd2"

for host in sentinel2fa.xyz www.sentinel2fa.xyz relay.sentinel2fa.xyz; do
    echo "Routing ${host}"
    cloudflared tunnel route dns "${TUNNEL_ID}" "${host}"
done
