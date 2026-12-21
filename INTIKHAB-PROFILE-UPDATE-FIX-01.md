# INTIKHAB-PROFILE-UPDATE-FIX-01

Date: 2026-12-21. Scope: voter profile management only (biography, profile photograph, CV) across the Flutter app, the Next.js web portal/dashboard and their backend APIs. Voting, nomination, attendance, appeals and other election functions were not changed.

Nothing was committed, pushed or deployed. No production data, `.env` file or production service was read or contacted. All database and file-storage tests ran against a throw-away `mongod` (127.0.0.1, random port, temp data dir; the test helper refuses any other host), a temporary storage folder and a mocked Firebase verifier.

## 1. Final assessment

| # | Requirement | Result |
|---|---|---|
| 1 | Biography / photograph / CV: upload, update, replace, remove | **PASS** (Flutter and backend verified end to end; web through its API and unit tests) |
| 2 | Changes reflect between Flutter and web, both directions | **PASS**, with one browser-level gap (see §7) |
| 3 | Persistence, file storage, media rendering, retrieval after refresh / logout / login | **PASS** |
| 4 | Profile editing independent of stages and login windows | **PASS** (backend, Flutter, web entry point) |
| 5 | Validation, file ownership, partial updates, errors, retries, duplicate prevention | **PASS** |
| 6 | Arabic and English profile translations | **PASS** |
| 7 | Orphaned attachments: investigation and safe-cleanup proposal | **DONE**: read-only audit tool, no deletion, proposal in §6 |
| 8 | Profile unit / integration / end-to-end tests on Flutter and web, isolated | **PASS** with the limits in §7 |

**Overall: PASS for the tested scope.** It is not certified on a physical device, in a browser, or through the real Next.js router (§7).

## 2. Findings and root causes

Every "Confirmed" item has a test that fails on the original code (or on a mutation that restores it).

### Round 1 (Flutter profile save path)

| # | Defect | Effect | Status |
|---|---|---|---|
| F1 | The model's display placeholder `لا يوجد وصف` was loaded into the biography editor | Any later save persisted the placeholder as the voter's bio | Confirmed, fixed |
| F2 | Backend rejected an empty `photoURL`; Flutter omitted it | Removing the photo never persisted | Confirmed, fixed |
| F3 | Every save re-sent the existing photo/CV URL and the backend demanded that the voter had uploaded it | A photo/CV set by staff, imported, or uploaded before upload records existed made the whole save fail with 403 | Confirmed, fixed (both sides) |
| F4 | Avatar built from the raw relative URL, not `resolveMediaUrl` | No picture when the backend returns relative URLs | Confirmed, fixed |
| F5 | Bio validator never ran on save; backend had no length cap | Invalid/oversized bios accepted | Confirmed, fixed |
| F6 | After a save, state relied on a forced reload (rate limited to 10/min) | Reopening the screen could show old values | Confirmed, fixed |
| F7 | Retry after a failed PATCH uploaded the same files again | Duplicate uploads, orphans | Confirmed, fixed |
| F8 | Unsaved picks survived reopening the screen | Inconsistent editor | Fixed |
| F9 | `VotersModel.copyWith` reset `nominatedBy`/`secondedBy` | Silent data loss in cached profile | Confirmed, fixed |
| F10 | CV pick without a path became a CV deletion; upload answer without URL kept the old file; no client size check | Silent deletion / false success | Fixed |
| F11 | Errors used `message.tr` and lost the 429 retry hint | Less helpful message | Fixed |
| F12 | **The photo options sheet crashed** ("No Material widget found, ListTile"). `showAvatarOptions` opens its sheet through `Get.bottomSheet`, which hosts it in Flutter's own material library, but the tiles are `material_ui`'s and need a `material_ui` `Material` above them. A second debug assertion was hiding behind the first (a coloured box above a `ListTile` hides its ink) | Tapping the camera/edit icon on the profile picture threw, so no photo could be chosen or removed from the app | Reported on the emulator, reproduced by a widget test, fixed |

### Round 2 (web, cross-platform, stage independence)

| # | Defect | Effect | Status |
|---|---|---|---|
| W1 | **Profile edits were gated by the election.** `PATCH /api/appapi/voters` required an active login window, an enabled stage, attendance and a ballot-fence write before any profile change | A voter could not edit their profile after an election, before it, or in any gap between stages (403/`NoActiveStage`/`LoginPeriodInactive`) | Confirmed, fixed |
| W2 | **Web voter portal had no reachable profile editor outside a stage.** `/dashboard/appusers` replaces everything with an attendance notice or "no stage found"; the bio form and photo/CV form live inside individual stage views | A web voter could not reach profile editing when no stage was active, whatever the API allowed | Confirmed, fixed (new entry point) |
| W3 | **Dashboard edits wiped profiles.** The staff voter update schema built `photoURL`, `bio` and `deviceToken` from fields with an empty-string default, and Zod 4 keeps defaults under `.partial()`. Renaming a voter (`{fullName, phone, canbeCandidate}`, exactly what the edit form sends) was parsed as `{…, photoURL:'', bio:'', deviceToken:''}` | Renaming a voter or changing eligibility on the web **erased their photo, biography and push registration** | Confirmed (probe: absent fields became `''`), fixed |
| W4 | The web editor stores biographies as **HTML** (`<p>…</p>`); Flutter showed and edited the raw markup, and the 140-character rule would have blocked saving anything else for a long web-written bio | Web-written bios looked broken in the app and could block unrelated saves | Confirmed, fixed |
| W5 | The Round-1 backend bio cap (1000) would have rejected legitimate rich-text bios from the web | Web saves failing | Caught while reviewing the web editor; cap set to 10 000 |
| W6 | English profile strings were missing (20 keys): English users saw Arabic via the fallback; two Arabic strings were wrong or vague | Incomplete translations | Fixed |
| W7 | **A voter's CV never appeared on the candidate details screen** ("no CV uploaded" although one exists). Two independent causes: the voter directory (`GET /api/appapi/voters`) did not return `cv` (deliberately, per the earlier remediation notes), and private storage let only the file's owner read it | Nobody, including the owner, could open a CV from that screen | Reported on the emulator, fixed under your decision below |

## 3. Fixes

### Backend (`election-backend`)
- `src/app/api/appapi/voters/route.ts`: a request from the signed-in voter whose keys are only `_id`, `photoURL`, `cv`, `bio` is a **profile edit**. It skips the login-window, stage, attendance and ballot-fence checks and updates only that voter inside an audited transaction (`voter.profile.update`). Anything else (nomination, endorsement, confirmation, withdrawal, protected fields, device tokens) takes the unchanged election path, so a mixed request cannot smuggle a profile edit past the election rules. Authentication, App Check, rate limit, election scope and file ownership still apply; ownership is proven only for files being newly attached.
- **CV visibility (W7), decision: every voter of the election may see and open every voter's CV.** `GET /api/appapi/voters` now returns `cv`. `src/app/api/_core/storage-access.ts` lets a signed-in voter read a private file only when it is the **current CV of a voter of the same election** (non-deleted). Replaced, removed or never-saved uploads, appeal attachments (which the app also uploads to the storage root, so a blanket "private files" rule would have exposed them), other elections' files, anonymous callers and attaching/deleting stay forbidden. Photographs were already public. The rule needs no stage or attendance.
- `src/app/api/appapi/voters/voters.zod.ts`: `photoURL`/`cv` accept `''` (removal), capped at 2048; `bio` trimmed and capped at 10 000.
- `src/app/api/voters/voters.zod.ts` (staff/web): removed the empty-string defaults for `photoURL`, `bio`, `deviceToken` so an absent field stays absent (W3).
- `src/app/api/lib/services/profile-file-audit.ts`, `scripts/audit-profile-files.ts`, `package.json` (`profile-files:audit`): read-only orphan audit (§6).

### Flutter (`intikhab`)
- `user_controller.dart`: sends only changed fields, removal as `''`; bio validated before any upload and only when changed; placeholder never loaded; uploads reused on retry; local profile patched after a successful save; pending edits discarded on reopen; unreadable/oversize files refused; localized errors.
- `utils/function/bio_text.dart` (new), `models/voters.dart`: HTML biographies from the web become plain text; `copyWith` keeps nominations; `kNoBioPlaceholder`.
- `profile_header.dart`: avatar URL resolved. `user_setting.dart`: body wrapped in a `Form`, save validates first. No visual change.
- `user_controller.dart` (`showAvatarOptions`, F12): the sheet content is wrapped in a `Material` that paints the same background colour and rounded top itself, instead of a `Container` doing it. Same look, tiles now work and ripple.
- `localization/en.dart`: 20 profile keys added, plus the 5 candidate-details keys (`bio`, `candidate_details`, `candidate_profile_information`, `curriculum_vitae`, `open_cv`). `localization/ar.dart`: bio label and file-hint wording corrected.

### Web (`election-backend`)
- New `src/sections/appusers/profile-form.tsx` and `profile-changes.ts`: a "My profile" dialog (photograph, CV, rich-text biography) built from the same dialog, form and upload components as the existing forms. Only changed fields are sent, removal sends `''`, the save button is disabled while saving, and the session is refreshed afterwards.
- `src/sections/appusers/list-view.tsx`: one outlined "My profile" button above the portal content for voters (staff carry a role and do not see it). It appears in every state: no stage, attendance required, request failed, loading, normal. This is the **only UI addition**; no existing screen, layout or stage view was altered.
- `src/locales/langs/{en,ar}/common.json`: `voters.my_profile`.

### Existing test changed (disclosure)
`tests/integration/attendance-guard.test.ts` used a biography edit as its probe for "a not-attended voter is blocked". That encoded the old rule. The matrix test now expects the profile edit to succeed in every combination, and the transaction re-read test now probes with a nomination (a genuine election action). All attendance assertions for election actions are untouched; the file passes (91).

## 4. Modified and new files

Backend: `src/app/api/appapi/voters/route.ts`, `src/app/api/appapi/voters/voters.zod.ts`, `src/app/api/voters/voters.zod.ts`, `src/sections/appusers/list-view.tsx`, `src/locales/langs/en/common.json`, `src/locales/langs/ar/common.json`, `package.json`, `tests/integration/attendance-guard.test.ts`.
New backend: `src/app/api/lib/services/profile-file-audit.ts`, `scripts/audit-profile-files.ts`, `src/sections/appusers/profile-form.tsx`, `src/sections/appusers/profile-changes.ts`, `tests/helpers/http-adapter.ts`, `tests/integration/profile-update.test.ts`, `tests/integration/profile-file-audit.test.ts`, `tests/e2e/profile-e2e.test.ts`, `tests/unit/profile-changes.test.ts`, `tests/unit/profile-portal.test.ts`.

Flutter: `lib/controllers/user_controller.dart`, `lib/models/voters.dart`, `lib/screens/more/profile/profile_header.dart`, `lib/screens/more/profile/user_setting.dart`, `lib/localization/en.dart`, `lib/localization/ar.dart`, `test/api_contract_test.dart` (one test updated to the new contract).
New Flutter: `lib/utils/function/bio_text.dart`, `test/profile_update_test.dart`, `test/profile_screen_test.dart`, `test/profile_text_test.dart`, `test/e2e/profile_e2e_test.dart`, this report.

The `intikhab` repository already had uncommitted changes before this task (attendance guard, env, theme, voters controller, pubspec …); they were not touched. `test/e2e/profile_e2e_test.dart` gained a safety guard (§7). The backend test suite rewrites timing numbers in 9 tracked files under `docs/audit/INTIKHAB-COMPLETE-REMEDIATION-01/evidence/policy-resolution/` on every run; they were restored to their committed state and should not be committed.

## 5. Test evidence

| Suite | Before | After |
|---|---|---|
| Flutter `flutter test` | 455 pass | **523 pass, 3 skipped** (the E2E cases, which run only under the orchestrator) with `lib/env.dart` as it was; **with the current hard-coded `env.dart`: 522 pass, 1 fail, 3 skipped** (see §7) |
| Flutter `flutter analyze` | | No issues |
| Backend `vitest run` | 1304 pass | **1368 pass with a runnable E2E**; with the current `env.dart` the E2E aborts on purpose (§7) and the other 1367 pass |
| Backend `tsc --noEmit`, `eslint` on changed source | | Clean |

New coverage:
- **Flutter** (42 tests): `profile_update_test` (26, controller against a stateful fake of the backend contract: partial updates, removal, replacement, retries, duplicate taps, persistence, HTML biographies), `profile_screen_test` (8 widget tests on the real screens, including the photo options sheet and the candidate details screen showing the CV button or "no CV"), `profile_text_test` (8: HTML-to-text and translation completeness by scanning the profile sources).
- **Backend** (45 + 3): `profile-update.test.ts` (real handlers, including the CV-visibility rule: directory returns `cv`; another voter opens the current CV; replaced/removed/unsaved/appeal files, other elections, deleted voters and anonymous callers are refused; attaching someone else's CV is refused; real uploads and Mongo; 8 election states × save/replace/remove, auth still enforced with no stage, ownership, mixed-request guard, audit event, no ballot fence, web ↔ app both ways including the dashboard rename keeping the profile, bounds, duplicate saves); `profile-file-audit.test.ts` (3, nothing is deleted).
- **Web** (15): `profile-changes.test.ts` (7: only changed fields, removal, empty editor) and `profile-portal.test.ts` (8: the profile button in six portal states, absent for staff and signed-out visitors).
- **End to end** (`tests/e2e/profile-e2e.test.ts` + `test/e2e/profile_e2e_test.dart`): real route handlers behind a real TCP server, temporary mongod and storage, the real Flutter `UserController` and Dio client driven by `flutter test` in two phases, in an **"after the election" state** (login window over, no stage, voter not marked attended). Web writes first (photograph, rich-text bio); phase 1 reads it in the app, edits all three fields, logs out and in, fetches the photograph (WebP, public) and CV (PDF, owner only, 401 anonymous); the dashboard sees the app's changes, renames the voter (profile intact) and sets a biography; phase 2 reads that in the app, removes photograph and CV; the dashboard sees the removal; the orphan audit lists the replaced files and nothing is deleted.

Regression proof (each defect re-introduced, tests fail, then restored): original backend files fail 4 of the first 20 profile tests; profile path disabled → 9 profile tests and the E2E fail; staff schema defaults restored → the dashboard-rename test fails; plus Flutter mutations for F1, F7, "send every field" and F4.

## 6. Orphaned profile attachments

**How they arise** (all confirmed by tests): a replaced photograph or CV; a removed photograph or CV; an upload whose profile save then failed or was abandoned (the app now reuses completed uploads on retry, but a closed screen still leaves one); files uploaded by staff and later replaced. The app has no delete endpoint (only staff can call `DELETE /api/storage/upload`), and the backend never removes the previous file. Orphans waste space only; no data is lost and no private file becomes visible. What the voter-facing app uploads goes to `photos/` (public) and the storage root (private CV); the web uses `photos/` and `cvs/`; appeals use their own directory.

**Investigation tool (implemented, read-only):** `npm run profile-files:audit -- [--grace-days=7] [--json]`. It uses the native MongoDB driver without model registration (so it cannot create indexes or write), reads every string in voters, appeals, notifications, advertises, elections, app settings, users and polls (so rich-text bios and appeal attachments count as references), walks the storage folder, and reads the upload records. It classifies each file as `referenced`, `orphan-candidate` (uploaded by a voter, in a profile directory, unreferenced and older than the grace period), `within-grace` (young; may belong to a pending save), `unrecorded` (no upload record: never auto-classified), or `out-of-scope` (staff, appeals, logos …), and lists **dangling references** (a profile pointing at a missing file). It contains no code path that deletes, moves or writes.

**Proposed safe cleanup (not implemented, needs your approval):**
1. Run the audit read-only against a restored copy of the latest backup first (`db:backup`/`db:restore` exist), then against production; review the JSON. Expect candidates to be replaced photos and unsaved CVs.
2. Take a database backup and a snapshot of the storage folder.
3. **Quarantine, do not delete:** move candidates older than 30 days (the audit's grace should be at least 7) to `<storage>/.quarantine/<date>/`, preserving relative paths and upload records, from a script that defaults to a dry run and writes a manifest. Re-check the reference immediately before each move.
4. Keep the quarantine 60 days, watching for dangling-reference reports; only then delete the quarantine folder.
5. Never touch `unrecorded` files or anything under another category; review those by hand.
6. Longer term (separate change): quarantine the previous file when a save replaces or removes it, and run the audit on a schedule.

## 7. Limits and observations

- **`lib/env.dart` currently hard-codes `https://intikhab.app` and ignores `BASE_URL`** (a change made in the working tree during this work, marked `TODOO`). Consequences: (a) a debug run on the emulator now talks to **production**, so uploading a photo there writes real data; (b) the older test `development and production select explicit platform origins` fails, because it expects `http://localhost:3000`; (c) the end-to-end suite cannot reach its isolated server. For (c) I added a guard to `test/e2e/profile_e2e_test.dart` that aborts before any request when the app is not pointed at the local test server; it was exercised (the run aborted with "app targets https://intikhab.app"), and no request left the machine. Restoring the commented block in `env.dart` brings the full suite back to green and lets the E2E run again. I did not edit `env.dart`.

- **Not run:** a physical device or emulator (`integration_test`), a real browser, a real Firebase/App Check token, push. The E2E drives the real Flutter controller and HTTP client against the real route handlers, but the **Next.js router/proxy layer is replaced** by a minimal adapter: a real `next` server would load the production `.env`, and token verification needs a Firebase backend, so it was deliberately not started.
- **Web UI is tested through its logic and portal rendering, not in a browser** (the repository has no DOM test environment). The dialog's field rendering, the editor and the upload widgets are existing components used as in the existing forms. A manual browser check of "My profile" on the portal is recommended before release.
- The web confirm-candidacy form (photo + CV sent together with a status change) is election functionality and was left as is.
- Newlines typed in the app are plain text and render as one paragraph in the web Markdown view; text, not layout, is preserved.
- **Web links to CVs:** the web tables already link `row.cv`, which now has a value, but a plain link cannot carry the voter's bearer token, so opening a private CV from a web page is unauthenticated (401) as it was for the owner before. Not changed; the app opens CVs with the token.
- **Deploy order:** backend first. A new app against the old backend gets a 400 when removing a photo; old apps keep working against the new backend.
