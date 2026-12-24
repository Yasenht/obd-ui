
# Authentication and Smart Fleet Management — DriveScope

## 1. Main Objective

Enhance the existing DriveScope application by implementing a comprehensive and secure user authentication system alongside a professional Smart Fleet Management system.

The application must support both individual vehicle owners and businesses that manage multiple vehicles, allowing them to manage drivers, monitor vehicle health, track maintenance, review diagnostic information, and analyze fleet activity.

The new systems must integrate with all existing DriveScope features without negatively affecting current functionality or rebuilding the application from scratch.

---

## 2. Project Analysis Before Implementation

Before making any modifications:

- Perform a comprehensive analysis of the existing project and its software architecture.
- Review `DRIVESCOPE_COMPLETE_PROJECT_DOCUMENTATION.md`, if available.
- Inspect the existing authentication and account management implementation.
- Review the vehicle management system.
- Understand data storage and Backend synchronization mechanisms.
- Review navigation and state management architecture.
- Review existing diagnostic, maintenance, trip recording, notification, and AI services.
- Identify existing services and components that can be reused.
- Use all relevant available development, UI/UX, security, and architecture skills and tools.

If equivalent functionality already exists, improve and extend it instead of creating duplicate implementations.

Do not delete any existing functionality, service, component, or file without my prior explicit approval.

---

# Part One — Authentication and Account Management

## 3. Account Registration

Create a professional account registration screen containing the following fields:

- Username.
- Email Address.
- Phone Number.
- Password.
- Confirm Password.

### Registration Validation

Implement:

- Email address format validation.
- Username availability validation.
- Duplicate email prevention.
- International phone number and country code support.
- Password confirmation validation.
- Password strength indicators.
- Show and hide password functionality.
- Clear and concise validation messages.
- Acceptance of the Terms of Service and Privacy Policy.

Final validation, account uniqueness, and registration security must be enforced by the Backend rather than relying exclusively on client-side validation.

---

## 4. Email Verification System

After completing account registration, send a randomly generated six-digit verification code to the registered email address.

Example:

`583921`

### Verification Workflow

1. The user enters the required registration information.
2. The application submits the registration data to the Backend.
3. The Backend validates the submitted information.
4. An inactive or pending-verification account is created.
5. The Backend securely generates a random six-digit verification code.
6. The verification code is sent to the registered email address.
7. The application navigates to the OTP Verification screen.
8. The user enters the received verification code.
9. The application submits the code to the Backend for verification.
10. The Backend activates the account after successful verification.
11. The user becomes eligible to log in.

Self-registered personal accounts must not access protected application functionality before completing email verification.

---

## 5. Free Email Delivery Service

Research legitimate and reliable transactional email delivery services suitable for account verification.

Evaluate providers such as:

- Resend.
- Brevo.
- Mailjet.
- MailerSend.
- Suitable SMTP providers.
- Other verified transactional email services.

Compare providers according to:

- Availability of a genuine free plan.
- Daily and monthly email sending limits.
- Backend integration capabilities.
- Transactional email support.
- Domain verification requirements.
- Email deliverability.
- Reliability.
- Scalability.
- Security.
- Future operating costs.

Verify current pricing, limitations, and service requirements using official sources before selecting a provider.

Select the most suitable solution for DriveScope, prioritizing free and scalable options.

All email delivery operations must be handled exclusively by the Backend.

Never expose email service API keys, SMTP credentials, or other sensitive configuration within the mobile application.

Do not activate paid subscriptions or services without my prior approval.

---

## 6. OTP Verification Screen

Design a professional, intuitive, and responsive OTP Verification screen.

The screen must include:

- Six dedicated verification code input fields.
- Automatic movement between input fields.
- Full-code paste support.
- Automatic code filling when supported by the operating system.
- A partially masked version of the registered email address.
- Resend countdown timer.
- Resend verification code button.
- An option to correct the registered email address.
- Loading state during verification.
- Smooth success animations.
- Clear error messages for incorrect or expired codes.

### OTP Security Requirements

The Backend must support:

- Cryptographically secure random verification code generation.
- Configurable expiration periods, such as five minutes.
- Single-use verification codes.
- Maximum verification attempt limits.
- Resend cooldown periods.
- Rate limiting.
- Invalidation of previous codes when a new code is generated.
- Secure protection of stored verification codes using an appropriate server-side keyed mechanism.
- Protection against brute-force attacks.
- Prevention of OTP abuse and email flooding.
- Prevention of verification code exposure in application logs.

The Backend must be solely responsible for verification code validation.

---

## 7. Login System

Create a professional Login screen containing:

- Username.
- Password.
- Login button.
- Show and hide password functionality.
- Secure Remember Me functionality.
- Forgot Password link.
- Create Account link.

### Login Workflow

- Submit authentication credentials securely to the Backend.
- Validate the username and password.
- Verify account status.
- Verify email confirmation status where required.
- Identify the user's account type.
- Retrieve the user's assigned roles and permissions.
- Establish a secure authentication session.
- Navigate the user to the appropriate application interface.

If a self-registered personal account has not been verified, redirect the user to the Email Verification screen.

If an account is suspended, disabled, or otherwise unauthorized, prevent access to protected application resources.

---

## 8. Password Recovery System

Implement a secure password recovery workflow.

The workflow should include:

1. Entering the username or registered email address.
2. Sending a verification code to the verified email address.
3. Verifying the submitted code.
4. Entering a new password.
5. Confirming the new password.
6. Updating the password securely through the Backend.
7. Revoking previous authentication sessions according to the security policy.

Password recovery responses must not disclose to unauthorized users whether a particular account or email address exists.

Do not permit password recovery through an unverified email address.

For fleet-managed driver accounts, support a secure administrator-authorized access reset mechanism where appropriate.

Never allow fleet owners or administrators to retrieve existing passwords.

---

## 9. Secure Session Management

Implement or improve the existing authentication session management system.

Support:

- Access Tokens.
- Refresh Tokens.
- Secure session renewal.
- Session expiration.
- Secure logout.
- Logout from all devices.
- Session revocation.
- Automatic session recovery when a valid session exists.
- Revocation of sessions when accounts are disabled.
- Permission validation for protected API requests.
- Secure token storage using operating system security mechanisms.

Do not store authentication tokens or passwords in insecure storage.

When the user logs out or switches accounts:

- Prevent access to the previous account's data.
- Clear or isolate account-specific cached information.
- Cancel obsolete authenticated requests.
- Handle unsynchronized records safely.
- Prevent data from being transferred accidentally between accounts.

---

# Part Two — Smart Fleet Management

## 10. Fleet Management Objective

Implement a centralized Smart Fleet Management system that allows individuals and organizations to manage multiple vehicles from a single account.

Fleet owners must be able to:

- Create and manage fleets.
- Add vehicles.
- Manage vehicle information.
- Create driver accounts.
- Assign vehicles to drivers.
- Manage user permissions.
- Switch between vehicles.
- Monitor vehicle health.
- Review diagnostic faults.
- Monitor maintenance requirements.
- Review trips and mileage.
- Monitor fuel consumption.
- Receive fleet-wide alerts.
- Compare vehicles.
- Generate fleet reports.

The Fleet Management system must reuse existing DriveScope diagnostic, maintenance, monitoring, and reporting functionality.

Do not create separate or duplicated systems for fleet vehicles.

---

## 11. Account Types, Roles, and Permissions

Implement a centralized Role-Based Access Control system (RBAC).

### Personal Account

A personal account should support:

- Managing personal vehicles.
- Vehicle diagnostics.
- Live Data monitoring.
- Vehicle health monitoring.
- Maintenance management.
- Trip recording.
- AI Assistant functionality.
- PDF reports.
- Creating a fleet when permitted.

### Fleet Owner

The Fleet Owner must be able to:

- Create and manage a fleet.
- Add and manage fleet vehicles.
- Create fleet user accounts.
- Assign Fleet Managers.
- Assign drivers to vehicles.
- Manage roles and permissions.
- Access authorized information for all fleet vehicles.
- Review fleet reports and statistics.
- Suspend or deactivate fleet user access.
- Review administrative activity.

### Fleet Manager

A Fleet Manager should be able to perform authorized operations, including:

- Managing assigned vehicles.
- Monitoring vehicle health and diagnostic information.
- Reviewing maintenance requirements.
- Managing drivers when permitted.
- Reviewing trips and reports.
- Managing fleet operations according to assigned permissions.

### Fleet Driver

A Fleet Driver should be able to:

- Log in using an individual account.
- Access only assigned vehicles.
- Connect to the OBD device when authorized.
- Use permitted diagnostic tools.
- View Live Data.
- Record trips.
- Receive relevant alerts.
- Review permitted maintenance information.
- Use other authorized DriveScope tools.

### Viewer

A Viewer account should support:

- Viewing authorized vehicle information.
- Viewing vehicle health.
- Viewing reports.
- Read-only access to authorized resources.

Viewer accounts must not modify data or perform administrative operations.

### Authorization Requirements

Role and permission enforcement must occur inside the Backend for every protected request.

Do not rely exclusively on hiding buttons or screens within the application.

A Fleet Owner is not a global DriveScope administrator and must never have unauthorized access to other fleets or users.

---

## 12. Create and Manage a Fleet

Add a dedicated application section named:

**Fleet Management**

Allow authorized users to create a fleet containing:

- Fleet ID.
- Fleet Name.
- Fleet Logo, when available.
- Company or Organization Name, optional.
- Fleet Description.
- Contact Information.
- Business Type.
- Fleet Owner Information.
- Fleet Status.

A personal account should be able to create a fleet without registering a completely separate account.

Design the architecture to support multiple fleets under a single authorized account in the future.

---

## 13. Adding Vehicles to the Fleet

Allow Fleet Owners and authorized Fleet Managers to add vehicles using the existing vehicle management functionality.

Vehicle information should include:

- Vehicle ID.
- Saved Vehicle Name.
- Manufacturer (Make).
- Model.
- Manufacturing Year.
- Trim.
- Vehicle Identification Number (VIN).
- License Plate Number.
- Exterior Color.
- Vehicle Image.
- Odometer Reading.
- Fuel Type.
- Engine Type.
- Transmission Type.
- Assigned Driver.
- Assigned OBD Device, when available.
- Operational Status.
- Additional Notes.

Provide the ability to associate existing registered vehicles with a fleet without requiring the user to enter all vehicle information again.

Vehicle transfers or fleet associations must require appropriate ownership verification and authorization.

Each vehicle must maintain independent records for:

- Diagnostic faults.
- Vehicle health.
- Maintenance.
- Trips.
- Fuel consumption.
- Odometer readings.
- Vehicle Health Baseline.
- AI diagnostic analysis.

---

## 14. Fleet User and Driver Account Creation

Allow the Fleet Owner to create independent accounts for drivers and other fleet users directly from the application.

### Account Information

The account creation form should include:

- Driver or Employee Name.
- Username.
- Temporary Password.
- Email Address, when available.
- Phone Number.
- Account Role.
- Assigned Vehicle or Vehicles.
- Assigned Permissions.
- Account Status.

### Driver Account Creation Workflow

1. The Fleet Owner opens the Fleet User Management section.
2. The owner enters the driver's account information.
3. The owner creates a temporary password or uses a securely generated temporary password.
4. The owner selects the vehicles assigned to the driver.
5. The owner configures the driver's permissions.
6. The Backend creates the account and associates it with the fleet.
7. Temporary login information is delivered securely.
8. The driver logs in using the assigned credentials.
9. The driver is required to change the temporary password during the first login.

When a driver email address is available, reuse the existing email invitation and verification system.

If an email address is unavailable, support a separate and secure administrator-authorized account activation process using short-lived temporary credentials.

Never classify an unverified email address as verified.

Fleet Owners must never be able to retrieve a driver's existing password after account activation.

Instead, allow authorized owners to reset access, issue new temporary credentials, or revoke the account.

---

## 15. Vehicle Assignment System

Implement a flexible vehicle assignment system that separates user accounts from vehicle profiles.

Support:

- Assigning one vehicle to one driver.
- Assigning multiple vehicles to one driver.
- Assigning multiple authorized drivers to one vehicle.
- Reassigning vehicles to different drivers.
- Temporary vehicle assignments.
- Assignment start and end dates.
- Removing vehicle assignments.
- Assignment history.
- Associating trips with the appropriate driver when reliable information is available.

When the assigned driver changes, preserve all historical vehicle information, including:

- DTC records.
- Maintenance history.
- Trip history.
- Odometer records.
- Vehicle Health Baseline.
- Diagnostic reports.
- AI analysis.
- Fuel consumption history.

Revoking a driver's vehicle assignment must prevent further unauthorized access to that vehicle, including protected APIs and locally stored account-specific information.

---

## 16. Granular Permission Management

Create a professional permission management interface allowing authorized Fleet Owners to grant or revoke access to individual features.

Available permissions may include:

- View vehicle information.
- Edit vehicle information.
- Perform comprehensive vehicle diagnostics.
- Read diagnostic trouble codes.
- Clear diagnostic trouble codes when supported and authorized.
- View Live Data.
- View Diagnostic History.
- View Vehicle Health History.
- View maintenance records.
- Create maintenance records.
- Record trips.
- View GPS routes.
- View fuel consumption.
- Update odometer information.
- Use the AI Assistant.
- Generate PDF reports.
- Access the 3D Virtual Garage.
- Manage fleet users.
- Manage fleet vehicles.
- View fleet statistics.
- Export fleet reports.
- Manage vehicle assignments.

Prevent users from granting permissions that exceed their own authorization.

Sensitive operations must require appropriate confirmation and must be recorded in the administrative Audit Log.

Clearing diagnostic codes must respect existing diagnostic safeguards and must not be treated as confirmation that a fault has been repaired.

---

# Part Three — Fleet Management Interface

## 17. Fleet Dashboard

Design a professional and modern Fleet Dashboard that provides a centralized overview of all authorized fleet vehicles.

Display relevant indicators, including:

- Total Vehicles.
- Connected Vehicles.
- Moving Vehicles.
- Stationary Vehicles.
- Vehicles with Unavailable Data.
- Vehicles with Critical Faults.
- Vehicles Requiring Maintenance.
- Vehicles with Overdue Maintenance.
- Total Distance Traveled.
- Total Fuel Consumption.
- Total Recorded Trips.
- Total Registered Drivers.
- Average Vehicle Health Score for vehicles with valid health assessments.

All statistics must be calculated from actual available data.

Clearly display the last update time and distinguish between:

- Live Data.
- Recently Updated Data.
- Historical Data.
- Stale Data.
- Unavailable Data.

Do not classify a disconnected vehicle as healthy simply because no recent faults have been received.

---

## 18. Fleet Vehicle Cards

Create professionally designed vehicle cards within the fleet vehicle list.

Each card should display relevant information, including:

- Vehicle image or supported 3D representation.
- Vehicle name.
- Manufacturer and model.
- Manufacturing year.
- License plate number.
- Assigned driver.
- Odometer reading.
- Connection status.
- Fuel level, when available.
- Vehicle Health Score.
- Current fault count.
- Maintenance status.
- Next scheduled maintenance.
- Last data update time.

Use visually distinct status indicators for:

- Healthy or normal.
- Maintenance required.
- Warning.
- Critical fault.
- Disconnected.
- Data unavailable.

Do not rely on color alone to communicate important information.

Selecting a vehicle card must navigate to the corresponding vehicle's existing detailed interface.

Avoid continuously rendering independent 3D engines for every vehicle card, as this could negatively affect memory consumption and application performance.

---

## 19. Quick Vehicle Switching

Implement a professional and intuitive vehicle switching mechanism.

The Fleet Owner must be able to switch quickly between all authorized vehicles.

When a vehicle is selected, update the application context to display its corresponding:

- Home Screen.
- Live Data.
- Diagnostic History.
- Vehicle Health History.
- Maintenance Center.
- Trip History.
- Notifications.
- PDF Reports.
- AI Assistant.
- 3D Virtual Garage.

Ensure proper isolation of vehicle-specific information.

Never associate readings from one OBD device or vehicle with a different selected vehicle.

Selecting a vehicle for viewing must not automatically imply that the local OBD device is connected to that vehicle.

---

## 20. Fleet Live Map

Reuse the existing GPS and trip route recording functionality to create a centralized Fleet Map.

The map should display authorized vehicle information when reliable location data is available.

Supported information may include:

- Current vehicle location.
- Last known location.
- Moving vehicles.
- Stationary vehicles.
- Vehicle speed.
- Vehicle heading.
- Last location update time.
- Connection status.
- Assigned driver.
- Current trip route.
- Historical trip routes.

Clearly distinguish between:

- Live Location.
- Last Known Location.
- Stale Location.
- Location Unavailable.

### Remote Monitoring Requirements

If Freematics ONE+ Model B communicates with the driver's smartphone through Bluetooth, the driver's application must transmit permitted vehicle telemetry and location information to the Backend.

The Fleet Owner's application must retrieve or subscribe to the corresponding authorized information through the Backend.

Do not assume that Bluetooth connectivity alone enables remote fleet tracking.

Evaluate suitable technologies such as:

- WebSocket.
- MQTT.
- Server-Sent Events, where appropriate.
- Existing real-time Backend communication mechanisms.
- Efficient periodic synchronization when necessary.

Select the most suitable technology based on the existing application and Backend architecture.

Respect operating system background execution restrictions, location permissions, user consent, and privacy requirements.

---

## 21. Fleet Alerts Center

Extend the existing notification system to support fleet-wide alerts.

The Fleet Owner should be able to receive relevant notifications associated with authorized fleet vehicles.

Supported notifications may include:

- Critical diagnostic fault detected.
- Abnormal engine temperature.
- Low fuel level.
- Abnormal battery voltage.
- Upcoming maintenance.
- Overdue maintenance.
- Unexpected communication loss during a trip.
- Vehicle telemetry unavailable for an unusual period.
- Significant changes in the Vehicle Health Baseline.
- Trip completion.

Each notification should include:

- Vehicle name.
- Associated driver, when available.
- Notification type.
- Severity level.
- Event timestamp.
- Navigation action to the relevant vehicle or feature.

Reuse the existing centralized notification service.

Do not create an independent duplicate notification system.

Remote fleet notifications require appropriate Backend integration and Push Notification delivery mechanisms.

Implement notification deduplication and appropriate alert frequency controls.

Avoid sending repeated notifications for the same unchanged condition.

---

# Part Four — Reporting and Artificial Intelligence

## 22. Fleet Reports and Analytics

Create a professional fleet reporting and analytics section.

Support:

- Individual vehicle reports.
- Comprehensive fleet reports.
- Vehicle Health Score comparisons.
- Fuel consumption comparisons.
- Distance traveled comparisons.
- Trip count comparisons.
- Recurring diagnostic fault reports.
- Scheduled maintenance reports.
- Maintenance cost reports when actual costs are recorded.
- Driver activity reports based on authorized and reliable data.
- Vehicle usage statistics.

Provide selectable reporting periods:

- Today.
- This Week.
- This Month.
- This Year.
- Custom Date Range.

Reuse the existing PDF report generation functionality to support fleet reports.

Do not introduce duplicate reporting engines.

Do not generate unsupported driver performance ratings or assign responsibility for mechanical faults without sufficient reliable evidence.

---

## 23. AI Fleet Assistant

Extend the existing DriveScope AI Assistant to support fleet-wide analysis.

Fleet Owners should be able to ask questions about all vehicles they are authorized to access.

Example questions:

- Which vehicles require urgent maintenance?
- Which vehicles currently have critical faults?
- What are the most frequently occurring faults across the fleet?
- Which vehicles require an oil change soon?
- Compare fuel consumption between two vehicles.
- Which vehicles have not reported recent telemetry?
- What maintenance should be performed this week?
- Summarize the overall health of my fleet.
- Which vehicles have experienced repeated mechanical issues?

The application must collect the relevant authorized data and submit it to the Backend.

The Backend must be responsible for communicating with Gemini, processing the analysis, and returning the appropriate response.

Do not communicate directly with Gemini from the mobile application.

Reuse the existing AI Assistant architecture rather than creating a duplicate assistant.

AI responses must be:

- Concise.
- Clear.
- Practical.
- Relevant to the user's question.
- Based on actual available fleet and vehicle data.

Authorization checks must occur before collecting or submitting information for AI analysis.

The AI Assistant must never access or expose information belonging to unauthorized vehicles, users, or fleets.

---

# Part Five — Design, Security, and Integration

## 24. UI/UX Requirements

Act as a professional UI/UX designer when implementing all new screens.

Design the following interfaces:

### Authentication Interfaces

- Login Screen.
- Registration Screen.
- Email Verification Screen.
- Password Recovery Screen.
- Reset Password Screen.
- Account Management Screen.
- Session Management Screen.

### Fleet Management Interfaces

- Create Fleet Screen.
- Fleet Dashboard.
- Fleet Vehicle Management Screen.
- Fleet User Management Screen.
- Driver Account Creation Screen.
- Role and Permission Management Screen.
- Vehicle Assignment Screen.
- Fleet Reports Screen.
- Fleet Live Map.
- Fleet Alerts Center.
- Fleet Settings Screen.

### Design Standards

All interfaces must include:

- Modern and professional layouts.
- Smooth interactive animations.
- Consistent typography.
- Appropriate spacing.
- Rounded cards and controls.
- Glassmorphism effects where appropriate.
- Clear navigation.
- Responsive loading states.
- Professional empty states.
- Clear error handling.
- Arabic RTL support.
- English LTR support.
- Light Mode support.
- Dark Mode support.
- Integration with the existing color customization system.
- Accessibility support.
- Responsive layouts for different screen sizes.

Preserve the existing DriveScope visual identity and design system.

Reuse existing interface components rather than duplicating them.

The authentication and fleet management interfaces must feel like native extensions of the existing application.

---

## 25. Security, Privacy, and Multi-Tenant Data Isolation

Security must be treated as a fundamental architectural requirement.

Implement appropriate measures, including:

- Secure password hashing using a suitable algorithm such as Argon2id or properly configured bcrypt.
- Never storing plaintext passwords.
- Secure authentication token management.
- HTTPS communication.
- Login attempt rate limiting.
- OTP abuse prevention.
- Protection against brute-force attacks.
- Secure API authentication.
- Server-side authorization.
- Role-Based Access Control.
- Resource-level permission validation.
- Multi-Tenant Data Isolation.
- Vehicle ownership verification.
- Fleet membership verification.
- Protection against unauthorized vehicle access.
- Secure credential storage.
- Input validation.
- Session revocation.
- Protection against privilege escalation.
- Protection against insecure direct object references.
- Secure handling of vehicle location information.
- Protection of personally identifiable information.
- Secure logging practices.
- Prevention of sensitive information exposure.
- Appropriate consent and privacy controls for location sharing.

A user must never gain access to an unauthorized vehicle simply by modifying a Vehicle ID, Fleet ID, or User ID in an API request.

The Backend must validate the user's authorization for every protected resource.

### Administrative Audit Log

Create or extend an Audit Log system that records sensitive administrative operations, including:

- Fleet creation.
- Vehicle registration.
- User account creation.
- Role changes.
- Permission changes.
- Vehicle assignment changes.
- Account suspension.
- Access revocation.
- Authorized password reset actions.
- Sensitive changes to vehicle records.

Each audit record should contain:

- Acting User ID.
- Associated Fleet ID.
- Affected Resource ID.
- Action Type.
- Timestamp.
- Operation Result.
- Relevant non-sensitive metadata.

Never record passwords, verification codes, access tokens, or secret credentials in Audit Logs.

---

## 26. Backend Integration Requirements

Analyze all existing Backend APIs before proposing additional endpoints.

Reuse existing endpoints and authentication mechanisms whenever they are suitable.

If additional Backend functionality is required, create a separate Markdown file named:

`AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md`

### Authentication Requirements

Document Backend requirements for:

- Account registration.
- Email verification.
- OTP generation and delivery.
- OTP verification.
- OTP resend.
- Login.
- Token refresh.
- Logout.
- Logout from all devices.
- Password recovery.
- Password reset.
- Password change.
- Account status management.
- Session management.
- Account activation.
- Fleet-managed account provisioning.

### Fleet Management Requirements

Document Backend requirements for:

- Fleet creation.
- Fleet updates.
- Fleet membership management.
- Fleet vehicle registration.
- Vehicle association.
- Driver account creation.
- Fleet user management.
- Role management.
- Permission management.
- Vehicle assignment.
- Vehicle reassignment.
- Vehicle assignment removal.
- User activation and suspension.
- Fleet Dashboard data.
- Fleet statistics.
- Fleet reports.
- Fleet notifications.
- Remote Live Data synchronization.
- GPS location synchronization.
- AI Fleet Assistant integration.
- Administrative Audit Logs.

### API Documentation

For every required endpoint, document:

- Endpoint Name.
- Endpoint Path.
- HTTP Method.
- Purpose.
- Request Parameters.
- Request Headers.
- Request Body.
- Response Body.
- Authentication Requirements.
- Authorization Requirements.
- Validation Rules.
- Rate Limits.
- Error Codes.
- Success Response Examples.
- Error Response Examples.
- JSON Request and Response Examples.

### Data Model Requirements

Document the logical relationships required between:

- Users.
- User Profiles.
- Authentication Sessions.
- Email Verification Records.
- Fleets.
- Fleet Memberships.
- Roles.
- Permissions.
- Vehicles.
- Vehicle Assignments.
- Drivers.
- OBD Devices.
- Diagnostic Records.
- Maintenance Records.
- Trips.
- GPS Locations.
- Live Vehicle Telemetry.
- Notifications.
- Audit Logs.

Do not create a separate Backend database inside the mobile application.

Do not fabricate successful API responses or claim that unavailable Backend integrations are operational.

I will implement the Backend requirements separately based on the documentation you provide.

Prepare the application integration layer and clearly identify all missing dependencies.

---

## 27. Performance and Data Synchronization

The system must be designed to support fleets containing a large number of vehicles.

Implement suitable optimization techniques, including:

- Pagination.
- Lazy Loading.
- Search functionality.
- Advanced filtering.
- Authorized data caching.
- Efficient data synchronization.
- Incremental updates.
- Request deduplication.
- Cancellation of obsolete requests.
- Offline error handling.
- Prevention of duplicate records.
- Account-specific and vehicle-specific data isolation.
- Fleet-specific state management.
- Efficient real-time subscription management.
- Appropriate cache invalidation.

Do not continuously transmit every available sensor reading for every vehicle without a justified requirement.

Select an efficient telemetry synchronization strategy that balances:

- Data freshness.
- Diagnostic reliability.
- Network consumption.
- Battery consumption.
- Backend operating costs.
- Application responsiveness.

Remote fleet synchronization must not interfere with:

- Bluetooth connectivity.
- OBD command execution.
- Automatic diagnostic scanning.
- Continuous Live Data monitoring.
- Trip recording.
- GPS tracking.
- Smart notifications.

---

## 28. Testing and Acceptance Criteria

### Authentication Testing

Verify:

- Successful account registration.
- Duplicate username prevention.
- Duplicate email prevention.
- Verification email delivery.
- Successful verification using a valid OTP.
- Rejection of invalid OTPs.
- Rejection of expired OTPs.
- Prevention of OTP reuse.
- OTP resend functionality.
- Prevention of unauthorized access before required verification.
- Successful login.
- Secure logout.
- Password recovery.
- Password reset.
- Session expiration.
- Session renewal.
- Session revocation.

### Fleet Management Testing

Verify:

- Fleet creation.
- Adding multiple vehicles.
- Creating driver accounts.
- Temporary password enforcement.
- Mandatory password change during first login.
- Assigning one vehicle to a driver.
- Assigning multiple vehicles to a driver.
- Assigning multiple authorized drivers to a vehicle.
- Vehicle switching.
- Role management.
- Permission management.
- Account suspension.
- Vehicle access revocation.
- Driver reassignment.
- Preservation of historical vehicle records.
- Fleet Dashboard functionality.
- Fleet reports.
- Fleet notifications when the required integration is available.
- Remote telemetry synchronization when the required integration is available.

### Security Testing

Verify:

- Unauthorized vehicle access prevention.
- Unauthorized fleet access prevention.
- Privilege escalation prevention.
- Server-side permission enforcement.
- Rejection of revoked authentication sessions.
- OTP rate limiting.
- Login rate limiting.
- Protection of sensitive credentials.
- Protection against unauthorized direct API requests.
- Proper data isolation between users.
- Proper data isolation between fleets.
- Proper local data isolation when switching accounts.

### Regression Testing

Verify that all existing application features remain operational, including:

- Bluetooth connectivity.
- OBD Diagnostics.
- Live Data.
- Automatic DTC Scanning.
- Vehicle Health History.
- Vehicle Health Baseline.
- Maintenance Center.
- Trip Recording.
- GPS Tracking.
- Odometer Synchronization.
- Smart Notifications.
- AI Assistant.
- PDF Reports.
- 3D Virtual Garage.
- Real-Time 3D Vehicle Motion Synchronization.
- Dynamic Theme Customization.

After implementation, build and run the application on the emulator.

Perform all applicable automated and manual tests.

Clearly distinguish between:

- Successfully verified functionality.
- Functionality verified using isolated test data.
- Functionality requiring Backend integration.
- Functionality requiring a physical OBD device.
- Functionality requiring actual vehicle testing.

Do not claim successful verification for functionality that could not be tested.

---

## 29. Mandatory Development Rules

- Analyze the existing project before making modifications.
- Do not delete any existing feature, function, component, service, or file without my prior explicit approval.
- Do not duplicate existing functionality.
- Do not rebuild the application from scratch.
- Preserve the current application architecture.
- Preserve all existing diagnostic functionality.
- Preserve the existing visual identity.
- Reuse existing services and components.
- Use all relevant available skills and development tools.
- Maintain clean, modular, secure, and scalable code.
- Apply appropriate software architecture and security practices.
- Avoid unnecessary dependencies.
- Avoid unnecessary Backend API requests.
- Do not modify the Firmware unless technically necessary.
- Document required Firmware modifications before implementing them.
- Do not modify Backend architecture without authorization.
- Do not introduce fictional APIs or external services.
- Do not use fake production data.
- Do not activate paid services without my approval.
- Do not expose sensitive credentials.
- Do not treat incomplete integrations as completed functionality.
- Do not generate images, videos, screenshots, or screen recordings for the implementation report.

---

## 30. Final Documentation and Deliverables

After completing the implementation, create the following Markdown files.

### 30.1 Implementation Report

Filename:

`AUTHENTICATION_AND_FLEET_MANAGEMENT_IMPLEMENTATION_REPORT.md`

Include:

- Executive Summary.
- Implementation Overview.
- Selected Software Architecture.
- Authentication Architecture.
- Email Verification Workflow.
- Session Management.
- Fleet Management Architecture.
- Role and Permission Management.
- Vehicle Assignment Architecture.
- All Modified Files.
- All Newly Created Files.
- Technical Names of Screens and Components.
- Completed Features.
- Partially Implemented Features.
- Missing Backend Dependencies.
- Security Measures.
- Testing Results.
- Performance Considerations.
- Known Issues.
- Technical Limitations.
- Production Readiness Assessment.

### 30.2 Backend Requirements

Filename:

`AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md`

Include:

- Complete Backend Integration Requirements.
- Existing APIs That Can Be Reused.
- Required New API Endpoints.
- Request and Response Schemas.
- Authentication and Authorization Requirements.
- Email Delivery Service Recommendations.
- Email Verification Requirements.
- Session Management Requirements.
- Logical Data Model Requirements.
- Fleet Management Requirements.
- Vehicle Assignment Requirements.
- Role and Permission Requirements.
- Notification Requirements.
- Remote Telemetry Synchronization.
- GPS Synchronization.
- AI Fleet Assistant Integration.
- Security Requirements.
- Audit Logging Requirements.
- External Service Configuration.
- Expected Operating Costs.
- Scalability Recommendations.

### 30.3 Roles and Permissions Documentation

Filename:

`FLEET_ROLES_AND_PERMISSIONS.md`

Include:

- Supported Account Types.
- Role Definitions.
- Complete Permission Matrix.
- Allowed Operations for Each Role.
- Vehicle Assignment Rules.
- Fleet Membership Rules.
- Multi-Tenant Data Isolation.
- Permission Inheritance Rules.
- Authorization Enforcement.
- Account Suspension and Revocation.
- Sensitive Data Access Rules.
- Administrative Audit Requirements.

### 30.4 UI Component Registry

Update the existing `UI_COMPONENT_REGISTRY.md` file, if available.

Register all newly implemented screens, cards, buttons, dialogs, panels, and reusable components.

Use their actual technical names and source file paths.

This must allow me to reference a specific component by its technical name when requesting future modifications.

---

## Final Instructions

I require a professional, secure, and scalable authentication and fleet management system that transforms DriveScope into a platform suitable for both individual and commercial automotive management.

Fleet Owners must be able to manage all their vehicles from a centralized account, create independent driver accounts, assign vehicles, manage permissions, and monitor vehicle health, diagnostic faults, maintenance, trips, fuel consumption, and relevant alerts.

Drivers must be able to access their assigned vehicles using their own individual login credentials.

All user accounts, roles, permissions, fleets, and vehicles must be securely isolated and managed.

I do not want isolated systems that duplicate existing application functionality.

I want the existing DriveScope architecture to be extended professionally to support multiple users, multiple vehicles, and multiple fleets.

Start by analyzing the current project, then implement all technically achievable application functionality and prepare the required Backend integration documentation.

Prioritize:

- Security.
- Data Privacy.
- Multi-Tenant Data Isolation.
- Professional UI/UX.
- Clean Software Architecture.
- Performance.
- Scalability.
- Maintainability.
- Reliability.
- Preservation of Existing Functionality.

Do not stop at analysis, planning, or theoretical recommendations.

Implement the required features, perform applicable testing, resolve discovered implementation issues, and complete all required Markdown documentation.

**Start implementation now.**
