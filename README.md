# Salary Counter

A small native macOS widget that turns your workday earnings into little wins.
Built with SwiftUI + AppKit. Local only; no accounts, backend, or analytics.

[Download v1.0.0](https://github.com/HR2AY/salary_counter/releases/tag/v1.0.0)

<p>
  <img src="Screenshots/light-expanded.png" width="350" alt="Floating earnings widget" />
  <img src="Screenshots/route-dark.png" width="300" alt="Full metro-style achievement route" />
</p>

## What it does

- A draggable, always-on-top widget that stays out of your keyboard focus.
- Live take-home earnings based on your workweek, shift, and unpaid breaks.
- Collectible product milestones with transparent illustrated stickers.
- A full metro-style route: expand it with the arrow between work status and hourly pay. A large NOW circle marks your current earnings.
- Editable products in CSV. Same-price products unlock together.
- Light/dark appearance, compact capsule, and a replayable demo mode.

## Download & run

Download the **macOS arm64 DMG** or **application ZIP** from [Releases](https://github.com/HR2AY/salary_counter/releases).
Open the DMG and drag the app into Applications, or unzip the application.
The application bundle is currently named `PaycheckQuest.app`; the widget itself has no app-name header.

**Requirements:** Apple Silicon Mac, macOS 14 or newer.
This is an **ad-hoc signed, non-notarized developer preview**, not a Developer ID-signed distribution.
macOS may block a download on another computer. Intel Macs are not supported by this build.

Use the dollar-circle menu bar icon for Settings, Show/Hide Widget, product reload, Demo, and Quit.
Click the bottom-center chevron to show or hide all milestones.

## How earnings work

Defaults: **$25/hour after tax**, Monday–Friday, 9 AM–5 PM, with an unpaid noon–1 PM break.
The full default workday earns $175. No tax estimation is performed.

Earnings are recalculated from scheduled intervals, including time while the app is closed or your Mac is asleep.
Changing the schedule or hourly rate recalculates the entire current day.
The time zone saved on first launch defines the day. Earnings reset at local midnight; there is no history ledger.
Overnight shifts are not supported. Milestones do not subtract money, and an unreachable goal is marked “Beyond today’s shift.”

## Products & artwork

The active CSV is at `~/Library/Application Support/PaycheckQuest/products.csv`.
Reveal it from the menu bar, edit it, then choose **Reload Products**. See [PRODUCTS.md](PRODUCTS.md).
Prices are illustrative values supplied for this prototype, not live market prices or purchase offers.

Original transparent stickers, generation prompts, and web references are included in [Resources](Resources/IMAGE-SOURCES.md).
Product and brand names identify the milestones; this app is not affiliated with those brands.

[Sticker catalog](Sticker-Catalog.png) · [Five-second component demo](Demo.mov)

## Build & test

Open `PaycheckQuest.xcodeproj` and select the `PaycheckQuest` scheme, or run:

```sh
make build
make test
make run
```

Building requires Xcode with a macOS SDK and Swift 5.9+; the current release was built with Xcode 27.2.
Quit the running app before replacing its bundle. No third-party runtime dependencies are required.
Core tests run through the included Swift Package; the Xcode target builds the UI app.

[Validation and known limits](VALIDATION.md) · [Development notes in Chinese](docs/DEVELOPMENT.zh-CN.md)
