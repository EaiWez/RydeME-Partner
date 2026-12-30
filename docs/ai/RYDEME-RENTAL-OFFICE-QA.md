# RydeME Rental Office QA

Unstable v0.8 candidate. The existing rental menu is unchanged. Use an isolated Developer shift and simulated payments only. Keep the owner in control until explicit handover. Back up the affected runtime before installing the exact candidate, including both new PNG files and the restored hub image.

| Point | X | Y | Z from player | Heading in radians |
| --- | ---: | ---: | ---: | ---: |
| Office | -1702.256 | -97.907 | 3.391 | 1.849106 |
| Sojourn, repair and return | -1694.497 | -99.191 | 3.538 | 0.010638 |
| Maria | -1701.507 | -130.771 | 3.540 | 4.357951 |

The vehicle spawner checks pavement height and clearance. Maria uses the same ground offset as Gellhorn. Allow up to 40 seconds for her approach and entry at this office.

## Live checks still required

1. Confirm the car and key on the phone Rentals tab. Confirm the original hub images at VCIA and Gellhorn and the purple RydeME Rental Office image at the new location. Check map cleanup and the player's waypoint.
2. Approach the desk offline on foot. Confirm that a blocked bay causes no vehicle creation or charge. Check the Sojourn model, taxi equipment, heading and unlocked driver entry with a clear bay. Confirm phone routing for a Sojourn and VCIA routing for parked fleet models.
3. Verify repair, waiver, return, Maria walking to the vehicle, driver entry, departure and cleanup. Check that the old hubs still work. Stop on unexpected profile, cash or save activity.
4. For an unexplained runtime error or native route creation returning -1 during authorized QA, record the failure. With exclusive control and a safe game state, restart GTA once on the same build and known working save, and repeat the same test. No New Game, save edits or forced allocation. Record both outcomes. If it recurs, stop and escalate.
