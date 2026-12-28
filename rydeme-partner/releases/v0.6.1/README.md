# RydeMe v0.6.1

[Manual ZIP](RydeMe%20v0.6.1.zip) · [SHA256SUMS.txt](SHA256SUMS.txt) · [Driver guide](../../README.md#rydevans) · [Verification](../../../docs/testing/0.6.1-release.md)

Windows · GTA VI 1.0.2.1 · [Full VISE 1.0.0 runner](https://github.com/letilav0/VISE/releases/tag/v1.0.0) required separately

RydeVans brings four or five passengers to the Vapid Shuttle. Enable Group, then select RydeVans in Ride Types while offline. Citywide pickups use checked routes. Look for hotel and airport transfers, a longer pickup allowance, the active ride screen and clearer pickup cancellation messages.

## Install or upgrade

1. Download the manual ZIP and checksum. GitHub also offers automatically generated source archives. Choose the RydeMe ZIP under release assets.
2. Run `Get-FileHash -Algorithm SHA256 -LiteralPath '.\RydeMe v0.6.1.zip'` in PowerShell, substituting your download name. Compare the result with `SHA256SUMS.txt`. Stop if the digest differs.
3. Extract to a temporary folder. Close the game, launcher and any settings watcher. Back up your full `scripts` folder including hidden files, profiles and story saves.
4. Merge the extracted `scripts` folder into the game root containing `vise-bundle.json`. Allow matching Partner files to be overwritten. Keep the existing `scripts` folder, `.data`, configuration, shared libraries and other mods. There should be one `scripts/rdyeme_partner.luau` and no nested `scripts/scripts`.
5. The 0.5.6 package included `scripts/lib/rydeme/locations/survey.luau`. The new runtime does not use it. If you want to archive the old copy, move it outside the game only if its SHA-256 is `b650197641d6b5c0416614ede0c7d6469c73a1dce65682c9e15cab10dc31b924`. Leave customized and separate survey installations alone.
6. Check `vise.log` for `v0.6.1 loaded` and verify the driver, balance and preferences before going online.

The ZIP contains 77 Luau files, 11 images and three license notices. It excludes installers, generated profiles, editable settings, saves, Coordinate Suite, private survey data and development tools. Back up `scripts/.data/rdyeme_partner.json` and `scripts/.data/rdyeme_drivers.json` along with your story saves. Keep private data off public issue trackers.

## Rollback

Close the game and watcher. Preserve the latest player data. Restore just the prior Partner runtime files from the backup. For an upgrade from [0.5.6](../v0.5.6/), the only new path is `scripts/lib/rydeme/vans/control.luau`. Remove it only if it came from this ZIP. Restore the archived survey module if applicable. Keep current settings, profiles and saves. For a fresh install, remove only files introduced by this ZIP that are still unchanged. Check the loaded version after restarting.

## Known limitations

The offer mix varies by road connectivity, rating, distance limits and recent offers. Immediate return boarding remains deferred. Native testing covered earlier builds. The final balance has offline coverage only. If a payment shows **Unconfirmed**, preserve the save and compare the bank balance and receipt before driving again.
