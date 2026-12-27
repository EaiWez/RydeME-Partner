# Airport passenger luggage — GTA VI / VISE 1.1.0 feasibility

27 December 2026 · Research only · Native-first continuation · No implementation authorization

## Conclusion

The native-first continuation identifies a named Rockstar taxi-luggage loading dictionary, airport-bag locomotion assets and a stronger reverse-engineered vehicle-storage ABI. The exact ambient model, clip/scene mapping, carry config, cargo sockets and complete invocation remain unverified. Prioritize passive VCIA identification and native proof; defer if the engine contract cannot be recovered. No native test or game launch occurred.

## Native-first investigation — continuation, 27 December 2026

**Current recommendation: investigate Rockstar's authored taxi loading event and the reusable engine carry/storage tasks before considering any custom choreography.** Cosmetic alternatives in the original study below are historical comparison only; they are not the current development direction. No new passenger controller, no implementation authorization.

### 0.1 Evidence status and breakthrough

Read-only repository and public reverse-engineering research completed. The actual local VODKA/game process, extracted archives, local saves, installed VISE runtime and live VCIA observations are not accessible from this session. No game launch, native invocation, tracer activation or ambient mutation occurred. The previous 15-model catalogue was reused, not re-screened. **Zero exact ambient luggage model identities are newly certified**; this is an evidence gap, not a negative observation.

New primary leads:

- The 1.0.2.1 [DurtyFree animation dictionary dump](https://github.com/DurtyFree/gta-vi-data-dumps/blob/0c7751eb0e3a77bf7210c0adc2ef0124833d6d8b/animDicts.json) contains **a taxi-specific loading dictionary**, four airport-bag locomotion dictionaries, and differentiated vehicle storage dictionaries for sedans, SUVs, passenger vans and transit vans.
- [rage.tools native RE](https://github.com/ragetools/vi-natives/tree/a8b349159fd28da7a86da203204b39dc5d92173c) documents a five-parameter carriable task and a pointer-based storage task. The latter resolves a target entity and optional item, then builds an entity-interaction task. This is stronger than a name-only match; it does not establish the full input structure or NPC success.
- There may be **two distinct systems**: a scripted non-interactive taxi loading event (possibly synchronized roles and props) and the general carriable/vehicle-storage system. The dictionary name supports the first hypothesis, not its exact VCIA placement, event controller or cast. Do not conflate either system with the airport baggage-handler mission or player stash-bag inventory.

### 0.2 Exact animation dictionary identifiers

Parsed the pinned DurtyFree JSON (70,119 names; [dataset README](https://github.com/DurtyFree/gta-vi-data-dumps/blob/0c7751eb0e3a77bf7210c0adc2ef0124833d6d8b/README.md)). Filtered case-insensitively for luggage, suitcase, airport_bag and veh_storage; calculated lowercase JOAAT32 for exact strings using unsigned 32-bit Jenkins one-at-a-time arithmetic. There are 11 luggage/suitcase-name matches (ten seated-rummage/react dictionaries, one taxi-loading dictionary), four airport_bag matches and 959 veh_storage-name matches. These are dictionary names, not clip names, native playback observations or exhaustive asset coverage.

| Exact dictionary | JOAAT32 | Evidence / interpretation |
| --- | --- | --- |
| `scripted@non_interactive_events@vehicle@taxi_load_luggage@load_2g` | `0x691C463D` | Highest-priority direct taxi-loading lead. The non-interactive-event namespace suggests authored coordination. Role count and meaning of 2g are unverified. |
| `gameplay@interaction_prop@carry@special_loco@airport_bag@lh@idle` | `0xF0ACB0A5` | Airport-bag left-hand idle dictionary. |
| `gameplay@interaction_prop@carry@special_loco@airport_bag@lh@walk` | `0x7E16626D` | Airport-bag left-hand walk dictionary. |
| `gameplay@interaction_prop@carry@special_loco@airport_bag@rh@idle` | `0x5B3C07DC` | Airport-bag right-hand idle dictionary. |
| `gameplay@interaction_prop@carry@special_loco@airport_bag@rh@walk` | `0x4072CD77` | Airport-bag right-hand walk dictionary. |
| `gameplay@interaction_prop@carry@med_hard_case@default@lh` | `0x1D156773` | Generic hard-case carry alternative within Rockstar's assets; no airport usage established. |
| `gameplay@interaction_prop@carry@med_hard_case@default@rh` | `0x27656883` | Same, right hand. |
| `gameplay@interaction_ped@veh_storage@car@sedan@stow` | `0x48432494` | Generic sedan stow candidate. |
| `gameplay@interaction_ped@veh_storage@car@sedan@remove` | `0xA35F25CA` | Generic sedan removal candidate. |
| `gameplay@interaction_ped@veh_storage@quick_stow@van_passenger` | `0x46382B70` | Passenger-van stow candidate. |
| `gameplay@interaction_ped@veh_storage@quick_remove@van_passenger` | `0xAA2E3E01` | Passenger-van removal candidate. |
| `gameplay@interaction_ped@veh_storage@quick_stow@van_transit` | `0x284CF507` | Transit-van stow candidate. |
| `gameplay@interaction_ped@veh_storage@quick_remove@van_transit` | `0x5F1E9F56` | Transit-van removal candidate. |
| `gameplay@interaction_ped@veh_storage@quick_stow@van_transit@gate_open` | `0xB2D33401` | Gate-state variant. |
| `gameplay@interaction_ped@veh_storage@quick_stow@van_transit@gate_closed` | `0xCB7D2ECC` | Gate-state variant. |
| `gameplay@interaction_ped@veh_storage@quick_remove@van_transit@gate_open` | `0x602558F7` | Gate-state variant. |
| `gameplay@interaction_ped@veh_storage@quick_remove@van_transit@gate_closed` | `0x7AAEB324` | Gate-state variant. |
| `gameplay@interaction_prop@veh_storage@access@van_vertical@trunk@default@stand@unarmed@open@rh` | `0xB4EB85CB` | Generic vertical-van door opening candidate. |
| `gameplay@interaction_prop@veh_storage@access@van_vertical@trunk@default@stand@unarmed@close@rh` | `0xF2C3C040` | Matching closing candidate. |

The four airport_bag names are credible locomotion leads but do not prove that the bag has wheels or rolls. Exact taxi clip names/hashes, unloading event, rolling/handle animation, blend/root motion, prop tracks and synchronization markers remain unknown. No dictionary explicitly named taxi_unload_luggage or rolling suitcase was found in the inspected name list; generic storage-remove and other assets may implement the missing stages. No native playback or clip inspection was performed.

**Next asset step (local, read-only):** inspect the named taxi dictionary in the installed game's asset metadata; enumerate clip hashes, actor/prop/vehicle tracks, event markers and root transforms; follow references from this exact name/hash into non-interactive-event definitions and scene registrations, then look for the relevant carry config, locomotion graph and VCIA placement. Correlate rather than assume that an animation dictionary is an AnimScene name. Use existing Kerosene/VISE catalogues and local archive inspection tools; do not distribute extracted assets.

VISE [custom animation documentation](https://github.com/letilav0/VISE/blob/v1.1.0/docs/custom-animations.md) supports individual clips. Its [AnimGraph visualizer](https://github.com/letilav0/VISE/blob/v1.1.0/docs/anim-visualizer.md) describes owned or attached graphs, not an automatic ambient clip dumper; it can drive graphs and change poses, so it is **not** an approved passive observer. The [ViceHook scene bridge](https://github.com/letilav0/VISE/blob/v1.1.0/compat/vicehook/src/vh_anim_scene.cpp) includes scene binding/start/enter functions; this is evidence of scene-related infrastructure, not a supported RydeME Luau taxi-event replay API.

### 0.3 Carriable configurations and ABI

Sources: [TASK_CARRIABLE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/TASK/TaskCarriable.md), [GTA VI native catalogue](https://gta6.gg/natives/0x0CA3380A0F4B08A6/), [VISE task shard](https://github.com/letilav0/VISE/blob/v1.1.0/docs/re-shards/graphics-script-tasks-1.0.2.1.md#L446-L453). The catalogue reports 530 static call references; not 530 verified live invocations. RDR3 correspondence corroborates the name and parameter types but not GTA VI luggage-specific behaviour or slot values.

| Operation | Source-derived VISE ABI / candidate | Interpretation and limits |
| --- | --- | --- |
| TASK_CARRIABLE (0x0CA3380A0F4B08A6) | `h,u32,h,u32,i32->` (7 cells; derived) | Entity, carry-config hash, carrier ped, 32-bit slot token, flags. rage.tools types slot as Hash; gta6.gg/RDR3 label it int. Preserve raw bits; do not import horse slots or flag values. No luggage config/flag/slot or execution success certified. |
| _REQUEST_CARRIABLE_CONFIG (0xB91E61D3008BA4FC) | `u32,h->` (handler unpack verified in VISE RE) | Request config for entity; exact entity role/lifetime in airport interaction still needs evidence. |
| _HAS_REQUESTED_CARRIABLE_CONFIG_LOADED (0x7B5833A6470AD5C0) | `u32,h->b` (handler unpack verified) | Read readiness for config/entity. |
| _REQUEST_CARRIABLE_ENTITY_MOVE_TO_SOCKET (0x7732FA1794976637) | `h,h,u32,i32,b->` (handler unpack verified) | Ped, entity, socket/slot hash, integer and bool. [RE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/TASK/_RequestCarriableEntityMoveToSocket.md) describes existing carry-task lookup (0x12A), not arbitrary trunk attachment. Tail parameter semantics unknown. |
| _REMOVE_TASK_CARRIABLE (0x754907DB6142CB6A) | `h->` (handler unpack verified) | [RE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/TASK/_RemoveTaskCarriable.md) describes aborting carriable task 0x15C. Does not prove complete resource disposal or safe use on ambient entities. |
| _GET_CURRENT_OPTIMAL_CARRY_CONFIG (0x1B73B694CB0FF758) | `h,i32->i32` (VISE shard; interpret raw result as u32 hash where appropriate) | [RE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/ENTITY/_GetCurrentOptimalCarryConfig.md) describes a dynamic entity and slot < 3 selecting a config passed to TASK_CARRIABLE; candidate to resolve actual bag config after confirming this is side-effect-free and what each slot means. |
| _GET_ENTITY_ATTACHED_AT_SLOT (0x198C46E39DEC3567) | `h,u32->h` (derived from mapped 3-cell input/2-cell result) | Read entity at named socket; [RE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/ENTITY/_GetEntityAttachedAtSlot.md). |

Confirmed named **human_left_hand** socket hash `0xC9843C43` from the [left-hand getter RE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/ENTITY/_GetEntityAttachedToPedLeftHand.md); human_right_hand and human_duffle_back also appear in native research. These are character sockets, not verified taxi or van cargo sockets. Internal task numbers are not assumed to be GET_SCRIPT_TASK_STATUS identifiers. The [DurtyFree enums](https://github.com/DurtyFree/gta-vi-data-dumps/blob/0c7751eb0e3a77bf7210c0adc2ef0124833d6d8b/enums.json) contain CCarryingFlags flags such as CanBeCarriedOnFoot (bit index 1) and CanBeCarriedByHumanAI (8); these are distinct from TASK_CARRIABLE's last argument, whose flags remain unknown. The same dataset does not resolve the luggage-specific carry configuration.

### 0.4 Storage task — exact ABI progress and critical remaining blocker

`TASK::_TASK_VEHICLE_STORAGE_INTERACTION` / `0x485347F7F7732E64` / handler RVA `0x044CA2C0`.

- [VISE binary-derived shard](https://github.com/letilav0/VISE/blob/v1.1.0/docs/re-shards/streaming-physics-ai-1.0.2.1.md#L824): unpack 16-byte entity handle plus one 64-bit cell; call implementation `0x1444D64C0`; return bool. Raw ABI is `h,u64->b`.
- [rage.tools handler research](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/TASK/_TaskVehicleStorageInteraction.md) resolves the logical prototype as `BOOL (Ped, Any* data)` and reports 16 static call references. The callee resolves the target entity from data +0x10 and an optional item entity from +0x44, constructs SCRIPT_TASK_ENTITY_INTERACTION (0x31), and appears in scripts between boot-opening and closing operations.
- Therefore the second cell is **a pointer to an interaction descriptor, not a vehicle handle, slot hash, or door number**. Full descriptor size, alignment, entity field layout, action/mode enum, socket/slot fields, flags, ownership, GC metadata and pointer retention lifetime have not been recovered. The reported offsets are RE leads, not a safe struct definition. Boolean acceptance does not establish that the item transferred. VISE's [buffer/script-struct ABI](https://github.com/letilav0/VISE/blob/v1.1.0/docs/luau-cookbook.md#pointer-buffers-buf--buffer) offers buf/sbuf marshaling, but neither is authorized for this unknown descriptor until these details and pointer lifetime are verified. Do not pass a guessed raw pointer, fabricate a descriptor or brute-force parameters.

Storage observation candidates: [OBJECT::_HAS_PROP_STORAGE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/OBJECT/_HasPropStorage.md) (0x99AA091336E23A77) and [OBJECT::_IS_PROP_STORAGE_BUSY](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/OBJECT/_IsPropStorageBusy.md) (0xFEF0D2BC94A9ADF9) both have h->b in the [VISE vehicle/object shard](https://github.com/letilav0/VISE/blob/v1.1.0/docs/re-shards/sweep-veh-obj-systems-1.0.2.1.md#L704-L713). Their component/queue semantics are medium-confidence; a true result does not certify suitable luggage storage. [ENTITY::_GET_STORED_ENTITIES_OF_ENTITY](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/ENTITY/_GetStoredEntitiesOfEntity.md) (0x4CE7928F8528FBC5) reportedly allocates a script array of stored entities; not a 16-byte object handle. Hold this getter until safe managed-array readback and ownership are verified. No boot socket names or usable capacity are established for any target vehicle.

### 0.5 Passive VCIA observation and tracing plan (not executed)

Start with an already-running, separately authorized idle free-roam session, **not** active RydeME gameplay. Observe the original event from a safe position without acquiring, recruiting, freezing, mission-claiming, retasking, attaching, spawning, deleting, opening doors, forcing scenarios, starting missions, or changing ambient actors. Do not launch/restart the game or install/enable tracing without authorization.

Read-only candidates after local signature review:

| Observation | Native and source-derived signature |
| --- | --- |
| Which object is held? | PED::_GET_FIRST_ENTITY_PED_IS_CARRYING (0xB0D3D66927F932D5), h->h; ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND (0xECDA45FE2912BC38), right hand (0x562E4C2A72A20A2F), both h->h. |
| Where is the object attached? | ENTITY::GET_ENTITY_ATTACHED_TO (0x75A99B7EA928EC77), h->h; IS_ENTITY_ATTACHED_TO_ENTITY (0x6B68FAC1EAB5C3AD), h,h->b. |
| Carry state | ENTITY::GET_CARRIABLE_ENTITY_STATE (0x3C9102249E6EBDF6), h->u32. _GET_CARRIABLE_ENTITY_LIST_FROM_PED (0x69BBC28AFCC0AD86) returns raw u64/managed data; do not treat it as a handle or use yet. |
| Model and scenario | Read entity model using existing verified handle/model read path, preserve full MM3 key; TASK::_GET_SCENARIO_TYPE_OF_POINT_PED_IS_USING (0xAA78625DD2FA8E44) candidate h->i32 from RE, interpret as 32-bit type hash. Default 0x6C8555B7 may mean no resolved type. |
| Cargo door and storage | VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO (0x098A5D55219FEBD4), h,i32->f32; storage existence/busy candidates above. |
| Authored scene | ANIMSCENE::IS_ENTITY_PLAYING_ANIM_SCENE (profile mapped); verify signature locally. _FIND_SCENE_FOR_ENTITY (0x9537FF710F2109A1) reportedly wraps a scene in a managed script object; no safe Luau decoding established. |

ABI sources: [entity sweep](https://github.com/letilav0/VISE/blob/v1.1.0/docs/re-shards/sweep-ped-entity-player-1.0.2.1.md), [attachment handler RE](https://github.com/letilav0/VISE/blob/v1.1.0/docs/re-shards/streaming-physics-ai-1.0.2.1.md#L666-L680), [scenario getter RE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/TASK/_GetScenarioTypeOfPointPedIsUsing.md), [scene finder](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/natives/ANIMSCENE/_FindSceneForEntity.md). Several names remain inference-based; verify available handlers and signature before using any getter. Do not use unsafe list/managed-return APIs simply because they are mapped.

The public event catalogue lists [EVENT_CARRIABLE_UPDATE_CARRY_STATE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/game-events/EVENT_CARRIABLE_UPDATE_CARRY_STATE.md) 0x48061112 (group 0, kind 301, 68-byte payload, seen during that project's runtime; not VCIA evidence), [EVENT_PICKUP_CARRIABLE](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/game-events/EVENT_PICKUP_CARRIABLE.md) 0xD7092502, and [EVENT_PLACE_CARRIABLE_ONTO_PARENT](https://github.com/ragetools/vi-natives/blob/a8b349159fd28da7a86da203204b39dc5d92173c/game-events/EVENT_PLACE_CARRIABLE_ONTO_PARENT.md) 0x4086BF1A. The latter two are listed but not observed there; their payload sizes are unknown. They are optional investigation leads, not a reason to hook or consume gameplay events.

**Tracer limits are decisive.** The [tagged tracer documentation](https://github.com/letilav0/VISE/blob/v1.1.0/docs/native-tracer.md) supports interpreter game-call and mod-call capture, requires game_hook_active, captures only mapped/discovered calls, and retains at most the first four raw input slots and one result slot per event (full arg_count still reported). TASK_CARRIABLE uses seven cells: object halves, config hash and only the first carrier half fit; remaining carrier half, slot and flags do not. The storage native's pointer value fits, but its pointed-to descriptor bytes do not. A default JSONL trace cannot recover a complete replayable call. No trace means the engine could have bypassed script natives; it is not evidence that an event never occurred. If tracing is authorized, collect named game calls (unnamed_only=false, game source on, mod source off where available) with a narrow allowlist, short observation windows, idle control, unique local output, and no sampling throttle during a short target window if performance permits. Disable on hitch, active booking or mission transition. The documented tracer control bridge is C/C++, not assumed to be a Luau API. Do not collect or publish process addresses, full raw descriptor contents, or other memory dumps. Inspect exact input layout offline first; any future additional instrumentation requires separate approval.

Collect a suggested three naturally occurring complete loading cycles and three unloading cycles if observable, at lower VCIA terminals where the original behaviour occurs. If unloading is never seen, report observed cycles, duration and missing evidence, not a fabricated pass. For each cycle record location/curb, video or timestamped notes, actor/vehicle/bag identities and hashes, scenario/scene/carry evidence, door index/ratio, bag attachment parent or storage evidence, boarding/exit order, and whether the object disappeared/reappeared. Record whether the same bag persists as an entity versus engine-managed representation replacement; continuity may be logical rather than a constant handle. Resolve the observed model keys against the original section 1, preserving unknown hashes. Read only scoped entities at modest cadence, not all-world per-frame polling.

### 0.6 Vapid Shuttle and future RydeTaxi compatibility

| Vehicle | Evidence | Qualification |
| --- | --- | --- |
| Vapid Shuttle (shuttle, JOAAT32 0x875550CE) | [DurtyFree vehicle row](https://github.com/DurtyFree/gta-vi-data-dumps/blob/0c7751eb0e3a77bf7210c0adc2ef0124833d6d8b/vehicles.json): VC_VAN; Layout omitted and DoorJointInfo empty in this dump. Generic passenger/transit van storage dictionaries exist. | Unknown actual storage component, usable sockets, rear access, supported bag sizes and animation family. Existing four/five-passenger journeys do not certify storage. |
| Stanier G2 taxi | [Taxi research](../taxi/compatibility.md) records candidate factory kit 0xC9034744 and three preset IDs. The taxi-loading dictionary and sedan stow/remove assets are strong leads. | First test vehicle only if the ambient observation confirms this exact body/variant. Never assume base model or taxi livery proves compatible cargo layout. |
| Sojourn taxi (minivan) | Existing taxi research records candidate kit 0x000EFAC4 / preset 0x1E3584FF; passenger-van and transit-van dictionary families exist. | Separate body, door and storage qualification. Generic van class is insufficient. |

Use the exact ambient taxi body as the positive reference first. Then inspect the Vapid Shuttle's actual cargo layout, storage component and gate geometry without assuming it uses a particular van family; compare both with the Sojourn. A passenger seat, cargo bench, accessible rear door and luggage slot are distinct capabilities. Existing [parked shuttle seat tests](README.md) and [Session 79](../../ai/0.6.1-next-session.md) remain valid for their tested passenger journeys only. For each body verify stopped approach, unobstructed rear space, door state, valid native storage slot, transfer in/out, occupied seat clearance and no conflict with progressive boarding. No larger capacity or taxi eligibility change is approved.

### 0.7 Proposed native-only proof of concept — gated, not implementation

1. **Passive observation and asset correlation:** identify the authored event, model, clip/graph names, configs, sockets, participants and observed stage order. Compare native trace and video; no changes to ambient actors. Deliver an evidence table with exact hashes and sources.
2. **Static ABI gate:** locally inspect existing RE/binary metadata and the storage task's actual script call sites; recover full descriptor size, alignment, modes, offsets, entity field representation, any managed object requirements, lifetime, return semantics and safe teardown. Confirm carry config and slot/flags using a known compatible object. If the authored event is a registered scene, recover the proper scene identifier, roles, playback and ownership contract instead of guessing from the dictionary name. If VISE lacks a safe bridge for either path, stop and report the missing upstream capability.
3. **Isolated proof after separate authorization:** one owned test ped, one identified suitcase, one exact reference taxi body in a quiet test area, no ordinary ride, no saves/inventory modifications. Use Rockstar's event/carry/storage mechanism, not manual attachments or custom clip sequencing as substitute evidence. Verify naturally acquired/held/rolled luggage, native load, independent carry/storage readbacks, door closes, natural entry and travel, stopped exit, native retrieval/unload and cleanup. If the native system replaces the visible object, account for the logical item and both handles. If the taxi event only supports loading, report partial success; do not claim unloading. First test known vehicle, then same procedure on Shuttle and Sojourn. A manually played loading animation alone fails this proof.
4. **Lifecycle and integration gate:** only after native success, design a narrow optional adapter around the existing passenger controller, not a new dispatcher, ride coordinator or passenger state machine. Acquire luggage after verified passenger identity/appearance; keep individual readiness and seat reservations. Native task must finish safely or return a known abort disposition before that rider receives entry. Other riders continue existing progressive boarding unless actual rear geometry conflicts. Whole-party seated plus any new cargo departure guard only after owner approval. Never override active entry/exit, extend deadlines silently, double-settle or touch ambient actors. Test four/five riders with one bag before expanding. Keep current placement/appearance recovery, settlement and cleanup contracts. VISE tracked-object cancellation remains an unresolved gate from the prior compatibility review; use proven ownership/teardown or stop. No implementation now.

**Go/no-go conclusion:** authored taxi loading has a named dictionary and reusable native task families have credible RE evidence. Complete native reproduction through VISE 1.1.0 is **not yet established**; the storage descriptor ABI, original event controller, exact airport model/config/socket mapping and native evidence are missing. Prefer native event replay if it is safely reusable outside its authored context; otherwise use only the verified general engine carry/storage mechanism if it proves equivalent for NPCs. If neither can be demonstrated, defer the feature. Do not revert to cosmetic implementation under this authorization.


---

## Original feasibility study (historical reference)

The original visual-luggage recommendation is superseded by the owner's native-first research direction. Retain the catalogue, API map and safety evidence below; where this continuation supplies stronger information, use the updated findings. No cosmetic implementation is proposed or authorized.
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

## 6. Original options and recommendation (historical; superseded)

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
