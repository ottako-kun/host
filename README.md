# host — HLS (.m3u8) media hosting

Static repository for hosting HTTP Live Streaming (HLS) content: `.m3u8`
playlists plus their `.ts` / `.m4s` segments.

## Layout

```
stream/        put your .m3u8 playlists and segment files here
index.html     browser test player (native HLS + hls.js fallback)
scripts/
  serve.py         local dev server with correct HLS MIME types
  nginx-hls.conf   minimal nginx config (single server block)
deploy/
  nginx/hls-common.conf    shared HLS policy: MIME, cache, CORS, ranges
  nginx/hls-server.conf    full production block: HTTPS + HSTS + CSP
  docker/Dockerfile        nginx-based production image of this repo
  docker/nginx.conf        plain-HTTP block for containerized deploys
                           (TLS at your proxy/LB)
  docker-compose.yml       compose stack: HLS server + certbot renewals
  scripts/deploy.sh        install / update / check helper
mime.types     MIME mapping reference for other web servers
.gitattributes ensures Git treats media as binary (no EOL corruption)
```

## Usage

### 1. Add your files

Drop a master playlist and renditions into `stream/`, e.g.:

```
stream/master.m3u8
stream/720p/index.m3u8
stream/720p/seg-1.ts ...
```

Commit and push. Large segments: consider [Git LFS](https://git-lfs.com):

```bash
git lfs install
git lfs track "*.ts" "*.m4s" "*.mp4"
```

### 2. Preview locally

```bash
python3 scripts/serve.py            # http://localhost:8080/index.html
```

The dev server serves `.m3u8` as `application/vnd.apple.mpegurl` and `.ts`
as `video/mp2t` — required, or players will refuse the stream.

### 3. Production

#### Option A — bare nginx (Debian/Ubuntu)

```bash
sudo ./deploy/scripts/deploy.sh install hls.example.com   # copies configs, clones to /var/www/host, issues TLS via certbot, reloads nginx
./deploy/scripts/deploy.sh check https://hls.example.com  # verify headers end-to-end
sudo ./deploy/scripts/deploy.sh update                    # later: git pull + reload
```

Manually: copy `deploy/nginx/hls-common.conf` to `/etc/nginx/snippets/` and
`deploy/nginx/hls-server.conf` to `/etc/nginx/conf.d/`, replace
`hls.example.com` + cert paths, point `root` at this checkout, then
`nginx -t && systemctl reload nginx`. The production block adds TLS
(TLS 1.2/1.3), HTTP→HTTPS redirect, HSTS, CSP/nosniff headers, `.git`/dotfile
denial, `no-cache` on playlists, 30-day immutable caching on segments, and
CORS for any web player.

#### Option B — Docker

```bash
# build & run standalone (TLS terminates at your reverse proxy)
docker build -f deploy/docker/Dockerfile -t hls-host .
docker run -d -p 8080:80 --name hls hls-host
curl -sI http://localhost:8080/stream/master.m3u8   # check Content-Type

# or full stack with Let's Encrypt: edit HLS_DOMAIN + domain in
# deploy/docker-compose.yml and deploy/nginx/hls-server.conf, then
docker compose -f deploy/docker-compose.yml --profile certbot run --rm certbot-run
docker compose -f deploy/docker-compose.yml up -d
```

The compose stack mounts the repo read-only at `/var/www/host`, so pushing
new streams only needs a `git pull` on the server — no rebuild.

#### Option C — GitHub Pages (CI-verified, this repo's default)

Pushing to `main` triggers `.github/workflows/deploy.yml`, which:

1. **check** — runs `scripts/ci-check.sh` (playlist headers, missing segment
   references, `nginx -t` on the production configs, player page sanity).
2. **build + deploy** — publishes `index.html` + `stream/` to GitHub Pages.

One-time setup: repository **Settings → Pages → Build and deployment →
Source: GitHub Actions**. (The workflow itself handles everything else.)

Then your streams are live at:

```
https://ottako-kun.github.io/host/index.html?src=stream/master.m3u8   # test player
https://ottako-kun.github.io/host/stream/master.m3u8                  # playlist
```

Pages serves `.m3u8` as `application/vnd.apple.mpegurl` and `.ts` as
`video/mp2t` automatically and supports byte ranges — Safari plays it
natively, other browsers via the bundled hls.js player.

##### Hosting multiple streams

Yes — one site can host as many streams as you like. Give **each stream its
own folder** under `stream/`:

```
stream/
├── master.m3u8            # demo / single file
├── seg-1.ts
├── concert-live/          # ← stream #1: multi-bitrate (recommended layout)
│   ├── master.m3u8        #    lists variants via #EXT-X-STREAM-INF
│   ├── 720p.m3u8
│   ├── 720p-001.ts ...
│   ├── 1080p.m3u8
│   └── 1080p-001.ts ...
└── podcast-ep12/           # ← stream #2: simple single-rendition VOD
    ├── playlist.m3u8       #    (any filename; just keep it in its own dir)
    ├── ep12-001.ts
    └── subtitles-en.vtt    # optional captions, referenced from the playlist
```

Rules of thumb:

- **Keep each encode in its own directory.** ffmpeg/hls.js resolve segment
  URIs relative to the playlist, so per-stream folders never collide and you
  can upload a whole output directory with one `cp -r`.
- Any `.m3u8` anywhere under `stream/` is validated by CI (every referenced
  segment must exist) and every top-level playlist is auto-listed on the
  landing page. The catalog `stream/manifest.js` is generated by
  `bash scripts/gen-catalog.sh` — run it before committing (CI also rebuilds
  it at deploy time and warns if yours was stale).
- Direct links always work even without the catalog:
  `https://ottako-kun.github.io/host/index.html?src=stream/concert-live/master.m3u8`
- Watch GitHub's soft limits for Pages: repos ≤ ~1 GB and individual files
  ≤ 100 MB. Many long videos will hit these quickly — for larger libraries
  use the nginx/Docker option above, or S3+CloudFront.

Other static hosts (S3+CloudFront, Netlify) work too as long as they map
these extensions:

| Extension | Content-Type |
|-----------|------------------------------|
| `.m3u8` | `application/vnd.apple.mpegurl` |
| `.ts`   | `video/mp2t` |
| `.m4s`  | `video/iso.segment` |
| `.vtt`  | `text/vtt` |

### 4. Test playback

```bash
ffplay http://<host>/stream/master.m3u8
```

or open `http://<host>/index.html?src=stream/master.m3u8` in a browser.

## Notes

- Playlists must be served **relative** to their segments (default ffmpeg
  output does this automatically with `-hls_base_url` left unset).
- Segments are immutable once written; playlists are not — keep them out of
  aggressive CDN caches.
- GitHub raw/Pages URLs work for quick tests via
  `https://raw.githubusercontent.com/<user>/host/main/stream/master.m3u8`
  but raw.githubusercontent sends `text/plain`; use a proper server or
  jsDelivr (`https://cdn.jsdelivr.net/gh/<user>/host@main/stream/master.m3u8`)
  for real players.
