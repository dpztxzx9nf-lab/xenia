#!/bin/sh
# Let's Encrypt deploy hook: refresh DTLS PEMs after a successful renewal.
set -eu
DOMAIN="${XENIA_PLAY_DOMAIN:-xenia-play.thinkcore.io}"
case "${RENEWED_DOMAINS:-$DOMAIN}" in
	*"${DOMAIN}"*)
		/opt/xenia/src/scripts/dedicated-server/install-certs.sh
		;;
esac
