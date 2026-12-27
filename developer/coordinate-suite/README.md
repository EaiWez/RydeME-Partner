# RydeME Coordinate Suite

Optional Developer add-on for Partner 0.6.1-dev.2 and VISE 1.0.0. It starts disabled. Nothing in this directory belongs in the release inventory.

## Field survey

Press **F2**, enable **Survey** and use Up/Down to move, Left/Right to change values, Enter to select and Backspace to return. D-pad and A/B also work. F2 hides the panel and keeps the draft. The installed **F4 or Insert → Extensions & Custom Menus → RydeME Coordinate Suite** bridge lists the same actions, with Enter to cycle values. Use the F2 panel for typing, dropdowns and individual point changes. Use one menu at a time.

Walk with **WASD** or the **left stick** while the F2 panel is open. D-pad and arrows navigate the menu. Text entry, vehicles and pending travel retain the standard control lock. On Category, Passengers, saved Location and teleport destination, Enter/A opens the list. Move to an option and press Enter/A to apply it or Backspace/B to cancel. Left/Right still provides a quick change without opening the list.

1. **Location** — Choose Name, type directly on your keyboard, then press Enter. Esc cancels and Ctrl+Backspace clears text. Choose the category before testing.
2. **Capture points** — Park in the driver seat and select Vehicle stop. On foot, capture Waiting point on the pavement 3–8 m away on the same level. Optionally capture Entrance. Turn on Live XYZ and heading to see coordinates on the capture page or with the menu hidden. Select a captured point to replace or remove it. Select it again to undo its last change while the same draft is open. Removing or undoing a stop or waiting point resets test results. Point markers include native coordinate blips and camera-projected labels within 100 m. Blue STOP marks the car, amber WAIT the passenger and green DOOR the entrance. The map requests blue, yellow and green, with white and red fallbacks if the game rejects blue and green. The player's GPS route is unchanged. The labels can show through obstacles.
3. **Passenger test** — Sign out of work as Developer. For four or five riders enable RydeVans only and park the Vapid Shuttle within 3 m of the recorded stop. Press Left from 1 to select 5. Check the count on Spawn, select it, then choose Board. You can start boarding during spawning. Wait for the seated count. Clear riders keeps the points and test outcome. Stay parked while they exit. To retry, wait for clearance and choose Spawn again. Starting work, leaving the vehicle or timing out ends a test.
4. **Finish survey** — Save and start new writes a new staging record and clears the draft. Discard draft asks twice within four seconds. Saving without testing is allowed. Recapturing a stop or wait point or changing count resets the results. Later category edits preserve the recorded test category. Save before a reload.

## Saved locations

Left/Right selects one survey at a time. The page shows its ID, status and boarding result. Nearby points appear when markers are enabled.

- **Test as new survey** copies points to a fresh draft. Saving the test creates another ID and keeps the original evidence.
- **Use stop for teleport** selects a target. Teleport needs a separate action.
- **Edit location** opens a draft for the same ID. Choose Finish survey and confirm Update twice to replace that record. Discard draft leaves the original intact.
- **Disable location** keeps the record but excludes it from testing, travel and review until re-enabled. **Remove location** requires two selections within four seconds and deletes only that staging record. **Undo removal** restores the most recently removed saved record until the script reloads or another record is removed.

For handoff, ask the Vehicle & Location Testing chat to review the saved survey IDs. Include observations about access, decks or obstacles. Agents with workspace access can read the JSON directly. Review only enabled `survey_NNNN` records and ignore `lastSurveyId`, which prevents ID reuse. Check the recorded test category against the proposed classification. Main Development integrates approved sites separately with owner approval for deployment.

## Teleport for UAT

1. Select Developer and sign out of work. Clear any test passengers and wait for cleanup. Stay stationary on solid ground, either on foot or in the driver seat.
2. Press **F2**, enable **Survey**, choose **Teleport**, and check **To / VCIA South Alternate**. This is the default airport preset at `-1976.6,-916.7,1.9,270`. Activate **To** to cycle through the preset, the current custom destination and saved survey points. Use saved waiting points and entrances on foot only.
3. For another destination, choose **Enter XYZ and heading**. Type X, Y, ground Z and heading in degrees, separated by commas. Press Enter. Selecting a point or editing coordinates leaves you in place.
4. Choose **Teleport** to move your current vehicle or your character on foot. Stay still. Select **Cancel** during loading to abort. The suite waits up to eight seconds for streaming and two consistent ground readings within 0.8 m of the selected level. A wrong deck, unavailable terrain, nearby vehicles or pedestrians, or a change in driver or work status can block the move.
5. Wait for **Teleport verified** and check the actual curb, clearance and terminal level before driving. Verification checks position and heading only. It cannot certify the absence of walls or other obstacles. If the move is unconfirmed, inspect your position. The suite never retries automatically.

Save any draft before a reload. Installing the initial travel gate requires a Partner reload. Panel-only updates reload the suite alone. The menu loads `scripts/lib/coordinate_travel.luau` and requires the updated Partner permission check before each move.

## Staging

VISE writes `scripts/.data/rydeme_coordinates.json` on the first save. Each `survey_NNNN` contains the original XYZ and heading, nearby ground Z when available, a separate nearest road node or false, optional entrance, category, matching purpose, count and the latest test results. The checked lead position can differ from the raw waiting point. A road node alone does not certify a drivable route. Interrupted tests retain partial counts. A failed save leaves the draft available. Check the file before retrying an unverified write. Archive a full staging file with the game closed. No automatic import occurs.

## Integration and verification

The standalone menu owns UI and storage. A local entry overlay made by `overlay.mjs` loads `scripts/lib/coordinate_test.luau` in Partner's VM. Its VISE export checks live sign-in, dispatch, offers, service navigation and driver state. The module uses Spot, Party, Manager, Pilot, Fare and Cleanup directly. There is no separate creation native or simulated payout. The entry overlay is intentionally absent from the shipping scripts. Replacing the entry in a later Partner upgrade removes the hook. Revalidate the overlay against that build before reinstating it.

Run `node check.mjs` here with the project's luau-web dependency installed. Pass the game root as the first argument if it differs from the local installation. Use `node check.mjs --verify-live` after installation to check the installed files. The runner compiles all three add-on scripts, the generated entry, installed menu bridge and UI kit, and reuses the synthetic Shuttle and wardrobe hosts. It covers dev.1 and dev.2, one through five riders, boarding while spawning, explicit gates, ownership release, appearance readback and recovery, donor fallback, protected work, raw versus ground Z, F2 navigation, on-foot movement controls, physical typing, dropdowns, point undo, marker projection, native map blip cleanup, staging failure, saved record edits, disabling, deletion, reset, vehicle and foot travel, saved points, streaming failures, cancellation and deck mismatch. Native menu focus, keyboard, HUD, collision, routing, boarding and cleanup still need UAT.

Rollback with the game closed. Restore the backed-up `rdyeme_partner.luau` only if the installed entry still matches the overlay checksum. Move `rydeme_coordinates.luau`, `lib/coordinate_test.luau` and `lib/coordinate_travel.luau` out of the scripts directory. Keep the staging JSON. Never restore an older Partner entry over a newer build.
