# Vercel Status

**[Download the latest release](https://github.com/ten1seven/vercel-status-app/releases/latest/download/VercelStatus.zip)** · [Website](https://ten1seven.github.io/vercel-status-app/)

An unofficial macOS menu bar app that shows the state of your Vercel account at a glance:

- **Usage gauge in the menu bar**: a small progress bar (plus optional percentage) tracking how much of your monthly usage credit you've consumed this billing period. It turns into a warning sign once the limit is exceeded or Vercel has a major incident.
- **Usage** in the dropdown: large gauges for the $20 Pro monthly credit and your spend-management limit with "resets in" countdowns, the amount due so far, and per-service bars (Hobby teams see each resource against its included allotment).
- **Pace and projection**: a tick on the credit bar marks where even spending would be, and a line below projects the cycle total from billed days (billing posts about a day late), as a range between the cycle average and the last three days. It shows the daily rate, the date the credit would run out, and last cycle's total. When even the slower rate runs past the credit, a message is posted.
- **Movers**: services whose daily spend changed sharply against the last week of the previous cycle (new, at least 1.75× faster, or down by half or more), and fixed daily costs large enough to matter, each with a short tip. Last cycle's daily totals are fetched once per cycle and cached.
- **Traffic and errors** for the selected project (needs Vercel Observability): requests, 5xx errors and error rate over a rolling 24 hours, with an hourly chart that puts errors on their own scale so a handful stays visible next to thousands of requests. A sustained 5xx rate (at least 2% and 10 errors over the last two hours) posts a message. Refreshed at most every five minutes; the section hides itself if Observability isn't available for the scope.
- **Deployment status** of a selected project: latest production deployment (state, commit, branch, author, build time) plus recent preview deployments, with links to visit or inspect.
- **Shareable usage image**: the share button in the Usage section renders the cycle's stats as a dark 1440px-wide PNG card (credit gauge, on-demand charges, days remaining, top services) that you can save to Downloads or copy to the clipboard.
- **Messages**: active Vercel platform incidents and scheduled maintenance, usage warnings at 75% and over, account restrictions, failed deployments for the selected project, and any API errors.
- Optional macOS notifications when a production deployment finishes or fails, and launch at login.
- **Updates**: Sparkle checks the appcast on the website once a day and installs updates signed with the project's key. A banner in the menu says when one is waiting; Settings has Check for Updates… and the daily-check toggle.

Built with SwiftUI (`MenuBarExtra`) for macOS 14+, universal (Apple silicon and Intel). The only dependency is [Sparkle](https://sparkle-project.org) for updates.

Not made by, endorsed by or affiliated with Vercel Inc.

## Install

Download `VercelStatus.zip` from the [latest release](https://github.com/ten1seven/vercel-status-app/releases/latest), unzip it, drag Vercel Status to Applications and open it. It's signed with a Developer ID and notarized by Apple. Then follow [Setup](#setup).

## Requirements

- macOS 14 Sonoma or later
- Xcode 15 or later
- [xcodegen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) to generate the Xcode project

## Build and run

```bash
xcodegen generate
xcodebuild -project VercelStatus.xcodeproj -scheme VercelStatus -configuration Release -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Release/VercelStatus.app
```

Or open `VercelStatus.xcodeproj` in Xcode and press Run.

### Local packaged copy

`scripts/package.sh` builds a Release copy into `dist/` and zips it, signed with the Apple Development certificate, for local installs. Debug builds and copies run from DerivedData never update themselves.

## Releasing

`scripts/release.sh 1.0.1` bumps the version in `project.yml` (and commits it), builds a universal Release, signs it with Developer ID and hardened runtime (Sparkle's helpers inside out, then the app), notarizes and staples it, checks it with Gatekeeper, and signs the zip for Sparkle. It needs the Developer ID certificate, the `notarytool-profile` notary credential and the Sparkle key (keychain account `vercel-status`) on this Mac. `--dry-run` builds and signs the current version without notarizing or committing.

Then add an `<item>` to `docs/appcast.xml` with the printed `edSignature` and `length`, tag the version, upload `build/release/VercelStatus.zip` to a GitHub release with that tag, and push `main`, in that order so the appcast never points at a missing zip. The website (`docs/`, on GitHub Pages) reads the newest version from the appcast. Its screenshots come from `--snapshot` (`menu-full.png` and `usage-card.png`), and `swift scripts/render-og.swift` re-renders its social preview image.

The Sparkle private key lives only in this Mac's login keychain. Back it up (`generate_keys --account vercel-status -x key.txt`, from `build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin`) and keep it somewhere safe: without it, installed copies can't be updated.

### Code signing

`project.yml` signs with an Apple Development certificate for team `7G49Y875S8`. A real certificate matters here: the Keychain grants access to the stored token based on the app's signing identity, and an ad-hoc signature changes on every build, which makes the token unreadable until you paste it again. If you build on a machine with a different team, change `DEVELOPMENT_TEAM` (find yours with `security find-identity -v -p codesigning`, then read the `OU=` field of the certificate; the ID shown in the certificate's name is not the team ID).

"Launch at login" points at the app's location on disk, so enable it from a copy in `/Applications`, not from the build folder.

### Previewing the UI without a token

The app can render its views with sample data to PNG files, which is handy for checking layout changes:

```bash
build/DerivedData/Build/Products/Debug/VercelStatus.app/Contents/MacOS/VercelStatus --snapshot /tmp/vercel-status-snapshots

Snapshot mode uses a scratch `UserDefaults` suite, so the sample team and project it loads never overwrite the app's real settings.
```

This writes `menu.png`, `menu-full.png` (the whole menu without the sample's refresh errors, for the website), `menubar-label.png`, `settings.png`, `usage-card.png` (the shareable image), `pace-states.png` and `menu-no-token.png`, then exits.

To debug usage numbers, `--dump-usage <dir>` writes the raw team, user, contract-commitment, and 45-day charge responses for the selected scope to files using the token already in the Keychain (the token itself is not written):

```bash
build/DerivedData/Build/Products/Debug/VercelStatus.app/Contents/MacOS/VercelStatus --dump-usage /tmp/vercel-status-dump
```

## Setup

1. Create an access token at <https://vercel.com/account/tokens>. Scope it to the team you want to watch, or to your whole account.
2. Click the triangle in the menu bar, open **Settings…**, and paste the token. It is stored in the macOS Keychain, never in plain text.
3. Pick the **account or team** scope and the **project** to track.
4. Under **Usage limits**, confirm the monthly credit ($20 on Pro) and set the spend limit to match your Spend Management threshold in Vercel (defaults to $200). Either can be set to 0 to hide its gauge.

## Vercel API endpoints used

| Feature | Endpoint |
| --- | --- |
| Account | `GET /v2/user` |
| Teams | `GET /v2/teams` |
| Projects | `GET /v10/projects?teamId=` |
| Deployments | `GET /v7/deployments?projectId=&target=production&limit=1` and `limit=8` |
| Usage | `GET /v1/billing/charges?teamId=&from=&to=` (FOCUS v1.3 JSONL) |
| Billing cycle | `GET /v1/billing/contract-commitments?teamId=`, then the team's billing period, then fee/credit rows in the charges |
| Traffic | `POST /v2/observability/query` with `vercel.request.count` grouped by `http_status`, hourly, scope `{"type":"project","ownerId":…,"projectIds":[…]}` |
| Platform status | `https://www.vercel-status.com/api/v2/summary.json` (public Statuspage API) |

### Limitations worth knowing

- **Usage is team-scoped.** Vercel's billing charges endpoint only works for a team, and only for roles that can see billing (Owner, Member, Developer, Security, Billing, Enterprise Viewer). Personal scope shows a note instead. If your token or role can't read billing, the app says so rather than failing.
- **Limits are configured, not fetched.** Vercel doesn't expose the credit or spend-management thresholds through the API, so the app uses the documented $20 Pro credit and the $200 default alert, both editable in Settings. Usage value is the sum of `EffectiveCost` over `Usage` rows, excluding rows whose `ServiceCategory` is "Subscription Licenses" (the Pro fee and seats are amortized daily as usage rows but the dashboard doesn't count them against the credit). That matches the "Included Credit" figure on the dashboard's Usage page. On-demand charges are whatever exceeds the credit.
- **Billing cycles follow your subscription date, not the calendar month.** The dashboard's "N days remaining in cycle" counts to your renewal date. The app resolves the cycle from the contract-commitments endpoint, an undocumented `billing.period` on the team if present, or the period of the platform-fee and credit rows in recent charges. If none of those work it falls back to the calendar month and flags "cycle not detected"; pick the start day under Settings → Usage limits in that case.
- **The Observability query API is undocumented.** It appears in Vercel's OpenAPI spec without a description, and the scope shape was confirmed against the live API. It may change. Requests returning 402, 403 or 404 hide the Traffic section and are retried hourly.
- **Dashboard notifications are not exposed by the REST API.** Vercel has no public endpoint for the bell-icon inbox, so the Messages section is built from the public status page, account flags returned by `/v2/user`, and failed deployments of the selected project.
- The app polls every 60 seconds by default (configurable), and every 10 seconds while a build is in progress. Usage, the account and the project list change slowly, so those are fetched at most every 15 minutes; the refresh button fetches everything.

### App icon

The icon is generated, not drawn by hand. `scripts/render-icon.swift` draws the 1024px artwork with CoreGraphics (dark rounded square, white triangle, green usage bar); the asset catalog sizes were produced from it with `sips`. To change the icon, edit the script, then:

```bash
swiftc -O -o /tmp/render-icon scripts/render-icon.swift && /tmp/render-icon /tmp/icon-1024.png
```

and resize `/tmp/icon-1024.png` into `VercelStatus/Assets.xcassets/AppIcon.appiconset/` at 16, 32, 64, 128, 256, 512, and 1024 pixels.

## Project layout

```
project.yml                 xcodegen spec (generates VercelStatus.xcodeproj)
scripts/package.sh          Builds and zips a Release app into dist/
scripts/release.sh          Developer ID build, notarization and Sparkle signature for a release
scripts/render-icon.swift   Draws the app icon artwork
scripts/render-og.swift     Draws the website's social preview image
docs/                       The website (GitHub Pages) and the Sparkle appcast
VercelStatus/Assets.xcassets  App icon set
VercelStatus/
  VercelStatusApp.swift     App entry: MenuBarExtra + Settings scene
  Models/VercelModels.swift API response models, usage aggregation, message types
  Services/VercelAPI.swift  REST client (bearer auth, error envelope, JSONL parsing)
  Services/StatusPageAPI.swift
  Services/Keychain.swift   Token storage
  Services/Updater.swift    Sparkle auto-updates and the menu's update banner
  Services/NotchbarBridge.swift  Publishes the gauge readout to Notchbar, if it's installed
  State/AppModel.swift      Observable state, polling, notifications, launch at login
  State/Formatting.swift    Date, duration, currency and quantity formatting
  State/Snapshot.swift      --snapshot mode: renders views with sample data to PNG
  State/Diagnostics.swift   --dump-usage mode: saves raw billing responses for debugging
  Views/GaugeViews.swift    Progress bars and the menu bar gauge image
  Views/UsageCardView.swift Shareable usage card and PNG export (save / copy)
  Views/                    Menu, sections, and settings
```
