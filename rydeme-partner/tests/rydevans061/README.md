# RydeVans only

The Developer session filter limits the normal dispatcher to RydeVans Group bookings in a Vapid Shuttle. The [Developer location trial](../../../docs/testing/0.6.1-locations.md) covers three lower VCIA terminals and six hotels. The [dev.2 candidate](../../../docs/testing/0.6.1-dev2.md) uses five verified seats, one party theme and a weighted return draw after completion. Four-rider control cases remain in the offline fixture. Run the separate read-only diagnostics fixture with `node tests/vans_diagnostics.mjs`.

The normal booking card, pickup, GPS, passenger controller, boarding, drop-off and cancellation behavior apply. The Developer ticket uses the standard base rate for its simulated estimate and receipt. No player money is credited. A missing or unverified rider prevents a full Shuttle trip from settling.

The shared workflow runs under `node tests/context/run.mjs vans061 wardrobe`. The integration fixture supplies simulated road and pedestrian paths, vehicle geometry, riders and native task responses. The wardrobe suite checks ownership and outfit readbacks for all five riders. Neither test establishes native gameplay.

The former standalone trial is archived under `legacy/` for offline regression coverage only. The historical `native.mjs` and `check.mjs` tests exercise those earlier designs separately.

## Original offline menu proposal

**Recommend a dedicated Developer entry first.** Keep the existing dispatch and player service list unchanged while vehicle access and the full journey are being tested. The labels below are mockups. The runner exercises menu actions in memory, with no game UI or installation.

### Developer entry for testing

```text
Developer Home → RydeVans Test
  TEST ONLY     No saves, pay or progression
  Vehicle       Vapid Shuttle • simulated
  Party         5 riders   [4 / 5]
  Transfer      VCIA Central lower → Banner Hotel
  Direction     [Reverse]
  [Start test]                   [Back]

RydeVans Test • Boarding
  Seated        4 / 5
  Depart        Locked until all five match
  [Cancel test]

RydeVans Test • Cleanup
  Waiting for rider release
  Return to Developer Home when clear
```

Back before booking returns directly. Back or Cancel after booking aborts the trip and waits for release. A forced departure with a partial party fails. A changed seat or wrong destination also fails. A completed or aborted session clears its references and returns to Developer. No ordinary dispatch resumes automatically.

### Possible later player entry

```text
Partner → Services → RydeVans
  Eligible vehicle required
  Airport ↔ Hotel only
  [Go online for RydeVans only]   [Back]
```

Defer this entry until native certification, owner fare approval and separate review of normal save, dispatch and payout integration. The player would select availability and accept an eligible offer. Manual route and party controls belong in Developer.

### Reproduce

From `rydeme-partner`, install dependencies with `npm ci --ignore-scripts --omit=dev` and run `node tests/rydevans061/check.mjs`. Append `cancel`, `partial`, `lost`, `abort` or `wrong` to show a failure trace instead of the successful five-rider trace. Each run checks 24 cases across four and five passengers, two directions and six outcomes. The simulated trip uses 805 m and a 300 m approach. The first rejected release deliberately tests the cleanup lock.

[vans.luau](vans.luau) accepts only the Vapid Shuttle and uses the [offline policy](policy.luau) with synthetic clearance. [Tests](vans_cases.luau) block other services, the Rental Bus, residential stops, invalid party sizes and restarting during cleanup. There is no host connection, storage, dispatched offer, real payment, history, XP, rating or streak update. The simulation discards the internal receipt. It assumes travel and release signals and cannot demonstrate runtime isolation or physical access.

Vehicle names stand in for native identifiers. Verify the actual vehicle, seat order and both curbs in game before allowing a native trip.
