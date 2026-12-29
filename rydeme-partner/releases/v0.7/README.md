# RydeMe v0.7

[Manual ZIP](RydeMe.v0.7.zip) · [SHA-256](SHA256SUMS.txt) · [Driver guide](../../README.md#driver-guide) · [Test record](../../../docs/testing/0.7-uat.md)

Tested on Windows with GTA VI 1.0.2.1 and the [full VISE 1.2.1 runner](https://github.com/letilav0/VISE/releases/tag/v1.2.1). Install the runner separately. The in-game version is v0.7.0.

## Find your next pickup

- Open **RydeME Demand** on the pause map while online. Up to 12 pickup areas can appear at a time. Amber icons show High demand from 1.25×. Orange-red icons show Very high demand from 1.50×. The circles use the game's own shading.
- Check Home for a nearby suggestion. The dispatcher can send a short banner about busy pickup areas or a rain-related increase. Areas can change before you arrive. An accepted quote stays fixed.
- The map and alerts start on. To disable either, go offline and open **Settings → Configuration**. Upgrades respect saved choices.
- If dispatch cannot find a route twice, Home suggests where to move. With alerts enabled, one reminder can follow after at least 90 seconds of active play. This warning is separate from the market rate.
- Release A or Enter when a new offer appears, then press again to respond. A repeated input while holding the button could previously select a new booking.
- Your ride summary shows net pay and deductions in plain language.

## Known limitations

Native circle shading stays grey. Long district labels can clip, and nearby coverage may appear on the minimap. The icons carry the demand colour. Selecting a demand area does not set a GPS route automatically. Compatibility with every map mod is unverified.

A rider can get stuck on the way to the car. In an ordinary group pickup, the ride can continue with the seated passengers after the boarding timeout. The original quote still applies, subject to normal adjustments.

## Manual installation

1. Close GTA VI, the launcher and any settings watcher. Back up your scripts folder, including hidden files, profiles and saves.
2. Download **RydeMe.v0.7.zip** and **SHA256SUMS.txt** from the [release assets](https://github.com/diskondire/RydeME-Partner/releases/tag/v0.7).
3. Run `Get-FileHash -Algorithm SHA256 -LiteralPath '.\RydeMe.v0.7.zip'` in PowerShell. Compare it to the checksum file. Extract the ZIP outside the game folder.
4. Merge the extracted `scripts` folder into your game directory. Replace matching RydeME runtime files only. Keep `scripts/.data`, message templates, custom settings and other mods.
5. Launch the game. Look for `v0.7.0 loaded` in `vise.log` and verify your selected driver and balance before going online.

The verified ZIP contains 103 runtime files. Its SHA-256 is `b18302a6b3e2287a809ba62bb48a9b6eaaaf6b23a1f3bdc7ae248c9c500f6d19`.

## Rollback

Close the game. Restore the previous runtime from your backup. Use the ZIP contents to identify files introduced in v0.7 and remove only unchanged RydeME additions. Preserve current progress, user settings and saves. [Previous manual package](../v0.6.2/).
