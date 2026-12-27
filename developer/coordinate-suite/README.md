# RydeME Coordinate Suite

Optional Developer add-on for Partner 0.6.1-dev.2 and VISE 1.0.0. It starts disabled. Nothing in this directory belongs in the release inventory.

## Field survey

1. Press **F6** to open the suite. Use arrows and Enter or D-pad and A. Backspace, B or F6 closes the menu. VODKA also assigns F6 to cursor lock. The suite does not change global bindings. Alternatively use **F4 or Insert → Extensions & Custom Menus → RydeME Coordinate Suite** on the current installation. Use only one menu at a time.
2. Switch **Survey** on. Toggle **Live XYZ and heading** to read the vehicle position while seated and the player position on foot. Close the suite menu to see the HUD.
3. Enter the name with the VISE keyboard. Press Enter to finish typing. Select Category and Passengers repeatedly to cycle through the values.
4. Park in the driver seat and capture the vehicle stop. Walk onto nearby pavement, ideally 3–8 m away on the same level, and capture the waiting point. Optionally stand at the entrance and capture it. The entrance is metadata for later review.
5. To test, select the **Developer** driver in Partner and stay offline. For four or five riders, enable the existing **RydeVans only** filter and use the verified Vapid Shuttle. Return to the driver seat and remain stopped within 3 m of the recorded stop. Choose **Test spawning**. Select **Test boarding** when ready, including during acquisition to exercise progressive entry. Check the seated count. No dispatch booking, journal settlement, rating or career update is created.
6. **Clear test passengers** hands them back through the existing exit and cleanup queues. Stay parked while they exit. They can walk away. Recheck physical clearance before another test. Disabling, saving or resetting also requests cleanup. Changing driver, starting work, leaving the vehicle or timing out ends a test. A world load discards stale handles.
7. **Save location and reset** requires a name, stop and waiting point. **Reset without saving** discards the draft. Changing the stop, waiting point, category or passenger count invalidates earlier results. Saving an untested survey is allowed.

## Teleport for UAT

1. Select Developer and sign out of work. Clear any test passengers and wait for cleanup. Stay stationary on solid ground, either on foot or in the driver seat.
2. Press **F6**, enable **Survey** and scroll to **To / VCIA South Alternate**. This is the default airport preset at `-1976.6,-916.7,1.9,270`. Activate **To** to cycle through the preset, the current custom destination and saved survey points. Use saved waiting points and entrances on foot only.
3. For another destination, choose **Enter XYZ and heading**. Type X, Y, ground Z and heading in degrees, separated by commas. Press Enter. Selecting a point or editing coordinates leaves you in place.
4. Choose **Teleport** to move your current vehicle or your character on foot. Stay still. Select **Cancel** during loading to abort. The suite waits up to eight seconds for streaming and two consistent ground readings within 0.8 m of the selected level. A wrong deck, unavailable terrain, nearby vehicles or pedestrians, or a change in driver or work status can block the move.
5. Wait for **Teleport verified** and check the actual curb, clearance and terminal level before driving. Verification checks position and heading only. It cannot certify the absence of walls or other obstacles. If the move is unconfirmed, inspect your position. The suite never retries automatically.

Save any draft before a reload. The menu and Partner must both reload for this version. The menu loads `scripts/lib/coordinate_travel.luau` and requires the updated Partner permission check before each move.

## Staging

VISE writes `scripts/.data/rydeme_coordinates.json` on the first save. Each `survey_NNNN` contains the original XYZ and heading, nearby ground Z when available, a separate nearest road node or false, optional entrance, category, matching purpose, count and the latest test results. The checked lead position can differ from the raw waiting point. A road node alone does not certify a drivable route. Interrupted tests retain partial counts. A failed save leaves the draft available. Check the file before retrying an unverified write. Archive a full staging file with the game closed. No automatic import occurs.

## Integration and verification

The standalone menu owns UI and storage. A local entry overlay made by `overlay.mjs` loads `scripts/lib/coordinate_test.luau` in Partner's VM. Its VISE export checks live sign-in, dispatch, offers, service navigation and driver state. The module uses Spot, Party, Manager, Pilot, Fare and Cleanup directly. There is no separate creation native or simulated payout. The entry overlay is intentionally absent from the shipping scripts. Replacing the entry in a later Partner upgrade removes the hook. Revalidate the overlay against that build before reinstating it.

Run `node check.mjs` here with the project's luau-web dependency installed. Pass the game root as the first argument if it differs from the local installation. Use `node check.mjs --verify-live` after installation to check the installed files. The runner compiles all three add-on scripts, the generated entry, installed menu bridge and UI kit, and reuses the synthetic Shuttle and wardrobe hosts. It covers dev.1 and dev.2, one through five riders, boarding while spawning, explicit gates, ownership release, appearance readback and recovery, donor fallback, protected work, raw versus ground Z, staging failure, reset, vehicle and foot travel, saved points, streaming failures, cancellation and deck mismatch. Native menu focus, keyboard, HUD, collision, routing, boarding and cleanup still need UAT.

Rollback with the game closed. Restore the backed-up `rdyeme_partner.luau` only if the installed entry still matches the overlay checksum. Move `rydeme_coordinates.luau`, `lib/coordinate_test.luau` and `lib/coordinate_travel.luau` out of the scripts directory. Keep the staging JSON. Never restore an older Partner entry over a newer build.
