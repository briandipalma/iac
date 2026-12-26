#!/usr/bin/env python3
"""Download all full-size photos from an Aladdin (aladdin.ie) connect album.

Uses the signed-in session cookies from the local Firefox profile, so it works
while Firefox is already logged in to https://www.aladdin.ie.

Usage:
    download_aladdin_album.py ALBUM_URL [-o BASE_OUTPUT_DIR]

Pass the album URL from Firefox. Photos are saved to
<BASE_OUTPUT_DIR>/<album title>/<photo_id>.webp (default BASE_OUTPUT_DIR is
~/Downloads), where the files are the full-resolution originals (gallery
thumbnails are <photo_id>_thumb.webp).
"""

import argparse
import glob
import html
import os
import re
import shutil
import sqlite3
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request

USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0"
)


def load_firefox_cookies(host="aladdin.ie"):
    """Return a Cookie header string from the most recently used Firefox profile."""
    candidates = glob.glob(
        os.path.expanduser("~/.mozilla/firefox/*/cookies.sqlite")
    )
    if not candidates:
        sys.exit("Could not find a Firefox cookies.sqlite file.")

    candidates.sort(key=os.path.getmtime, reverse=True)
    db_path = candidates[0]

    # Firefox keeps the database locked while running; copy the DB + WAL to a
    # temp dir and query the copy.
    with tempfile.TemporaryDirectory(prefix="ffcookies-") as tmp:
        copy_path = os.path.join(tmp, "cookies.sqlite")
        shutil.copy2(db_path, copy_path)
        for suffix in ("-wal", "-shm"):
            if os.path.exists(db_path + suffix):
                shutil.copy2(db_path + suffix, copy_path + suffix)

        con = sqlite3.connect(copy_path)
        try:
            rows = con.execute(
                """
                SELECT host, name, value FROM moz_cookies
                WHERE host = ? OR host = ? OR host = ?
                """,
                (host, "www." + host, "." + host),
            ).fetchall()
        finally:
            con.close()

    if not rows:
        sys.exit(
            "No aladdin.ie cookies found in Firefox. Sign in to "
            "https://www.aladdin.ie in Firefox first."
        )

    cookies = {}
    for _host, name, value in rows:
        cookies[name] = value
    return "; ".join(f"{name}={value}" for name, value in cookies.items())


def fetch(url, cookie_header, referer=None):
    headers = {
        "User-Agent": USER_AGENT,
        "Cookie": cookie_header,
        "Accept": "*/*",
    }
    if referer:
        headers["Referer"] = referer
    req = urllib.request.Request(url, headers=headers)
    return urllib.request.urlopen(req, timeout=60)


def get_album_title(html_text, album_url):
    """Extract the album title from the connect album page."""
    match = re.search(
        r'class="[^"]*connect_album_container[^"]*"[^>]*>.*?<h2[^>]*>(.*?)</h2>',
        html_text,
        re.DOTALL | re.IGNORECASE,
    )
    if not match:
        match = re.search(
            r'<div[^>]*class="[^"]*connect_album_container[^"]*".*?<h2[^>]*>(.*?)</h2>',
            html_text,
            re.DOTALL | re.IGNORECASE,
        )
    if match:
        title = re.sub(r"<[^>]+>", " ", match.group(1))
        title = html.unescape(title)
        title = " ".join(title.split())
        if title:
            return title

    # Fallback: use the album_id from the URL.
    query = urllib.parse.parse_qs(urllib.parse.urlsplit(album_url).query)
    album_id = query.get("album_id", ["album"])[0]
    return f"album_{album_id}"


def sanitize_dirname(name):
    """Make a plausible album title safe to use as a single directory name."""
    name = name.replace(os.sep, " - ")
    if os.altsep:
        name = name.replace(os.altsep, " - ")
    name = re.sub(r'[\x00-\x1f<>:"/\\|?*]', " ", name)
    name = " ".join(name.split()).strip(" .")
    return name[:200] or "album"


def main():
    parser = argparse.ArgumentParser(
        description="Download all full-size images from an Aladdin photo album."
    )
    parser.add_argument(
        "url", help="Album URL, e.g. https://www.aladdin.ie/photos/get_connect_album_photos?album_id=..."
    )
    parser.add_argument(
        "-o",
        "--output",
        default=os.path.expanduser("~/Downloads"),
        help="Base output directory; an album-named subfolder is created inside "
        "(default: ~/Downloads)",
    )
    args = parser.parse_args()

    # The fragment (#&gid=1&pid=1) is client-side only; strip it.
    album_url = args.url.split("#", 1)[0]
    cookie_header = load_firefox_cookies()

    print(f"Fetching album page: {album_url}")
    with fetch(album_url, cookie_header) as resp:
        html_text = resp.read().decode("utf-8", errors="replace")

    album_title = get_album_title(html_text, album_url)
    album_dir = os.path.join(args.output, sanitize_dirname(album_title))
    os.makedirs(album_dir, exist_ok=True)

    # Thumbnails look like: src="app/<photo_id>_thumb.webp"
    # The full-size file is the same path without "_thumb":
    #   https://www.aladdin.ie/photos/app/<photo_id>.webp
    ids = []
    seen = set()
    for match in re.finditer(r'app/(\d+)_thumb\.webp', html_text):
        photo_id = match.group(1)
        if photo_id not in seen:
            seen.add(photo_id)
            ids.append(photo_id)

    if not ids:
        if "signin" in html_text.lower() or "sign in" in html_text.lower():
            sys.exit(
                "The album page returned a sign-in page. Log in to aladdin.ie "
                "in Firefox and try again."
            )
        sys.exit("No photos found on the album page.")

    base = "https://www.aladdin.ie/photos/app/"
    print(f"Album: {album_title}")
    print(f"Found {len(ids)} photo(s). Saving to {album_dir}")

    failures = []
    for index, photo_id in enumerate(ids, 1):
        url = f"{base}{photo_id}.webp"
        dest = os.path.join(album_dir, f"{photo_id}.webp")
        if os.path.exists(dest) and os.path.getsize(dest) > 0:
            print(f"[{index}/{len(ids)}] exists, skipping {photo_id}.webp")
            continue
        try:
            with fetch(url, cookie_header, referer=album_url) as resp:
                data = resp.read()
            ctype = resp.headers.get("Content-Type", "")
            if "image" not in ctype or not data:
                raise ValueError(f"unexpected response ({ctype}, {len(data)} bytes)")
            tmp_dest = dest + ".part"
            with open(tmp_dest, "wb") as f:
                f.write(data)
            os.replace(tmp_dest, dest)
            print(f"[{index}/{len(ids)}] saved {photo_id}.webp ({len(data):,} bytes)")
        except (urllib.error.URLError, ValueError, OSError) as exc:
            failures.append((photo_id, str(exc)))
            print(f"[{index}/{len(ids)}] FAILED {photo_id}: {exc}", file=sys.stderr)

    if failures:
        print(f"\n{len(failures)} download(s) failed:", file=sys.stderr)
        for photo_id, err in failures:
            print(f"  {photo_id}: {err}", file=sys.stderr)
        sys.exit(1)

    print(f"Done. {len(ids)} photo(s) in {album_dir}")


if __name__ == "__main__":
    main()
