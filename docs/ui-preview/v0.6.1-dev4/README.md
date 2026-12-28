# v0.6.1-dev.4 active ride — owner UI reference

The owner attached `rydeme-active-ride-preview(1).html` on 28 December 2026 and selected it for D4-06.

Original attachment: 84,756 bytes; SHA-256 `3d65a2983a56e349ca869d5de2e5803ee49005dbd5f411696baee204d20b69ae`; Git blob SHA-1 `6b5e686f2fe46849fbdb3cd1048bdbc11f48a9af`.

The original is a standalone HTML/CSS/JS preview with two embedded PNG branding assets. The GitHub connector cannot directly transfer the mounted attachment. Obtain the original attachment from the owner/local Codex and commit it unchanged as `active-ride-preview.html`; verify the digest. Do not substitute a fabricated design or claim exact asset fidelity before this is done.

The preview includes Solo and RydePool (three pickups/three drops) cases, driving, pickup, boarding, passenger exit and cancelled/safe exit phases, quoted fare and comfort controls, and Developer simulation. The side controls and example values are preview-only. Preserve native layout conventions and existing footer; use the actual accepted fare, service, purpose, surge, stops and live metrics. The native confirmation controls real protection, review, streak and earnings consequences. Boarding/exit/safe exit cancellation locks must be authoritative at runtime. See [dev.4 plan](../../ai/0.6.1-dev4-plan.md).

Implementation belongs in the native renderer, not an embedded browser. Reuse native branding and UI artwork; check geometry, focus, fallbacks and rendering limits.

## Interim working preview

[Open the HTML reference with repository branding fallbacks](active-ride-preview-branding-fallback.html). All non-image HTML, CSS and JavaScript match the original attachment; only the two embedded PNG data URLs were replaced by URLs to existing repository branding. The resulting source was verified against the locally derived file (Git blob `651f4ed1afc47eb82cb4c3ce14b8299d8dcab238`, SHA-256 `8246719f23c5233148a0966e4e5a4f4410e37dbe6f6d518ba496a34075896163`). The preview requires access to those remote images. It is not the byte-identical owner attachment; the original remains authoritative for branding. Codex can use this interim file for layout/interaction work while the exact attachment is transferred. Do not treat its sample data as runtime rules.
