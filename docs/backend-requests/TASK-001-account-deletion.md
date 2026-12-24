# TASK-001 — Account deletion

| | |
|---|---|
| Identifier | TASK-001 (audit item DS-08) |
| Created | 2026-12-22 |
| Status | Implemented, merged and deployed 2026-12-22. Kept as the original request. Guide in Arabic: [TASK-001-account-deletion-GUIDE.md](TASK-001-account-deletion-GUIDE.md) |
| Backend | `Yasenht/backend-obd` |
| App side | Built. Not yet tried with a real account on the live server |

This is a technical request, not an approved contract. **Confirmed** = read in code. **Proposed** = needs review.

## 1. Objective

A signed-in person can delete their account and its data from inside the app.

Reason: Apple guideline 5.1.1(v) and the Google Play account deletion policy both require it for apps that create accounts. Google Play also asks for a web link where deletion can be requested without the app.

## 2. What exists and what is missing

- **Confirmed:** `controllers/auth.ts` (read 2026-12-22) has `GET` and `PATCH auth/me`, logout, logout-all, sessions and password routes. It has no route that deletes an account.
- **Confirmed:** no other route removes an account. The need was already recorded as G10 and Q5 in `AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md`.
- **Missing:** the route below, and the removal of the account's data.
- **APIs to modify:** none.

## 3. Proposed route

`DELETE /api/auth/me`, Bearer token of the account itself. No query parameters, paging or filters.

Request:

```json
{ "password": "the current password" }
```

| Field | Type | Rule |
|---|---|---|
| `password` | string | Required. Never trimmed, never logged. Same limits as `currentPassword` in `POST auth/password/change` |

Response `200`:

```json
{ "status": true, "data": null }
```

| Status | Code | When | What the app does |
|---|---|---|---|
| 200 | — | Deleted, or accepted for deletion | Signs out, erases this account's data on the phone |
| 422 | `WRONG_PASSWORD` | Wrong password. **Not 401**: a 401 starts a token refresh | Shows the reason, deletes nothing |
| 409 | `ACCOUNT_OWNS_FLEET` | The account owns an open fleet (see Q1) | Shows the reason, deletes nothing |
| 429 | existing rate-limit code, with `Retry-After` | Too many attempts | Shows the waiting time |
| 401 | existing codes | No valid session | Existing behaviour |

Error example:

```json
{ "status": false, "messages": [{ "code": "WRONG_PASSWORD", "message": "كلمة المرور الحالية غير صحيحة." }] }
```

## 4. What has to be true after a successful deletion

1. The profile, email, phone and password hash are gone. The username and email can be registered again.
2. All sessions, refresh tokens, pending codes and reset tokens stop working at once, on every device.
3. Vehicles owned by the account are gone with their records: scans, sensor data, health history, baselines, maintenance, odometer, trips, GPS routes, notifications, images, reports and assistant conversations.
4. Fleet records of vehicles the account does not own stay. The person is shown as "former member" (§19 of the main requirements file). Memberships and current assignments end, and the last known location is removed.
5. The security event is kept without personal data, for as long as security events are normally kept.
6. A confirmation email is sent to the old address, if it was confirmed.

## 5. Security and performance

- Rate limit like `password:change` (5 per 15 minutes per account).
- Only the account itself can call it. No account id in the path or the body.
- A failure half way must not leave an account that can sign in without its data, or data without an owner that another account could claim by VIN. Finishing the data removal in the background is fine if step 2 is immediate.
- Repeating the request after success is safe: the session is gone, so `401` is expected.

## 6. App side

| Part | File |
|---|---|
| Request | `lib/services/auth_api.dart`, `deleteAccount` |
| Flow | `lib/controllers/auth_controller.dart`, `deleteAccount` |
| Erasing the phone | `lib/data/account_storage.dart`, `erase`; called by `lib/controllers/account_host.dart` |
| Button and dialog | `lib/screens/auth/account_screen.dart` |

The app does not retry this request by itself. While the route is missing (404), it says that deletion is not available yet and that nothing was deleted.

## 7. Acceptance criteria

- [ ] Correct password: `200`, and the old access and refresh tokens are refused at once.
- [ ] Wrong password: `422 WRONG_PASSWORD`, nothing changed.
- [ ] Signing in with the deleted account fails. Registering the same username and email works.
- [ ] No document in any collection still holds the account id, email or phone, except the anonymous security event.
- [ ] Another account's vehicles and a fleet's vehicle records are untouched.
- [ ] Fleet owner: behaves as decided in Q1.
- [ ] Deleted vehicles cannot be claimed with their old records.

## 8. Risks

- Permanent data loss. Test on a separate database, never on the live one.
- Free database plan: check that backups do not keep the data longer than the privacy policy says.

## 9. Questions for the owner

Q1 to Q3: the guide follows the proposals (2026-12-22). Q4 is open.

| # | Question | Proposal |
|---|---|---|
| Q1 | What happens when a fleet owner deletes the account? The app has **no screen to close or transfer a fleet**, so refusing leaves the owner stuck, and the stores may reject that | Refuse with `409` for now and close the fleet by hand on request. Add "close fleet" before store release |
| Q2 | Delete at once, or after a waiting period with a way back? The older proposal was 30 days | At once. It is simpler, and matches the text shown in the app |
| Q3 | May a driver whose account was created by a fleet owner delete it? | Yes. The fleet keeps the vehicle records |
| Q4 | Where will the web page for deletion requests live (Google Play)? | A page on the same domain as the privacy policy. No domain is owned yet |
