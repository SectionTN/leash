# Local checks

Run these commands from the repository root with Xcode 26 or later. The tests and preview run without installing the network filter.

## Test the core and build the preview

```sh
swift test --package-path LeashCore
scripts/build-preview.sh
```

The build checks the sample usage totals and creates `build/Leash Preview.app`. This copy has its own preferences and no system extension. Each launch starts with fresh sample plans.

## Check the plan window

Quit any running copy of Leash Preview. Start the smaller window in Dark Mode and keep its process ID in the same terminal. The preview reopens at the size you left it, so the first command clears that size.

```sh
defaults delete me.sectiontn.leash.preview "NSWindow Frame main"
"build/Leash Preview.app/Contents/MacOS/Leash" -LeashDemoScreen other -LeashDemoSmall -LeashDemoDark &
previewPID=$!
```

Wait for **Home router** to appear and close any sheets. The [layout check](scripts/check-preview-layout.swift) needs Accessibility permission for your terminal. It reads the preview window without taking screenshots or sending input.

```sh
swift scripts/check-preview-layout.swift "$previewPID" 760x520
```

The last argument is the size the window has to have, and you can leave it out. Select **iPhone hotspot** and run the check again. It checks that the scene fills the top of the window, that its figures fit below the toolbar without covering each other, and that the filters, column headers and app count fit under it. Hide the sidebar and add `nosidebar` to check the wider page. Check the sort arrows and long names by eye.

Quit the preview and open a saved plan with Leash off.

```sh
"build/Leash Preview.app/Contents/MacOS/Leash" -LeashDemoScreen off -LeashDemoSmall &
previewPID=$!
```

Wait for **Leash is off**. Run the check at the smallest window size and again after widening the window. The title, its sentence and **Turn On Leash** must stay on the scene, below the toolbar. The sidebar and app count must fit inside the window.

```sh
swift scripts/check-preview-layout.swift "$previewPID" off
```

Quit the preview between launches. Use `-LeashDemoLight` for light mode or omit the appearance option to follow macOS. Other values for `-LeashDemoScreen` include `setup`, `plans`, `edit`, `add`, `history`, `hours`, `settings`, `appearance` and `notifications`.

Add `-LeashDemoState` to choose how the sample day stands. Without it the preview shows `room`, a day with data left, or `off` with `-LeashDemoScreen off`. The other values are `low`, `spent`, `over`, `paused`, `countOnly`, `firstUse`, `long`, `noPlan`, `offline`, `off`, `unreachable` and `setupNeeded`. `long` has a long plan name and the longest figures.

Add `-LeashDemoSize` with a width and a height, such as `760x950`, to open the window at any size. `760x660`, `760x950` and `860x950` are narrow for their height, where the main number is the first to run out of room.

Add `-LeashDemoDays` with a number from 1 to 365 to change how long the periods of **iPhone hotspot** are. The plan then also has an earlier period to go back to in History. Add `-LeashDemoHistory` with `empty`, `slow`, `failed` or `unsupported` to see History while its hours are missing, or while a read takes six seconds. `empty` needs `-LeashDemoState firstUse`. Add `-LeashDemoCorrected` for a period with 2 GB added to match the carrier.

```sh
"build/Leash Preview.app/Contents/MacOS/Leash" -LeashDemoScreen history -LeashDemoDays 365
```

Add `-LeashDemoRoom` with a height in points to see the popover as on a smaller screen. `525` is the room on a screen 665 points tall and `660` on one of 800. Content that needs more scrolls, and the buttons under it stay in place.

```sh
"build/Leash Preview.app/Contents/MacOS/Leash" -LeashDemoState spent -LeashDemoRoom 525
```

Setup opens at its third step. Add `-LeashDemoSetup` to open it anywhere else: `welcome`, `checkFailed`, `installing`, `stillWaiting`, `restart`, `wrongFolder`, `failed`, `recovery`, `declined`, `connecting`, `unidentified` or `owned`. The states `setupNeeded`, `unreachable` and `offline` of `-LeashDemoState` give the other steps. From `welcome`, **Install** goes on to the wait for System Settings.

```sh
"build/Leash Preview.app/Contents/MacOS/Leash" -LeashDemoScreen setup -LeashDemoSetup welcome
```

The welcome plays once when its window opens. Add `-LeashDemoWelcome` with a time in seconds, such as `1.4`, to hold it there. Add `-LeashDemoSaveFails` to see what a plan or an app choice that can't be saved shows.

`-LeashDemoRoom` also stands for the usable height of the screen. Under 710, setup says the plan's daily amount in words instead of on a card. Setup moves up when a step would run past that height, and the fields of the `add` and `edit` sheets scroll so their buttons stay in place. Add `-LeashDemoApps` with a number up to 8 for a longer list of open apps on the page after a new plan.

To check the warning when packet counting stops, launch the preview with sample traffic.

```sh
"build/Leash Preview.app/Contents/MacOS/Leash" -LeashDemoScreen plans -LeashDemoStatistics
```

Check for an incomplete usage warning beside the app count at the bottom of the window. Open Leash Preview from the menu bar and select **Try Again**. Both warnings should disappear. This simulates recovery without changing the Mac's network settings.

## See every screen on macOS 15 and 26

On each pull request, CI opens every screen of the preview on macOS 15 and macOS 26. The job fails when Leash quits by itself. The pictures stay on the page of the run for a week, as `screens-macos-15` and `screens-macos-26`. [The script](scripts/open-preview.sh) saves pictures of the whole screen, so run it only on a Mac that shows nothing private.

## Check the update controls

Build the preview from the direct download build, then launch it with a waiting update:

```sh
scripts/build-preview.sh --direct
"build/Leash Preview.app/Contents/MacOS/Leash" -LeashDemoScreen settings -LeashDemoUpdate
```

Check the two update switches in General settings, **Acknowledgments…** below the privacy policy, and **Check for Updates…** in the app menu. Open Leash Preview from the menu bar to see the **Leash 1.1 is available** banner and the menu item under the More button. The preview never starts the updater, so it doesn't make network requests. To go back to the App Store build, run `scripts/build-preview.sh` without `--direct`.

## Check signing settings

```sh
swift scripts/check-signing.swift
```

The [settings check](scripts/check-signing.swift) reads the Debug, Release, Debug-Direct and Release-Direct settings for both targets. It checks bundle IDs, entitlement files, the sandbox, app group, Mach service name and permissions. It reports when the project has no development team.

If you have development profiles, put `App.provisionprofile` and `Filter.provisionprofile` in the ignored `Config/profiles` directory. Run the check with that directory to compare the teams, app IDs, expiration dates, capabilities and allowed signing certificates.

```sh
swift scripts/check-signing.swift --profiles Config/profiles
```

The check leaves the keychain and signing settings alone. A shared certificate in the profiles does not confirm that the signing identity is available on this Mac.

## Inspect an unsigned archive

Archive the App Store build and check it:

```sh
xcodebuild -project Leash.xcodeproj -scheme Leash -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/dd -onlyUsePackageVersionsFromResolvedFile \
  -archivePath build/Leash.xcarchive CODE_SIGNING_ALLOWED=NO archive
scripts/check-release.sh --store build/Leash.xcarchive/Products/Applications/Leash.app
```

The [archive check](scripts/check-release.sh) inspects both executables, versions, extension providers, the Mach service name, icon and privacy files. It runs without opening the app. With `--store`, the default, it also fails when the app contains or links Sparkle or has updater settings. A signed build still needs signature checks and a separate test of the installed extension.

The direct download build uses the `Release-Direct` configuration. Its check requires Sparkle's two update services, the feed address and a public signing key:

```sh
xcodebuild -project Leash.xcodeproj -scheme Leash -configuration Release-Direct \
  -destination 'generic/platform=macOS' -derivedDataPath build/dd -onlyUsePackageVersionsFromResolvedFile \
  -archivePath build/Leash-Direct.xcarchive CODE_SIGNING_ALLOWED=NO archive
scripts/check-release.sh --direct build/Leash-Direct.xcarchive/Products/Applications/Leash.app
```

`-onlyUsePackageVersionsFromResolvedFile` builds with the Sparkle version pinned in `Package.resolved`.

## Build the DMG

You need a Developer ID Application certificate in your keychain and two Developer ID profiles for its team. Name them `DeveloperID-App.provisionprofile` and `DeveloperID-Filter.provisionprofile`, and put them in `Config/profiles`. Install [dmgbuild](https://github.com/dmgbuild/dmgbuild) with `uv tool install dmgbuild`. It lays out the installer window. Apple checks the app and the DMG, so the script also needs an App Store Connect API key:

```sh
NOTARY_KEY=path/to/AuthKey.p8 NOTARY_KEY_ID=<key ID> NOTARY_ISSUER=<issuer ID> scripts/build-dmg.sh
```

[The script](scripts/build-dmg.sh) signs the app, checks the signature of every program inside it, and uploads the app and then the DMG to Apple's notary service. It prints the path of the finished DMG. It doesn't install or publish anything.

To change the installer window, edit `background.svg` or `volume.svg` in `scripts/dmg`, then draw the pictures again. If you move a picture's place for an icon, change `settings.py` to match. `scripts/package-dmg.sh` makes an unsigned DMG from an app you already have:

```sh
swift scripts/dmg/render.swift
scripts/package-dmg.sh path/to/Leash.app build/Leash.dmg
```

## Publish an update

Installed copies from the DMG read `https://sectiontn.github.io/leash/appcast.xml`. The feed is signed with Sparkle's private key, and Leash refuses a feed or a DMG signed with another one. Raise the build in `Config/Leash.xcconfig`, build the DMG, write the release notes in a Markdown file, then write the feed:

```sh
SPARKLE_KEY=path/to/sparkle.key scripts/build-feed.sh path/to/Leash.dmg notes.md v1.0
```

Upload the `Leash.dmg` it names to the GitHub release first. Then merge `site/appcast.xml` into `main`, which deploys it with the website. Don't edit the feed by hand, because that breaks its signature.

## Build settings and updater files

Change build settings in the `Config` xcconfig files. Set the version and build in `Config/Leash.xcconfig`, which every configuration reads. Xcode's General tab and build settings editor write into the project file instead, and the [project check](scripts/check-project.sh) then fails. Put updater code in files named `App/Sparkle*.swift`, inside `#if DIRECT`, because the App Store configurations leave out only those files. Run the check before you commit:

```sh
scripts/check-project.sh
```
