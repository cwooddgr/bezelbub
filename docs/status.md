# Bezelbub status history

The current status is the one line at the top of `CLAUDE.md`. When it's replaced, the old line moves here with its date. Newest first.

## 2026-12-14

Old status line, replaced when 3.7.0 went live (leo directive, 2026-12-14):

> **Status (2026-12-12):** 3.7.0 (Apple Watch, 51 devices; macOS 21, iOS 17) is waiting for review on both platforms, resubmitted 2026-12-12 after a brief pull (the planned Watch screenshot was dropped) and registered with the release watch; CLI 1.7.0 is on the tap and MCP 1.7.0 is on npm and the registry. The 14" PROLED capture table is still the inferred native size only.

## 2026-12-12

> **Author:** Claude Code (coder) · **Date:** 2026-12-12 · **Status:** facts from this session; the decisions behind them are in `docs/decisions.md`

3.7.0 (Apple Watch, 51 devices; macOS build 21, iOS build 17) is waiting for review on both platforms. The day, in order:

- Weekly Apple bezel watch on dgrhub (house unit `bezel-watch`, Sundays 18:17 MT; `Scripts/bezel-watch/`): bezelbub 9c30cdf, house 7410f1c. Watch packs brought into scope: cce1498, then d9d1249.
- Apple Watch Series 11 42mm and 46mm and Ultra 4, with a portrait-only engine flag (`hasLandscapeBezel`): d9d1249.
- Versions bumped to 3.7.0 / CLI 1.7.0 / MCP 1.7.0, tagged `v3.7.0` and `cli-v1.7.0`: 4f93d76.
- CLI 1.7.0 released, Homebrew tap updated (homebrew-tap 03e6f0c). MCP 1.7.0 on npm (Charlie published) and the official MCP registry.
- App Store: submitted, pulled minutes later to add a Watch screenshot, then resubmitted unchanged after Charlie dropped the screenshot. Review submissions `a56dce01-…` (macOS) and `cef9a56f-…` (iOS); release-watch 43f9ebe. Marketroid staged the launch post (vro2lt) and a CLI/MCP post (lgi84p, 2026-12-14); Charlie approved them.
- The description now ends "Bezelbub is free, and it runs on Mac, iPhone, and iPad.", the change approved 2026-11-30.

## 2026-12-01

3.6.0 (macOS 20, iOS 16) has been live since 2026-11-16 on iOS and 2026-11-19 on macOS, with nothing pending, alongside CLI 1.6.0 and MCP 1.6.0 (2026-11-15); the 14" PROLED capture table is still the inferred native size only.
