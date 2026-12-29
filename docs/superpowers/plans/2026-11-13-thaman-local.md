# THAMAN local interface implementation plan

Goal: Complete the existing Arabic price-management app using mutable session-only data.
Architecture: Preserve features/models/services/shared folders. An injected ChangeNotifier session owns products, immutable price snapshots, users, units and preferences. ProductRepository remains the replacement boundary. IndexedStack keeps tab drafts alive; routed details/settings/reports share the same session.
Stack: Flutter/Dart, bundled Cairo, Flutter localizations; local PDF/XLSX generation. Android system document picker via a native channel; browser download and local desktop Downloads output. Removed unused google_fonts and its native dependencies once Cairo was bundled. Android/Gradle configuration is unchanged.
Spec: User request dated 2026-11-13 in this conversation.

Constraints: Six seed products retained; no inventory/sales/invoices, backend, authentication or Android/Gradle edits. Palette #0A3C3E #0E4A4B #F49F1C #FFFFFF #E2F1EE #052627. Arabic RTL. Three decimals; finite nonnegative prices. Viewer reads/searches only. Session data resets on restart.

- [x] Test price validation, Arabic input, margin equations, changes/history, permissions, CRUD and filtering; run RED.
- [x] Implement session models, pricing utilities, product repository and session services; run domain tests.
- [x] Bundle Cairo; apply palette, responsive shell, retained tab state and role simulation.
- [x] Complete products/editor/details, pricing calculator, home, history, staff/activity and settings/units.
- [x] Generate and save filtered PDF/XLSX locally; test file signatures and content.
- [x] Exercise every screen and main mutations in widget tests, including viewer restrictions and draft retention.
- [x] Run format, flutter analyze, full tests and Android debug build; report actual results.

Review focus: zero cost/sale margin, 100% sale margin, Arabic decimal separators, deleting selected entities, changing role with an editor open, inclusive date boundaries and empty reports. Do not sum per-unit price differences and label them realized profit. Historical snapshots retain currency, names and units after edits/deletion.

Review result: independent code review found a canceled product selection displaying the wrong item and stale calculator defaults after settings edits. Both reproduced RED then passed GREEN. A long-list search field losing text was also reproduced and fixed with owned controllers. Repository wholesale contract updated. No deferred review findings.

Final verification (2026-11-14): flutter analyze --no-pub: no issues. flutter test --no-pub: 28 passed. Android Gradle assembleDebug --offline for android-arm64: BUILD SUCCESSFUL. APK confirmed to contain lib/arm64-v8a/libflutter.so and bundled Cairo. Universal build remains dependent on downloading uncached ARMv7/x86_64 engine artifacts. No physical-device UI or native save-picker test was performed.
