# Coordination retirement and development handoff

The owner retired central orchestration. Dedicated development conversations now report directly to the owner. This snapshot grants no implementation, deployment or release authority. It is local to the develop checkout. No remote refresh or publication was performed.

## Distinguish the three RydeVans states

1. Local `develop` and cached `origin/develop` pointed to `e321979d367c5d8e3396120182785f65733d42b5`. Cached `origin/main` was `6377063ef8354892932156f8419a6a52ea61edd7` (v0.5.6). The development commit reused offers, pavement lookup and HUD but retained separate passenger creation and boarding. Its dev.1 banner does not uniquely identify an installation.
2. The later six-file local Group patch added a partial bridge to the shared passenger manager and companion search. Its 97 installed files matched the private Group manifest at inspection. No live load of that patch was established by the coordinator. Seven focused suites and script validation passed, but the van fixture mocked group acquisition. An additional synthetic run with real companion search reached three riders and rejected rider four on occupied or reserved spots with no alternative. This was an offline failure of the intermediate patch.
3. The dedicated RydeVans development conversation has separate owner authorization for the shared ride flow. Its working tree has advanced beyond the six-file patch. The owner wants a Developer-only van offer filter with the existing dispatcher, Group spawning, NPC controller, boarding, GPS, drop-off, cleanup and settlement. The intermediate patch and earlier UAT do not verify this working tree.

## Uncommitted inventory at inspection

The index was empty of staged changes. The working tree was changing independently. Under `rydeme-partner/`, 24 tracked files were modified, five tracked files removed and five legacy test files untracked before this note was added.

- Entry point `scripts/rdyeme_partner.luau`.
- Under `scripts/rydeme/lib/`, modified Luau modules were `dispatch/{context,group,tiers}`, `notifications/{card,journal}`, `passengers/{behaviour,manager,pilot,spawn}`, `rides/{party,ride}`, `ui/screen`, `vans/control` and `vehicles/cabs`.
- Removed from the tracked runtime working tree were `vans/{actors,fixtures,plan,trial,vehicle}.luau`. Files of the same names appeared under untracked `tests/rydevans061/legacy/`. Preserve both sides of this change.
- Modified tests were `tests/context/run.mjs`, `tests/modules.mjs`, `tests/passengers.luau`, `tests/rydevans061/native.mjs`, `tests/vans061.luau` and `tests/wardrobe.luau`. Tool changes were `tools/build.py`, `tools/runtime-files.txt` and `tools/test_inventory.py`.

## Native evidence and remaining dependencies

Session 68 completed one four-rider trip over 852 m with one simulated receipt and zero pending. Other runs stopped on movement, a driver or session guard, and a reload during boarding. The reload left five cleanup confirmations unresolved. Session 69 recorded three stops. Movement interrupted boarding, the fifth rider timed out at seat 0 after four seated, and a sample gap followed a teleport. The latter run had all four seated. None of those three completed. The logs do not prove the precise cause of the seat timeout or a persistent entity leak.

At the two timed pickups in session 69, three of four and two of five were ready. The 175 m trigger was an eligibility radius. Position selection finished at 33.8 m and 38.2 m respectively. Neither run demonstrates a full approach from 175 m. Only VCIA central lower and Banner were wired into the tested route. Other researched endpoints lack native qualification.

Open evidence includes actual four- and five-rider placement and seat recovery, full-party boarding, interrupted cleanup, both directions, shared GPS and banners, Developer isolation from real progression and payments, and regression results for the final shared working tree. No UAT acceptance or release decision is recorded here.

## Private rollback material

The workspace's private backup inventory includes `uat061-1cb1ada` (staging, rehearsal and rollback), `uat061-xy-hot`, `uat061-dispatch`, `uat061-preboard`, `uat061-group` and `uat061-shared-before`. Earlier overlays may contain only replaced files. The shared-before backup contains the six intermediate source/test files and a scripts snapshot. All 97 listed script hashes in that snapshot matched its manifest at inspection. No restore was performed. This does not back up subsequent edits or certify player saves. Raw logs, local manifests, private data and backup contents stay outside Git.

## Assignment references

- [Shuttle Services](../research/shuttle/README.md) and the dedicated RydeVans development chat own the open v0.6.1 work. The former isolated lab has historical evidence only.
- [Taxi Operations](../research/taxi/README.md) remains dependent on upstream confirmation. The separate Taxi conversation owns the [VISE passenger cleanup issue](https://github.com/letilav0/VISE/issues/503) watch.
- [Dynamic Demand](../research/dynamic-demand/proposal.md) and Demand Intelligence remain proposals for review after Shuttle. Local handoff commits `1867d441463d6618b9c1a300904ef6c4993eb4f3` and `2fbd4db22ff3e4c6b33793249ac7e3ede2ed2bf8` were available locally. The shared snapshot format and timing, actual Shuttle boundaries, map behavior and performance remain unapproved or unverified.
- [Technical review](../research/technical-review/README.md) and [diagnostic feasibility](../research/technical-review/diagnostics-feasibility.md) retain prior evidence. Private Stage A tests were offline only. Native DevBridge verification remained on hold at the last handoff.
- [Research register](../research/README.md), [master specification](master-specification.md) and [coordination history](MASTER-COORDINATION.md) retain the other assignments and prior decisions. Historical central routing instructions are superseded by the owner's retirement instruction.

The three coordinator subagents had completed. The UAT monitoring chat was idle. No running coordinator-owned log watcher was found. Independently owned conversations and schedules were left intact.
