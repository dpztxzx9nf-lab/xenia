# Xenia dedicated world server

Headless Godot 4.8 server for the shared online world. Clients try this server first at `xenia-play.thinkcore.io` over encrypted UDP (ENet + DTLS). If it is unreachable, PLAY falls back to the existing WebSocket relay.

The server runs the same first zone as PLAY: survivor camp, Main Street, the highway loop with its gas station, barn and houses, shared zombies, downed/revive, supply runs, and the camp supply table. Camp stays a safe zone. A game with a different map version is turned away and uses the relay, so update the server and the game together.

## Local or Tailscale test

On the machine that will host the world:

```
godot --headless --path godot -- --dedicated --insecure --auth=local --port=7777
```

`--insecure` makes a temporary self-signed DTLS certificate and skips public ticket checks. Use it only on localhost or Tailscale.

On the game client:

```
godot --path godot -- --online-play --play-host=localhost --play-port=7777 --play-insecure
```

For Tailscale, replace `localhost` with the host's Tailscale name and keep `--play-insecure` until a public certificate is installed.

You can also put `localhost:7777` in `play-server.txt` next to the game executable.

## Ubuntu VPS (Vultr Dallas)

These steps assume a fresh Ubuntu 24.04 box, DNS for `xenia-play.thinkcore.io` pointing at that box, and Godot 4.8 Linux installed as `/opt/xenia/godot`.

1. Create a non-root service user and install the game tree:

```
sudo adduser --system --group --home /opt/xenia xenia
sudo mkdir -p /opt/xenia /etc/xenia
sudo chown -R xenia:xenia /opt/xenia
```

2. Copy this repository to `/opt/xenia/src` and install Godot 4.8:

```
curl -sSL -o /tmp/godot.zip https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
sudo unzip -o /tmp/godot.zip -d /opt/xenia
sudo mv /opt/xenia/Godot_v4.8-stable_linux.x86_64 /opt/xenia/godot
sudo chmod +x /opt/xenia/godot
```

3. Open the firewall for SSH and the world port:

```
sudo ufw allow OpenSSH
sudo ufw allow 7777/udp
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw enable
```

UDP `7777` is the game. TCP `80`/`443` are only for Let's Encrypt.

4. Install a certificate for DTLS:

```
sudo apt-get update
sudo apt-get install -y certbot
sudo certbot certonly --standalone -d xenia-play.thinkcore.io
sudo mkdir -p /etc/xenia/tls
sudo scripts/dedicated-server/install-certs.sh
```

5. Install and start the service:

```
sudo cp scripts/dedicated-server/xenia-world.service /etc/systemd/system/xenia-world.service
sudo cp scripts/dedicated-server/xenia-world.env.example /etc/xenia/xenia-world.env
sudo systemctl daemon-reload
sudo systemctl enable --now xenia-world
sudo systemctl status xenia-world
```

6. Renew certificates and refresh the DTLS PEMs:

```
sudo cp scripts/dedicated-server/cert-renew-hook.sh /etc/letsencrypt/renewal-hooks/deploy/xenia-world.sh
sudo chmod +x /etc/letsencrypt/renewal-hooks/deploy/xenia-world.sh
```

`scripts/dedicated-server/update.sh` pulls the current tree and restarts the service.

## Sign-in

The live accounts service issues a session `ticket` after email-code sign-in. The dedicated server posts that ticket to `https://xenia-api.thinkcore.io/v1/ticket` and uses the returned account name. Until that route exists, production ticket checks fail closed and PLAY falls back to the WebSocket relay. Local `--auth=local` is only for private tests.

## Flags and environment

| Setting | Flag | Environment |
| --- | --- | --- |
| UDP port | `--port=7777` | `XENIA_PLAY_PORT` |
| Bind address | `--bind=*` | `XENIA_PLAY_BIND` |
| Certificate | `--tls-cert=` | `XENIA_TLS_CERT` |
| Private key | `--tls-key=` | `XENIA_TLS_KEY` |
| Auth mode | `--auth=ticket` or `--auth=local` | `XENIA_AUTH_MODE` |
| Local test | `--insecure` | `XENIA_PLAY_INSECURE=1` |

Keep certificate and key files off the repository. The public scan rejects `.pem` and `.key` files.
