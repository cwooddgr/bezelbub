# Bezelbub releases

> **Author:** Claude Code (coder) · **Date:** 2026-09-26 · **Status:** moved verbatim from `CLAUDE.md` when it was slimmed (decided-by-user 2026-09-26); provenance stamps inside the text are the originals.

**App Store status:** 3.7.0 (macOS build 21 / iOS build 17; Apple Watch Series 11 and Ultra 4, 51 devices) is live on both platforms (READY_FOR_SALE; release-watch applied both releases 2026-12-12). It was submitted 2026-12-12, pulled minutes later to add a Watch screenshot (App Store Connect doesn't allow screenshot changes while a version waits for review), and resubmitted unchanged the same day after Charlie dropped the screenshot ("too much trouble"): review submissions `a56dce01-…` macOS and `cef9a56f-…` iOS, registered with the release watch. The listing's screenshots still show no Watch; framed Watch source images are in `App Store Screenshots/v3/Raw Screenshots/Watch/` (gitignored) if that changes. 3.6.0 (macOS 20 / iOS 16) was the previous release. Inventory: `docs/release-inventories/3.7.0.md`. Update this line at every submission.

### Pending for the next version

> **Author:** Claude Code (bezelbub dispatch) · **Date:** 2026-11-30 · **Status:** decided-by-user (Charlie approved the wording and timing in the 2026-11-30 weekly meeting); the bookkeeping is proposed-by-agent

Done in 3.7.0 (2026-12-12). The next submission (3.6.1 or 3.7.0) must update the live App Store description on both the iOS and macOS records. Change the last line from "Universal Purchase — buy once, use on Mac, iPhone, and iPad." to "Bezelbub is free, and it runs on Mac, iPhone, and iPad." (`APP_STORE_METADATA.md` already has the new line.) No promotional-text change now. As always, nothing goes to Apple until Charlie says "submit it" for that version.

> **Author:** Claude Code (coder) · **Date:** 2026-12-12 · **Status:** the feature is decided-by-user; the listing note is proposed-by-agent

Done in 3.7.0. The next version also adds Apple Watch (Series 11 42mm and 46mm, and Ultra 4; 51 devices, up from 48). Its What's New and the description's device paragraph on both platforms should say so. The CLI and MCP server need a release too (the MCP manifest, README, and tool descriptions already say 51 devices and Apple Watch; tool schemas are unchanged, and `devices --json` gains a `hasLandscapeBezel` field).

### Releasing

> **Author:** Claude Code (coder) · **Date:** 2026-09-11 · **Status:** proposed-by-agent (mechanics as run for 3.4.0; the App Store as the only macOS channel is assumed from 3.3.0 onward, not confirmed)

App Store builds go up headlessly: `xcodebuild archive` per scheme (`Bezelbub` for macOS, `Bezelbub-iOS` for iOS) with `-allowProvisioningUpdates`, then `xcodebuild -exportArchive -exportOptionsPlist build/ExportOptions-upload.plist` (method `app-store-connect`, destination `upload`, automatic signing; Xcode's logged-in ASC session does the auth). Then `Scripts/asc_prepare_version.py --version X --macos-build N --ios-build M --whats-new-file F` creates the App Store versions on both platforms, waits for build processing, attaches the builds, and sets the en-US What's New through the ASC API (Admin key via the marketroid venv); add `--submit` only on Charlie's say-so, since it creates and submits the review submission. Bump `MARKETING_VERSION` and each `CURRENT_PROJECT_VERSION` in `project.yml` first (macOS and iOS build numbers run independently), `xcodegen generate`, commit, tag `vX.Y.Z`. The CLI (`cli-vX.Y.Z` GitHub release + Homebrew tap formula) and the MCP server (npm + registry) are separate release rituals with their own version numbers. Build-number history: 3.4.0 shipped macOS 18 / iOS 14; 3.5.0 was submitted as macOS 19 / iOS 15. `build/ExportOptions-upload.plist` lives in the gitignored `build/`; if it is missing, recreate it (method `app-store-connect`, destination `upload`, automatic signing, team `2CTUXD4C44`, `manageAppVersionAndBuildNumber` false). An upload interrupted by the laptop sleeping hangs; kill it and re-run only the export from the existing archive (2026-10-18). `Scripts/build-dmg.sh` still works but no DMG has been cut since 3.2.1; the README links the App Store.

### Who submits to App Review

> **Superseded 2026-12-01** (Claude Code, CLAUDE.md audit; decided-by-user 2026-12-01 that App Store guidance lives in one place): who submits and the review-submission calls are in the `app-store-release` skill and `~/projects/APP_STORE_RELEASE.md`, and the session-start status check is the `~/.claude/hooks/asc-status.py` SessionStart hook. Kept as history.


> **Author:** Claude Code (coder, written from an `sf` session) · **Date:** 2026-09-21 · **Status:** the permission is decided-by-user (Charlie's words, quoted; he asked that day for it to be recorded in every app we have submitted to the App Store); the mechanics note is proposed-by-agent.

Charlie, 2026-09-21, for all DGR Labs app projects (also in the workspace `CLAUDE.md` and as an `autoMode.allow` rule in `~/.claude/settings.json`): "Standing permission: in my app projects, the project's agent may submit a version to App Review through the App Store Connect API once I've told it in that session to submit that version. It never resubmits after a rejection without asking me."

Mechanics, as run for Flip Flap 1.2 that day and as `overflight/docs/release-sync.md` records them: check `/v1/apps/6759073631/reviewSubmissions` for an open submission, then `POST /v1/reviewSubmissions` (one per platform the version ships on; here `MAC_OS` and `IOS`), `POST /v1/reviewSubmissionItems` with the version, and `PATCH` the submission with `submitted: true`; expect `WAITING_FOR_REVIEW`. A new version does not inherit `promotionalText`, so copy it from the previous version before submitting. App Store Connect app id `6759073631`. `Scripts/asc_prepare_version.py --submit` (see "Releasing" above) makes these calls for this project. Read `../APP_STORE_REJECTIONS.md` first, and update this file's status line after submitting.

The shared release guide for all our apps (order of the work, each project's recipe, App Store Connect gotchas) is `../APP_STORE_RELEASE.md`, approved by Charlie 2026-09-21; read it when cutting a build, and add to it when a release teaches us something new.

### 3.6.0 run notes

> **Author:** Claude Code (coder) · **Date:** 2026-11-15 · **Status:** proposed-by-agent (what happened)

- `asc_prepare_version.py --submit` hit the age-rating `socialMedia` 409 (the tminus gotcha in `../APP_STORE_RELEASE.md`). I answered it with `PATCH /v1/ageRatingDeclarations/<PREPARE_FOR_SUBMISSION appInfo id>` `{"socialMedia": false}`; Bezelbub has no social feed. The macOS version then went in on a leftover empty review submission. A second empty MAC_OS submission (`bba72353-…`) refused `canceled: true` with 409 and was left in place.
- The script doesn't set promotional text or the description; I patched both on each version's en-US localization by hand. The live description had drifted from `APP_STORE_METADATA.md` (still "38+ DEVICE MODELS").
