# INTIKHAB-FLUTTER-API-INTEGRATION-FIX-01

Date: 2026-12-20. Flutter 3.50.3 / Dart 3.14.3. App version 1.2.5+26.

## 1. Executive summary

**Assessment: FAIL for release readiness.** Confirmed Flutter defects have been remediated and regression coverage restored and extended. Live authenticated election workflows cannot be certified: the owner confirmed that no isolated backend/test accounts are available and requested controlled mocks. The backend still makes profile access depend on FCM registration. Platform results are recorded below; passing mocks do not establish production election correctness.

Scope: all Flutter sources, every consumed backend route and shared auth/attendance/results/storage code were inspected. Backend source was read only. No database client, migration, test reset service, authenticated production endpoint, vote, nomination, withdrawal or account update was executed against real records. No commit, push, deployment or service restart was performed.

References reviewed:

- `docs/INTIKHAB-FLUTTER-FINAL-AUDIT-01.md` in the migrated app, including the former 33-checkpoint lifecycle and known limitations.
- `integration_test/election_e2e_test.dart`.
- Prior regression files under sibling `election/test/`, read only. Four files were absent from the migrated app and have been restored here, then extended for the current contract.
- `INTIKHAB-FLUTTER-MIGRATION-FINAL-AUDIT-01.md` was not found by name under the available Desktop projects or attachments. Its claims cannot be verified.
- Installed Next.js route-handler guide under `node_modules/next/dist/docs/app/api-reference/file-conventions/route.md`; backend `AGENTS.md`.

## 2. Original connection error: evidence and root cause

**Confirmed cause: the migrated default targets an unused local port.** `Env.baseUrl` was `http://localhost:3001`, `BaseUrl.url` forwards it, and Dio uses it as `BaseOptions.baseUrl`. The generated launch configuration contained no `BASE_URL` or `PRODUCTION` override. Thus the reported relative path resolves to `http://localhost:3001/api/appapi/appsetting/`, rather than being a missing-base-URL error.

Read-only host evidence before remediation:

| Check | Observed result | Meaning |
|---|---|---|
| Process/listener inspection | Next.js node process listening on `*:3000`; process working directory is the authorized backend | Local server is running on 3000 |
| Credential-free GET `http://localhost:3001/api/appapi/appsetting/` | curl exit 7, HTTP `000`, no remote response | Connection refused; **no HTTP server error was received** |
| Same path on `http://localhost:3000` | HTTP 401 from `::1` | DNS, loopback transport, port and route reachable; auth rejection is a separate HTTP response |
| System proxy inspection | No enabled HTTP/HTTPS proxy entry | No configured system web proxy explains the wrong-port failure |
| Production HTTPS probe, no credentials | HTTP 401; TLS verification result 0 | Production DNS/TLS reachable from host, without bypassing certificate validation |

The original log did not include the full URI, so it concealed the wrong port. Diagnostics now log the effective origin and path, method, failure type and HTTP status, excluding headers, query values, payloads and tokens. Device-specific reproduction is recorded in the platform verification section. A hostname/port correction does not establish authentication or database health.

## 3. Effective configuration

| Mode/device | Default after fix | Override |
|---|---|---|
| Debug iOS simulator / desktop | `http://localhost:3000` | `--dart-define=BASE_URL=<HTTP(S) origin>` |
| Debug Android emulator | `http://10.0.2.2:3000` | Same; Android emulator loopback belongs to the emulator |
| Release, or `PRODUCTION=true` | `https://intikhab.app` | Explicit HTTPS origin only |
| Physical device | Development defaults do not identify the host computer | Configure a reachable HTTPS backend; local development also requires host reachability and platform permission configuration |

`BASE_URL` is trimmed and validated as an origin. Embedded credentials, query strings, fragments and API-path prefixes are rejected. Release builds always require HTTPS even if `PRODUCTION=false`. No guessed LAN address is embedded. The pre-existing pre-login app token remains unchanged and is redacted from this report. It is used only on the pre-login settings route; authenticated requests never fall back to it.

Android: permanent Internet permission added to the main manifest. A debug-only network security configuration permits HTTP only for `localhost`, `127.0.0.1`, and emulator host `10.0.2.2`; other cleartext destinations remain denied. iOS: local networking and its usage description are declared; no `NSAllowsArbitraryLoads` or certificate-validation override was added. Physical LAN access remains unverified.

## 4. Complete integration inventory

There are **12 distinct consumed appapi paths and 14 HTTP operations**, plus the storage media-read URL family. All canonical API paths end in `/` to match backend `trailingSlash: true`.

Shared contract: `Accept: application/json`; JSON bodies use JSON content type; uploads let Dio supply the multipart boundary. Except `checkuser` and pre-login settings, routes require a verified Firebase ID token and derive election scope from that identity. App Check is not verified in the inspected backend auth path; the Flutter dependency set has no active App Check integration. No enforcement was disabled. Success normally means `{ok:true,data,error:null,meta}`. Failure means `{ok:false,data:null,error:{code,message,fields?},meta:{requestId?}}`; legacy string errors remain supported. Storage returns `{ok:true,fileUrl}`. Backend authorization remains the authority even when the UI hides actions.

Evidence labels: **S** = source contract inspected, **M** = controlled mock/controller/transport/model test, **L** = live credential-free network check. None of the rows establishes live authenticated end-to-end correctness.

| Endpoint | Verb | Request and validation | Response / scope / rules | Verification |
|---|---|---|---|---|
| `/api/appapi/appsetting/` | GET | Bearer app token before login, ID token after; no body | `data` settings object or null. Null/malformed configuration is shown as a recoverable configuration failure, not accepted silently | S/M/L unauthorized transport only |
| `/api/appapi/checkuser/` | GET | `q` normalized phone; backend validates phone; no auth required, rate limited | `data` is exactly `Ok`, `NOT_FOUND`, or `LOGIN_PERIOD_NOT_ACTIVE`; all handled | S/M all three outcomes |
| `/api/appapi/user/` | GET | ID token; **nonempty `deviceToken` required**; 5/min limit | Safe signed-in voter object. Omits phone/device token/UID and internal fields. This GET may bind an imported UID and update device registration; it was not called live | S/M profile/cache/session/failure cases |
| `/api/appapi/electionsettings/` | GET | ID token; scope from voter | Election object and `stageAccess:{stage,attendedStatus,checkedAt}`. Dates are epoch milliseconds; current stage is first enabled inclusive time match inside login window | S/M stage/attendance refresh and race coverage |
| `/api/appapi/voters/` | GET | `q,page,limit,sortBy,sortDir`; page >=1, limit <=100 | List + `{page,limit,total,pages}`. Stage filters nomination/candidate lists; voting candidates must be Confirmed. Per-stage attendance checked before serving list. Projection omits CV | S/M pagination/search/denials; business filters inspected |
| `/api/appapi/voters/` | PATCH | `_id`; allowed profile fields `photoURL,cv,bio,deviceToken`, or nomination/seconding/status payloads. Object IDs validated. Empty photo is invalid; empty CV/bio accepted | Stage/attendance and election scope rechecked. Actor identity comes from auth. Nomination/endorsement limits enforced; no self-seconding or seconding own nominee. Confirmation/withdrawal only by the eligible self in confirm stage. CV requirement checks **CV**, not photo | S/M profile update and confirmation; other transitions source-reviewed and retained in isolated E2E |
| `/api/appapi/voting/` | POST | `{candidateIds:[ObjectId...]}`; 1..configured maximum or fallback 13, distinct IDs | 201 `{_id}`. Backend transaction enforces stage, login window, attendance, candidate eligibility, same election and one accepted ballot/voter | S/M duplicate clicks, receipts, lost responses, unknown status and denials; no live ballots |
| `/api/appapi/voting/` | GET | ID token; search/pagination supported | Ranked candidate array + meta. Only preliminary/final publication stages; per-stage attendance enforced. `voteCountsVisible=false` means votes are redacted, not zero actual votes. Ties share server rank; UI does not invent winners | S/M parsing, pagination, hidden tallies/rank; live not run |
| `/api/appapi/appeal/` | POST | `{type,filedAgainst?,summary,attachments}`; Member/Candidate/Result | `{_id}`. Types restricted to their objection stage; attachments require authorized provenance; voter/election scope enforced | S/M payloads for all types; isolated E2E retained, live not run |
| `/api/appapi/storage/` | POST multipart | `file`, optional `directory`; backend sniffs JPEG/PNG/WebP/PDF, bounds size (default 10 MiB), validates ownership/provenance | `{ok:true,fileUrl}`; URL can be relative or absolute. Public photo uploads use the supported `photos` directory. CV/appeal files remain private | S/M boundary and response; native file opening/live upload unverified |
| `/api/appapi/polls/` | GET | ID token; same `users:list:<voter>` rate key as `/user`, limit 5/min | One Published poll or null, questions/options with IDs, participation/results flags. Server selection does not filter active dates; client blocks not-started/ended submission UI | S/M null/error/model handling; live selection unverified |
| `/api/appapi/pollresponse/` | POST | `{pollId,answers:[{questionId,optionId}]}` | 201 `{_id}`. Backend validates election, Published poll dates and answer IDs; administrative operations forbidden to voters. No automatic retry | S/M body and repeated-tap suppression; live not run |
| `/api/appapi/notifications/` | GET | ID token; common list search/sort/pagination | Published notifications addressed to voter or global within election; list/meta. Administrative PATCH/DELETE not used by client | S/M pagination/error/empty response; read status mutation unsupported |
| `/api/appapi/advertises/` | GET | ID token; common list parameters | Active Published advertisements, array + meta. Backend field is `phone`; optional legacy company/mobile values tolerated | S/M fixed array parsing, nulls and phone mapping |

Additional consumed media route: `GET /api/storage/<path>` (and legacy media URLs). Public categories are `public`, `logos`, `photos`, `advertises`, `notifications`; other files require authorized ownership/RBAC. Relative paths resolve against the configured origin. Private images use authenticated reads, do not use the public disk image cache, and clear memory on session changes. Private CVs download to app temporary storage with same-origin credentials, open via the native viewer and are removed on session reset. Foreign media hosts never receive Firebase credentials. Live ownership/provisioning was not exercised.

All date comparisons use epoch milliseconds. Settings display uses the server's `checkedAt` plus elapsed local time, avoiding device clock skew when deciding snapshot expiry. Existing Qatar UTC+03 display conversion is preserved. Pagination now aggregates all authorized pages for list screens, fails rather than accepting an incomplete later page, and uses server totals. Lists are not transactionally snapshot-versioned by the backend; concurrent changes between pages remain a limitation.

## 5. Confirmed defects and remediation

| ID | Severity | Confirmed defect / root cause | Implemented fix and regression evidence |
|---|---|---|---|
| F01 | High | Local default pointed at unused 3001; runtime diagnostics printed only relative path | Correct platform development defaults; full safe URI diagnostics; host refused/reachable comparison, configuration tests |
| F02 | High | Release could inherit HTTP localhost; production flag did not change URL | HTTPS production default and release validation; configuration tests |
| F03 | High | Migrated Android main manifest lacked Internet permission; local HTTP lacked scoped policy | Main permission + host-scoped debug policy; built APK permissions inspected |
| F04 | High | Four prior regression files lost; unrelated counter smoke test failed before initialization | Restore prior regression suite, replace broken template with application tests; baseline 0 pass/1 fail, restored baseline 353 cases, final suite recorded below |
| F05 | High | Native notifications called before Flutter binding and dependencies registered after `runApp` | Binding first, awaited guarded setup, DI before app; analyzer/compilation |
| F06 | High | Settings errors returned false silently and startup continued with missing settings | Deduplicated request, error state, splash retry, cancellation recovery; mock failure/recovery and device smoke |
| F07 | High | Session epoch checked only after responses; credentials could be acquired after an account change; external account changes did not clear all state | Guard before/after token lookup and response/error, discard stale requests, clear all per-account controllers on identity transitions; token/account race tests |
| F08 | High | Old profile request completion/finally could clear a newer account's pending/loading state; profile editor read pre-refresh object | Identity-safe completion and epoch guards; use current refreshed profile; restored concurrency tests |
| F09 | High | Confirmation required CV **and** photo using list record, although list omits CV and backend only requires CV | Use self profile CV in actual confirm action; allow CV without photo, block required missing CV; regression tests |
| F10 | High | Voter/candidate/results/notification lists silently stopped at first page | Aggregate all pages, preserve totals, reject partial failures; pagination tests |
| F11 | High | Confirmed vote followed by failed profile refresh could offer another submission; unknown outcomes could be manually resent without a successful status check | Lock confirmed state immediately; unknown outcome requires fresh status before dispatch; one-POST and receipt/failure tests |
| F12 | Medium | 401 interceptor replayed non-idempotent writes without backend idempotency contract | Single token refresh replay limited to safe reads; POST/PATCH/DELETE no-replay tests |
| F13 | Medium | Advertisements checked for Map but backend returns List; model required missing `comName`/`mobile` | Array parsing, backend `phone` mapping, null-safe optional values, paginated read; regression |
| F14 | Medium | OTP resend only restarted timer; screen opened before `codeSent`; overlapping verification could navigate twice | Actual Firebase resend token flow, wait for code callback, ignore stale callbacks, loading/duplicate guards and precise errors; fake-Firebase tests |
| F15 | Medium | Media helper rejected HTTP development images, duplicated absolute uploads URLs and did not resolve new storage paths; remote CV button did not open file | Shared URL resolver, authenticated private media, temporary CV download/native open; URL tests; native viewer unverified |
| F16 | High | Profile editors were never populated; saving could clear existing fields; empty photo failed backend validation | Initialize profile editors on entry, use fresh profile, omit invalid empty photo; persistence/payload regression |
| F17 | Medium | Notifications screen never loaded on entry, unread count reversed, taps no-op | Initial fetch, correct unread count, details/external links and explicit supported internal destinations; arbitrary unsupported destinations give localized error |
| F18 | Medium | Poll/network errors looked empty; future Published poll could show submission UI | Explicit recoverable errors, null remains valid empty, own poll date gating; regression |
| F19 | Medium | In-flight search dropped later keystrokes; clearing search retained filter; old finally reset newer loading | Debounce, cancel superseded queries, generation guards, identical-read sharing; latest-wins and dedup tests |
| F20 | Medium | Timer stage changes retained previous list/selection and snapshot could outlive closing time | Reset lists/results on stage/election change, expire server-timed snapshot, recoverable settings failure; stage/race regression baseline |
| F21 | Medium | Background notification payload could be displayed twice; signed-out foreground messages displayed; failures could escape plugin setup | OS handles background notification payload; guard data-only payloads and signed-out handling, await/catch notification setup, best-effort token revocation and notification cleanup at logout; delivery unverified |
| F22 | High | Android build failed: SMS plugin requires compile SDK 37; native Material Components themes had no corresponding dependency | compileSdk 37 and cached Material Components 1.13.0 native dependency; successful debug build |
| F23 | Medium | Timeouts/TLS/invalid success envelopes collapsed into ambiguous generic failures | Specific bilingual timeout/certificate messages, strict envelopes, retained business codes/fields/reference, malformed write response treated as uncertain; transport/parser tests |
| F24 | Low | SDK-deprecated Cupertino import and outdated isolated E2E attendance expectation | Current Cupertino UI import; expect exact backend attendance denial; analyzer |

No backend rule was loosened. CV confirmation now matches backend requirements. Nomination/seconding/withdrawal, vote selection bounds, result ranking and attendance policy remain server-controlled.

## 6. Error handling and concurrency

Dio is constructed centrally with 20 s connect and 60 s send/receive timeouts. No generic network retry was added. A safe GET/HEAD may refresh and replay once after 401. Voting, profile modification, nomination, withdrawal, appeals, polls and multipart uploads never retry automatically. Requests cannot send credentials to a foreign origin, and redirects are disabled rather than forwarding authorization through a redirect.

Mocked coverage includes network/connection failure, send/receive/transform timeouts, cancellation, malformed/empty success, 2xx business rejection, 400/401/403/404/405/409/413/415/422/429/5xx, structured fields, unknown server text and known election denial codes. Error mapping preserves business meaning, suppresses cancellation and never exposes raw server internals. DNS/refusal/offline share a network message; timeout and certificate failures are distinct. Not every physical network failure was induced.

Profile caching and concurrent loads respect the backend limit. Searches use latest-request wins; repeated identical list reads share work. Settings failure, empty lists and request failure have distinct UI states and retry actions. Session resets clear profile editors/files, voter selections, results, settings, polls, notification feed, ads, navigation index and pending account data. Old errors cannot impose attendance denial on the next user. Native push cleanup is best effort and needs device verification.

## 7. Authentication verification

| Workflow | Current evidence | Live result |
|---|---|---|
| Phone lookup and login-window statuses | All three backend statuses tested through actual UserController/Dio with mock adapter | Not authenticated live |
| OTP request, failure, resend | Actual AuthenController with fake Firebase callbacks, callback timing/resend token/duplicate request assertions | SMS/APNs delivery unverified |
| Invalid/expired OTP, rate limit, disabled account, network/app-verification error | Fake Firebase exceptions mapped to precise localized messages | Firebase Console configuration not changed |
| Successful OTP | Fake Firebase credential flow returns signed-in user | No real account used |
| Concurrent refresh, token race/account switch | Actual controller tests with delayed fake tokens | Real token revocation not exercised |
| Startup/session restoration/expiration/logout/re-login | Source reviewed; cache/epoch and failed-signOut regressions; prior live assertions retained behind isolation guard | Cold restore, real logout/account switch not run |
| Registration | App accepts only imported/pre-provisioned voters through checkuser and Firebase phone auth | No self-registration form/API exists |
| App Check | No active backend verification in inspected path | Not bypassed or disabled; enforcement cannot be claimed |

No dummy notification token is submitted to satisfy `/user`. Missing FCM registration produces a specific recoverable message, but fully removing this dependency requires backend remediation.

## 8. Election workflow verification

| Area | What was verified | What remains live-unverified |
|---|---|---|
| Discovery/details/settings/current stage | Models, scoped API, server snapshot, dates and stage transitions by source/mocks | All authenticated reads; app has no multi-election selector |
| Attendance-required stages | Every stage, required/optional attendance, unknown/malformed status, voted/nonvoted combinations; protected builder not mounted when blocked; server denial overrides stale cache | Real attendance changes through staff system |
| Voter/final voter lists and search | Pagination, totals, cancellation/latest search, failure recovery | Large real election and concurrent record changes |
| Nomination/endorsement/confirmation/withdrawal | Backend stage/scope/participation rules inspected; payload source preserved; confirmation CV regression; lifecycle assertions retained | No real nomination or withdrawal sent |
| Member/candidate/result objections | All three API body contracts and attachment upload transport; server type/stage/ownership rules inspected | Native picking, live upload, real objection submission/review |
| Ballot selection and voting | Existing selection limit/fallback, one-flight guard, one-POST, hidden state, duplicate rejection, receipt/profile failure, lost response, unknown outcome and attendance denial tests | Real database transaction, accepted ballot persistence, app restart after voting |
| Preliminary/final results | Server rank/redaction model/controller and share tests; source publication gates/attendance; existing winner presentation retained | Real tally accuracy, ties, server transition and published election |
| Election switching | Per-account/election-scoped cache invalidation; stage change clears list and selection | No implemented in-account election chooser; backend identity lookup requires an unambiguous imported voter |

The prior test's 33 live checkpoints are **historical evidence only**, not a pass from this session.

## 9. Other application features

- Profile: persisted-field initialization, save disabled during initialization, empty-photo handling, body shape, upload boundary, session cleanup and error recovery mocked; camera/gallery/PDF picker, real saved changes and native viewer remain unverified.
- Ads: backend array, phone field, optional/null fields and complete pagination corrected; controller currently has no rendered advertisement screen in this source tree.
- Notifications: initial loading, failure vs empty, unread calculation, safe external URLs, supported internal home/polls/profile destinations; no backend read-status endpoint is available to app users. Arbitrary internal destination values have no defined mobile route contract.
- Firebase Messaging: foreground listener stays process-wide, preserves existing subscription, ignores signed-out UI delivery, avoids duplicate OS/background rendering. No test push sent. iOS push provisioning/entitlements and APNs registration remain unverified; no signing configuration changed.
- Language/themes/navigation: added failures and new actions have Arabic and English keys; existing RTL/LTR/theme storage behavior preserved. Full English UI remains incomplete and some screen subtitles are hard-coded Arabic. No full visual dark-theme/small-screen/font-scale/back-stack review is claimed.
- Images: public/relative/absolute/development/private resolution reviewed and tested; authenticated private file ownership was only source-reviewed.

## 10. Automated and platform results

**Pending final platform run completion.** This section will be finalized from actual command results before delivery.

Latest completed host suite: **400 passed**, exit 0. It includes unit tests, Flutter widget attendance tests, controlled Firebase tests and mocked Dio/controller integration tests. These are not live backend tests.

`flutter pub get` succeeded, preserving `pubspec.lock`. The unrelated migrated counter test originally failed (0 passed, 1 failed). After restoration, the prior 353 cases had one obsolete timeout-message expectation; it was updated to the new specific timeout key without weakening uncertainty assertions. Subsequent new tests caught and corrected the profile feedback test seam. Final counts above reflect the completed final suite.

Android build initially reproduced both migration defects (SDK requirement and missing Material Components resources). After Flutter-side configuration repairs, `flutter build apk --debug` succeeded. APK manifest inspection confirms Internet and notification permissions.

The final sequential `flutter build ios --simulator` succeeded (259.1 s Xcode build). Initial overlapping builds produced missing Flutter framework symbols / Swift compile errors; these disappeared when builds ran sequentially with consistent generated metadata. No Swift Package Manager project change was needed. Device test outcomes are recorded separately.

## 11. Untested functions and exact reasons

1. All authenticated live backend workflows, state transitions, votes, nominations, withdrawals, profile changes, objections and poll responses: no verified isolated environment or authorized test accounts; owner requested mocks. Even authenticated GET `/user` is not a safe production read because it updates registration/UID binding.
2. Real Firebase OTP/SMS, session revocation and App Check: no authorized accounts or enforced test setup; fake Firebase covers client behavior only.
3. Push delivery/permissions/launch navigation: no test message or physical provisioning setup; simulator build does not establish APNs/FCM correctness.
4. Physical iOS/Android reachability, LAN permissions, VPN/firewall combinations and interrupted cellular transitions: no authorized physical device supplied; host probes cannot establish device behavior.
5. Camera/gallery/native attachment viewer, real upload/provenance and server read ownership: mocked transport/source only; no live storage mutation allowed.
6. Real tallies and transaction integrity: no test ballots written and no production record comparison made. Backend rules were inspected, not executed in an isolated DB.
7. Release signing/archive, distribution, complete visual/language/accessibility review: only requested debug/simulator build scope and available automated checks; Android release signing still uses the pre-existing debug configuration.
8. Candidate CV browsing, notification mark-read, in-account multi-election selection and arbitrary internal deep links: backend projections/API or mobile UI contracts do not provide these capabilities. They were not invented or bypassed.

## 12. Backend findings — recommendations only

| Finding | Evidence | Proposed future remediation |
|---|---|---|
| **High:** profile depends on device push registration | `appapi/user/user.zod.ts` requires nonempty `deviceToken`; GET route writes it | Make identity reads independent of push availability; optional token, explicit authenticated registration/removal endpoint |
| **Medium:** GET identity/authentication can write | `/user` device update and `_core/auth.ts` imported UID binding | Separate/clearly document enrollment and notification mutations; retain verified phone binding safeguards |
| **Medium:** profile/polls share restrictive rate budget | Both use `users:list:<voter._id>` with 5/min | Separate budgets/keys and allow normal lifecycle/refresh behavior |
| **Medium:** arbitrary Published poll selected without date filter/sort | `appapi/polls/route.ts` `findOne` uses election/deleted/Published only | Define active/archived selection, date conditions and ordering; client can hide future polls but cannot choose a different server poll |
| **Medium:** push unregister/account switch contract absent | App-user surface exposes registration through profile GET, no deregistration endpoint | Explicit registration ownership/unregister flow and device tests; do not retain another account's delivery target |
| Contract limitations | Voters list projection omits CV; notification PATCH is administrative-only; no internal mobile URL enum | Define authorized candidate-document access, app mark-read and supported mobile notification destinations before adding such client actions |
| App Check verification absent | Inspected token verifier checks Firebase ID token, not App Check | Coordinate supported providers/enforcement with mobile and backend; no changes made here |
| Generic business messages | Some denials carry generic FORBIDDEN with English text | Stable business codes would avoid client message-string mapping |

## 13. Backend integrity

Before implementation, backend `git status --porcelain=v1` and `git diff --stat` were empty. Working-tree diff SHA-256:

`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`

Digest of sorted Git-tracked file checksums:

`de5d2d99c506a7163ac8e94e0ec0aa1c44ec0a18d4a383fd3c3d13fb468f4f9d`

An interim recheck produced the identical clean status and both identical digests. Final recheck is recorded before delivery. No backend install/build/dev command, source/config edit, migration, deployment or production restart was performed. The existing Next.js process was only inspected, not started or restarted. No credentials, tokens or environment values are reproduced here.

Production data was not snapshotted or queried for comparison; therefore a database-wide unchanged-state claim would exceed the evidence. This audit made no authenticated/live state-changing calls. The live appsetting probes sent no credentials and are rejected before database access. All test writes used in-memory adapters and fake Firebase.

The Flutter directory has no `.git` repository. A source/config checksum manifest was captured before edits to preserve user work and enumerate changes. Swift Package Manager project/scheme files, both Package.resolved files and pubspec.lock remain byte-identical to that baseline. No CocoaPods files were added.

## 14. Changed files

The complete checksum-derived list is finalized below. Generated Flutter metadata changes are distinguished from source/configuration edits.

## 15. Remaining risks and final readiness

**FAIL for release readiness.** Host regression success establishes the covered Flutter behavior, not end-to-end election correctness. Release requires verified isolated lifecycle execution, successful final platform/device checks, push-independent profile availability (or proven supported registration on every supported device), push/provisioning verification and production signing configuration. Full English/visual coverage and large paginated election behavior also need acceptance testing. No release or deployment was attempted.
