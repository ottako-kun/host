#!/usr/bin/env bash
# CI validation for the HLS repo: structure, playlists, nginx configs.
set -euo pipefail

fail=0
err() { echo "  ✗ $*"; fail=1; }
ok()  { echo "  ✓ $*"; }

echo "== Repository structure =="
for f in index.html .gitattributes; do
  [ -f "$f" ] && ok "$f exists" || err "$f missing"
done

echo "== Generated catalog =="
if [ -f stream/manifest.js ]; then
  catalog_before=$(mktemp)
  cp stream/manifest.js "$catalog_before"
  bash scripts/gen-catalog.sh >/dev/null
  if cmp -s "$catalog_before" stream/manifest.js; then
    ok "stream/manifest.js is generated and current"
  else
    err "stream/manifest.js is stale; run bash scripts/gen-catalog.sh"
  fi
  rm -f "$catalog_before"
else
  err "stream/manifest.js missing; run bash scripts/gen-catalog.sh"
fi

echo "== Playlist validation (stream/) =="
playlists=$(find stream -name '*.m3u8' -type f)
if [ -z "$playlists" ]; then
  err "no .m3u8 playlists found under stream/"
fi
while IFS= read -r pl; do
  head -n1 "$pl" | grep -q '^#EXTM3U' \
    && ok "$pl starts with #EXTM3U" \
    || err "$pl is missing the #EXTM3U header"

  dir=$(dirname "$pl")
  # every referenced URI that isn't an external URL must resolve to a file
  while IFS= read -r ref; do
    case "$ref" in
      ''|\#*) continue ;;
      http://*|https://*) continue ;;
    esac
    if [ ! -f "$dir/$ref" ]; then
      err "$pl references missing file: $dir/$ref"
    fi
  done < <(grep -v '^#' "$pl" || true)
done <<< "$playlists"

# Media segments should be binary-safe per .gitattributes
if git ls-files --eol stream/ 2>/dev/null | grep -E 'i/(lf|crlf)' ; then
  : # informational only; text vtt files are allowed
fi

echo "== nginx configuration syntax =="
if command -v nginx >/dev/null 2>&1; then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp/logs"
  cat > "$tmp/nginx.conf" <<EOF
pid $tmp/nginx.pid;
error_log $tmp/logs/error.log;
events {}
http {
  access_log $tmp/logs/access.log;
  server {
    listen 8443;
    root $(pwd);
    include $(pwd)/deploy/nginx/hls-common.conf;
  }
}
EOF
  if nginx -t -p "$tmp" -c "$tmp/nginx.conf" >/dev/null 2>&1; then
    ok "nginx -t passes for deploy/nginx configs"
  else
    err "nginx -t failed:"; nginx -t -p "$tmp" -c "$tmp/nginx.conf" || true
  fi
else
  echo "  - nginx not installed here; CI installs it (skipped locally)"
fi

echo "== HTML sanity =="
grep -qi '<video' index.html && ok "index.html contains a player" || err "index.html has no <video> element"

exit $fail
