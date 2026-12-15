# HLS Host

A static HTTP Live Streaming (HLS) host with an HLS test player. It publishes
`.m3u8` playlists and media segments from `stream/` through GitHub Pages,
nginx, or Docker.

## Repository layout

| Path | Purpose |
|---|---|
| `index.html` | Browser player |
| `stream/` | Playlists and media segments |
| `stream/manifest.js` | Generated landing-page stream catalog |
| `scripts/serve.py` | Local server with HLS MIME types |
| `scripts/ci-check.sh` | Playlist, catalog, and nginx validation |
| `scripts/gen-catalog.sh` | Regenerate `stream/manifest.js` |
| `.github/workflows/deploy.yml` | CI and production deployment |
| `deploy/nginx/` | nginx HLS and TLS configuration |
| `deploy/docker/` | Docker and Docker Compose deployment |

## Add a stream

Keep every rendition in a separate folder. Relative segment and variant paths
make the playlist portable.

```text
stream/
├── hypno/
│   ├── playlist.m3u8
│   └── segment-000000.ts
├── concert/
│   ├── master.m3u8
│   ├── 720p.m3u8
│   └── 720p-00001.ts
└── manifest.js
```

Rules:

- Each `.m3u8` must begin with `#EXTM3U`.
- Segment URIs and variant playlists must resolve relative to the playlist.
- Do not store private or unlicensed media in a public repository.
- Keep media immutable after publishing. Append to or replace playlists with
  care.
- For new or changed media, run `git lfs install` and track large files when
  appropriate:

  ```bash
  git lfs track "*.ts" "*.m4s" "*.mp4"
  ```

After adding a stream, regenerate the catalog:

```bash
bash scripts/gen-catalog.sh
bash scripts/ci-check.sh
```

The catalog is generated; do not edit `stream/manifest.js` manually.

## Local development

```bash
python3 scripts/serve.py
# http://localhost:8080/
```

The local server sends the MIME types required for HLS playback. Test a direct
playlist or use the catalog UI:

```text
http://localhost:8080/index.html?src=stream/hypno/playlist.m3u8
```

## Production workflow

The production path is automated through GitHub Actions:

1. A pull request or push triggers validation.
2. Validation checks required site files, `.m3u8` headers and references,
   generated catalog drift, HTML sanity, and nginx syntax.
3. Only a push or dispatch on `main` creates the Pages artifact.
4. GitHub Pages deploys that artifact to the `github-pages` environment.

One-time repository setup:

1. Open **Settings → Pages**.
2. Set **Build and deployment** to **GitHub Actions**.
3. Protect `main` with required status checks from the CI job.
4. Optionally set a required reviewer on the `github-pages` environment.

Release sequence:

```bash
bash scripts/gen-catalog.sh
bash scripts/ci-check.sh
git add stream index.html scripts README.md
git commit -m "Add HLS stream"
git push origin main
```

GitHub Actions then publishes:

```text
https://ottako-kun.github.io/host/
https://ottako-kun.github.io/host/index.html?src=stream/hypno/playlist.m3u8
https://ottako-kun.github.io/host/stream/hypno/playlist.m3u8
```

For a custom domain, configure it in **Settings → Pages**. The repository
workflow does not replace DNS, TLS certificates, or CDN configuration.

### Hosting an independent production server

GitHub Pages is the default release target. Use nginx or Docker when you need
custom HLS headers, byte-range behavior, your own domain/TLS, or a CDN.

#### nginx

```bash
sudo ./deploy/scripts/deploy.sh install hls.example.com
./deploy/scripts/deploy.sh check https://hls.example.com
sudo ./deploy/scripts/deploy.sh update
```

The nginx target provides HTTP→HTTPS redirect, HSTS, MIME types, CORS,
no-cache playlists, immutable segment caching, and denial of repository
dotfiles.

#### Docker

```bash
docker build -f deploy/docker/Dockerfile -t hls-host .
docker run --rm -d -p 8080:80 --name hls hls-host
curl -sI http://localhost:8080/stream/hypno/playlist.m3u8

# For TLS:
# edit deploy/docker-compose.yml and deploy/nginx/hls-server.conf,
# then set DNS and run:
docker compose -f deploy/docker-compose.yml --profile certbot \
  run --rm certbot-run
docker compose -f deploy/docker-compose.yml up -d
```

## Static-host requirements

Every production host must map these extensions correctly:

| Extension | Content-Type |
|---|---|
| `.m3u8` | `application/vnd.apple.mpegurl` |
| `.ts` | `video/mp2t` |
| `.m4s` | `video/iso.segment` |
| `.m4a` / `.fmp4` | `audio/mp4` or `video/mp4` |
| `.vtt` / `.srt` | `text/vtt` / `application/x-subrip` |

HLS delivery also needs successful HTTP range requests. Verify both a playlist
and a segment:

```bash
curl -I https://hls.example.com/stream/hypno/playlist.m3u8
curl -I -H 'Range: bytes=0-99' \
  https://hls.example.com/stream/hypno/segment-000000.ts
ffplay https://hls.example.com/stream/hypno/playlist.m3u8
```
