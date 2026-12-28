# v0.6.1-dev.4 active ride — owner UI reference

The owner attached `rydeme-active-ride-preview(1).html` on 28 December 2026 and selected it for D4-06.

Original attachment: 84,756 bytes; SHA-256 `3d65a2983a56e349ca869d5de2e5803ee49005dbd5f411696baee204d20b69ae`; Git blob SHA-1 `6b5e686f2fe46849fbdb3cd1048bdbc11f48a9af`.

The [original owner HTML](active-ride-preview.html) is preserved byte for byte, including both embedded PNGs. Its size, SHA-256 and Git blob match the supplied reference. The [native implementation and UAT handoff](../../testing/0.6.1-dev4.md) describe the Luau translation. The preview stays outside the runtime.

The preview includes Solo and RydePool (three pickups/three drops) cases, driving, pickup, boarding, passenger exit and cancelled/safe exit phases, quoted fare and comfort controls, and Developer simulation. The side controls and example values are preview-only. Preserve native layout conventions and existing footer; use the actual accepted fare, service, purpose, surge, stops and live metrics. The native confirmation controls real protection, review, streak and earnings consequences. Boarding/exit/safe exit cancellation locks must be authoritative at runtime. See [dev.4 plan](../../ai/0.6.1-dev4-plan.md).

Implementation belongs in the native renderer, not an embedded browser. Reuse native branding and UI artwork; check geometry, focus, fallbacks and rendering limits.

## Earlier branding fallback

The [interim version](active-ride-preview-branding-fallback.html) uses remote repository images. Retain it for comparison. The embedded-asset original above is authoritative.
