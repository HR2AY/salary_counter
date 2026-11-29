# Salary Counter

A small native macOS widget that turns your workday earnings into little wins.
Built with SwiftUI + AppKit. Local only; no accounts, backend, or analytics.
When [KuroCat](https://github.com/chanke17/KuroCat) is on screen, the card sits above the cat’s head. Otherwise it stays a floating panel.

[Latest release](https://github.com/HR2AY/salary_counter/releases/latest) · [v1.0.0](https://github.com/HR2AY/salary_counter/releases/tag/v1.0.0)

<p>
  <img src="Screenshots/light-expanded.png" width="350" alt="Floating earnings widget" />
  <img src="Screenshots/route-dark.png" width="300" alt="Full metro-style achievement route" />
</p>

## What it does

- Follows KuroCat’s head while that app is open, and falls back to a draggable, always-on-top panel. Either way it stays out of keyboard focus.
- Live take-home earnings based on your workweek, shift, unpaid breaks, and the pay unit you set.
- Language and currency follow KuroCat: Chinese shows yuan, English shows dollars.
- Collectible product milestones with transparent illustrated stickers.
- A full metro-style route. The arrow on the status row eases it open and shut. A large NOW circle marks your current earnings.
- Editable products in CSV. Same-price products unlock together.
- Light/dark appearance, compact capsule, and a replayable demo mode.

## Download & run

Download the **macOS arm64 DMG** or the **Windows x64** package from [Releases](https://github.com/HR2AY/salary_counter/releases/latest).
On a Mac, open the DMG and drag **PaycheckQuest.app** into Applications. The widget itself has no app-name header.

**Requirements:** Apple Silicon Mac, macOS 14 or newer.
This is an **ad-hoc signed, non-notarized developer preview**, not a Developer ID-signed distribution.
macOS may block a download on another computer. Intel Macs are not supported by this build.

Use the dollar-circle menu bar icon for Settings, Show/Hide Widget, product reload, Demo, and Quit.
Right-click the card and choose **设定工资… / Set Pay…** to change the amount and the counting unit.
Click the arrow on the status row to show or hide all milestones. Collapsed, it points up. Expanded, it points down.

## With KuroCat

The card is a separate app. It reads KuroCat’s window frame and the `KuroCat.Language` preference in `com.chanke.kurocat`. It does not hook the keyboard or change KuroCat’s typing code.

Missing language, or any value other than `en`, means Chinese. `en` means English. This widget notices the preference while it is running. KuroCat itself reloads that preference when it launches.

Chinese amounts use a fixed mid rate of **1 USD = 6.6634 CNY** (2026-11-26). Pay is still stored in US cents, so English mode and unlock times stay on the original prices. Milestone names switch to Chinese, and the route ends at the GTA 6 disc. The two more expensive items remain in the CSV and come back in English.

Collapsed, the card stays about as wide as the cat and hugs its text. Expanded, it widens so the route labels do not collide. The size eases over about 0.6 seconds. Reduce Motion snaps to the final size. If KuroCat is not running, the same card is the floating panel from the screenshots above.

## How earnings work

Defaults: **$25/hour after tax**, Monday–Friday, 9 AM–5 PM, with an unpaid noon–1 PM break.
The full default workday earns $175. No tax estimation is performed.

Right-click **Set Pay** to count per second, minute, hour, day, or month. A day rate is spread across that day’s paid hours. A month rate is spread across the scheduled weekdays. The menu-bar **Settings** window still edits the workweek, breaks, time zone, and an hourly rate; saving it stores the pay unit as per hour.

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
