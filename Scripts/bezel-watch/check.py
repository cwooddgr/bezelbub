#!/usr/bin/env python3
"""Weekly check of Apple's product-bezel downloads against what Bezelbub has seen.

Reads https://developer.apple.com/design/resources/, collects every bezel
download (any .dmg/.zip link in the Product Bezels section, plus any download
whose file name contains "Bezel"), and HEADs each one for Last-Modified and
Content-Length. Compares those against known-packs.json.

Usage:
  check.py --state known-packs.json --out changes.json   # compare
  check.py --state known-packs.json --seed               # rewrite state from the live page

Exit codes: 0 nothing new, 10 new or re-uploaded packs (written to --out), 2 the check failed.
No third-party modules; runs under `python3 -I`.
"""
import argparse
import html
import json
import re
import sys
import urllib.parse
import urllib.request
from datetime import datetime, timezone

PAGE = "https://developer.apple.com/design/resources/"
UA = ("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/131.0 Safari/537.36")
MIN_PACKS = 10  # fewer than this means the page changed shape, not that Apple pulled packs


def fetch(url, method="GET"):
    req = urllib.request.Request(url, method=method, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.headers, (r.read() if method == "GET" else b"")


def bezel_links(page):
    links = set()
    start = page.find('id="product-bezels"')
    if start >= 0:
        end = page.find("<section", start + 1)
        section = page[start:end if end > 0 else start + 60000]
        for href in re.findall(r'href="([^"]+\.(?:dmg|zip))"', section, re.I):
            links.add(urllib.parse.urljoin(PAGE, html.unescape(href)))
    for href in re.findall(r'href="([^"]+\.(?:dmg|zip))"', page, re.I):
        if "bezel" in href.rsplit("/", 1)[-1].lower():
            links.add(urllib.parse.urljoin(PAGE, html.unescape(href)))
    return sorted(links)


def survey():
    _, body = fetch(PAGE)
    links = bezel_links(body.decode("utf-8", "replace"))
    if len(links) < MIN_PACKS:
        raise RuntimeError(f"found only {len(links)} bezel downloads on {PAGE}; the page layout may have changed")
    packs = {}
    for url in links:
        headers, _ = fetch(url, method="HEAD")
        packs[url] = {
            "last_modified": headers.get("Last-Modified", ""),
            "content_length": headers.get("Content-Length", ""),
        }
    return packs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", required=True)
    ap.add_argument("--out")
    ap.add_argument("--seed", action="store_true")
    args = ap.parse_args()

    try:
        live = survey()
    except Exception as e:  # network, HTTP, or layout failure
        print(f"bezel-watch: check failed: {e}", file=sys.stderr)
        return 2

    if args.seed:
        with open(args.state) as f:
            state = json.load(f)
        for url, info in live.items():
            entry = state.setdefault("packs", {}).setdefault(url, {})
            entry.update(info)
        state["checked"] = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        with open(args.state, "w") as f:
            json.dump(state, f, indent=2, sort_keys=True)
            f.write("\n")
        print(f"seeded {len(live)} packs")
        return 0

    with open(args.state) as f:
        known = json.load(f).get("packs", {})

    new, changed = [], []
    for url, info in live.items():
        k = known.get(url)
        if k is None:
            new.append({"url": url, **info})
        elif (k.get("last_modified"), k.get("content_length")) != (info["last_modified"], info["content_length"]):
            changed.append({"url": url, **info, "previous": {
                "last_modified": k.get("last_modified"), "content_length": k.get("content_length"),
                "status": k.get("status"), "note": k.get("note")}})
    removed = sorted(set(known) - set(live))

    print(f"bezel-watch: {len(live)} packs live, {len(new)} new, {len(changed)} re-uploaded, {len(removed)} no longer listed")
    if not new and not changed:
        return 0
    report = {"page": PAGE, "new": new, "changed": changed, "removed": removed}
    if args.out:
        with open(args.out, "w") as f:
            json.dump(report, f, indent=2)
    else:
        json.dump(report, sys.stdout, indent=2)
    return 10


if __name__ == "__main__":
    sys.exit(main())
