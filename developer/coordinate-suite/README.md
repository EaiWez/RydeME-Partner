# RydeME Coordinate Suite

Optional Developer add-on for Partner 0.6.1-dev.2 and VISE 1.0.0. It starts disabled. Nothing in this directory belongs in the release inventory.

## Field survey

Press **F2**, enable **Survey** and use Up/Down to move, Left/Right to change values, Enter to select and Backspace to return. D-pad and A/B also work. F2 hides the panel and keeps the draft. The installed **F4 or Insert â†’ Extensions & Custom Menus â†’ RydeME Coordinate Suite** bridge lists the same actions, with Enter to cycle values. Use the F2 panel for typing, dropdowns and individual point changes. Use one menu at a time.

Walk with **WASD** or the **left stick** while the F2 panel is open. D-pad and arrows navigate the menu. Text entry, vehicles and pending travel retain the standard control lock. On Category, Passengers, Spawn point, saved Location and teleport destination, Enter/A opens the list. Move to an option and press Enter/A to apply it or Backspace/B to cancel. Left/Right still provides a quick change without opening the list.

1. **Location** â€” Choose Name, type directly on your keyboard, then press Enter. Esc cancels and Ctrl+Backspace clears text. Choose the category before testing.
2. **Capture points** â€” Park in the driver seat and select Vehicle stop. On foot, select **Waiting points** on the pavement 3â€“8 m from the stop. Walk to each additional spot in this area and choose **Waiting points â†’ Add here**. Select a W number to replace or remove that point. Undo last change restores the previous list. Optionally capture Entrance. The Point markers toggle requests red waypoint pins for the vehicle, yellow for waiting points and white for the entrance. The game controls final rendering. The suite leaves the player's GPS route alone. Live XYZ and heading works independently.
3. **Passenger test** â€” Sign out of work as Developer. For four or five riders enable RydeVans only and park the Vapid Shuttle within 3 m of the recorded stop. Press Left from 1 to select 5. Set **Spawn point** to Random or pick W1, W2, etc. Check the count on Spawn, select it, then choose Board. You can start boarding during spawning. Wait for the seated count. Clear riders keeps the points and test outcome. Stay parked while they exit. To retry, wait for clearance and choose Spawn again. Starting work, leaving the vehicle or timing out ends a test.
4. **Finish survey** â€” Save and start new writes a new staging record and clears the draft. Discard draft asks twice within four seconds. Saving without testing is allowed. Recapturing a stop or wait point or changing count resets the results. Later category edits preserve the recorded test category. Save before a reload.

### Several waiting points in the same area

Keep one name, category, stop and optional entrance for the area. Each waiting point gets a stable ID. Capture points at least 0.5 m apart. Test points within 10 m of the stop on the same level. Random shuffles eligible points once per spawn request. One group uses one point, then Adaptive Placement V2 and Party handle nearby passenger positions. Only a failed initial walk check with zero passengers can advance to another eligible point, once per candidate. A specific selection stays fixed. Clear riders before retrying. To keep separate evidence for each test, save the first result and use **Test as new survey** for the next one.

## Saved locations

F2 â†’ Saved locations opens a dropdown with numbered records. Up/Down highlights a site. Enter/A selects it. Press Right to highlight Remove, then Enter/A to review the name and survey ID. The confirmation starts on Cancel. Select Confirm removal to delete only that record. Backspace/B cancels. From the detail page, open Location to browse again or use Left/Right to cycle. The page shows the selected ID, status and boarding result. Nearby points appear when markers are enabled.

- **Test as new survey** copies points to a fresh draft. Saving the test creates another ID and keeps the original evidence.
- **Use stop for teleport** selects a target. Teleport needs a separate action.
- **Edit location** opens a draft for the same ID. Choose Finish survey and confirm Update twice to replace that record. Discard draft leaves the original intact.
- **Disable location** keeps the record but excludes it from testing, travel and review until re-enabled. **Remove location** on the F2 detail page opens the same confirmation. The VISE extension requires two selections within four seconds. **Undo removal** restores the most recently removed saved record until the script reloads or another record is removed.

For handoff, ask the Vehicle & Location Testing chat to review the saved survey IDs. Include observations about access, decks or obstacles. Agents with workspace access can read the JSON directly. Review only enabled `survey_NNNN` records and ignore `lastSurveyId`, which prevents ID reuse. Check the recorded test category against the proposed classification. Main Development integrates approved sites separately with owner approval for deployment.

## Developer test bookings

1. Sign out as **Developer**, clear preview passengers and wait for handoff. Enable **RydeVans only**. Park as driver of an empty Vapid Shuttle.
2. **F2 → Coordinate Tools → Survey on**. Press Right on the home page for **RydeME Testing**. Open **Test booking**.
3. Open **Pickup → Locations**, inspect the stop and choose **Select as pickup**. Repeat with **Destination**. Combine an Airport and a Hotel in either direction, using saved surveys, database stops or one of each. Choose one to five passengers and a pickup waiting point or Random.
4. Check **Readiness**. Waiting points must be within 10 m horizontally and 2 m vertically of the stop. Stops must be over 400 m apart. The ordinary approach and trip route checks still apply. Use the optional teleport before starting and confirm deck and clearance visually.
5. Select **Start test** once, hide F2 and accept the offer unless Auto Accept did. Drive the route normally. Let everyone exit. Declining or missing an offer ends the attempt.
6. Reopen F2 for the result. Repeat restores the configuration. Reverse swaps roles and resets pickup selection to Random. Review the route before pressing Start test again. New booking clears the route.

**Location browser** searches saved surveys and the read-only database. The Partner overlay indexes R1 in small batches and returns eight DB rows per page. The browser may briefly show indexing. Nearby uses horizontal distance. A nearby match within 30 m during capture warrants inspection, particularly on stacked roads. No records are merged. General capture remains unrestricted. Route selection is limited to eligible surveys and three lower terminal stops plus six supported hotels.

**UAT progress** stores role and waiting-point evidence separately from rotating history under `uat_<source key>`. Review counts and current geometry. Historical one-endpoint reports remain readable. Final cleanup may still be unverified after all passengers have exited.

### How to interpret results

- Random selects one eligible anchor for the party. A failed walking check can try another eligible point before passenger creation. Fixed never switches. The effective point is recorded. A drop-off result does not prove boarding at that point.
- A rider time runs from the start of group boarding to first confirmed seating. Door numbers identify the intended entry door. A timeout does not establish a broken door. A completed booking confirms the simulated receipt and end of trip. Final cleanup can continue afterwards.
- The latest 24 reports across all sites use separate rotating `testRun_NN` keys. Older geometry is marked Old. Reports do not overwrite saved surveys. A rejected request has no trip report. A reload during a test can interrupt result collection. Check the session log for details.
- The read-only export serves enabled survey records only. Partner snapshots the selected geometry and rechecks it before dispatch, acceptance and passenger creation. The temporary endpoint is local to the plan. It never enters normal dispatch, career payouts, automatic returns or earnings-comparison samples. Keep the Suite and Partner loaded during testing.

## Teleport for UAT

1. Select Developer and sign out of work. Clear any test passengers and wait for cleanup. Stay stationary on solid ground, either on foot or in the driver seat.
2. Press **F2**, enable **Survey**, choose **Teleport**, and check **To / VCIA South Alternate**. This is the default airport preset at `-1976.6,-916.7,1.9,270`. Activate **To** to cycle through the preset, the current custom destination and saved survey points. Use saved waiting points and entrances on foot only.
3. For another destination, choose **Enter XYZ and heading**. Type X, Y, ground Z and heading in degrees, separated by commas. Press Enter. Selecting a point or editing coordinates leaves you in place.
4. Choose **Teleport** to move your current vehicle or your character on foot. Stay still. Select **Cancel** during loading to abort. The suite waits up to eight seconds for streaming and two consistent ground readings within 0.8 m of the selected level. A wrong deck, unavailable terrain, nearby vehicles or pedestrians, or a change in driver or work status can block the move.
5. Wait for **Teleport verified** and check the actual curb, clearance and terminal level before driving. Verification checks position and heading only. It cannot certify the absence of walls or other obstacles. If the move is unconfirmed, inspect your position. The suite never retries automatically.

Save any draft before a reload. Installing the initial travel gate requires a Partner reload. Panel-only updates reload the suite alone. The menu loads `scripts/lib/coordinate_travel.luau` and requires the updated Partner permission check before each move.

## Staging

VISE writes `scripts/.data/rydeme_coordinates.json` on the first save. Schema 2 stores the ordered `waitingPoints` and keeps the first as `wait`. Schema 1 loads its existing `wait` as W1. The latest test records `waitMode`, `waitId` and `attempts`, including requested coordinates, count, lead position when available, outcomes and any walk failure. A passed test covers the selected point only. Each `survey_NNNN` contains the original XYZ and heading, nearby ground Z when available, a separate nearest road node or false, optional entrance, category, matching purpose, count and the latest test results. The checked lead position can differ from the raw waiting point. A road node alone does not certify a drivable route. Interrupted tests retain partial counts. A failed save leaves the draft available. Check the file before retrying an unverified write. Archive a full staging file with the game closed. No automatic import occurs.

## Integration and verification

The standalone menu owns UI and storage. A local entry overlay made by `overlay.mjs` loads `scripts/lib/coordinate_test.luau` in Partner's VM. Its VISE export checks live sign-in, dispatch, offers, service navigation and driver state. The module uses Spot, Party, Manager, Pilot, Fare and Cleanup directly. Direct previews do not settle a fare. The optional `lib/coordinate_booking.luau` connects the Suite to the Developer-only one-shot shift in the matching Partner checkout. The normal Group lifecycle owns actors, exit, simulated settlement and cleanup. The entry overlay is intentionally absent from the shipping scripts. Replacing the entry in a later Partner upgrade removes the hook. Revalidate the overlay against that build before reinstating it.

Run `node check.mjs --bookings` for one-shot dispatcher journeys and failure cases. Run `node check.mjs` here with the project's luau-web dependency installed. Pass the game root as the first argument if it differs from the local installation. Use `node check.mjs --verify-live` after installation to check the installed files. The runner compiles all five add-on scripts, the generated entry, installed menu bridge and UI kit, and reuses the synthetic Shuttle and wardrobe hosts. It covers dev.1 and dev.2, one through five riders, boarding while spawning, explicit gates, ownership release, appearance readback and recovery, donor fallback, protected work, raw versus ground Z, F2 navigation, on-foot movement controls, physical typing, dropdowns, point undo, Inter glyph bounds, multiple waiting points, failed walk fallback, legacy saves, native map blip cleanup, staging failure, saved record edits, disabling, deletion, reset, vehicle and foot travel, saved points, streaming failures, cancellation and deck mismatch. Native menu focus, keyboard, HUD, collision, routing, boarding and cleanup still need UAT.

Rollback with the game closed. Restore the backed-up `rdyeme_partner.luau` only if the installed entry still matches the overlay checksum. Move `rydeme_coordinates.luau`, `lib/coordinate_test.luau`, `lib/coordinate_booking.luau`, `lib/coordinate_locations.luau` and `lib/coordinate_travel.luau` out of the scripts directory. Keep the staging JSON. Never restore an older Partner entry over a newer build.
