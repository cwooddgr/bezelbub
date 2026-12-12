# Weekly bezel watch: build Apple's new bezels into Bezelbub

You are running headless on dgrhub, started by `Scripts/bezel-watch/run.sh`, in the bezelbub repo (working directory). Nobody is watching. The weekly check found bezel downloads on Apple's Design Resources page that are new or were re-uploaded since we last looked. The list is in `$WORK/changes.json` (the path is at the end of this prompt). Your job is to build the new art into Bezelbub's catalog, prove it works, commit it to `main`, push, and write a short result file.

Charlie asked for this on 2026-12-12: "if they have any, download them and build them into bezelbub." Don't cut a release, bump versions, touch App Store metadata, or publish the CLI or MCP server. Those stay with Charlie.

## Read first

- `CLAUDE.md`, and the "Regenerating bezel assets" section of `docs/architecture.md`.
- `BezelbubKit/Sources/BezelbubKit/DeviceDefinition.swift` (the catalog, and `MacCaptures` for Mac capture sizes).
- `git show a8566c9` is the model to follow: the last time we added packs (iPad mini A20 Pro and the PROLED MacBook Pros). It shows every file a pack add touches and the kind of commit message we write.
- `Scripts/bezel-watch/known-packs.json`, which records what each earlier pack became.

## Steps

1. For each entry in `changes.json`, download the file with `curl -sL -o "$WORK/dl/<name>"` and mount it read-only: `echo Y | hdiutil attach -nobrowse -readonly -mountpoint "$WORK/mnt/<short-name>" "$WORK/dl/<name>"` (the DMGs carry a license prompt; the `echo Y` answers it). Detach each one when you're done with it. Never copy a DMG into the repo.
2. A **re-uploaded** pack (`changed`): compare its PNGs with ours in `BezelbubKit/Sources/BezelbubKit/Resources/Bezels/` (`cmp`, or compare pixels with a short Swift or `sips` check if the bytes differ). If our art is unchanged and nothing usable was added, only update that pack's entry in `known-packs.json`. If Apple changed the art or added a device or color, treat that part as new.
3. A **new** device that fits what Bezelbub already frames (iPhone, iPad, Apple Watch, Mac laptop, iMac, external display, Apple TV): add it the way `a8566c9` did. For a Watch, follow the Apple Watch paragraph in `docs/architecture.md` (portrait only, one color per case-and-band pairing, every pairing Apple ships, and the near-transparent screen cleanup if the art needs it).
   - Catalog entry in `DeviceDefinition.swift`: id in our scheme (lowercase, no spaces, like `ipadminia20pro`), display name, colors with Apple's names, default color.
   - PNGs copied as `<id>-<color>-<p|l>.png` (color lowercased, spaces removed). Macs, displays, and Apple TV are landscape only (`hasPortraitBezel: false`).
   - Run `swift Scripts/generate-screen-regions.swift` (incremental) to write the masks and `screen-regions.json`.
   - Check every new screen region against the panel resolution on Apple's tech-specs page for that device (fetch it with `curl -sL`). iPhones and iPads must match within ±1 px; if the flood fill comes out short, look for an antialiasing ring like the iPad mini's and fix it as `docs/architecture.md` describes.
   - Macs need `captureSizes`. Use only sizes from a source you can cite (Apple's specs page, or `Scripts/display-modes.js` output if someone has run it). If none is published, list only the native size, with a comment saying it's inferred, as `proledPro14` does.
   - Add a matcher test in `BezelbubKit/Tests/BezelbubKitTests/BezelbubKitTests.swift` that a native-size screenshot finds the new device.
   - Update the device lists and counts in `README.md` and `bezelbub-mcp/manifest.json`. Leave `APP_STORE_METADATA.md` and the App Store description alone; note the new count in your result instead.
4. **Out of scope**, so record it and don't build it: Vision Pro, Keynote bezels, any new product category, and art that can't take a flat screenshot (folded or angled views). Mark these `"status": "skipped"` in `known-packs.json` with a one-line reason, and say so in the result so Charlie can decide.
5. Verify: `cd BezelbubKit && swift test` must pass, and `swift build --product bezelbub` must succeed. Then run the built CLI's `devices` subcommand and confirm the new ids are listed. If anything fails and you can't fix it in the code you added, don't commit a broken catalog: revert your changes with `git checkout -- .` and `git clean -fd BezelbubKit`, and write a `failed` result.
6. Update `known-packs.json` for every pack you handled: set `last_modified` and `content_length` from `changes.json`, `status` (`built` or `skipped`), and a short `note` naming the device ids. Do this even when nothing was new, so next week doesn't download the same files again.
7. Commit to `main`, staging files by path (never `git add -A`). Write the message like `a8566c9`'s: what Apple posted and when, the new ids, the screen regions checked against which spec, and any caveat. End it with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Push; if the push is rejected, `git pull --rebase` and push again. If a rebase conflicts, stop, run `git rebase --abort`, and write a `failed` result.
8. Write `$WORK/result.md`. Its first line is exactly one of:
   - `RESULT: built` (new devices are in the catalog and pushed),
   - `RESULT: needs-charlie` (something new is out of scope or needs a decision; anything you did build is also listed),
   - `RESULT: nothing-new` (only re-uploads with unchanged art; `known-packs.json` updated and pushed),
   - `RESULT: failed` (say what broke).

   Then a short paragraph for leo, our chief of staff: what Apple posted, what you added (device ids, colors, commit hash), the new device count, what still needs Charlie (a release to ship it, unverified capture sizes, skipped packs), and anything odd. Plain sentences, no em-dashes.

## Rules

- This repo is public. Write nothing private into it: no account details, no paths outside the repo, nothing about other projects.
- Oxford comma in every list of three or more, in code comments, docs, and commit messages.
- Don't edit `CLAUDE.md`, `docs/release.md`, or anything outside this repo. `run.sh` passes your result to leo.
