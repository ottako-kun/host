# Production HLS image: nginx + this repository's static content.
#
# Build:  docker build -f deploy/docker/Dockerfile -t hls-host .
# Run:    docker run -d -p 8080:80 --name hls hls-host
# Then:   curl -sI http://localhost:8080/stream/master.m3u8
FROM nginx:1.27-alpine

# HLS MIME types / cache / CORS policy (single source of truth)
COPY deploy/nginx/hls-common.conf /etc/nginx/snippets/hls-common.conf

# Server block (TLS terminates at your reverse proxy / CDN)
COPY deploy/docker/nginx.conf /etc/nginx/conf.d/default.conf

# Site + streams
COPY index.html /usr/share/nginx/html/index.html
COPY stream/    /usr/share/nginx/html/stream/

EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s \
  CMD wget -q -O /dev/null http://127.0.0.1/index.html || exit 1
