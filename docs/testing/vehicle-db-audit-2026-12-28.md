# Vehicle database and service wording audit · 28 December 2026

## Outcome and scope

**Owner-approved development correction; not a new release.** The owner chose XL as a larger-vehicle category while retaining the existing passenger limits. RydeXL and RydePlus XL now use three usable passenger positions, rear passenger door access and the existing model, condition, occupancy and driver gates. Ordinary bookings remain limited to three passengers plus the driver. RydeVans remains a standalone Vapid Shuttle service for four or five passengers, requiring five accessible free passenger seats.

The review started from `develop` and `main` at [c05554f4f3600315dd58d5721089b94d3145ff09](https://github.com/diskondire/RydeME-Partner/commit/c05554f4f3600315dd58d5721089b94d3145ff09), the published v0.6.1 source. This report describes the corrections in the commit containing this file. The published v0.6.1 package and historical test records retain their original behavior.

Coverage includes every vehicle database entry, the service classifier, vehicle inspection and seat allocation boundaries, model examples, Help Centre, Ride Types rate labels, both current READMEs, the current specification, release wording, related issue evidence and the existing offline regression workflow. This is a complete source/catalogue consistency audit for that scope, not a native test of every vehicle.

The [329-row catalogue snapshot](vehicle-db-audit-2026-12-28.csv) records every model hash, name, record type, internal rank, XL size approval, potential services, passenger limit and evidence boundary. It is a dated audit output, not another runtime database.

## Why the original report mattered

[Issue #3](https://github.com/diskondire/RydeME-Partner/issues/3) contains two distinct kinds of evidence:

- The original Cavalcade XL test records natural boarding and exit for interior seats 0–2. Other reported positions either failed natural boarding or placed riders outside the cabin. The recorded test was parked boarding/exit, not a complete chauffeured journey.
- [The Aleutian report](https://github.com/diskondire/RydeME-Partner/issues/3#issuecomment-8147998011) shows a vehicle information panel reporting four seats and a locked RydePlus XL card that recommends the Aleutian while saying “Needs 5 seats.” The screenshot does not independently document every seat's native accessibility.

The old database approved the Aleutian for XL, while the live gate demanded five passenger positions. Under that old capacity definition, removing its XL flag would have aligned the list with the gate. **The owner instead changed the service definition.** The correct resulting action is to retain Aleutian, restore Cavalcade XL as a larger vehicle, and remove the separate five-position XL requirement.

The historical [Session 43 report](0.5.5-dev10-session43.md) also records two Aleutian Group trips with three naturally boarded riders, verified seats, transit and exits. Its baseline was `e4aad3b`, GTA VI 1.0.2.1 and VISE 0.9.10. It supports the ordinary three-passenger use case but is not native acceptance of this development correction.

## Approved service definitions

Passenger counts below exclude the driver. Model classification is only one part of availability.

| Service | Meaning | Booking limit |
| --- | --- | --- |
| RydeBike | Supported passenger motorcycles | 1 passenger |
| RydeLite | Affordable everyday car rides | Up to 3 passengers |
| RydeGo | Standard car rides | Up to 3 passengers |
| RydeXL | Approved larger SUVs and MPVs | Up to 3 passengers |
| RydePlus | Approved premium vehicles | Up to 3 passengers |
| RydePlus XL | Approved premium larger SUVs and MPVs | Up to 3 passengers |
| RydeBlack | Approved executive vehicles | Up to 3 passengers |
| RydeVans | Standalone Vapid Shuttle transfers | 4 or 5 passengers |

Solo, Group and RydePool remain booking structures. RydePool is available on RydeLite, RydeGo and RydeXL; the number of available seats and booking preferences still apply. RydeVans remains selected while offline, requires Group enabled and preserves saved ordinary-service choices.

XL approval is curated. A model's name containing “XL,” its broad native SUV class, or a large raw seat count does not grant approval. Other SUVs, pickups or display-only models are not automatically promoted.

## Corrections made

| Finding | Correction | Preserved boundary |
| --- | --- | --- |
| XL's old five-position gate conflicted with the approved vehicle-size meaning | Removed the unused `xlSeats` setting and used the existing three-position requirement for non-base car tiers | Rear passenger access, at least one accessible free seat, model rank, condition and driver/rating checks |
| Cavalcade XL was excluded under the old capacity interpretation | Restored `xl=true`, retaining Premium rank | Ordinary booking order still excludes unsupported exterior positions |
| Aleutian example and eligibility disagreed | Kept the model and example; its three-position XL eligibility now matches the approved meaning | No fourth/fifth ordinary passenger |
| “Needs 5 seats” omitted the driver/passenger distinction | Current higher-tier requirement says “Needs 3 passenger seats”; rear access message is explicit | No change to native door-count interpretation |
| Guide heading implied unconditional compatibility | “Potential Ride Types,” with live-check wording and the XL passenger limit | Display names do not grant eligibility |
| Examples were independent strings | Each short example now refers to a catalogue model, with regression checks for advertised service membership and matching names | Compact presentation retained |
| Ride Types rounded 0.75 and 1.65 to 0.8 and 1.6 | Exact configured multipliers now render with up to two decimal places; malformed multiplication text replaced by safe ASCII | Actual fare rates and calculations unchanged |
| Driver guide claimed ordinary raw seat IDs were always 0–2 | Described the three supported passenger positions instead | Alternate verified raw mapping remains unchanged |
| Tests fabricated six Aleutian passenger slots | Realistic three-position cases now cover Aleutian/Cavalcade, negative gates and unchanged booking capacity | Positive service coverage retained; shared mock and passenger trace oracles unchanged |

The earlier [terminology research](../research/terminology/README.md) had already identified rate-label rounding. This correction resolves that source finding without rewriting its historical baseline.

## Complete catalogue results

| Structural check | Result |
| --- | ---: |
| Eligibility records | 57 |
| Additional display-name records | 272 |
| Unique model hashes | 329 |
| Duplicate model hashes | 0 |
| Invalid/non-normalized 64-bit model keys | 0 |
| Duplicate eligibility model names | 0 |
| Eligibility/display-name hash overlap | 0 |
| XL-approved larger models after the change | 7 |
| Unique fallback name strings | 312 |

There are three deliberately generic display-label groups: **Baggage Trailer** identifies two hashes, **Boat Trailer** five, and **Trailer** thirteen. These are distinct model variants in the display-only table, not duplicate model identities or service approvals. They were retained. Runtime identification continues to prefer valid localized game labels before catalogue and category fallbacks.

The 57 eligibility records retain their original ranks: Economy 29, Comfort 8, Premium 14, Executive 2 and Moto 4. The internal Comfort rank maps to RydeGo; it is not an extra public service. Persisted service IDs, preferences and storage schemas were not renamed.

### XL model list

| Model | Internal rank | Potential XL services |
| --- | --- | --- |
| Declasse Granger | Economy | RydeXL |
| Karin Vivanite | Economy | RydeXL |
| Dundreary Landstalker XL | Comfort | RydeXL |
| Vapid Aleutian | Premium | RydeXL, RydePlus XL |
| Albany Cavalcade XL | Premium | RydeXL, RydePlus XL |
| Declasse Granger 3600LX | Premium | RydeXL, RydePlus XL |
| Vapid Montagne XL | Premium | RydeXL, RydePlus XL |

The remaining 50 eligibility entries keep their existing flags. Other SUV or pickup classifications require a separate model decision; absence from XL is not evidence of a data error by itself. Size is a product classification, not a native passenger count.

### Potential guide memberships

| Service | Listed models |
| --- | ---: |
| RydeBike | 4 |
| RydeLite | 54 |
| RydeGo | 54 |
| RydeXL | 7 |
| RydePlus | 16 |
| RydePlus XL | 4 |
| RydeBlack | 2 |
| RydeVans | 1 |

These are overlapping catalogue memberships, including the guide's explicit Shuttle entry. They are not counts of vehicles independently accepted in current native gameplay. The 272 display names cannot unlock premium or XL service. The Shuttle specialist rule is separate and explicit.

## Passenger, payment and data audit

- Ordinary Group capacity still uses live vacancy and the bounded three-position booking order. Extra native positions do not become additional ordinary riders.
- The Cavalcade's exterior positions remain excluded from ordinary bookings. The specialist seating path remains reserved for the verified Shuttle configuration.
- RydeVans still checks its exact model, layout, door configuration, non-warp access and five accessible free seats, including acceptance-time rechecks.
- Safety, vehicle damage, existing condition thresholds, driver ratings, route limits, stored disabled services and explicit booking acceptance are unchanged.
- No fare multiplier, settlement code, player-money API, save key, profile schema or migration path changed. Newly eligible XL services retain their existing published multipliers.
- No artwork, new service, fourth ordinary rider, VIP chauffeur service, private rental service, installation, game launch or release package was added.

## Offline verification

Verification used Node.js 24.24.0, npm 11.21.3 and Python 3.12.16 on the audit host. The pinned `luau-web` dependency was installed with lifecycle scripts disabled. These are offline code, fixture and rendering checks; they are not the Windows VISE native validator or an in-game session.

| Check | Result |
| --- | --- |
| Full runtime compilation and regression | 77 modules compiled; all 79 suites passed |
| Passenger traces | All 11 verified against unchanged original trace oracles |
| Focused core checks | 96 passed |
| Vehicle identification/classification checks | 1,103 passed |
| Phone checks | 507 passed, peak 472; existing ceiling 480 retained |
| Service wording lifecycle | 47 passed |
| Luau/media inventory | 77 Luau files, 11 images and required notices verified |
| Python inventory/upgrade fixtures | 5 passed |
| Isolated RydeVans scenarios | 24 passed; native-backend offline guards, RV2 isolation and diagnostics passed |
| Synthetic wardrobe Python checks | 21 passed |
| Synthetic wardrobe selector | Passed |
| Sprite comparison | Passed after independently reviewing the changed phone text |
| Markdown links | 132 Markdown files and 1,185 local targets checked; zero errors; external URLs not checked by the script |
| Whitespace and line endings | Existing CRLF preserved; checked with `core.whitespace=cr-at-eol` |

### Rendering evidence

The original and corrected 50-frame phone streams were compared in a detached worktree at `c05554f`. Only frames **3 and 12** changed: two exact fare labels, the two XL descriptions and the old five-seat lock hint for the non-XL preview car. Those five text runs explain all six additional glyph submissions. Every remaining draw is byte-identical in the optimized, fallback and reference comparisons. Text origins, colors, alignment and opacity are unchanged; the shorter Premium XL description fits at the normal 23px size.

| Stream | Captures | Sprite submissions | Peak |
| --- | ---: | ---: | ---: |
| Phone optimized | 50 | 13,751 | 374 |
| Phone fallback | 50 | 16,251 | 465 |
| Phone reference | 50 | 16,281 | 465 |
| HUD optimized | 59 | 3,389 | 139 |
| HUD fallback | 59 | 3,948 | 153 |

The broader phone fixture includes additional states and peaks at 472. The existing 480/154 ceilings were retained. HUD, Developer, landing and missing-art pins passed unchanged. Only reviewed phone stream pins were updated; no gameplay trace was regenerated.

## Native follow-up and rollout

Before stable release, check this development revision in the intended GTA VI/VISE environment:

1. In Aleutian and Cavalcade XL, verify the XL services appear with three usable passenger positions and correct locked/available states for the current driver. Check all three Ride Types pages, Help and exact fare labels.
2. Complete an ordinary three-rider Group booking in each vehicle: natural interior boarding, separate reserved seats, normal exits, one settlement and the correct service receipt. Do not attempt a fourth ordinary rider.
3. Confirm a non-approved sedan or pickup does not gain XL from its name or raw seat count. Check no-free-seat, blocked passenger access, condition and rating restrictions.
4. Confirm Vapid Shuttle still requires five accessible free passenger seats for RydeVans and remains a separate mode; standard bookings still use their existing limit.

This audit did not run the game, install files or certify every vehicle's physical dimensions. Other XL models still require normal current-build native checks; the source audit does not promote missing evidence to a pass.

The development change can be reverted as one commit on develop if necessary. It introduces no player-data migration. Retain the published v0.6.1 package and the user's existing deployment backup for any later authorized runtime rollback; this audit did not replace either. Stable integration, a version bump and a new manual release remain separate actions.

## Copy for the next public description

The earlier supplied VISE description listed seven services. The current repository describes eight, including RydeVans. When publishing the next release, use the eight-service table above and the following clarification:

> RydeXL and RydePlus XL offer approved larger SUVs and MPVs, with up to three passengers per ordinary booking. RydePlus XL adds the premium vehicle requirement. For four or five passengers, RydeVans provides dedicated Vapid Shuttle transfers. Passenger counts exclude the driver, and live vehicle and driver requirements still apply.

This wording is ready for the next update. No external website or Discord/Fluxer announcement was published by this audit.
