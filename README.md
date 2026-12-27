<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.svg">
    <img alt="Put your Mac on a leash" src=".github/assets/banner-light.svg" width="100%">
  </picture>
</p>

# Leash

Leash shows which apps use your hotspot or data plan, from your Mac's menu bar. It splits the plan into a share for each day and stops the apps you didn't allow.

<p align="center">
  <img alt="The Leash window and menu bar view, with 400 MB left for today and the data each app used" src=".github/assets/app.webp" width="100%">
</p>

## Features

- A share of your plan for each day, based on how much data you have left
- Data use for each app, by day and by hour
- New apps blocked until you allow them, or only counted
- Daily limits per app and extra data for today
- Separate rules for each plan
- Alerts for blocked apps, limits and renewals

## Installation

1. Download [Leash.dmg](https://github.com/SectionTN/leash/releases/latest/download/Leash.dmg).
2. Open it and drag Leash to **Applications**.
3. Open Leash from **Applications** and follow the setup checklist. Setup asks you to allow the network filter.

Requirements:

- macOS 15 or later
- A Mac with Apple silicon

## Usage

Connect to your metered network and choose **Add Data Plan**. Enter the plan size, renewal period, start date and any data you've already used. Choose which apps can connect.

Open **History** to see usage by day or hour. Export a CSV to compare measured traffic with your bill.

Leash stores usage on your Mac. Read the [privacy policy](https://sectiontn.github.io/leash/privacy/).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) to build the preview, run the tests and check your changes.

## License

MIT

---

<p align="center">Made by <a href="https://github.com/SectionTN">SectionTN</a></p>
