# UI and runtime consistency corrections · 28 December 2026

## Scope and baseline

The owner authorized the fixes after the follow-up audit of [develop 383e3be216a19b846647c3ba7e6bded5798937b2](https://github.com/diskondire/RydeME-Partner/commit/383e3be216a19b846647c3ba7e6bded5798937b2). This is unreleased development work. It follows the [vehicle database correction](vehicle-db-audit-2026-12-28.md) and does not alter the published v0.6.1 package.

The Dundreary Landstalker XL already has size approval and qualifies for RydeLite, RydeGo and RydeXL, subject to live checks. Its Comfort rank does not grant RydePlus or RydePlus XL. No further model promotion is part of this patch.

## Findings and corrections

| Audited inconsistency | Correction | Preserved rule |
| --- | --- | --- |
| A career reset could complete while booking preferences failed to save and returned after reload. | Verify dependent preference and service records with the reset. Restore verified previous records after a failure, or report incomplete recovery and block paid work. | Existing story/profile authority, other-driver data, global settings, unknown fields, game money and normal safety holds. |
| Safety history could report clear while unreadable safety data blocked sign-in. | Add an unavailable safety state and handle it on Home, Career, Safety history, its log view and the HUD. Omit a fabricated countdown and empty-history reassurance. | Unavailable data still blocks normal dispatch; existing recovery polling and Developer isolation remain. |
| A selected but blocked RydeVans card hid the actual reason. | Show the blocked selection and its current repair, Group, rating or seat reason. | Selection remains saved and can still be turned off while offline. |
| Current benefits could advertise a wanted-hold reduction after persistence failure had disabled it. | Report reduction availability separately from membership entitlement. Show the 15-second minimum when it limits the reduction. | Nominal comparison/Developer previews, captured incident tier, longer holds and the existing persistence fallback. |
| The offer card used a general protection label for pickup grace. | Name pickup grace explicitly. | Rating-based grace and membership cancellation allowances remain separate policies. |
| Global Group preference help described only ordinary riders. | Include ordinary 2–3 and RydeVans 4–5 passenger ranges. Align unused preference metadata too. | Ordinary multi-stop rules and one-destination Vans transfers. |
| The phone still showed waiting while the HUD showed Group boarding. | Recognise boarding already underway during the Group waiting phase. | Progressive acquisition/tracker text, single-rider wording and the passenger controller. |
| Activity and receipts ignored the game's imperial preference. | Use one shared distance formatter with the appropriate display precision. | Stored kilometres, route calculations, quoted fares and previous offer rounding. |
| The driver guide said tab switching required a controller. | Document Page Up and Page Down alongside LB and RB. | Existing input handling and shortcut restrictions. |
| Safety instructions mixed automatic-resume wording with a manual go-online step. | Explicitly instruct the driver to go online after the hold. Qualify the base duration for membership reductions. | Suspension expiry does not automatically start a shift. |

## Reset failure handling

Normal resets retain the existing confirmation, active-profile and loaded-save checks. Preference and service records are prepared and read back before the career change is reported as complete. The successful path updates matching in-memory state without another unchecked reset write.

When an operation fails, restoration is verified. A fully restored operation reports **Change not saved. Profile kept.** If restoration cannot be established, the operation reports **Change incomplete. Check storage.** and uses the existing storage-failure block. It does not report ordinary completion.

This is verified failure handling across existing records, not a new database transaction or migration. No persistent transaction marker or storage schema is added. Abrupt process termination between separate storage operations is not certified atomic. An incomplete recovery needs investigation against the owner's known-good backups; do not replay payments or automatically erase stores.

## Validation

The complete local offline workflow passed on the integrated changes. These results use the shipped modules with the existing mocked host; they are not native gameplay acceptance.

| Validation | Result |
| --- | --- |
| Module compilation and complete regression run | 77 modules; 82 suites passed |
| Existing passenger trace verification | All 11 hashes unchanged |
| Coordinated reset fault matrix | 301 checks passed |
| Profile workflow, including failed UI confirmation | 653 checks passed |
| Safety/hold lifecycle | 325 checks passed |
| UI consistency regression | 162 checks passed; phone peak 363 |
| Distance formatting regression | 77 checks passed |
| Existing expanded phone / benefits checks | 507 / 612 checks passed; peaks 473 / 453 |
| RydeVans | 24 isolated cases, offline native-backend guards and RV2 diagnostics passed |
| Source/package inventories | 77 Luau modules, 11 pictures and required notices; five inventory tests passed |
| Synthetic wardrobe checks | 21 Python tests and Luau selector/weight comparison passed |
| Documentation | 133 Markdown files; 1,189 local targets; no errors |
| Rendering | Phone, HUD, Developer and landing comparison gates passed with original ceilings |

The full regression command was `RYDE_TRACE=verify npm test`. The inventory, RydeVans, wardrobe and sprite commands match `.github/workflows/test.yml`. GitHub Actions must be checked against the exact published commit separately.

The focused suites exercise actual modules and renderers with the repository's in-memory host:

- Reset write failures, reload behaviour, preservation and recovery.
- Genuine first-use safety data versus unreadable records, retry/reload behaviour, disabled reductions and Developer isolation.
- Selected RydeVans blockers and the actual offline disable action.
- Independent pickup grace and cancellation allowance states.
- Matching phone/HUD Group boarding status and retained progressive tracker text.
- Metric and imperial Activity, receipt and performance output without rewriting stored distance.
- Unknown safety displays without a zero countdown or false clear history.
- Benefit availability and minimum-duration wording.

The exact preceding commit remains the comparison baseline. Visual pin changes require a frame/text-run review, retention of the existing optimized-versus-glyph comparison and unchanged phone/HUD submission ceilings. Native screenshots and frame-time improvements are not inferred from these offline counts.

### Reviewed visual changes

The matched 50-frame phone captures change 16 text runs across nine frames. Those changes cover distance units, pickup-grace captions and safety guidance. Every non-text draw and every unchanged text run matches the preceding commit byte for byte. Changed text retains its original position, font size, colour, opacity, font and alignment. Two revised captions use the existing glyph fallback instead of their old atlas text.

| Surface | Optimized sprites across captures | Optimized peak | Fallback peak |
| --- | --- | --- | --- |
| Phone | 13,788 | 374 | 465 |
| HUD | 3,389 | 139 | 153 |

The reference phone stream has 16,282 sprites and 13,115 glyphs. Its hash is `358e29890a52e52e0d39ecaaec643c18c5652c1382b5e0c60ce593202ea210be`; the optimized stream hash is `e80fc5bfdca185bd0754a6cda28c3d365c2b63fb37497986d4fd678006d54394`. HUD, Developer and landing pins are unchanged. The strict phone/HUD ceilings remain 480/154; the separate landing missing-artwork peak remains 470.

## Native follow-up and rollback

Offline verification does not establish native storage, phone readability or gameplay acceptance. The next owner-controlled session should check:

1. A selected Shuttle with Group turned off, a repair requirement or an occupied passenger seat: the Ride Types blocker should be clear and the selection should still turn off while offline.
2. Group boarding on phone and HUD, including progressive boarding and the transition into the journey.
3. One trip viewed in Activity and its receipt under each game distance-unit preference.
4. Benefit and safety text at the normal display scale, including a return to driving after a hold.
5. A successful career reset and reload using a backed-up disposable profile. Keep injected storage failures in the offline host.

For a source rollback, the pre-correction development commit is `383e3be216a19b846647c3ba7e6bded5798937b2`. Runtime rollback uses the owner's matching verified backup and source-to-installed-path mapping. Preserve settings and player records; reverting source does not undo an intentionally completed career reset. This cloud validation does not install runtime files, launch the game, merge to main or build a release package.
