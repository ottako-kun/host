#!/usr/bin/env bash
# Production deployment helper for the HLS host (bare nginx on Debian/Ubuntu).
#
# Usage:
#   ./deploy/scripts/deploy.sh install <domain>   # first-time setup + TLS
#   ./deploy/scripts/deploy.sh update             # git pull + reload nginx
#   ./deploy/scripts/deploy.sh check              # validate config & headers
set -euo pipefail

REPO_DIR_DEFAULT="/var/www/host"
REPO_DIR="${REPO_DIR:-$REPO_DIR_DEFAULT}"
DOMAIN="${2:-}"

require_root() { [[ $EUID -eq 0 ]] || { echo "run with sudo"; exit 1; }; }

cmd_install() {
    require_root
    [[ -n "$DOMAIN" ]] || { echo "usage: $0 install <domain>"; exit 1; }

    mkdir -p /etc/nginx/snippets /var/www/certbot
    cp deploy/nginx/hls-common.conf /etc/nginx/snippets/hls-common.conf

    # Install server block with the domain substituted in
    sed "s/hls\.example\.com/${DOMAIN}/g" deploy/nginx/hls-server.conf \
        > /etc/nginx/conf.d/hls.conf

    # Checkout/update the repo at the docroot
    if [[ ! -d "$REPO_DIR/.git" ]]; then
        git clone "$(git rev-parse --show-toplevel)" "$REPO_DIR"
    fi
    git -C "$REPO_DIR" pull --ff-only

    apt-get install -y certbot python3-certbot-nginx 2>/dev/null || true
    certbot certonly --webroot -w /var/www/certbot -d "$DOMAIN" \
        --agree-tos --non-interactive --keep-until-expiring

    nginx -t && systemctl reload nginx
    echo "Deployed https://${DOMAIN}/stream/master.m3u8"
}

cmd_update() {
    require_root
    git -C "$REPO_DIR" pull --ff-only
    nginx -s reload
    echo "Updated from git and reloaded nginx."
}

cmd_check() {
    local base="${1:-http://localhost}"
    # -k only for self-signed test certs; drop it in production checks
    local CURL="curl -skI"
    [[ "$base" == https://* && "$base" != *localhost* ]] || CURL="curl -sI"
    echo "== playlist =="
    $CURL "${base}/stream/master.m3u8" | grep -Ei 'HTTP/|content-type|cache-control|access-control' || true
    echo "== index =="
    $CURL "${base}/index.html" | grep -Ei 'HTTP/|content-type' || true
    echo "== byte-range support =="
    curl -sk -r 0-99 -o /dev/null -D - "${base}/stream/master.m3u8" | grep -Ei 'HTTP/|content-range' || true
}

case "${1:-}" in
    install) cmd_install ;;
    update)  cmd_update ;;
    check)   shift; cmd_check "$@" ;;
    *) echo "usage: $0 install <domain> | update | check [base-url]"; exit 1 ;;
esac
