# INTIKHAB-FLUTTER-FINAL-AUDIT-01

Flutter audit, backend compatibility check, repairs, and full election E2E testing.

- **Date:** 2026-12-18
- **Flutter app:** `election/`, version 1.2.4+25 (Flutter 3.47.5, Dart SDK ^3.11)
- **Backend:** `election-backend/` (Next.js 16.5.3, Node 26.7)
- **Release status: PASS WITH CONDITIONS** (§12)

Nothing was committed, pushed or deployed. No Next.js source was modified. The production database was **only read**.

---

## 1. Executive summary

Flutter talks to 13 `appapi` endpoints. All 13 are now compatible with the current Next.js backend. The audit confirmed and fixed **19 Flutter defects**. The most serious ones:

- Attendance is now checked per stage. Non-attended voters were locked out of every stage.
- Voting has a double-submit guard and safe handling of lost responses.
- A response belonging to the previous account could be shown after an account switch.
- Hidden vote totals were displayed as "0 votes".
- Every refresh showed a spurious "forbidden" error.
- The session was dropped on rate-limit (429) responses.

**Production finding.** The backend `.env` points at the production database. `https://intikhab.app` and the local server return the identical `appsettings` document. With the owner's approval, all write testing ran against an **isolated local copy** of the test election. That copy ran on a separate MongoDB replica set and a separate Next.js instance. Production was re-checked afterwards and is unchanged (4 ballots, 4 appeals, final-results stage).

**Verified on the iPhone 16 Pro simulator (iOS 18.1):**
- 38 unit tests pass and `flutter analyze` is clean.
- A full **A–H election lifecycle** test with **33 checkpoints passes**. It uses real Firebase phone login with the two test accounts and real votes against the real backend code.

---

## 2. Backend compatibility

The reference is the current `election-backend/src/app/api/appapi/**` and `_core/**`.

| Endpoint | Method(s) used | Status | Notes / correction |
|---|---|---|---|
| `/api/appapi/appsetting/` | GET | ✅ | Accepts `APP_TOKEN` before login. Path normalized (see below). |
| `/api/appapi/electionsettings/` | GET | ✅ fixed | `attendRequired` is now **per stage** (`IStage.attendRequired`, default `true`). Flutter read a missing election-level field that defaulted to `true`. |
| `/api/appapi/checkuser/` | GET | ✅ | Returns `Ok` / `NOT_FOUND` / `LOGIN_PERIOD_NOT_ACTIVE`. All three handled. |
| `/api/appapi/user/` | GET | ✅ fixed | Requires `deviceToken` (min 1). Limited to 5 requests/min. See defects D3 and D4. |
| `/api/appapi/voters/` | GET, PATCH | ✅ | `photoURL` field. Pagination `meta.total` is now used. Nomination, seconding and confirm/withdraw payloads verified end-to-end. |
| `/api/appapi/voting/` | POST | ✅ fixed | `{candidateIds}` returns 201 `{_id}`. Ten denial codes are now mapped (see §6). |
| `/api/appapi/voting/` | GET (results) | ✅ fixed | Returns `rank` and `voteCountsVisible`. When counts are hidden, `votes` is sent as 0. Returns 403 outside the two result stages. |
| `/api/appapi/appeal/` | POST | ✅ | The backend checks the stage for each appeal type. |
| `/api/appapi/storage/` | POST multipart | ✅ fixed | Response is `{ok, fileUrl}`. The client no longer forces `Content-Type` (needed so Dio sets the multipart boundary). |
| `/api/appapi/polls/` | GET | ✅ | Limited to 5 requests/min. |
| `/api/appapi/pollresponse/` | POST | ✅ | Errors are now shown instead of swallowed. |
| `/api/appapi/notifications/` | GET | ✅ | Read-only for app users. |
| `/api/appapi/advertises/` | GET | ✅ | — |

**Path normalization.** `next.config.ts` sets `trailingSlash: true`. Six GET paths without the trailing slash took an extra 308 redirect and relied on the redirect keeping the `Authorization` header. All `Paths` now end in `/`. All write paths already did, and dart:io does not follow redirects for POST or PATCH.

**Response envelope.** `{ok, data, error:{code,message,fields?}, meta}` is handled centrally. Two other shapes are handled too:
- the legacy `{ok:false, error:"string"}` from storage;
- non-JSON or HTML proxy error pages.

A 2xx response with `ok:false` is treated as an error.

**Error mapping** (`lib/api_error.dart`):
- A specific business key wins over a generic code. For example, `FORBIDDEN` + `already_nominated` shows "already nominated".
- Known English backend messages are mapped to translation keys.
- Unknown server text falls back to a localized generic message for the status code. Raw server text, Dio internals and IP addresses are never shown.
- Cancelled requests are silent.

The following cases all have specific Arabic messages: 400, 401, 403, 404, 405, 409, 413, 415, 422, 429, 5xx, timeout, connection failure, invalid response, and expired session.

---

## 3. Authentication and security

- **Firebase phone auth.** The two test accounts are Firebase **fictional test numbers**, and their values are **OTP codes** (not passwords). Login was verified on the simulator.
- **Firebase Auth error mapping.** Errors are now mapped to specific messages:
  - `invalid-verification-code` → wrong code
  - `session-expired` → code expired
  - `too-many-requests` → rate limit
  - `network-request-failed` → network error
  - `invalid-app-credential` and `captcha-check-failed` → app verification failed
- **ID tokens.**
  - Every request uses `getIdToken()`, which refreshes the token when it is about to expire. The old code used a cached token that could be expired.
  - On a 401, the request is retried **once** with a force-refreshed token. This is safe for writes: every route authenticates before doing any write. Multipart requests are not retried.
  - A transient token-fetch failure keeps the last token instead of sending the app token.
- **Session restoration.** Verified on a real cold start: the simulator reopened straight into the restored account.
- **Logout and account switching.**
  - Logout now clears all per-account state: profile, voters, selections, results, settings, poll and notifications.
  - Logout bumps a session epoch. Any response that started before logout is discarded. Without this, a slow in-flight `/user` reply showed **the previous account's profile**; the E2E caught this and it is fixed.
- **App Check.** The Flutter app has App Check commented out, and the backend **never verifies** App Check tokens (no references in `src/`). So App Check errors cannot occur today. Enabling App Check is a joint Flutter + backend change. It needs:
  - the debug provider on the simulator, with the debug token registered in Firebase Console → App Check → Manage debug tokens and supplied at run time, never committed;
  - DeviceCheck or App Attest in release builds.
  - Production enforcement was not touched.
- **Credentials.**
  - No test phone numbers or OTPs are in source. The E2E receives them through `--dart-define` at run time.
  - The pre-existing default `APP_TOKEN` in `lib/env.dart` is committed in source. It is a public pre-login token by design, since it ships in the binary. Rotate it if it is considered secret.
- **Authorization is enforced by the backend.** Verified in the E2E: H1, H2, C2, C4, C6, C7 and D1–D8.

---

## 4. Functional verification

| Area | Result | Evidence |
|---|---|---|
| Login / logout / account switch | ✅ Verified | E2E A1, A3, A4 |
| Session restore on cold start | ✅ Verified | Simulator run 1 |
| Election settings and stage resolution | ✅ Verified | E2E A2; unit tests |
| Voter list and pagination total | ✅ Verified | E2E B1 |
| Nomination, seconding, confirm | ✅ Verified | E2E C1–C8 |
| Voting and duplicate protection | ✅ Verified | E2E D1–D8, E1–E3 |
| Results (hidden counts, totals, rank, publication) | ✅ Verified | E2E F0–F3; screenshot of the final-results screen |
| Appeals with attachment | ✅ Verified (create) | E2E G1–G3 |
| Appeal status visible in Flutter | ⚠️ Not supported | The app has no appeal list. Status was changed by the committee and verified in the database only (G4). |
| Profile edit (photo / CV upload) | ◻️ Not executed | Code reviewed; error handling fixed. The upload path itself was verified in G1. |
| Polls, notifications, ads | ◻️ Not executed end-to-end | Code reviewed; error handling fixed. |
| Push notifications | ◻️ Not executed | Data-only push crash and duplicate listeners fixed (D9, D10). |

---

## 5. Election E2E testing

**Environment.** The run used:
- an isolated MongoDB 8.2 single-node replica set (`election_e2e`);
- a copy of the production test election, made **read-only**: elections, voters, users, roles, app settings, notifications (no ballots, appeals or audit events);
- a second Next.js dev server on `127.0.0.1:3005`, running the **unmodified** backend source with only `MONGODB_URI`, `MONGO_DB` and `STORAGE_ROOT` overridden.

Firebase Auth was the real project.

Two helper services ran on loopback only:
- `:3006` stood in for the committee dashboard: stage changes, attendance, appeal review.
- `:3007` was a "lossy" proxy that forwards a request, lets the server commit it, then drops the connection before the response.

Test: `integration_test/election_e2e_test.dart`. It ran on the iPhone 16 Pro simulator with the real `MyApp`, controllers and Dio client. Run command is in the file header. Final run: **`All tests passed!`, exit 0.**

| # | Step | Result |
|---|---|---|
| A1–A2 | Account 1 logs in (Firebase OTP); profile and current stage load | ✅ |
| B1 | Voter list visible, total 5 | ✅ |
| C1 | Account 1 nominates two members (database: `Nominated`, nominator recorded) | ✅ |
| C2 / C3 / C4 | Nominator seconding own nominee / duplicate nomination / writing protected `voteStatus` | ✅ Rejected: `FORBIDDEN` / `already_nominated` / `FORBIDDEN` |
| A3 | Logout, then Account 2 logs in; previous state cleared | ✅ |
| C5 / C6 | Account 2 seconds a member / self-seconding | ✅ Seconded / ✅ Rejected |
| C7 / C8 | Nomination outside its stage / candidate self-confirm in the confirm stage | ✅ Rejected / ✅ Confirmed |
| D1 | Vote outside the voting stage | ✅ Rejected `VOTING_STAGE_NOT_ACTIVE`, 0 ballots |
| F0 | Results before publication | ✅ Rejected `results_not_published` |
| D2 | Voting list shows only the 2 confirmed candidates | ✅ |
| D3 / D4 | Ballot with a non-candidate / more selections than `voteCount` | ✅ Rejected `INVALID_CANDIDATES` / `INVALID_BALLOT` |
| D5 | **Double tap**: two submissions in the same frame | ✅ Outcomes `recorded` + `ignored`; **exactly 1 ballot**; app shows "voted" |
| D6 | Direct duplicate POST | ✅ Backend rejects `ALREADY_VOTED`; still 1 ballot |
| D7 | Real home screen in the Voting stage | ✅ "Already voted" chip shown, no submit button |
| D8 | Non-attended voter tries to vote | ✅ Rejected `VOTER_NOT_ELIGIBLE` |
| E1–E2 | **Lost response:** server committed the vote (proxy log `DROPPED response 201`) but the connection dropped | ✅ App re-checked `voteStatus`, reported **recorded**, made no retry; 2 ballots total |
| E3 | Manual re-submit afterwards | ✅ Blocked; still 2 ballots |
| F1 | Preliminary results while counts are unpublished | ✅ Tallies redacted (no misleading "0 votes") |
| F2 | Counts published | ✅ Candidate 2 = 2 votes (rank 1), candidate 3 = 1 vote (rank 2); matches the ballots |
| G1–G3 | Upload attachment, submit `Result` appeal; disallowed appeal type | ✅ Database: `Pending`, 1 attachment / ✅ Rejected |
| G4 | Committee sets the appeal to `Acceptable` | ✅ (database) |
| H1 / H2 | Voter token on the staff settings API / voter creating a poll | ✅ Rejected (401 / 403) |
| F3 | Final results published | ✅ Top-ranked candidate correct |
| A4 | Logout clears the Firebase session and all state | ✅ |

**Final isolated-DB state:** 2 accepted ballots, 1 appeal (`Acceptable`), and the nomination chain as expected. The data is kept in the session scratchpad; it was not deleted.

**Not executed:**
- slow-network throttling;
- a real app restart *after* voting. The persisted `voteStatus` comes from the server, so this is covered indirectly by D7 and E2.
- the committee actions through the real dashboard UI (the control service wrote the same fields directly).

---

## 6. Defects and corrections

| ID | Severity | Defect / root cause | Owner | Fix (files) |
|---|---|---|---|---|
| D1 | **High** | Flutter read `election.attendRequired`, which the backend no longer sends. It defaulted to `true`, blocking non-attended voters in every stage. | Flutter | Per-stage `attendRequired`; first-enabled-active-stage rule shared with the backend (`models/election_setting.dart`, `election_setting_controller.dart`, `election_main.dart`) |
| D2 | **High** | No in-flight guard on voting. A timeout was treated as failure, so a vote that the server had committed looked failed. | Flutter | `submitVoting` guard; ambiguous outcomes re-check the server; never auto-retries (`voters_controller.dart`, `api_error.dart` `isIndeterminate`) |
| D3 | **High** | Any profile error, including 429 from the 5/min limit, set `userInfo=null` and logged the user out of the UI. | Flutter | Keep the profile on transient errors; de-duplicate requests; 15 s cache; forced reloads never reuse an older in-flight request (`user_controller.dart`) |
| D4 | Medium | On iOS, FCM `getToken()` throws without APNs, which aborted the profile load. | Flutter | Guarded with timeout and last-known token (`pub_funtion.dart`) |
| D5 | **High** | After logout or account switch, an in-flight response from the previous account repopulated state. Found by the E2E. | Flutter | `SessionEpoch` guard in all data controllers; `resetSession()` on logout |
| D6 | **High** | Results showed "0 votes / 0%" when the server hid tallies. The percentage was computed against the first page of voters. | Flutter | `voteCountsVisible` and `rank` parsed; hidden counts labelled; `meta.total` used (`models/result.dart`, results tile) |
| D7 | Medium | `refreshApp` always requested results; outside the result stages that is a 403, so every pull-to-refresh showed an error. | Flutter | Results fetched only in the two result stages |
| D8 | Medium | Business errors (already nominated, voting closed, …) were shown as the generic "forbidden"; some raw English and `e.toString()` were shown. | Flutter | Rewritten mapping (`api_error.dart`); appeal sheet, polls and profile use it |
| D9 | Medium | `ElectionMain` added a new FCM `onMessage` listener on every rebuild, causing duplicate local notifications. | Flutter | Registered once per process |
| D10 | Medium | Null-assert crash on data-only push messages, in both foreground and background handlers. | Flutter | Null-safe handlers (`main.dart`, `election_main.dart`) |
| D11 | Medium | `RootScreen` replaced the whole tab with a loader on every profile refresh, which disposed and re-created `ElectionMain`. | Flutter | Loader on first load only (`root_screen.dart`) |
| D12 | Medium | Confirm dialog: a fast double tap could pop the route underneath. | Flutter | One-shot guard (`confirm_request.dart`) |
| D13 | Low | Splash hung forever if the video failed to initialize. | Flutter | Navigates on error |
| D14 | Low | Splash video (4.56 s) completes before the 5 s navigation; `video_player`'s own `seekTo` then ran on a disposed controller (debug assertion). | Flutter / package | Video set to loop; disposal deferred until the pending call settles |
| D15 | Low | 6 GET paths caused a 308 redirect (`trailingSlash: true`). | Flutter | Trailing slashes (`api.dart`) |
| D16 | Low | Multipart uploads were forced to `application/json`. | Flutter | Header only for non-FormData |
| D17 | Low | Logout navigated twice; the cold start pushed a second splash. | Flutter | `auth_rep.dart` |
| D18 | Low | `voteCount` 0 blocked all selections; the backend allows 13. | Flutter | `maxSelections` |
| D19 | Low | Final-results screen used the wrong loading flag, had no empty state, and its subtitle invited appeals. | Flutter | `publication_final_results.dart` |

**Next.js findings.** Documented only, not changed:

1. **`GET /api/appapi/user`** requires `deviceToken` (`UserQueryZ`, `min(1)`). A device that cannot get an FCM token (push disabled, APNs failure) can never load its profile. This GET also *writes* `deviceToken`.
   - Fix: make `deviceToken` optional and move the update to a POST or PATCH.
   - Flutter impact: mitigated with the cached token, but a first-run device with no token still fails.
2. **Rate limits of 5/min** on `/user` (key `users:list:<voter>`) and `/polls` are tight for normal app use.
   - Fix: raise them, or use separate keys. `checkuser` also shares the `users:list:` key prefix.
3. **Generic `FORBIDDEN` with English free text.** Several denials return this instead of stable codes. Examples: `Participation limit reached`, `CV required`, `Results not published`, `User not found`, and plain `forbidden()` in the voters PATCH.
   - Fix: send `error.code` constants.
   - Flutter impact: keys are mapped by message today, which is brittle if the wording changes.
4. **The staff route answers a voter token with `401 User not found`.** It is not reachable from the app.
5. **App Check is not verified anywhere** (§3).

---

## 7. UX review

**Improvements made:**
- Arabic messages for every backend error and voting denial (88 translation keys added across Arabic and English).
- English falls back to Arabic instead of showing raw keys.
- "Already voted" chip and no submit button once voted; loading state on the submit button.
- The server's competition rank is shown as a badge. Ties share a rank. The UI does not declare winners or play celebration effects; ranking and winner decisions stay with the server and the committee.
- Hidden tallies are labelled "عدد الأصوات غير معلن".
- Preliminary results are clearly separated from final results: the final screen has its own subtitle and no appeal prompt.
- Refreshes no longer flash a full-screen loader.
- Empty state on final results.

**Observed on the simulator:** RTL layout, Arabic typography, the final-results screen in the light theme. The runtime log showed no layout overflow and no unhandled exceptions.

**Not reviewed visually:** dark theme, small screens (iPhone SE), large text scaling, keyboard handling on the OTP screen.

**Remaining UX gaps:**
- The English translation is incomplete (~90 UI keys, now falling back to Arabic).
- The signed-out cold start shows the system notification prompt over a blank splash. This was not verified past the prompt because there was no UI automation to answer it.
- Some screen subtitles are hard-coded Arabic.

---

## 8. Automated verification

| Command | Result |
|---|---|
| `flutter pub get` | ✅ exit 0 |
| `dart format --output=none --set-exit-if-changed lib test integration_test` | ✅ exit 0 (0 changed) |
| `dart format --output=none --set-exit-if-changed .` | ❌ exit 1, **only** for third-party sources under `build/ios/SourcePackages` (flutterfire checkouts). Every project file is formatted. |
| `flutter analyze` | ✅ No issues |
| `flutter test` | ✅ **38 passed** |
| `flutter test integration_test/election_e2e_test.dart -d <iPhone 16 Pro>` | ✅ **1 test / 33 checkpoints passed** (isolated backend) |

Baseline before the work: format check failed on 10 project files, analyze had 1 warning, tests were 5 passed / 1 failed. The failing test was the stock counter template, which can never pass for this app; it was removed and replaced.

**New tests:**
- `test/api_error_test.dart`: envelope parsing; all 10 voting denials; business key vs. generic code; English message mapping; uncertain-outcome classification; retry policy; translation coverage.
- `test/models_test.dart`: per-stage attendance; current-stage rule; tolerant numeric parsing; results rank and redaction; share calculation.
- `test/voting_controller_test.dart`: uses the real Dio client with a fake HTTP adapter. Covers:
  - double-tap → one POST;
  - lost response → verified, not retried;
  - unconfirmable outcome → "unknown";
  - `ALREADY_VOTED` handling;
  - stage denial message;
  - 401 → one refresh and retry;
  - profile de-duplication;
  - 429 keeps the session;
  - stale response after logout discarded;
  - forced reload not reusing an older request.

---

## 9. Simulator verification

- **Device:** iPhone 16 Pro simulator, iOS 18.1 (already booted).
- **Build:** the first build failed with linker errors for missing `FIRPipeline*Bridge` symbols, caused by stale Swift Package Manager / `build/` state from earlier dependency changes. Fixed with `flutter clean` and a rebuild. The regenerated `Package.resolved` is byte-identical to the original, which was backed up beforehand.
- **Run 1** (local backend on :3000, which uses the production DB; read-only use): cold start restored the existing session and opened the final-results screen with the new rank badges and totals. No runtime errors. Note: loading the profile sends `deviceToken` to `/user`, which only writes if the token changed.
- **Run 2:** the E2E above against the isolated backend: login ×3, logout ×3, all stages, voting, results, appeals. During development it caught D5 and D14, which are now fixed.
- **Run 3** (signed out): the app launches. The system notification permission prompt appears straight away; screens behind it were not verified.

---

## 10. Remaining issues and limitations

1. **Release blocker (configuration):** `lib/env.dart` defaults `BASE_URL` to `http://localhost:3001`. This was a pre-existing uncommitted change, left untouched. A release build without `--dart-define=BASE_URL=https://intikhab.app` would not reach the server.
2. **Next.js findings 1–3 (§6)** should be scheduled. Finding 1 can block users who have no FCM token.
3. **`cloud_firestore` is declared but unused.** It is the dependency that broke the iOS link step. Consider removing it.
4. **Pre-existing uncommitted iOS changes** (CocoaPods → Swift Package Manager migration: `Podfile.lock`, `project.pbxproj`, scheme) were kept. An archive and release build of that setup was not performed.
5. **Not executed:** Android, release build, dark theme and small-screen review, slow-network throttling, push delivery, profile and CV edit, polls and notifications end-to-end, staff dashboard flows, App Check.
6. **`README.md`** was modified during the session by someone other than this work and was left untouched.

---

## 11. Modified files

**Flutter `lib/`:**
- `api.dart`: `SessionEpoch`; token refresh and 401 retry; multipart header; trailing-slash paths; `ApiException.indeterminate`.
- `api_error.dart`: error mapping, uncertain-outcome classification. (Pre-existing new file, rewritten.)
- `controllers/auth_rep.dart`: lazy `FirebaseAuth` (testability); no duplicate profile loads or navigation; full logout reset; Firebase error mapping.
- `controllers/user_controller.dart`: de-duplicated, epoch-guarded profile loading; `resetSession`.
- `controllers/voters_controller.dart`: safe `submitVoting`; stage-aware `refreshApp`; guards; `resetSession`.
- `controllers/voiting.controller.dart`, `election_setting_controller.dart`, `polls.dart`, `notity_controller.dart`: epoch guards; `resetSession`; current stage and results-stage helpers; error display.
- `models/election_setting.dart`: per-stage `attendRequired`, `currentStage`, `maxSelections`, tolerant parsing.
- `models/result.dart`: `rank`, `voteCountsVisible`, tolerant parsing, `resultShare`.
- `main.dart`: null-safe background push handler; `fallbackLocale`.
- `localization/ar.dart`, `localization/en.dart`: 41 and 47 keys added.
- `screens/home/root_screen.dart`, `stages/election_main.dart`: first-load-only loader; per-stage gating; one-time FCM registration.
- `screens/home/stages/stages/07-voting/voting.dart`: voted state, `maxSelections`, loading state.
- `.../widget/confirm_request.dart`: double-tap guard.
- `.../08_publication_results_objections/voter_tile.dart` and `publication_results_objections.dart`, `.../09_publication_final_results/publication_final_results.dart`: rank badge, hidden counts, correct denominator, loaders, empty state, subtitles.
- `.../widget/modal_sheet.dart`, `screens/polls/polls.dart`: localized API errors.
- `screens/landing/splash_screen.dart`: no hang on video error; safe disposal; looping.
- `utils/function/pub_funtion.dart`: guarded FCM token; `debugSnackOverride` test seam; analyzer warning fixed.
- Formatting only: `screens/more/more_page.dart`, `utils/constants/text_strings.dart`, `utils/function/validator.dart`, `utils/widget/{form_header,header,input,small_icon}.dart`.

**Tests and configuration:**
- `test/api_error_test.dart` (extended), `test/models_test.dart` (new), `test/voting_controller_test.dart` (new).
- `test/widget_test.dart` removed (broken template).
- `integration_test/election_e2e_test.dart` (new).
- `pubspec.yaml` / `pubspec.lock`: `integration_test` SDK dev dependency.
- This report.

Pre-existing uncommitted changes that were preserved unchanged: `env.dart`, `models/voters.dart`, the voter tiles, `phone_auth_screen.dart`, `analysis_options.yaml`, and the iOS project files.

---

## 12. Final release assessment

**PASS WITH CONDITIONS**

The core election flows are verified against the real backend code on an iOS simulator: authentication, stages, nominations, one-vote-per-voter integrity (including double taps and lost responses), result accuracy and visibility, appeals, and backend authorization. No critical Flutter defect remains open.

Conditions before release:
- (a) build with `BASE_URL=https://intikhab.app` (§10.1);
- (b) run the not-executed checks in §10.5, at least an Android build, a release build, and a dark-theme / small-screen pass;
- (c) schedule Next.js findings 1–3.
