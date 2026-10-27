# Vercel Status

A macOS menu bar app that shows the state of your Vercel account at a glance:

- **Deployment status** of a selected project: latest production deployment (state, commit, branch, author, build time) plus recent preview deployments, with links to visit or inspect.
- **Usage** for the current billing month: total billed, metered usage cost, and a per-service breakdown (data transfer, function invocations, etc.).
- **Messages**: active Vercel platform incidents and scheduled maintenance, account restrictions, failed deployments for the selected project, and any API errors.
- The menu bar icon reflects the current production deployment (outline while building, warning sign on error) and can show the status text next to it.
- Optional macOS notifications when a production deployment finishes or fails, and launch at login.

Built with SwiftUI (`MenuBarExtra`) for macOS 14+. No third-party dependencies.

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

To keep the app around, copy `VercelStatus.app` into `/Applications` before enabling "Launch at login" (the login item points at the app's location on disk).

## Setup

1. Create an access token at <https://vercel.com/account/tokens>. Scope it to the team you want to watch, or to your whole account.
2. Click the triangle in the menu bar, open **Settings…**, and paste the token. It is stored in the macOS Keychain, never in plain text.
3. Pick the **account or team** scope and the **project** to track.

## Vercel API endpoints used

| Feature | Endpoint |
| --- | --- |
| Account | `GET /v2/user` |
| Teams | `GET /v2/teams` |
| Projects | `GET /v10/projects?teamId=` |
| Deployments | `GET /v7/deployments?projectId=&target=production&limit=1` and `limit=8` |
| Usage | `GET /v1/billing/charges?teamId=&from=&to=` (FOCUS v1.3 JSONL) |
| Platform status | `https://www.vercel-status.com/api/v2/summary.json` (public Statuspage API) |

### Limitations worth knowing

- **Usage is team-scoped.** Vercel's billing charges endpoint only works for a team, and only for roles that can see billing (Owner, Member, Developer, Security, Billing, Enterprise Viewer). Personal scope shows a note instead. If your token or role can't read billing, the app says so rather than failing.
- **Dashboard notifications are not exposed by the REST API.** Vercel has no public endpoint for the bell-icon inbox, so the Messages section is built from the public status page, account flags returned by `/v2/user`, and failed deployments of the selected project.
- The app polls every 60 seconds by default (configurable), and every 10 seconds while a build is in progress.

## Project layout

```
project.yml                 xcodegen spec (generates VercelStatus.xcodeproj)
VercelStatus/
  VercelStatusApp.swift     App entry: MenuBarExtra + Settings scene
  Models/VercelModels.swift API response models, usage aggregation, message types
  Services/VercelAPI.swift  REST client (bearer auth, error envelope, JSONL parsing)
  Services/StatusPageAPI.swift
  Services/Keychain.swift   Token storage
  State/AppModel.swift      Observable state, polling, notifications, launch at login
  State/Formatting.swift    Date, duration, currency and quantity formatting
  Views/                    Menu, sections, and settings
```
