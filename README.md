# ClearCents

A private, offline budget and debt-payoff app for iPhone, built with Swift and SwiftUI.

- Capture spending and income by typing plain text, such as `Coffee 6.50` or `Paycheque 2400`. Nothing counts until you confirm it.
- Track 30 days of real spending and reconcile it against your plan.
- Plan debt payoff with avalanche and snowball comparisons.
- Everything stays on your iPhone. There is no server, no analytics and no AI service.

Design, database schema and roadmap: **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**

## Status

Phase 1 of 7: architecture, SQLite schema and migrations, validated models, and the app shell with five tabs and Settings. Feature screens arrive in later phases.

## Requirements

- Mac with **Xcode 16 or later**
- iOS 17+ (Simulator or an iPhone)

## Run it

1. Open `ClearCents.xcodeproj`.
2. Wait for Xcode to fetch the one dependency, GRDB (shown under *Package Dependencies*).
3. Pick an iPhone simulator and press **⌘R**.

To run it on your own iPhone, select the **ClearCents** target › *Signing & Capabilities*, choose your Team (a free Apple ID works), and change the bundle identifier if Xcode reports it is taken.

## Test it

- In Xcode: **⌘U** runs the ClearCentsKit test suite.
- In Terminal:

  ```bash
  cd ClearCentsKit
  swift test
  ```

In a Debug build, **Settings › Developer › Load Sample Data** fills an empty database with a sample household.

## Layout

```
ClearCents/       SwiftUI app: screens only
ClearCentsKit/    Swift package: money maths, dates, models, SQLite (GRDB), tests
docs/             Architecture
```
