# Leash

Leash tracks data use from your Mac's menu bar. It counts downloads and uploads by app on networks you add to a data plan.

## Features

- A daily allowance based on how much data you have left
- Per-app limits and extra data for today
- Separate rules for each plan, including how to handle new apps
- One plan for multiple connections to the same phone or router
- Alerts for blocked apps, limits and renewals
- Daily and hourly usage charts with CSV export

## Installation

1. Download [Leash.dmg](https://github.com/SectionTN/leash/releases/latest/download/Leash.dmg).
2. Open it and drag Leash to **Applications**.
3. Open Leash from **Applications** and follow the setup checklist. Setup asks you to allow the network filter.

Requirements:

- macOS 15 or later
- A Mac with Apple silicon

## Try the preview

Build the preview from the repository root with Xcode 26 or later.

```sh
scripts/build-preview.sh
```

Open `build/Leash Preview.app` on macOS 15 or later. The preview uses sample plans and its own preferences. It runs without the network filter.

## Usage

Connect to your metered network and choose **Add Data Plan**. Enter the plan size, renewal period, start date and any data you've already used. Choose which apps can connect.

Open **History** to see usage by day or hour. Export a CSV to compare measured traffic with your bill. Carrier corrections affect the plan balance and stay out of the export.

Leash stores usage on your Mac. Read the [privacy policy](App/PrivacyPolicy.txt) or open **Settings** and choose **General**.

## Tests

```sh
swift test --package-path LeashCore
```

## Contributing

See [local checks](CONTRIBUTING.md) for the [preview layout check](scripts/check-preview-layout.swift), signing settings and unsigned archive.

## License

MIT

---

<p align="center">Made by <a href="https://github.com/SectionTN">SectionTN</a></p>
