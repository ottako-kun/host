# host — HLS (.m3u8) media hosting

Static repository for hosting HTTP Live Streaming (HLS) content: `.m3u8`
playlists plus their `.ts` / `.m4s` segments.

## Layout

```
stream/        put your .m3u8 playlists and segment files here
index.html     browser test player (native HLS + hls.js fallback)
scripts/
  serve.py         local dev server with correct HLS MIME types
  nginx-hls.conf   production nginx config for static hosting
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

### 3. Production (nginx)

Copy `scripts/nginx-hls.conf` into your nginx `conf.d/` and point `root` at
this repo's checkout. It sets the HLS MIME types, `no-cache` on playlists,
long-lived caching on immutable segments, and CORS so any web player can
fetch the stream.

Any static host works too (GitHub Pages, S3+CloudFront, Netlify) as long as
it maps these extensions:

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
