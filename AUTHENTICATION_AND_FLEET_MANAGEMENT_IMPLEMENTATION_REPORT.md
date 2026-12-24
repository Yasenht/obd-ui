# Authentication and Fleet Management — Implementation Report

Scope: `AUTHENTICATION_AND_FLEET_MANAGEMENT_IMPLEMENTATION.md`. Date: 2026-12-17.
Related: `AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md` (server work), `FLEET_ROLES_AND_PERMISSIONS.md`, `UI_COMPONENT_REGISTRY.md`, `TEST_REPORT.md` Part 37.

> **Update, later on 2026-12-17.** The server team built the routes (`AUTHENTICATION_AND_FLEET_FRONTEND_CHANGES.md`, `LOGIN_FRONTEND_GUIDE.md`) and the app was matched to them. Both files say "not deployed yet", but the live server already answers: account routes exist, and every car and health route refuses requests without a token. Searching for other people's cars without an account is closed. Where this report says that the server has no accounts, read it as the state before this update. Sign-in is now **mandatory by default** (owner's decision, same day). **Still unproven:** a real registration with an emailed code. Details: `CHANGELOG.md`, `TEST_REPORT.md` Part 38.

## 1. Executive summary

The app side of accounts and fleets is built: registration with an email code, sign-in, password recovery, sessions, fleets, users, permissions, assignments, dashboard, map, alerts, reports and a fleet assistant.

**None of it works for a real user yet, because the server has no accounts or fleets.** On 2026-12-17 the live server answered `404` to sign-in, registration, users and fleets. The app says so honestly and shows no invented data. Everything was tested against an isolated fake server that exists only in the test folder.

Nothing existing was removed. Without an account the app works as before: sign-in is **optional**, by the owner's decision, and becomes mandatory with one build setting when the server is ready.

How each statement in this report is proven:

| Mark | Meaning |
|---|---|
| **V** | Verified by tests or by running the app |
| **T** | Verified only with isolated test data |
| **B** | Needs the server |
| **D** | Needs the physical OBD device and a phone |
| **C** | Needs a real vehicle |

## 2. Implementation overview

| Area | State |
|---|---|
| Accounts, email code, recovery, first password | T, B |
| Sessions: renew, sign out, all devices, list | T, B |
| Secure storage of tokens | V on the iOS simulator. Not tried on a real phone or Android |
| Separate data per account on the phone | V |
| Fleets, users, permissions, assignments | T, B |
| Permissions checked in existing features | V |
| Dashboard, vehicle list, map, alerts, reports | T, B |
| Live state from the driver's phone | T, B, D, C |
| Fleet assistant | T, B |
| App without an account, as before | V |

## 3. Selected software architecture

The existing architecture was extended, not replaced.

- **One controller per account.** `AccountHost` builds a new `AppController` when the account changes and closes the old one. No list, cache or timer of one user can survive into another's session. This was chosen over clearing dozens of existing fields by hand, where one forgotten field is a leak.
- **One network client per account.** `SessionHttpClient` adds and renews the token under the existing API clients, so they did not have to change one by one.
- **One policy.** `AccessPolicy` answers "may this account do this to this car?" for screens and for operations.
- **Fleet cars use the existing screens.** Opening a fleet car selects it in the app. There is no second health, maintenance or report system.

```text
AuthController ──► AccountHost ──► AppController (one per account)
      │                               ├─ FleetController ── FleetApi
SessionStore (Keychain/Keystore)      ├─ FleetTelemetryReporter
      │                               └─ existing services
      └── SessionHttpClient ──────────────► HealthBackendApi and the others
```

## 4. Authentication architecture

- `AuthController` holds the state: restoring, signed out, waiting for the code, first password, signed in.
- Passwords are never stored or logged. Only the session is kept, and only if "keep me signed in" is on.
- An unknown name and a wrong password give the same message.
- The app checks input for convenience. The server must check again, and hash passwords with Argon2id or bcrypt.
- `--dart-define=AUTH_REQUIRED=true` makes sign-in mandatory. Turn it on last, after the server phases in the backend document §24.

Data saved before having an account moves into the account only after a question.

## 5. Email verification workflow

Register → the server creates a pending account and emails a 6-digit code → the user enters it → the account becomes active → first sign-in.

- The app shows the masked address, a countdown, resend with a wait, remaining attempts, and "change email".
- The code can be pasted or filled by the system.
- Generating, hashing, expiring and limiting codes is server work. The app never creates or knows a code.

**Email provider.** Chosen by the owner on 2026-12-17: **Brevo over its HTTPS API**, free for 300 emails a day. Suggested fallback: Resend (100 a day, 3,000 a month). SMTP is not possible on free Render, which blocks its ports. Limits were read on the providers' official pages on 2026-12-17; the comparison and what could not be confirmed are in the backend document §8. **No service was activated**, and no key exists in the app. A sending domain is needed.

## 6. Session management

- Short access token and a renewable refresh token, in Keychain or Keystore.
- Several requests that need renewal share one renewal. A request refused for an expired token is renewed and repeated once.
- No internet during renewal does not sign the user out. After 30 days offline (3 for fleet-managed accounts) the session closes; if the internet is back, the server is asked first.
- A suspended account, ended session or password change signs the phone out with the reason.
- Signing out clears the phone even if the server cannot be reached, and first says how many records were not uploaded.
- Device names contain only the phone type and system version.

## 7. Fleet management architecture

- `FleetController`: pages of 30, server search, one request per list at a time, late answers dropped, refresh every 30 s only while a fleet screen is visible.
- The last fleet list is kept for offline viewing, per account and **without locations**.
- A car's state is computed from what is known. No data is never shown as healthy. Every state has an icon and text, not colour alone.
- Cards use pictures, never a 3D engine each.
- Creating something twice by accident is prevented with one key per attempt.

**Live state.** Bluetooth reaches only the driver's phone, so that phone sends short samples to the server and the owner's phone reads them. Moving: at most every 15 s. Parked: every 2 minutes. A change of motion or faults is sent at once. Samples are not queued; trips are, as before. The telemetry sends nothing to the device and adds no Bluetooth command.

Periodic requests were chosen over WebSocket and MQTT: the server has neither, and they would keep a connection open for data that changes every 15 s. Server-Sent Events are the next step if needed, since the server already uses them for the assistant.

**Location** is sent only during a trip and only if the driver agreed. Withdrawing consent is reported, so that the server deletes the last position.

## 8. Roles and permissions

Four roles and 23 permissions. Details in `FLEET_ROLES_AND_PERMISSIONS.md`. Sensitive permissions ask for confirmation, and nobody is offered a permission they do not hold. Checks run in the operations themselves, not only on buttons.

## 9. Vehicle assignment

Drivers see only cars assigned to them now. Assignments have a start and an optional end, keep their history, and never change the car's records. A car opened from the fleet is view only until the user confirms that the connected device is in it, so readings are never recorded to the wrong car.

## 10. Modified files

| File | Change |
|---|---|
| `lib/main.dart` | Session, `AccountHost`, `AccountGate` |
| `lib/controllers/app_controller.dart`, `app_controller_monitoring.dart` | Storage and client per account, permission checks, view-only cars, fleet parts |
| `lib/services/health_backend_api.dart` | General request, field errors, waiting time, fleet assistant path |
| `lib/services/maintenance_center_controller.dart` | Manual odometer needs permission |
| `lib/services/trip_route_tracking_service.dart` | Exposes the last position |
| `lib/services/report_service.dart` | Title and subtitle for fleet reports |
| `lib/services/vehicle_assistant_controller.dart`, `lib/models/ai_assistant.dart` | Fleet conversations |
| `lib/services/notification_center.dart`, `lib/models/vehicle_notification.dart` | `tripCompleted` alert type |
| `lib/history_repository.dart`, `lib/data/vehicle_image_store.dart` | Storage per account |
| `lib/screens/home_screen.dart`, `home_widgets/vehicle_overview.dart`, `main_shell.dart` | Car switcher, Fleet tool, permissions |
| `lib/screens/settings_screen.dart` | Account card |
| `lib/screens/trip_route_screen.dart`, `notifications_screen.dart`, `vehicle_assistant_screen.dart`, `vehicle_diagnostic_history_screen.dart` | Permissions, reusable card, fleet scope, account client |
| `lib/widgets/assistant_components.dart`, `lib/widgets/vehicle_image_card.dart` | Fleet questions, compact size |
| `pubspec.yaml`, `pubspec.lock`, generated plugin lists for Linux, macOS and Windows | `flutter_secure_storage` 11.2, approved by the owner |
| `test/local_alert_rules_test.dart` | Expects the new server-only alert type |

The firmware was **not** changed for this work.

## 11. New files

| Folder | Files |
|---|---|
| `lib/models/` | `account.dart`, `fleet.dart`, `credential_rules.dart` |
| `lib/data/` | `account_storage.dart`, `session_store.dart` |
| `lib/services/` | `session_http_client.dart`, `auth_api.dart`, `fleet_api.dart`, `access_policy.dart`, `fleet_telemetry_reporter.dart` |
| `lib/controllers/` | `auth_controller.dart`, `fleet_controller.dart`, `account_host.dart` |
| `lib/widgets/auth/` | `auth_form.dart`, `auth_strings.dart` |
| `lib/widgets/fleet/` | `fleet_widgets.dart`, `fleet_strings.dart`, `fleet_vehicle_switcher.dart` |
| `lib/screens/auth/` | `auth_flow_screen.dart`, `account_gate.dart`, `account_screen.dart`, `terms_screen.dart` |
| `lib/screens/fleet/` | `fleet_home_screen.dart`, `fleet_vehicles_screen.dart`, `fleet_form_screen.dart`, `fleet_members_screen.dart`, `vehicle_assignment_screen.dart`, `fleet_map_screen.dart`, `fleet_alerts_screen.dart`, `fleet_reports_screen.dart`, `fleet_settings_screen.dart` |
| `test/` | `auth_test.dart`, `fleet_test.dart`, `account_fleet_screens_test.dart`, `support/fake_account_server.dart` |

## 12. Screens and components by name

| Requested | Name in code |
|---|---|
| Login, registration | `LoginScreen`, `RegistrationScreen` in `AuthFlowScreen` |
| Email code | `OtpVerificationScreen`, `OtpPanel`, `OtpCodeField` |
| Recovery, new password | `PasswordRecoveryScreen`, `ResetPasswordScreen`, `FirstPasswordScreen`, `ChangePasswordScreen` |
| Account and sessions | `AccountScreen`, `SessionManagementScreen`, `AccountEntryCard` |
| Create fleet | `FleetFormScreen` |
| Dashboard | `FleetHomeScreen`, `FleetDashboardScreen`, `FleetOverviewCard` |
| Vehicles | `FleetVehiclesScreen`, `FleetVehicleCard` |
| Users and driver accounts | `FleetMembersScreen`, `DriverAccountScreen` |
| Roles and permissions | `FleetPermissionsScreen`, `FleetAccessEditor` |
| Assignments | `VehicleAssignmentScreen` |
| Quick switching | `FleetVehicleSwitcher` |
| Map, alerts, reports | `FleetMapScreen`, `FleetAlertsScreen`, `FleetReportsScreen` |
| Settings and audit log | `FleetSettingsScreen`, `FleetAuditScreen` |
| Fleet assistant | `VehicleAssistantScreen` with a fleet scope |

Open them from Settings → account card, and Tools → «الأسطول».

## 13. Completed in the app

All screens in §12; validation; token handling; data separation; permission checks; view-only cars; quick switching; state calculation; search, filters and paging; map with live, last known, stale and missing positions; alerts without repeats; reports for a day, week, month, year or custom range with PDF; temporary passwords shown once; Arabic and English text; light and dark.

## 14. Partly implemented

| Feature | What is missing |
|---|---|
| Everything in §13 that shows server data | The server (**B**) |
| Fleet alerts | Appear inside the app. **No push notifications** while the app is closed: that needs a push service in the app and the server |
| Live map | Current and last positions only. Routes of trips recorded on **another** phone are not shown, because routes are not uploaded |
| Live data of a remote car | Main values only (speed, fuel, battery, temperature, faults), not every sensor |
| Driver activity | Only trips that the server can link to the driver |
| Fleet users | Cannot yet be removed for good, only suspended. A fleet cannot be transferred or closed |
| Managed users | Cannot confirm an email themselves, so the owner resets their password |
| English | All text exists and is tested, but the app is fixed to Arabic (known issue `UIB-14`) |
| Terms and privacy | `TermsScreen` holds a **draft**. The owner must approve the legal text |

**Account deletion** inside the app does not exist. Apple and Google require it for apps with registration, so it must be added before a store release.

## 15. Missing server work

17 account endpoints and 23 fleet endpoints, with phases and tests, in the backend document. Status: `PENDING_BACKEND`. Two things matter most:

1. **Today the server gives any caller other people's vehicles with their VINs** (`BE-1`). The app cannot fix this. It is phase 0.
2. Every existing route needs the ownership check, not only the new ones.

## 16. Security measures

In the app: tokens only in Keychain or Keystore; sent only to the DriveScope server over HTTPS; never in logs; separate storage and controller per account; requests of a previous account cancelled; permissions checked in operations; unknown roles and codes get the least access; locations only with consent; no contact details, password or location to the assistant.

Not possible in the app: enforcing any of it against someone who writes their own client. Until the server checks every request, **there is no real isolation between users**.

Found in review and fixed before finishing: a driver could be created with access to all cars; a driver's phone could overwrite the maintenance plan; the offline limit was checked only at start; some server errors showed no message; two clients ignored the configured server address (`BE-2`); a phone whose storage fails raised an unhandled error in the fleet parts.

## 17. Test results

| Check | Result |
|---|---|
| `flutter analyze lib test` | No issues |
| `flutter test` | **1419 passed**, 0 failed, twice in a row. 95 are new for accounts and fleets |
| Screens in tests | Arabic and English, light and dark, 320 pt wide with large text, and tablet size |
| iOS simulator build | Succeeded |
| iOS simulator, isolated data | 16 screens in 3 combinations (48 openings): 0 errors, 0 overflows |
| iOS simulator, secure storage | Written, read and cleared |
| iOS simulator, real app with existing data | Starts signed out, restores the saved car, 0 errors |

By category:

| Category | What |
|---|---|
| Verified | Existing features without an account, data separation on the phone, permission checks, layouts |
| Verified with isolated test data | Every account and fleet flow |
| Needs the server | Every account and fleet flow with real users, email delivery, isolation between tenants |
| Needs the physical device | Live state sent from a driver's phone over Bluetooth |
| Needs a real vehicle | The same during a drive, with position and faults |

**Not run:** Android build, real phone, screen reader, load with a large real fleet. No screenshots or videos were made, as requested.

## 18. Performance

- Lists build only visible rows and load 30 at a time. Alerts ask for at most 10 unknown cars.
- No background polling: timers stop when the screen is hidden.
- Telemetry is at most 4 small requests a minute while driving, and stops for 6 hours if the server does not offer it.
- The app without an account makes no new requests.

## 19. Known issues

- Local records of a withdrawn car stay in that account's isolated storage. They cannot be opened, and are not erased, to protect trips not yet uploaded.
- Deleting a trip and changing a car's picture have no permission of their own.
- Two people editing the same user: the last one wins.
- A record of a car that was withdrawn is retried once a day.
- An existing issue remains for personal cars: a new phone can upload an empty maintenance plan (`BE-3`). It is blocked for fleet cars.

## 20. Technical limitations

- The owner sees live data only while the driver's phone is connected to the car, has internet, and the system lets the app run.
- Phones limit apps in the background. Updates may stop when the driver closes the app.
- A session restored from an Android backup cannot be read on a new phone, and the user signs in again.

## 21. Production readiness

| Part | Ready? |
|---|---|
| App without an account | Same as before this work |
| Accounts | **No.** Needs server phases 0 to 2, a sending domain, final legal text and account deletion |
| Fleets | **No.** Needs server phase 3, and phase 4 for the live map |
| Mandatory sign-in | **No.** Last step |

Decisions needed from the owner are in the backend document §28. The first: a domain for sending email, and the server and database plan.
