#!/bin/sh
# Copy the current Let's Encrypt PEMs into the dedicated-server TLS directory.
set -eu
DOMAIN="${XENIA_PLAY_DOMAIN:-xenia-play.thinkcore.io}"
SRC="/etc/letsencrypt/live/${DOMAIN}"
DST="/etc/xenia/tls"
if [ ! -f "${SRC}/fullchain.pem" ] || [ ! -f "${SRC}/privkey.pem" ]; then
	echo "Let's Encrypt files for ${DOMAIN} are not in place yet." >&2
	exit 1
fi
mkdir -p "${DST}"
cp "${SRC}/fullchain.pem" "${DST}/fullchain.pem"
cp "${SRC}/privkey.pem" "${DST}/privkey.pem"
chown -R xenia:xenia /etc/xenia
chmod 750 "${DST}"
chmod 640 "${DST}/fullchain.pem" "${DST}/privkey.pem"
if command -v systemctl >/dev/null 2>&1; then
	systemctl try-reload-or-restart xenia-world.service || true
fi
