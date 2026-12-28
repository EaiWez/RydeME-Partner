# RydeMe v0.6.2

[Manual ZIP](RydeMe.v0.6.2.zip) · [SHA256SUMS.txt](SHA256SUMS.txt) · [Driver guide](../../README.md#driver-guide) · [Verification and UAT](../../../docs/testing/0.6.2-uat.md)

Windows · GTA VI 1.0.2.1 · [Full VISE 1.0.0 runner](https://github.com/letilav0/VISE/releases/tag/v1.0.0) required separately

## What's changed

- **Quick Phone Access** opens RydeME when you open the phone online. Press Back from RydeME Home to use the native menu until you close the phone. Offline access stays the same. The shortcut defaults on and remembers your choice. To turn it off, end your shift and go to **Settings → Configuration → Quick Phone Access**. Thanks for the suggestion in [#8](https://github.com/diskondire/RydeME-Partner/issues/8).
- **Vehicle eligibility** now includes the Aleutian and Cavalcade XL in the larger SUV and MPV category. Regular bookings still carry up to three passengers. RydeVans remains a separate Shuttle service for four or five riders. See [#3](https://github.com/diskondire/RydeME-Partner/issues/3).
- **Career reset** verifies that booking preferences and ride types were reset with the career. If saving fails, RydeME attempts to restore the previous records and blocks paid work if recovery cannot be verified.
- **Phone and HUD** agree on Group boarding progress. Ride Types explains why RydeVans is unavailable. Activity and receipts follow the game's distance units. Safety, benefits and keyboard instructions are clearer.

## Manual installation or upgrade

1. Download **RydeMe.v0.6.2.zip** and **SHA256SUMS.txt** from the [release assets](https://github.com/diskondire/RydeME-Partner/releases/tag/v0.6.2). The automatic source archives are for development. No installer is required.
2. Run `Get-FileHash -Algorithm SHA256 -LiteralPath '.\RydeMe.v0.6.2.zip'` in PowerShell. Compare the result with the checksum file before extracting to a temporary folder.
3. Close the game, launcher and any settings watcher. Back up your entire `scripts` folder including hidden files, profiles and story saves.
4. Merge the extracted `scripts` folder into the game root containing `vise-bundle.json`. Overwrite only matching RydeME files. Keep `scripts/.data`, custom configuration, shared libraries and other mods. Avoid creating a nested `scripts/scripts` folder.
5. Start the game and check `vise.log` for `v0.6.2 loaded`. Confirm your driver, balance and preferences before going online.

## Rollback

Close the game and restore the previous RydeME runtime files from your backup. The file list is unchanged from v0.6.1. Keep current saves, settings and player data. For a fresh install, remove only unchanged files introduced by this package.
