# Airport passenger luggage — GTA VI / VISE 1.1.0 feasibility

27 December 2026 · Research only · No implementation authorization

## Conclusion

GTA VI exposes luggage object archetypes and general carry, animation, door and vehicle-storage primitives. A visual-only suitcase is a plausible extension of RydeVans, but neither the exact airport taxi-rank interaction nor a complete callable load/unload sequence is identified. No native luggage trial has been performed. Start with an optional stationary visual prop in an isolated Developer experiment only after owner approval; do not make luggage a prerequisite for boarding or v0.6.1 release. Full animated handling is a separate research gate, not merely a prop attachment.

## Evidence and baseline

- Published RydeME develop inspected at [36ecc46](https://github.com/diskondire/RydeME-Partner/commit/36ecc46bdfabe2694d6256ae67566b3a38437582). The [Session 79 continuation](../../ai/0.6.1-next-session.md) reports working shared passenger lifecycle, Adaptive Placement V2, appearance recovery, progressive boarding and whole-party seat reservation, with physical luggage deferred. Actual unpushed local implementation, game files, live airport NPCs and installed VISE are not accessible in this review.
- [VISE v1.1.0](https://github.com/letilav0/VISE/releases/tag/v1.1.0), source tag [e447e6c](https://github.com/letilav0/VISE/tree/e447e6cd609ea392f3ad6ba88ffd07c0f780cb84), target game 1.0.2.1. Native names below are from its [pinned profile](https://github.com/letilav0/VISE/blob/v1.1.0/profiles/natives.1.0.2.1.json); a mapped handler is not proof of a safe ABI, successful invocation or correct gameplay.
- [Kerosene object data](https://kerosene.gg/research-db/objects.json) and [scenario data](https://kerosene.gg/research-db/animations.json?v=2026-12-25), for 1.0.2.1. The object catalogue lists archetypes encountered at runtime; it does not map each prop to the taxi interaction or certify grip, wheels, dimensions or spawnability. [Scenario names](https://github.com/shyncf-source/gta6-runtime-hashes/blob/main/data/scenarios.tsv) are a separate community runtime dump. The owner's airport observation is a research lead, not a captured trace.

## 1. Luggage model shortlist

All 14 luggage-name matches and one luggage trolley in the Kerosene object table are recorded below. The 32-bit name hash is useful for search; use the **64-bit MM3 model key** for creation and model streaming, preferably a hex string or vise.mm3_64(name) rather than an imprecise floating-point number. See [VISE reverse-engineering hub](https://letilav0.github.io/VISE/) and [verified object signatures](https://github.com/letilav0/VISE/blob/v1.1.0/docs/natives-verified-1.0.2.1.md).

| Model | JOAAT32 | MM3-64 model key |
| --- | --- | --- |
| prop_am_luggage_01a | 0x637D5EB9 | 0x87B85BA00CF6BC27 |
| prop_am_luggage_01b | 0x71B9FB32 | 0x114059E6EB99674F |
| prop_am_luggage_02a | 0xA3D0601E | 0xDA0110C576F044D2 |
| prop_am_luggage_02b | 0x3A8D8D9A | 0xF778F0123F159C8B |
| prop_am_luggage_03a | 0xA899E229 | 0xE1DA1229A16F3C26 |
| prop_am_luggage_03b | 0x9A484586 | 0xD063D8136563A2C3 |
| prop_am_luggage_04a | 0x8F5A308A | 0x502314123862CA2A |
| prop_am_luggage_06a | 0x48412499 | 0xDC2D10A0B23CD941 |
| prop_am_luggage_09a | 0x31ADF053 | 0xBF0B2E30DD2F6181 |
| prop_am_luggage_11a | 0x6C9F2153 | 0x96996273077A3C16 |
| prop_am_luggage_13a | 0xD2FA6FC8 | 0x29C654CCB241FF05 |
| prop_am_luggage_13b | 0x60CE0B6D | 0xC43F8A6B45B30216 |
| prop_am_luggage_14a | 0xD427EF0B | 0x246EB1E172DE1536 |
| prop_am_luggage_14b | 0xBDE4C285 | 0x72D24619503DA6C8 |
| prop_am_trolley_luggage_01a | 0xC17E1C9A | 0xE7F6BEC9D57B6257 |

Begin visual inspection with 01a/01b, 02a/02b, 03a/03b as convenient paired variants, not a claim about appearance or native usage. Exclude trolley from initial per-passenger trials. A name search for suitcase and briefcase returned no matches in this object catalogue; this does not rule out other archetypes or scenario-owned props.

## 2. Animations and scenario IDs

| Evidence | Identifier | Interpretation |
| --- | --- | --- |
| Kerosene scenario table | Ground Suitcase Rummage (Male), 0xF8C95634 | Identified suitcase-related seated scenario; not carry, loading or unloading. |
| Kerosene scenario table | 122 carry-labelled scenario hashes (0x020368E3 through 0xF9087E46 in the listed block) | Generic carry candidates; labels do not identify suitcase, vehicle or taxi behaviour. Do not brute-force them in a production ride. |
| Runtime scenario names, cross-match | carry_pickup_box_1 0x779AF551; carry_putdown_box_1 0x3B0545B0 | Named generic box pickup/putdown control candidates, not suitcase clips. |
| Runtime scenario names | vehicle_exterior_car_sit_ontrunk 0x3032023E | Sitting on trunk, not boot loading. |
| Community [outfit notes](https://github.com/HelloMoon-1/save-garage/blob/main/docs/outfit-notes.md#bags-after-1540-experimental) | gameplay@interaction_prop@veh_storage@...@med_rucksack | Partial asset-family naming from player bag/container investigation, not a literal dictionary name, not NPC suitcase evidence. |
| Airport taxi pickup observed by owner | exact carry loop, rolling suitcase locomotion, insert/remove luggage clips, dictionary names, clip hashes, condition hashes and task IDs | Unknown. No independently inspected taxi-rank trace or extracted asset mapping. |

The scenario database explicitly excludes certain code, level-design and kit-prop scenarios; a missing label is not evidence of absence. The source labels are derived from dictionaries, not verified clip names. The runtime-name dump does not resolve all carry hashes. Do not substitute GTA V animation dictionaries, task enums, or door IDs.

VISE's [ped animation RE](https://github.com/letilav0/VISE/blob/v1.1.0/docs/re-deep/ped-flags-anims-tasks-1.0.2.1.md) documents 32-bit dictionary/clip hashes; GTA V TASK_PLAY_ANIM and TASK_PLAY_ANIM_ADVANCED are absent on this build. TASK::PLAY_ENTITY_SCRIPTED_ANIM (0xB818030E885E113A) replaces them, with a structured parameter block. Prefer the documented [vise.anim.play(ped, dict, clip, opts)](https://github.com/letilav0/VISE/blob/v1.1.0/docs/custom-animations.md) interface once exact assets are identified; it supports stock and custom clips and secondary upper-body gestures. A successful play request is not evidence of clip completion or hand/prop synchronization. Kerosene's scenario-oriented limitation does not negate the separate VISE playback wrapper.

## 3. Native API map

| Function (namespace abbreviated where obvious) | Native hash | Evidence / intended use |
| --- | --- | --- |
| ENTITY::ATTACH_ENTITY_TO_ENTITY | 0x54F86920946442C7 | Profile mapped; ABI, bone offsets and collision semantics need verification. |
| ENTITY::DETACH_ENTITY | 0x4071352C9B321629 | Profile mapped; ABI unverified here. |
| PED::GET_PED_BONE_INDEX | 0x41A551CEC0BD72F7 | Profile mapped; resolve actual hand for each rig. |
| ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME | 0x3893EDB145357016 | Profile mapped; identify cargo/boot bone, verify name parameter representation. |
| ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY | 0x6B68FAC1EAB5C3AD | Profile mapped; confirm relationship, not just call return. |
| ENTITY::DELETE_ENTITY | 0x42E65B68B32C7387 | Verified buf->, pointer to 16-byte handle; RydeME already uses this for owned peds. |
| OBJECT::CREATE_OBJECT_NO_OFFSET | 0xB5D931480F975EE7 | Verified raw ABI has skipped padding cell; prefer VISE task-token wrapper. |
| VEHICLE::SET_VEHICLE_DOOR_OPEN | 0x5B98DBEDAAF31C6D | Verified h,i32,b,b->. |
| VEHICLE::SET_VEHICLE_DOOR_SHUT | 0xE02F15F695C3DB46 | Verified h,i32,b->. |
| VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO | 0x098A5D55219FEBD4 | Profile mapped; door-angle readback candidate. |
| VEHICLE::IS_VEHICLE_DOOR_DAMAGED | 0x1CCF9BB8A9653CFA | Profile mapped; skip unsuitable hatch. |
| TASK::TASK_OPEN_VEHICLE_DOOR | 0x5B775F9D69A86E56 | Profile mapped; not verified NPC boot task. |
| TASK::_TASK_VEHICLE_DOOR_INTERACT | 0x36B0DA5231CFE40B | Profile mapped; potential coordinated door action. |
| TASK::_TASK_VEHICLE_STORAGE_INTERACTION | 0x485347F7F7732E64 | Strongest semantic lead for native storage; unknown parameters, inventory/config side effects, NPC applicability. |
| TASK::TASK_CARRIABLE | 0x0CA3380A0F4B08A6 | Profile mapped; engine carry task candidate. |
| TASK::_REQUEST_CARRIABLE_CONFIG | 0xB91E61D3008BA4FC | Profile mapped; config identity and ABI unknown. |
| TASK::_HAS_REQUESTED_CARRIABLE_CONFIG_LOADED | 0x7B5833A6470AD5C0 | Profile mapped; readiness lead. |
| TASK::_REQUEST_CARRIABLE_ENTITY_MOVE_TO_SOCKET | 0x7732FA1794976637 | Profile mapped; transfer/socket lead. |
| TASK::_REMOVE_TASK_CARRIABLE | 0x754907DB6142CB6A | Profile mapped; teardown lead. |
| ENTITY::GET_CARRIABLE_ENTITY_STATE | 0x3C9102249E6EBDF6 | Profile mapped; state readback lead. |
| ENTITY::_GET_CARRIABLE_ENTITY_LIST_FROM_PED | 0x69BBC28AFCC0AD86 | Profile mapped; observation candidate, output buffer ABI unknown. |
| PED::_GET_FIRST_ENTITY_PED_IS_CARRYING | 0xB0D3D66927F932D5 | Profile mapped; observation candidate. |
| TASK::_GET_SCENARIO_TYPE_OF_POINT_PED_IS_USING | 0xAA78625DD2FA8E44 | Profile mapped; correlate ambient scenario with luggage. |
| TASK::GET_SCRIPT_TASK_STATUS | 0x79CD772A880E4147 | Existing RydeME h,i32->i32 usage for a known task; luggage status ID unknown. Native hash is not the task enum. |
| TASK::TASK_START_SCENARIO_IN_PLACE_HASH | 0xEDD6EAB0ADB4ABC9 | Existing RydeME h,u32,i32,b,u32,f32,b->; verified hash-based ABI. |
| TASK::TASK_START_SCENARIO_AT_POSITION | 0xCB50C32EB2E09E03 | Existing RydeME hash-based position helper; heading radians. |
| TASK::TASK_ENTER_VEHICLE | 0xB92F63573DF1AF55 | Existing natural entry h,h,i32,i32,f32,i32->; preserve. |

Do not call older string-based TASK_START_SCENARIO_IN_PLACE (managed-string crash trap). Do not assume trunk index 5 is correct for the Vapid Shuttle, double cargo doors, hatchbacks or other vans; inspect each vehicle's geometry and door state. Opening a door does not transfer cargo. Avoid player inventory, saved storage containers, or modifying ambient vehicles.

### VISE 1.1.0 object ownership

[Cookbook](https://github.com/letilav0/VISE/blob/v1.1.0/docs/luau-cookbook.md#creating-an-object) describes VISE::_CREATE_OBJECT (u64,v3,b->i32; accepted/queued, not handle) and VISE::_CREATE_OBJECT_TRACKED (u64,v3,b->u32; request ID), _CREATE_RESULT (u32->i32,h; states 0 unknown, 1 pending, 2 ready, 3 failed), _CREATE_RELEASE (u32->). Tracked creation is attractive for exact prop identity, but release is not delete or cancellation. The existing [VISE compatibility review](../vise/v1.1.0-development-review.md) identifies incomplete public cancellation registration/cleanup wiring despite the release headline. Do not presume that object cancellation, timeout or unload is solved. A prototype needs a reviewed exact-handle late-result disposal strategy; hold pending IDs while still responsible, no nearest-model scavenging, no blind retries, no release-before-accounting. A reload/unload with pending work is a blocking safety case. Keep the existing passenger spawning backend unchanged.

## 4. Can the original airport interaction be invoked?

Not established. The mapped storage/carry tasks and animation wrapper are evidence of building blocks, not a public taxi-luggage API. The ambient interaction could be coordinated by scenario points, carry configuration, vehicle storage sockets, population AI or an authored scene. A separate mission or player bag animation does not establish equivalent NPC functionality. Native resolution alone is insufficient.

Proposed read-only discovery, if separately authorized locally:
1. At a lower VCIA taxi rank, record multiple naturally occurring pickup/drop interactions without recruiting, changing tasks, touching or deleting actors. Capture game build, location, ped/vehicle/object handles and model keys, scenario type, carry state, attachment changes, door index/ratio, entry state and timing. Log state transitions rather than polling the full world each frame.
2. Use [VISE native tracer](https://github.com/letilav0/VISE/blob/v1.1.0/docs/native-tracer.md) only within its documented scope. If ambient engine AI bypasses script natives, absence of a trace is inconclusive. Correlate locally available scenario info, carry config, clips/graphs, storage sockets and script metadata; keep extracted assets local. Record exact names/hashes and evidence for each stage.
3. Confirm ABI and parameters for storage/carry/attach functions against tagged reverse engineering and game build; inspect typed signatures, return values, ownership and task tokens. No guessed calls or raw pointers in production.
4. Separate isolated owned-ped/prop/car trials: stationary ground prop, hand grip, locomotion, boot access, storage transfer, unload, entry and release. Distinguish actual storage from cosmetic attachment. A native sequence is accepted only when a non-player NPC in a mod-owned test context completes both directions without inventory side effects, leaks or task interference.

## 5. Compatibility with passenger controller

Published source: [manager](https://github.com/diskondire/RydeME-Partner/blob/36ecc46bdfabe2694d6256ae67566b3a38437582/rydeme-partner/scripts/rydeme/lib/passengers/manager.luau#L104-L126) claims acquired peds; [enter](https://github.com/diskondire/RydeME-Partner/blob/36ecc46bdfabe2694d6256ae67566b3a38437582/rydeme-partner/scripts/rydeme/lib/passengers/manager.luau#L317-L423) verifies seat/access and issues natural entry; [boarding](https://github.com/diskondire/RydeME-Partner/blob/36ecc46bdfabe2694d6256ae67566b3a38437582/rydeme-partner/scripts/rydeme/lib/passengers/boarding.luau) plans approach paths; [scenarios](https://github.com/diskondire/RydeME-Partner/blob/36ecc46bdfabe2694d6256ae67566b3a38437582/rydeme-partner/scripts/rydeme/lib/passengers/scenarios.luau#L77-L150) loads, starts and releases scenario assets; [cleanup](https://github.com/diskondire/RydeME-Partner/blob/36ecc46bdfabe2694d6256ae67566b3a38437582/rydeme-partner/scripts/rydeme/lib/passengers/cleanup.luau) protects actor identity and released handles; [exit](https://github.com/diskondire/RydeME-Partner/blob/36ecc46bdfabe2694d6256ae67566b3a38437582/rydeme-partner/scripts/rydeme/lib/passengers/exit.luau) uses natural exits. The reported local five-rider architecture is not independently inspected; reconcile before any implementation.

Proposed lifecycle, not code:

```text
Existing placement + appearance verification -> owned rider ready
   |-- optional visual luggage request (bounded, exact object ownership)
   |-- existing per-rider readiness -> approach -> reserved seat entry
   |      remove/cancel visual before approach/entry; never wait on suitcase
   |-- other riders continue acquiring/boarding independently
Whole party confirmed seated -> existing departure gate
Existing arrival -> natural exits -> optional safe visual at destination
Existing settlement + cleanup -> account for every owned prop/request
```

Use a separate prop record linked to booking ticket, rider identity, world generation and exact object handle. Never attach to an unverified replacement ped, donor or ambient bystander. Do not touch the appearance-recovery path, adaptive placement checks, seats, fare, passenger deadlines or single settlement. A ground prop must not obstruct a waiting point, path or door; failure to find clearance means omit. Suppress visuals during mission transitions, unsafe/ moving vehicles, cancellation, death, despawn, reload or unknown ownership. Dispose while still owned before releasing passenger handles. Do not add another per-frame world scanner or independent ride state machine.

Full handling adds a shared rear cargo interaction reservation and vehicle-specific staging geometry. Only the rider undertaking it may hold that cargo slot; other riders should continue their independent boarding where safe. Loading must finish or abort with the prop accounted for before that rider receives the natural entry task. Do not overwrite active enter/exit tasks or extend timeouts silently. Close only doors opened by this interaction, and only when safe and identity/state remain valid. No drive-away with unresolved rear interaction. Any new departure gate, dwell allowance or customer-facing delay requires owner approval and matched economics/UAT. Keep ordinary rides unchanged; no luggage capacity/seat changes or new payouts.

## 6. Options and recommendation

| Option | Visual result | Engineering assessment | Release recommendation |
| --- | --- | --- | --- |
| A: stationary visual luggage beside waiting passenger, remove before walking; optional destination visual | Native-looking airport context; no claim of carrying or loading | Lowest task conflict, still requires prop identity and cleanup | First candidate, after safety gate |
| B: hand-attached prop, remove before entry; optional upper-body carry clip | Passenger appears to carry a bag; no visible boot transfer | Moderate risk: bone offsets, clipping, locomotion animation, collisions, lifecycle | Separate follow-up after A |
| C: staged boot opening/closing and cosmetic transfer | Looks like luggage loaded, with potentially imperfect animation | Higher risk: door geometry, stopped vehicle, rear contention, continuity | Optional later prototype, disclose cosmetic handling |
| D: full native or choreographed carrying/loading/unloading | Persistent bag moves through hand, cargo and back | Highest uncertainty: carry config, exact clips/markers, task conflicts, storage sockets, partial/cancel/reload, vehicle-specific geometry | Defer until exact interaction and lifecycle proven |

A and B do not require actual vehicle inventory. Prefer A first, only on eligible airport/hotel transfers, at most one owned visual initially; expand only after evidence. This is an independent recommendation, not approved scope. Existing physical luggage deferral and location UAT remain unchanged.

## 7. Proposed acceptance gates (not executed)

- Asset census: verify model loading, exact handle, visible geometry, dimensions, hand grip and clearance; confirm model request and object resources return to baseline.
- Compare no-luggage controls against luggage trials for 1, 4 and 5 riders, both airport/hotel directions, lead boards before companions are ready, appearance fallback, blocked path, unsuitable boot and cancellation mid-request. Preserve independent readiness and all-riders-seated departure.
- Include repeated same-model props, late arrival, refusal, timeout, reload/unload, vehicle replacement/despawn, mission change, moving vehicle and pedestrian proximity; zero leaked objects or ambient mutations; no double settlements or invalid seats. If cleanup cannot be demonstrated, disable experiment.
- For full handling, require actual carry/load/unload animation evidence, exact native/clip/config IDs, successful identity and door-state readback, natural approach and exits, safe vehicle movement, cargo continuity, rear serialization without blocking other doors, no player inventory changes, and safe timeout/abort. Verify distinct van body types and cargo door indices separately.
- Log per-rider readiness, spawn request-to-ready time, attachment and deletion outcomes, outstanding prop count, boarding/dwell p50/p95/max and frame-time tails relative to matching controls. Do not infer FPS or reliability from offline call counts. Review fare-per-active-minute impact before any production scope.

No local/native tests, runtime modification, installer, deployment, main integration, Trello edits, or release approval were performed. Unknown exact taxi-rank model/animation/task mapping and unresolved tracked-spawn cancellation are explicit research blockers.
