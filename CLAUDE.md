# Bezelbub

macOS + iOS app that composites device bezels onto screenshots and screen recordings. Built with SwiftUI, targeting macOS 14+ and iOS 17+. Tier 1. Also ships the headless `bezelbub` CLI (GitHub release + Homebrew tap) and an MCP server (`bezelbub-mcp/`, npm `@dgr_labs/bezelbub-mcp`). Team `2CTUXD4C44`.

**Status (2026-12-12):** 3.7.0 (Apple Watch, 51 devices; macOS 21, iOS 17) is waiting for review on both platforms, resubmitted 2026-12-12 after a brief pull (the planned Watch screenshot was dropped) and registered with the release watch; CLI 1.7.0 is on the tap and MCP 1.7.0 is on npm and the registry. The 14" PROLED capture table is still the inferred native size only.

## Docs map

| Topic | File |
|---|---|
| Project structure, engine/adapters architecture, MCP server detail, bezel-asset regeneration | `docs/architecture.md` |
| CLI flags, output rules, exit codes | `docs/cli.md` |
| Archive/export/upload recipe, what the next version must change | `docs/release.md` |
| Status history (old status lines, newest first) | `docs/status.md` |
| MCP registry and directory listings | `bezelbub-mcp/REGISTRY_SUBMISSIONS.md` |
| App Store listing copy | `APP_STORE_METADATA.md` |
| Decisions and rationale (padding, 2026-10-18 onward) | `docs/decisions.md` |
| Release inventories for marketroid | `docs/release-inventories/` |
| Design plans | `docs/plans/` |
| Weekly Apple bezel watch (dgrhub job, house unit `bezel-watch`; builds new packs in and tells leo) | `Scripts/bezel-watch/` |

## Build

The apps are generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml`:

```sh
xcodegen generate
xcodebuild -project Bezelbub.xcodeproj -scheme Bezelbub -destination 'generic/platform=macOS' build
xcodebuild -project Bezelbub.xcodeproj -scheme Bezelbub-iOS -destination 'generic/platform=iOS Simulator' build
```

The engine + CLI build with SwiftPM:

```sh
cd BezelbubKit
swift build            # library + CLI
swift test             # engine round-trip tests
swift build --product bezelbub   # just the CLI
```

MCP server (from `bezelbub-mcp/`): `npm test`. Bezel masks and `screen-regions.json`: `Scripts/generate-screen-regions.swift` (details in `docs/architecture.md`).

The Xcode project has no test target; the engine tests are the SwiftPM ones above. Targets and schemes are listed in `docs/architecture.md`.

## Rules that have bitten us

- swift-argument-parser is a CLI-only dependency; it must not end up linked into the apps.
- A transparent video background goes through the custom Core Image compositor on both platforms (CALayer alpha is unverified; on iOS it doesn't composite correctly at all).
- `--webm` hands ffmpeg a ProRes 4444 master, never the HEVC `.mov`: ffmpeg before 8.0 silently drops HEVC alpha.
- The MCP server reads its version from `package.json` at runtime (a 0.2.0 once shipped announcing itself as 0.1.0).
- MCP tool argument schemas are a compatibility surface: clients cache the tool list per session. Add optional fields rather than retyping, bump as breaking, and tell users to restart their client in release notes.
- Asset flood fill falls back to the largest enclosed transparent region when the center is opaque (iPhone Duo); the Duo `-l` bezel is the `-p` art rotated 90° counter-clockwise.

## Settled: don't propose changing (decided-by-user)

Glama listing skipped: its checks run on Linux, so a macOS-only server would never be searchable (2026-09-11). The MCP update check runs on demand during a tool call, at most every six hours, never on a timer or at startup (2026-09-13; `bezelbub-mcp/src/update-check.ts`). Rationale in `docs/architecture.md`.

## App Store

- Bundle ID `co.dgrlabs.bezelbub`, ASC app `6759073631`, platforms macOS and iOS, release-watch key `bezelbub`. No supportbot guide.
- Archive and upload: `docs/release.md`, "Releasing" (automatic signing with Xcode's signed-in account; `Scripts/asc_prepare_version.py`, with `--submit` only once Charlie says "submit it").
- The next version must change the live description on both platforms; see `docs/release.md`, "Pending for the next version" (decided-by-user 2026-11-30).
- The CLI (`cli-vX.Y.Z` release + Homebrew tap) and the MCP server (npm + registry) are separate releases, but the MCP version mirrors the CLI version (decided-by-user 2026-11-15; MCP jumped 0.4.0 → 1.6.0). Publishing the MCP server needs Charlie (npm OTP, browser device flow for `mcp-publisher login github`).

Releases follow the `app-store-release` skill.
