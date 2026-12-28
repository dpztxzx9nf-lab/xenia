#!/usr/bin/env python3
"""Put the songs of the in-game radio on the public download server.

radio/songs.json lists every song with its source page, licence, trim and loudness change. Each one is
fetched once, trimmed, levelled, turned into Ogg Vorbis and stored. A song that is already stored is
left alone, so adding songs only fetches the new ones. Nothing is ever deleted.

  python3 scripts/publish-radio.py --check          # The list alone, no network.
  python3 scripts/publish-radio.py --out DIR --only cc38083,km_riptide   # Encode to a folder instead.
"""
import argparse
import importlib.util
import json
import re
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SONGS = ROOT / "radio" / "songs.json"
PREFIX = "xenia/radio/v1/"
PUBLIC = "https://dl.thinkcore.io/"  # Where the game gets them.
HOSTS = {"incompetech.com", "ccmixter.org", "tile.loc.gov"}
LICENSES = {
    "CC BY 4.0", "CC BY 3.0", "CC BY 2.5", "Public domain in the United States",
}
AGENT = "game-radio-fetch/1.0"
MOST = 60 * 1024 * 1024


def songs():
    return json.loads(SONGS.read_text(encoding="utf-8"))


def check(rows):
    seen = set()
    for row in rows:
        key = row["song"]
        if not re.fullmatch(r"[a-z0-9_]{3,80}", key) or key in seen:
            raise SystemExit(f"bad or repeated key: {key}")
        seen.add(key)
        for field in ("source", "page"):
            url = urllib.parse.urlparse(row[field])
            if url.scheme != "https":
                raise SystemExit(f"{key}: {field} is not https")
        if urllib.parse.urlparse(row["source"]).hostname not in HOSTS:
            raise SystemExit(f"{key}: unknown source host")
        if row["license"] not in LICENSES:
            raise SystemExit(f"{key}: licence {row['license']!r} is not on the approved list")
        if not row["title"] or not row["artist"]:
            raise SystemExit(f"{key}: a credit needs a title and an artist")
        if not (20 < row["seconds"] < 900 and 0 <= row["start"] < 60 and -30 < row["gain"] < 20):
            raise SystemExit(f"{key}: implausible trim or gain")


def store():
    spec = importlib.util.spec_from_file_location("publish_windows", ROOT / "scripts" / "publish-windows.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.s3


def fetch(row, target: Path):
    parts = urllib.parse.urlsplit(row["source"])
    url = urllib.parse.urlunsplit(parts._replace(path=urllib.parse.quote(urllib.parse.unquote(parts.path))))
    request = urllib.request.Request(url, headers={"User-Agent": AGENT})
    for turn in range(4):
        try:
            with urllib.request.urlopen(request, timeout=90) as answer:
                body = answer.read(MOST + 1)
            break
        except OSError:
            if turn == 3:
                raise
            time.sleep(5 * (turn + 1))
    if len(body) > MOST or len(body) < 50_000:
        raise ValueError(f"odd size {len(body)}")
    target.write_bytes(body)


def fetch_from_pages(rows, folder: Path):
    """ccMixter hands a song out through the download button on its page, so press that, one by one."""
    from playwright.sync_api import sync_playwright

    failed = {}
    with sync_playwright() as play:
        browser = play.chromium.launch()
        context = browser.new_context(accept_downloads=True)

        def route(item):
            ours = (urllib.parse.urlparse(item.request.url).hostname or "").endswith("ccmixter.org")
            if ours and item.request.resource_type not in ("image", "font", "media"):
                item.continue_()
            else:
                item.abort()

        context.route("**/*", route)
        page = context.new_page()
        for row in rows:
            for turn in range(2):
                try:
                    page.goto(row["page"], wait_until="domcontentloaded", timeout=60_000)
                    try:
                        page.wait_for_function("() => window.queryPopup", timeout=20_000)
                    except Exception:  # The button may work without it.
                        pass
                    page.locator("a.download_hook").first.evaluate("a => a.click()")
                    link = page.locator('a[href*="/content/"][href$=".mp3"]').first
                    link.wait_for(state="attached", timeout=20_000)
                    offered = link.evaluate("a => a.href")
                    if urllib.parse.unquote(offered) != urllib.parse.unquote(row["source"]):
                        raise ValueError("the page offers another file")
                    with page.expect_download(timeout=120_000) as waiting:
                        link.evaluate("a => { a.setAttribute('download', ''); a.click(); }")
                    waiting.value.save_as(folder / (row["song"] + ".mp3"))
                    failed.pop(row["song"], None)
                    break
                except Exception as error:
                    failed[row["song"]] = str(error).splitlines()[0][:200]
                    page.wait_for_timeout(4000)
            page.wait_for_timeout(1000)
        browser.close()
    return failed


def encode(row, source: Path, target: Path):
    seconds = row["seconds"]
    old = "tile.loc.gov" in row["source"]
    chain = (
        f"volume={row['gain']}dB,alimiter=limit=0.89:level=false,"
        f"afade=t=in:d=0.02,afade=t=out:st={max(0.0, seconds - 0.4):.3f}:d=0.4"
    )
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-ss", str(row["start"]), "-t", str(seconds), "-i", str(source),
         "-vn", "-map_metadata", "-1", "-af", chain, "-ac", "1" if old else "2", "-ar", "44100",
         "-metadata", f"TITLE={row['title']}", "-metadata", f"ARTIST={row['artist']}",
         "-metadata", f"LICENSE={row['license']}", "-metadata", f"CONTACT={row['page']}",
         "-c:a", "libvorbis", "-q:a", "2" if old else "3", str(target)],
        check=True, timeout=300,
    )
    if target.stat().st_size < 50_000:
        raise ValueError("empty result")


def look(rows):
    """Asks for a few songs the way the game does."""
    for row in rows[:: max(1, len(rows) // 5)]:
        request = urllib.request.Request(PUBLIC + PREFIX + row["song"] + ".ogg", method="HEAD", headers={"User-Agent": "XeniaRadio"})
        with urllib.request.urlopen(request, timeout=30) as answer:
            print("public:", row["song"], answer.status, answer.headers.get("Content-Length"), "bytes,", answer.headers.get("Date"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--out", type=Path)
    parser.add_argument("--only", default="")
    args = parser.parse_args()
    rows = songs()
    check(rows)
    print(f"{len(rows)} songs listed")
    if args.check:
        return
    if args.only:
        rows = [row for row in rows if row["song"] in args.only.split(",")]
    s3 = None if args.out else store()
    if s3:
        with ThreadPoolExecutor(8) as pool:
            there = list(pool.map(lambda row: s3("HEAD", PREFIX + row["song"] + ".ogg")[0] == 200, rows))
        rows = [row for row, known in zip(rows, there) if not known]
    print(f"{len(rows)} to add", flush=True)
    failed = {}
    with tempfile.TemporaryDirectory() as temporary:
        folder = Path(temporary)

        def finish(row):
            raw, done = folder / (row["song"] + ".mp3"), folder / (row["song"] + ".ogg")
            try:
                if not raw.exists():
                    fetch(row, raw)
                encode(row, raw, done)
                if s3:
                    s3("PUT", PREFIX + done.name, done.read_bytes(), "audio/ogg", "public, max-age=31536000, immutable")
                else:
                    args.out.mkdir(parents=True, exist_ok=True)
                    (args.out / done.name).write_bytes(done.read_bytes())
                print("added", row["song"], flush=True)
            except Exception as error:
                failed[row["song"]] = str(error).splitlines()[0][:200]
            finally:
                raw.unlink(missing_ok=True)
                done.unlink(missing_ok=True)

        paged = [row for row in rows if "ccmixter.org" in row["source"]]
        with ThreadPoolExecutor(4) as pool:
            list(pool.map(finish, [row for row in rows if row not in paged]))
        for at in range(0, len(paged), 10):
            batch = paged[at:at + 10]
            missed = fetch_from_pages(batch, folder)
            failed.update(missed)
            with ThreadPoolExecutor(4) as pool:
                list(pool.map(finish, [row for row in batch if row["song"] not in missed]))
    for key, why in sorted(failed.items()):
        print("FAILED", key, why)
    if failed:
        sys.exit(f"{len(failed)} songs are missing. Run this again to try only those.")
    if s3:
        look(songs())


if __name__ == "__main__":
    main()
