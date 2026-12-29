# Xenia dedicated world server

Headless Godot 4.8 server for the shared online world. Clients try this server first at `xenia-play.thinkcore.io` over encrypted UDP (ENet + DTLS). If it is unreachable, PLAY falls back to the existing WebSocket relay.

The server runs the same first zone as PLAY: survivor camp, Main Street, the highway loop with its gas station, barn and houses, shared zombies, downed/revive, supply runs, and the camp supply table. Camp stays a safe zone. A game with a different map version is turned away and uses the relay, so update the server and the game together.

Four two-seat buggies wait in the world: three on the rural highway, at the gas station, the red barn and the crossroads, and one in the Rocky Mountain Pass lodge lot. The server keeps their seats, passes their motion on to everyone, and lets a seated rider move as fast as the buggy. A driver who hits a zombie reports it, and the server applies the damage so the zombie dies for every player. Older games ignore these messages. The map name is `ZONE3`.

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

5. Import the project once, then install and start the service. Without the import the server stays running but no script loads:

```
sudo -u xenia env HOME=/opt/xenia /opt/xenia/godot --headless --path /opt/xenia/src/godot --import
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

## Updating

`scripts/dedicated-server/update.sh` prepares a version beside the live one, then swaps it in with a short restart. Run it from a copy outside `/opt/xenia/src`, because the swap moves that folder:

```
sudo cp /opt/xenia/src/scripts/dedicated-server/update.sh /root/xenia-update.sh
sudo bash /root/xenia-update.sh status
sudo bash /root/xenia-update.sh prepare <full commit>
sudo bash /root/xenia-update.sh switch <full commit>
sudo bash /root/xenia-update.sh rollback
```

`prepare` leaves the live server running. Importing on a small server can take hours; see Automatic deploys for how to avoid it. `switch` goes back by itself if the new version does not start cleanly. After the first switch `/opt/xenia/src` is a link into `/opt/xenia/releases`. Settings and certificates in `/etc/xenia` are not touched. The live version and the one before it are kept; older prepared versions are removed.

### Automatic deploys

The "Deploy dedicated server" workflow imports the game on GitHub's runner, sends the imported files to the server, and runs these same `prepare` and `switch` steps after every push to main that changes `godot/`, so every game merge restarts the live server. Players see a 10-second countdown and are then disconnected. It can also be started by hand on main. It needs three repository secrets, and does nothing while any of them is missing:

- `XENIA_SERVER_SSH_KEY`: private key that may log in as root
- `XENIA_SERVER_HOST`: server address
- `XENIA_SERVER_KNOWN_HOSTS`: the server's host key line, so the connection cannot be redirected

To skip the import by hand, run `GODOT=<Godot 4.8> scripts/dedicated-server/ci-import.sh imported.tar.gz` in a checkout of the same commit on a faster Linux machine, copy the file to the server, and add its path after the commit in `prepare`.

To pause automatic deploys, disable the workflow on the repository's Actions page.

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

## Restart countdown

Create the file `godot/restart-warning` in the live game folder to warn players before stopping the server. It shows everyone a 10-second countdown and then removes the file, which means the server may be stopped. With nobody playing it removes the file within a second.

## Player bases on disk

The server keeps every player base, so that it stands while its owner is away. They are in `user://xenia_world_bases.json` (under the service user's Godot data folder), saved every few seconds and on exit, and a base goes after 45 days without its owner. A file that cannot be read is renamed, never overwritten. `--bases=<path>` picks another file. A server started with `--insecure` keeps nothing on disk unless it is given a path. Include this file in backups.
