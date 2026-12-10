# Deploy on any Docker host

For a VPS, or a home server reachable through a tunnel (Cloudflare Tunnel, Tailscale Funnel). Caddy
gets the HTTPS certificate. You need a DNS name pointing at the host and ports 80 and 443 open (not
needed behind a tunnel: point the tunnel at port 8080 instead and leave Caddy out).

`compose.yaml` next to a clone of this repository:

```yaml
services:
  homerun:
    build: ./homerun-service
    restart: unless-stopped
    environment:
      HOMERUN_PUBLIC_URL: https://homerun.example.com
    volumes:
      - homerun-data:/data
    expose:
      - "8080"

  caddy:
    image: caddy:2
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    command: caddy reverse-proxy --from homerun.example.com --to homerun:8080
    volumes:
      - caddy-data:/data

volumes:
  homerun-data:
  caddy-data:
```

```sh
git clone https://github.com/NVMNovem/homerun-service
docker compose up -d --build
docker compose logs homerun | grep "/setup"
```

Open the URL it prints and follow the README's steps from there.

Back up the `homerun-data` volume: it holds the App registration (if you used the setup page), the
sessions and the audit log. Losing it means creating a new App and signing the Macs in again.

To keep the App key out of the volume, create the App yourself and pass `GITHUB_APP_ID`,
`GITHUB_PRIVATE_KEY_PATH` (a Docker secret), `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET` and
`GITHUB_WEBHOOK_SECRET` instead (see [Security](Security.md)).

Updating: `git -C homerun-service pull && docker compose up -d --build`. Read [Upgrading](Upgrading.md) first.
