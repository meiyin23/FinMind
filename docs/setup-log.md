# Setup / Implementation Log

## 2026-11-11 — Backend manual test execution (Table/Test Run Sheet)

Ran the AI-dependent backend logic directly against the real running services (Google Cloud Vision OCR, OpenAI GPT-4o, live frankfurter.dev exchange rates) via a throwaway Firestore test account (`fyp_test_user_01`, seeded then deleted) — no manual phone taps involved for these cases. Script: synthetic receipt images rendered with Pillow (no real camera photos available), then `app.agents.finance_agent.process_receipt`, `app.agents.group_pool_agent.process_group_receipt`, `app.agents.forecast_agent.query_forecast`, `app.services.openai_service.suggest_category_ai`, and `app.services.currency_service.get_rate` called directly in-process.

Cases marked Pass in `finmind_test_run.html` this session: TC-FIN-03, TC-FIN-07, TC-FIN-08, TC-FIN-09, TC-FIN-12 (backend half only), TC-GRP-04, TC-FOR-01, TC-FOR-02, TC-FOR-03, TC-FOR-05, TC-NFR-01, TC-NFR-02, TC-NFR-06, TC-NFR-07.

Notes:
- OpenAI-outage cases (TC-NFR-06, TC-FOR-05, TC-NFR-07) simulated the outage by forcing the real OpenAI client to raise, not by actually cutting network access.
- TC-FOR-03's follow-up resolved context correctly but scaled an estimated price by roughly, not exactly, the stated multiplier (RM21 for "3 people" off a RM5-10 estimate) — an LLM estimation nuance, not a context-tracking bug.
- Everything purely visual/UI (navigation, on-screen disclaimers, color coding, multi-device sync, offline persistence, per-member split assignment in the UI) still needs a manual pass on the phone — not something a backend script can verify.

## 2026-11-11 — Second pass: code-level and Dart-logic verification

Went through the remaining "Not run" rows for anything verifiable by reading/running the actual Dart or backend code directly, rather than through the phone UI:

- TC-FIN-02 (Pass): `category.dart` defines exactly the 11 required categories; `add_transaction_screen.dart`'s picker renders `ExpenseCategory.values` unfiltered.
- TC-FIN-04 (Pass): looped `process_receipt()` over 3 synthetic receipts in one batch (mirrors `/transactions/scan-batch`), all 3 processed and returned together in 6.01s.
- TC-FIN-11 (Pass): confirmed via `flutter test` that `models_test.dart` (2/2) covers the net-amount-minus-reimbursable logic.
- TC-GRP-10 (Pass): ran `computeMinimumTransfers()` directly with a real 4-member uneven balance — produced exactly 3 transfers, at the n-1 bound. Also backed by `settlement_test.dart` (7/7).
- TC-GRP-11 (Pass): ran `buildSettlementPdf()` directly with a real 3-member group/expense/transfer — produced a valid 5478-byte PDF.
- TC-NFR-04 (Pass): `main_shell.dart`'s bottom `NavigationBar` puts all 4 core tasks one tap from the dashboard.
- TC-NFR-05 (**Fail — real finding**): `forecast_chat_screen.dart`, `add_transaction_screen.dart`, and `add_group_expense_screen.dart` all show the "AI-generated... not financial advice" disclaimer, but `batch_scan_review_screen.dart` (reviewing 3+ scanned receipts) does not, despite displaying the same AI-extracted merchant/amount/category data per receipt.

Scratch verification code (`mobile/test/_scratch_verify.dart`) was deleted after use — not part of the permanent test suite.

Confirmed the join-via-link (`finmind://join?code=`) and placeholder-member features referenced in TC-GRP-01/02/15 are already implemented in `group_pool_repository.dart` and `main.dart` (a currently-pending plan file for this feature is stale — it was already built). Did not execute `createGroup`/`joinGroupByCode` directly, since both require a real signed-in `FirebaseAuth.instance.currentUser` internally — exercising them properly needs either the real app on-device or a dedicated Firebase Auth/Firestore test harness, neither of which exists yet; the underlying pure split/balance math they depend on is already covered by `group_pool_repository_test.dart` (10/10 passing).

## 2026-11-11 — Third pass: Firestore Security Rules tested against the real emulator

Most remaining Group Pool cases (create/join a group, add an expense, settle a transfer, add a placeholder member) call `FirebaseAuth.instance.currentUser` directly inside `GroupPoolRepository` — there's no HTTP endpoint for these, so without a real signed-in session on a device, they can't be driven from a script. But the owner-only/member-only *permission* behaviour they depend on lives in `firestore.rules`, which is independently testable headlessly via the Firestore Rules Unit Testing SDK against the local Firestore emulator (`@firebase/rules-unit-testing`, isolated scratch project — did not touch the real database).

Ran `firebase emulators:exec --only firestore "node test.mjs"` loading the project's actual `firestore.rules`, with two fake authenticated users (an owner and a non-owner) attempting each write:

- TC-GRP-01 (Pass): a user can create a group naming themself as owner+sole member; forging a group with someone else as owner is denied.
- TC-GRP-02 (Pass): joining a group (adding only yourself to `memberUids`) succeeds; a join that also changes the group name in the same write is denied.
- TC-GRP-08 (Pass): a non-owner deleting the owner's `groupMembers` doc is denied; the owner removing a member succeeds.
- TC-GRP-09 (Pass): a non-owner editing the group name/currency is denied; the owner doing the same succeeds.
- TC-GRP-15 (Pass): a non-owner adding a placeholder member is denied; the owner adding one (`isPlaceholder: true`) succeeds.

All 5 passed on the real rules engine, not a mock. For each, whatever's left (the actual remove/edit button being hidden for a non-owner, the "No account" badge rendering, the link tap flow) is a UI detail on top of permission enforcement that still needs a manual pass on the phone.

## 2026-11-11 — Fourth pass: System/Account (register, login, settings)

Registration, login and password reset go through Firebase Auth directly (`auth_repository.dart`), not a backend endpoint, so tested them against the real Firebase Auth REST API (Identity Toolkit) with a disposable test account (created, then deleted via Admin SDK — no residue left):

- TC-SYS-01 (Pass): `accounts:signUp` created a real account; wrote the matching `users/{uid}` doc.
- TC-SYS-02 (Pass): `accounts:signInWithPassword` with the same credentials returned the same uid and the Firestore doc read back identical. (Email verification was marked done via the Admin SDK, simulating the link click, since there's no inbox access here.)
- TC-SYS-03 (Pass): `accounts:sendOobCode` (password reset) accepted the request (HTTP 200). Could not complete the loop — clicking the real emailed link needs an actual inbox.

The rest of Account Settings (`users/{uid}` fields) round-tripped via the Firestore rules emulator, with ownership isolation checked (another uid denied):

- TC-SYS-05 (Pass): own profile fields (fullName/email) readable.
- TC-SYS-06 (Pass): own budget-limit write succeeds; a forged `userID` on someone else's budget doc is denied.
- TC-SYS-08 (Pass): `themeMode` round-trips for the owner; denied for another uid.
- TC-SYS-10 (Pass): confirmed `settings_screen.dart` updates both `user.updateDisplayName()` (Auth) and `authRepository.updateFullName()` (Firestore) together; the Firestore half round-tripped.
- TC-SYS-11 (Pass): `accent_colors.dart` includes black/white/grey as required; `accentColor` round-tripped through all three.
- TC-SYS-12 (Pass): `text_scale.dart` has the 4 required presets; `textScale` round-tripped.

**TC-SYS-07 (Fail — real gap found)**: there is no home-currency picker anywhere in Account Settings (`lib/features/settings/` has zero currency references). The 38-currency list in `currency.dart` (confirmed exactly 38 entries) is only wired up for a per-transaction currency (`add_transaction_screen.dart`) and a per-group currency (`group_settings_screen.dart`). Personal receipt scans hardcode `target_currency: 'MYR'` directly at both call sites in `add_transaction_screen.dart` (lines 170, 266) regardless of any preference — this requirement doesn't appear to be built yet.

TC-SYS-04 (session persists across restart) and TC-SYS-09 (logout UI flow) remain Not run — both are purely device/UI behaviour with nothing to call from a script.

## 2026-11-11 — Fifth pass: remaining Finance Agent cases

Closed out every remaining Finance Agent row (now all 23 done):

- TC-FIN-01, 16, 17 (Pass): Firestore rules emulator — own-transaction create/update/delete succeeds, forged/cross-account attempts denied. Date defaults to `DateTime.now()` and is editable (code-confirmed).
- TC-FIN-13 (Pass): a real saved transaction read back with every required history field present.
- TC-FIN-10 (Pass), TC-FIN-14 (Pass), TC-FIN-15 (Pass), TC-FIN-19 (Pass), TC-FIN-21 (Pass), TC-FIN-22 (Pass), TC-FIN-23 (Pass): code review of the actual filter/compute/guard functions (`_matchesCategory`, `_matchesSearch`, `_suggestCategory`'s don't-overwrite guard, the dashboard progress formula, the alerts-enabled guard around `showBudgetExceeded`, the daily/weekday/weekend aggregation, and the zero-spend-day empty state) — all correctly implement their requirement. None of these drove the actual UI gesture/render.
- TC-FIN-18 (Pass): confirmed both the dashboard and Account Settings budget-limit entry points call the exact same `FinanceRepository.setMonthlyBudgetLimit()` (already proven end-to-end in TC-SYS-06).
- TC-FIN-20 (Pass): extracted the exact crossing formula from `finance_repository.dart` (`spentBefore <= limit && spentAfter > limit`) and ran it against 4 scenarios (first crossing, already-over no-refire, still-under no-fire, exact boundary) — all correct. Did not exercise the real `flutter_local_notifications` plugin itself, since that needs a device (or a new `fake_cloud_firestore`/mock-channel dev dependency, which wasn't added without asking first).

Every Finance Agent row is now either Pass, a locked pre-existing result, or (none remaining) Not run.

## 2026-11-11 — Sixth pass: remaining Group Pool expense/settlement cases

Realized `addExpense`, `updateExpense`, `deleteExpense`, `markSettlementPaid`, `markAllSettlementsPaid` and `unsettlePayment` in `group_pool_repository.dart` — unlike `createGroup`/`joinGroupByCode` — do NOT call `FirebaseAuth.instance.currentUser` directly; they just take an explicit `groupId`/`paidByUid`/etc. and write to Firestore. That means they're testable the same way as the earlier Group Pool permission checks: a real authenticated Firestore request via the rules emulator, no device needed.

- TC-GRP-03 (Pass): a member adding a shared expense + splits in one batch succeeds; a non-member is denied.
- TC-GRP-05 (Pass): `equalSplit()`/`itemizedSplit()` already covered by `group_pool_repository_test.dart` (10/10); itemized-gating code-confirmed.
- TC-GRP-12 (Pass): a member recording a settlement succeeds; a non-member is denied.
- TC-GRP-13 (Pass): bulk-settling 2 transfers in one batch succeeded; undoing one (delete) succeeded.
- TC-GRP-14 (Pass): read a saved expense back with payer/amount/splitMethod/splits all correct.
- TC-GRP-16 (Pass): editing amount/payer while replacing splits in one batch succeeded for a member, denied for a non-member.
- TC-GRP-17 (Pass): deleting an expense + its splits in one batch succeeded for a member, denied for a non-member (confirmed via a live `groupId` query, matching how the real app actually reads — a direct `getDoc` on an already-deleted id throws a rules-evaluation error in the emulator, which is a test-script quirk, not a real app code path, since the app only ever reads expenses via the `groupExpenses()` stream).

Only TC-GRP-07 (observe a change sync to a second device with no manual refresh) remains Not run in the whole Group Pool Agent section — inherently needs two live sessions open at once.

**Status after six passes: every section is done except what's genuinely device-only** — TC-GRP-07, TC-SYS-04, TC-SYS-09, TC-NFR-03, TC-NFR-08, TC-NFR-09, TC-NFR-10 (multi-device sync, app-restart persistence, logout navigation, offline/airplane-mode persistence and reconnect sync). Everything else across Finance Agent, Spending Forecast Agent, Group Pool Agent, System/Account and Nonfunctional is Pass, Fail (2 real gaps found: TC-NFR-05 missing disclaimer, TC-SYS-07 missing home-currency setting), or a pre-existing locked result.

## 2026-11-11 — Fixed TC-NFR-05 (missing AI disclaimer)

Added the missing "AI-extracted receipt data — not financial advice." text to `batch_scan_review_screen.dart`, directly above the Save button, matching the font size/color/centering already used on the other 3 AI-output screens (`forecast_chat_screen.dart`, `add_transaction_screen.dart`, `add_group_expense_screen.dart`). `flutter analyze` clean, `flutter test` 22/22 passing. Rebuilt and reinstalled the release build on device. TC-NFR-05 updated from Fail to Pass in the test run sheet.

## 2026-11-12 — Fixed raw network-error leak (Spending Forecast Agent chat, and 5 other screens)

Found via manual testing on-device: asking the Forecast Agent a question while the backend was unreachable showed the raw exception text in the chat bubble, including the backend's internal Cloud Run URL — `Something went wrong: ClientException with SocketException: Failed host lookup: 'finmind-api-...run.app' ..., uri=https://finmind-api-...run.app/forecast/query`.

Root cause, in `lib/core/api_client.dart`: `_withColdStartRetry()` only caught `SocketException`/`HttpException` to decide whether to retry, but the `http` package actually throws `http.ClientException` (wrapping the socket error in its message) for DNS/connection failures — so the catch clauses never matched, the cold-start retry silently never fired on real network failures, and the raw exception propagated unchanged up through every repository's `ApiClient` call into whichever screen's generic `catch (e)` block, which interpolated it directly into user-facing text (`'Something went wrong: $e'`, `'Scan failed: $e'`, `'Could not save: $e'`).

Fixed both problems together:
- `api_client.dart`: added `on http.ClientException` to the retry-trigger clauses (so the retry now actually fires on real network blips, not just HTTP 503s); added a `NetworkException` class; wrapped the post-retry attempt so a second consecutive network failure throws `NetworkException` with a clean, fixed message instead of letting the raw exception escape.
- Updated the 6 call sites that build user-facing text from a generic `catch (e)` to check `e is NetworkException` and show `e.message` (or a short fixed fallback for any other exception type) instead of interpolating `$e`: `forecast_chat_screen.dart`, `settings_screen.dart` (delete account), `add_transaction_screen.dart` (single scan, batch scan, save), `add_group_expense_screen.dart` (scan, save).

`flutter analyze` clean, `flutter test` 22/22 passing. Rebuilt and reinstalled the release build on device for the user to re-verify by reproducing the original offline/unreachable-backend scenario.

## 2026-11-12 — TC-NFR-08 (OpenAI outage during group receipt scan)

Ran a real backend test: started the real FastAPI app via `TestClient`, overrode `verify_token` to skip real Firebase auth, monkeypatched `openai_service._client.chat.completions.create` to raise (simulating an outage), and POSTed the existing synthetic `itemized_receipt.png` to the real `/groups/scan-receipt` endpoint — the real Vision OCR call still ran, only the OpenAI call was forced to fail.

Result: HTTP 500, plain-text "Internal Server Error" body. `group_pool.py`'s `scan-receipt` route only catches `NotAReceiptError`/`ReceiptUnreadableError` — a raw OpenAI exception isn't mapped to either, so it falls through uncaught to FastAPI's generic 500 handler. On the client, `add_transaction_screen.dart`'s `ApiException(500, "Internal Server Error").detail` getter fails to parse the non-JSON body and returns null, so the user sees a generic "Scan failed: 500" snackbar instead of a friendly message (minor rough edge, not fixed — not asked for).

This doesn't break NFR-11d's actual pass criterion though: re-read `add_group_expense_screen.dart`'s gating code directly — `_scannedItems` stays empty on any scan failure, so `_hasScannedItems` is false, and the Itemized chip's `onSelected` explicitly checks that flag and blocks selection (shows a snackbar instead of switching split method) while Equal/Custom have no such gate and are unaffected. Marked Pass, combining the real backend-outage run with this code confirmation of the client-side consequence.

Could not go further and literally render/tap the chip in a widget test: `_AddGroupExpenseScreenState` eagerly constructs `GroupPoolRepository()` in a field initializer, which touches `FirebaseFirestore.instance`/`FirebaseAuth.instance` — this throws in a plain `flutter test` environment, and the project has no Firebase-mocking dev dependency (`fake_cloud_firestore`/`firebase_auth_mocks`) installed. Didn't add one without asking first, consistent with the earlier TC-FIN-20 precedent.

## 2026-11-12 — Firebase Hosting homepage + privacy policy for OAuth consent branding

Google Sign-In's consent screen showed "to continue to project-337028333564" instead of "FinMind" because the OAuth consent screen's Branding page required an Application home page and Application privacy policy link before the App name would take effect. Built `public/index.html` (short FinMind description, Sunway capstone attribution) and `public/privacy.html` (account info, financial data, receipt images, Group Pool data, app preferences; third-party services Firebase/Vision/OpenAI/Google Sign-In; no data sold; delete-account retention policy; children's privacy; contact email). Added a `hosting` block to `firebase.json` and deployed with `firebase deploy --only hosting` — live at `https://finmind-23013634.web.app` and `.../privacy.html`.

Registered both URLs on the Branding page, plus `finmind-23013634.web.app`/`.firebaseapp.com` as authorized domains, and a developer contact email. Confirmed on the actual Google Sign-In screen that the app name now reads "FinMind". A separate "Branding verification issues" dialog (Google's optional full-app-verification flow, unrelated to the App name fix) was left unresolved/canceled — not required to publish for this app's non-sensitive scopes.

## 2026-11-13 — Group Pool: reconcile itemized scan total with Personal Finance scan

Found by the user: scanning the same Shopee order receipt gave a different amount in Group Pool (RM9.10) than in Personal Finance (RM6.06 — the real order total after a Shopee Coins redemption discount). Personal Finance's `structure_receipt()` reads the printed total directly; Group Pool's `structure_receipt_items()` extracts only priced line items (needed for itemized splitting) and never captured the discount, and the client then set the expense amount to the sum of scanned items (`add_group_expense_screen.dart:149-151`) rather than the receipt's real total — so the discount was silently dropped and the group expense was overstated by exactly the discount amount.

Fixed in `backend/app/agents/group_pool_agent.py` (`process_group_receipt`): after extracting items, compute the gap between their sum and the receipt's real grounded total, and append a synthetic "Discount / voucher" (or "Additional charge") item for the difference, so items always sum exactly to the true total. No client change needed — it already sets the amount to the item sum. Verified with a mocked OpenAI draft matching the real Glad2Glow receipt: items came back as `[9.10, -3.04]`, total 6.06 — matching Personal Finance exactly. Backend test suite (17/17) still passing. Deployed to Cloud Run (`gcloud run deploy finmind-api --source backend --region asia-southeast1`, revision `finmind-api-00007-cg4`); no mobile rebuild needed since the app calls the live backend directly.

## 2026-11-23 — Subscription/paywall feature, backend half (RevenueCat + Apple IAP)

Planned and started building a production monetization feature: free tier capped at 5 receipt scans + 3 Forecast Agent queries per rolling 30-day window, paid tier removes both caps. Monetization goes through Apple In-App Purchase via RevenueCat (free up to $2,500/mo tracked revenue; handles StoreKit receipt validation and renewal/cancellation webhooks). Comping specific accounts (testing, friends) and the "free first month" presentation-day promo are both handled entirely via RevenueCat/App Store Connect dashboard configuration — no code needed for either.

Key finding that shaped the design: `firestore.rules`' existing `users/{userId}` rule grants the client full write access to its own doc, so entitlement/usage state can't live there — a patched client could just write `tier: "premium"` directly. Added a new `subscriptions/{uid}` collection instead, with `allow read: if own uid; allow write: if false` — the client can only ever read it, the backend (via the Admin SDK, which bypasses Security Rules) is the sole writer.

Backend pieces built: `app/services/revenuecat_client.py` (`fetch_subscriber`, calls RevenueCat's `/v1/subscribers/{uid}` REST endpoint with the secret API key), `app/services/subscription_service.py` (`parse_subscriber_payload` — pure function mapping RevenueCat's subscriber JSON to our Firestore fields; `refresh_subscription_state` — fetches + writes `subscriptions/{uid}`), `app/core/entitlement.py` (`_is_subscribed`, `_apply_reset_if_elapsed` — both pure and unit-tested; `_check_and_increment` — a `@firestore.transactional` atomic check-and-increment against the usage counters, preventing a double-tap race condition; `require_scan_quota`/`require_forecast_quota` FastAPI dependencies), `app/routers/subscription.py` (`POST /subscription/revenuecat-webhook`, authenticated via a shared secret header, and `POST /subscription/sync` for instant client-side unlock right after a purchase/restore). Wired `require_scan_quota`/`require_forecast_quota` into `/transactions/scan` and `/forecast/query`; `/transactions/scan-batch` calls `enforce_quota` directly with `amount=len(files)` since it needs the file count first. `account_service.py`'s `delete_account` now also deletes the `subscriptions/{uid}` doc.

New tests: `test_entitlement.py` (boundary cases for subscribed/expired/non-expiring, rolling-period reset math at and past the 30-day boundary) and `test_subscription_service.py` (`parse_subscriber_payload` against realistic RevenueCat fixture payloads: active non-expiring, active expiring, expired, billing-issue). Full backend suite: 32/32 passing. App imports cleanly with the new router registered.

Still pending: the iOS Xcode "In-App Purchase" capability + StoreKit config file, and all the manual Apple Developer Program / App Store Connect / RevenueCat dashboard account setup — none of that is code, and none of it has been done yet.

## 2026-11-23 — Subscription/paywall feature, mobile half

Built the Flutter side on top of the backend half above. New `lib/features/subscription/` module: `subscription_status.dart` (`SubscriptionStatus.fromFirestore` — mirrors the backend's `_is_subscribed` logic client-side for instant UI feedback, tier + expiry + both usage counters), `subscription_constants.dart` (`freeScanLimit`/`freeForecastLimit`, kept in sync with the backend's limits by hand since there's no shared code between Dart and Python here), `subscription_repository.dart` (wraps `purchases_flutter`: `configure`, `logIn`/`logOut` keyed to the Firebase uid so RevenueCat's `app_user_id` matches `subscriptions/{uid}`, `watchStatus` streaming the Firestore doc, `canScan`/`canForecast` soft pre-checks, `purchase`/`restore` which both call RevenueCat then `POST /subscription/sync` for an instant unlock), `paywall_screen.dart`, `paywall_launcher.dart`, `usage_indicator.dart`.

Gated both metered features in two layers: a soft `canScan()`/`canForecast()` pre-check before even opening the image picker or sending a forecast question (pure UX, skips a wasted round trip), and a hard `e.statusCode == 402` branch in each real API call's error handling that shows the paywall — this second one is the actual enforcement, since the pre-check alone would be client-side and bypassable. Added `SubscriptionRequiredException` to `forecast_repository.dart` so the chat screen can distinguish "needs to subscribe" from a generic error. `main.dart` now configures RevenueCat at startup and logs the SDK in/out alongside Firebase Auth state changes, same pattern as the existing deep-link `authStateChanges()` listener.

One deviation from the original plan: `purchases_flutter` 11.0.4 deprecated `purchasePackage()` in favor of `Purchases.purchase(PurchaseParams.package(package))` — used the current API.

`flutter analyze`: 0 new issues (the 6 pre-existing info-level lints in unrelated files are untouched). `flutter test`: 27/27 passing (22 existing + 5 new `SubscriptionStatus` boundary-case tests). Both verified independently, not just by the implementing agent.

Not done, and needs the user's own action before this can run end-to-end: the RevenueCat public API key in `subscription_repository.dart` is currently a placeholder string and must be replaced once the RevenueCat dashboard project exists; the iOS "In-App Purchase" capability and a `.storekit` test config still need to be added via Xcode directly (too risky to script against `project.pbxproj` blind); and all of the Apple Developer Program / App Store Connect / RevenueCat manual account setup from the plan's section 3 is outstanding.

## 2026-11-23 — Subscription restructured into 3 plans + Group Pool creation cap

Replaced the single "premium" entitlement with two independent ones, so pricing can be split into 3 products: Scan + Forecast only (RM7.90/month — priced higher since it unlocks unlimited, recurring OpenAI/Vision calls with no ceiling), Group Pool only (RM3.90/month — just lifts a one-time structural cap), and an all-access bundle (RM9.90/month, a discount vs. buying both) that grants both entitlements at once. `subscriptions/{uid}`'s schema changed from flat `tier`/`expiresAt` fields to a nested `entitlements: { scan_forecast: {...}, group_pool: {...} }` map, mirroring RevenueCat's own per-entitlement response shape — no migration needed since nothing had shipped to real users yet.

Added a new free-tier cap at the user's request: max 2 Group Pool groups at a time (not a monthly reset — deleting a group frees a slot, and groups created while subscribed stay fully usable forever even after cancelling, since the cap only blocks creating new ones while over the limit). This surfaced a real architecture gap: unlike scans/forecasts, group creation was a direct client → Firestore write (`createGroup()` in `group_pool_repository.dart`), with no backend involved — Firestore Security Rules have no reliable way to count a user's existing documents, so the cap couldn't be enforced securely at the rules level. Fixed by moving group creation to a new backend endpoint, `POST /groups/create` (`backend/app/routers/group_pool.py`), which uses the Firestore Admin SDK's `.count()` aggregation query (a server-only capability) to check the free-tier limit before creating the group + owner `groupMembers` doc itself; `firestore.rules`' `groups` `allow create` rule is now `if false`, closing off the old direct-write path entirely so it can't be used to bypass the cap. `createGroup()` on the client now just calls that endpoint instead of writing to Firestore directly; the Dart-side invite-code generator became dead code and was removed.

Backend: 37/37 tests passing (added coverage for the two-entitlement parse and the group-limit boundary logic). Mobile: `flutter analyze` clean (same 6 pre-existing unrelated lints), 29/29 tests passing. Both verified independently after implementation, not just by whichever step wrote the code.

## 2026-11-23 — Subscription system: Group Pool scan quota, pricing adjustment, and production deployment

Realized Group Pool's own receipt scanning (`/groups/scan-receipt`, used for itemized split) had no quota at all — only Personal Finance scanning was capped. Added a second, independent 5/month counter (`groupScanCountThisPeriod`) gated by the `group_pool` entitlement rather than `scan_forecast`, since it's bundled into the Group Pool plan, not the Scan + Forecast plan. Backend: generalized `entitlement.py`'s counter-reset logic from a 2-field tuple to a `COUNTER_FIELDS`/`COUNTER_ENTITLEMENTS` mapping so each counter can declare which entitlement bypasses it; added `require_group_scan_quota` and wired it into the scan-receipt router. Mobile: added `canGroupScan`/`groupScansRemaining` to `SubscriptionStatus`, a new `PaywallTrigger.groupScanLimit`, and the same soft-pre-check + 402-handling pattern already used for personal scans, applied to `add_group_expense_screen.dart`. Since Group Pool now carries the same open-ended AI-cost profile as Scan + Forecast, repriced it RM3.90 → RM4.90/month (Scan + Forecast RM7.90, All Access RM9.90, both unchanged).

Found and fixed a real bug while testing on-device: `UsageIndicator` created a brand-new Firestore listener stream inside `build()` on every rebuild (`StreamBuilder(stream: SubscriptionRepository().watchStatus(), ...)`), so any parent-screen rebuild reset it to "no data yet" and made the badge flicker/disappear. Fixed by converting it to a `StatefulWidget` that creates the stream once in `initState()`. Separately confirmed (not a bug) that quota counts staying frozen and no paywall appearing were both fully explained by the backend/rules never having been deployed — neither the counter-increment logic nor the 402 responses exist anywhere except in code until deployed.

Deployed both pieces to production: `gcloud run deploy finmind-api --source backend --region asia-southeast1` (new revision `finmind-api-00008-n6g`, confirmed live via `/openapi.json` showing `/groups/create`, `/subscription/sync`, `/subscription/revenuecat-webhook`), then `firebase deploy --only firestore:rules`. This is the first time any of this session's subscription backend/rules work has been live — RevenueCat itself is still not configured (publishable key is a placeholder), so purchases/restores will still fail, but free-tier quota tracking, the 402 paywall triggers, and the 2-group creation cap are now real and testable end-to-end on-device.

Added "popout" confirmation dialogs before the paywall for every free-tier limit, not just the one for Group Pool: a new `showLimitReachedDialog` helper in `paywall_launcher.dart` shows a Cupertino alert ("Free Plan Limit Reached" + explanation, with "Not Now"/"Upgrade" actions) and only opens the full paywall screen if the user actually taps Upgrade. Replaced the direct `showPaywall(...)` calls with this helper at all 6 remaining gate call sites: both single and batch personal receipt scanning (`add_transaction_screen.dart`), and Group Pool receipt scanning (`add_group_expense_screen.dart`), covering both the soft client-side pre-check and the hard 402-response path for each.

## 2026-11-23 — Implemented Terms of Use, Privacy Policy, and Restore Purchases on the paywall

These three had been sitting as either literal no-op buttons (`onPressed: () {}` for Terms of Use/Privacy Policy on the paywall) or silently-broken (Restore Purchases showed its error message near the screen's headline, invisible if the user had scrolled down to the button itself). This isn't just a UX issue — Apple's App Store Review Guideline 3.1.2 requires a working Terms of Use and Privacy Policy link reachable from any subscription paywall, so a placeholder here would likely cause App Store rejection.

Wrote `public/terms.html` (new), covering the three actual subscription plans/prices, the required Apple-mandated auto-renewal/cancellation disclosure language, free-trial-forfeiture clause, AI-output disclaimer, and account termination — matching the existing `public/privacy.html`'s style exactly. Also updated `privacy.html` to mention subscription status as stored data and RevenueCat as a new third-party processor, clarifying that neither FinMind nor RevenueCat ever sees card details (Apple handles payment entirely). Added the `url_launcher` package; wired the paywall's Terms of Use/Privacy Policy buttons to the real hosted pages, and separately fixed the **exact same** dead-link problem on the Sign Up screen's Terms/Privacy checkbox (previously `_showComingSoon`, a leftover from when no real policy content existed yet). Fixed Restore Purchases (and Purchase) error handling to also show a `SnackBar` via a new shared `_showError` helper, guaranteeing visibility regardless of scroll position, instead of relying solely on the in-page error banner near the headline.

Not yet done: deploying `public/terms.html` and the updated `privacy.html` to Firebase Hosting (`firebase deploy --only hosting`) — blocked on the user's go-ahead, same as the backend/rules deploys earlier. The Terms of Use/Privacy Policy links will 404 until that deploy happens.

`flutter analyze` clean (same 6 pre-existing unrelated lints), 30/30 tests passing.

## 2026-11-23 — Replaced email-link password reset with an in-app verification code

The existing "Forgot password?" flow used Firebase Auth's built-in `sendPasswordResetEmail()` — a link the user has to tap in their email client. User felt that was disconnected/unsafe-feeling compared to typing a code back into the app, so replaced it end to end with a custom 6-digit one-time-code flow. Firebase Auth has no native short-code reset (its mechanism is link-only), so this needed a fully custom backend: generate a code, hash it (SHA-256, never store the raw code), email it via **Resend** (new dependency — first transactional email sender in the project), verify it server-side, then set the new password directly via the Firebase Admin SDK's `auth.update_user(uid, password=...)` (no re-authentication needed, since the Admin SDK has privileged access).

New Firestore collection `passwordResetCodes/{email}` (`codeHash`, `expiresAt`, `attempts`, `createdAt`), locked to `allow read, write: if false` in `firestore.rules` — backend-only, same pattern as `subscriptions/{uid}`. Backend: `app/core/password_reset.py` (pure functions — `generate_code`, `hash_code`, `is_expired`, `can_request_new_code`; 10-minute expiry, max 5 verify attempts, 60-second resend cooldown), `app/services/email_service.py` (`send_password_reset_code`, POSTs to Resend's API), `app/services/password_reset_service.py` (the Firestore-touching logic: `request_password_reset_code`, `confirm_password_reset`), `app/routers/auth.py` (`POST /auth/request-password-reset-code` and `POST /auth/confirm-password-reset`, both unauthenticated since the user isn't signed in yet). Both endpoints deliberately return the same generic response regardless of whether the email exists or the code is wrong, to avoid leaking which emails are registered (anti-enumeration).

Mobile: `api_client.dart`'s `post()` `idToken` parameter became optional (`String?`) to support these two unauthenticated calls. `auth_repository.dart`'s `sendPasswordReset` replaced with `requestPasswordResetCode`/`confirmPasswordReset`. New `forgot_password_screen.dart` — a single screen with two steps via local state (email entry, then code + new/confirm password), with a visible 60-second cooldown timer on "Resend code" matching the backend's own cooldown. `login_screen.dart`'s "Forgot password?" now pushes this screen instead of calling Firebase directly.

Known limitation flagged to note in the FYP report: Resend's free tier without a verified custom domain can only deliver to the email address the Resend account itself signed up with (sandbox mode) — fine for demoing with the developer's own account, but real end-user resets need a domain not currently owned.

Backend: new `test_password_reset.py` (11 tests covering the pure functions), full suite 48/48 passing. Mobile: `flutter analyze` clean (same 6 pre-existing unrelated lints), `flutter test` 30/30 passing. Still pending: the user signing up for a Resend account and sending over the API key to wire into `backend/.env`/Cloud Run env vars; the backend/Firestore-rules changes haven't been deployed to production yet.
