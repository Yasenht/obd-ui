# Automatic Vehicle Health Monitoring, Smart Alerts, and Vehicle Image Customization

## 1. Automatic Diagnostic Scanning

Implement or improve an automatic diagnostic monitoring system within the driveScop application.

The application must automatically scan the vehicle for diagnostic trouble codes (DTCs) every 60 seconds while connected to the Freematics ONE+ Model B device and communicating successfully with the vehicle.

### Requirements

- Automatically perform a diagnostic scan every 60 seconds.
- Detect newly occurring faults.
- Detect recurring faults.
- Detect changes in existing fault statuses.
- Monitor confirmed, pending, and permanent DTCs.
- Associate detected faults with the correct vehicle.
- Record the detection date, time, and available odometer reading.
- Save newly detected faults to the vehicle health history through the existing Backend API.
- Avoid creating duplicate diagnostic records for unchanged faults.
- Automatically suspend monitoring when vehicle communication is unavailable.
- Resume monitoring when the connection is restored.
- Prevent overlapping diagnostic scans.
- Prevent interference with Bluetooth communication and live sensor monitoring.

Reuse the existing diagnostic services instead of creating a duplicate diagnostic system.

## 2. Smart Vehicle Alerts and Sound Notifications

Implement an intelligent notification system that continuously monitors available vehicle data and alerts the user when abnormal or potentially dangerous conditions are detected.

### Critical Fault Alerts

When a critical DTC is detected:

- Immediately display a high-priority notification.
- Play a distinctive warning sound, subject to device permissions and notification settings.
- Display the affected vehicle system.
- Display the fault code and severity.
- Provide a clear explanation and recommended action when available.
- Allow the user to open the fault details directly from the notification.
- Save the alert in the vehicle notification history.

Critical local alerts must not be delayed while waiting for Backend or Gemini analysis.

### Engine Temperature Monitoring

Continuously monitor engine coolant temperature using the existing Live Data service.

Notify the user when:

- Engine temperature exceeds the appropriate normal operating range.
- Engine temperature increases abnormally.
- Engine temperature approaches a critical level.
- A significant deviation from the vehicle's established health baseline is detected.

Use vehicle-specific thresholds and manufacturer specifications whenever available.

### Fuel Level Monitoring

Monitor the vehicle's fuel level when the corresponding sensor is supported.

Notify the user when:

- Fuel level becomes low.
- Fuel level reaches a critical level.
- An abnormal fuel level change is detected and confirmed by reliable readings.

Allow users to configure low-fuel notification thresholds.

### Battery Voltage Monitoring

Continuously monitor available battery or control module voltage readings.

Notify the user when:

- Battery voltage becomes abnormally low.
- Charging voltage becomes abnormally high or low.
- Significant voltage fluctuations are detected.
- Potential charging system problems are identified.
- Voltage readings deviate significantly from the vehicle's normal operating behavior.

Consider the engine operating state and distinguish between direct battery voltage and ECU-reported voltage.

Do not diagnose battery failure based solely on a single voltage reading.

### Additional Monitoring

Where supported, also monitor:

- Engine Oil Temperature.
- Engine Oil Pressure.
- Transmission Temperature.
- Tire Pressure.
- Abnormal Engine RPM.
- Fuel Pressure.
- Abnormal Sensor Readings.
- Vehicle Health Baseline Deviations.
- Upcoming and Overdue Maintenance.

Only monitor parameters that are actually supported by the connected vehicle.

## 3. Intelligent Notification Management

Implement a centralized notification management system.

Support the following severity levels:

- Informational.
- Low.
- Medium.
- High.
- Critical.

### Notification Requirements

- In-app notifications.
- Device system notifications.
- Sound alerts.
- Vibration alerts.
- Notification history.
- Read and unread status.
- Vehicle-specific notifications.
- Notification timestamps.
- Direct navigation to the associated fault or sensor.
- Customizable notification preferences.
- Configurable thresholds where appropriate.
- Different sounds for normal warnings and critical alerts.

Prevent unnecessary or repetitive notifications by implementing:

- Duplicate Notification Prevention.
- Notification Cooldown.
- Threshold Hysteresis.
- Abnormal Reading Validation.
- Configurable Alert Escalation.
- Condition Recovery Detection.

For example, if the engine temperature remains elevated, do not send the same notification every few seconds. Notify the user when the condition is first detected, escalates, or returns after recovery.

Critical conditions must remain visible until resolved or appropriately acknowledged.

## 4. Background Vehicle Monitoring

Investigate and implement reliable background monitoring according to the supported mobile operating system capabilities.

Monitoring should continue when technically possible while:

- The application is in the background.
- The phone screen is locked.
- The user is navigating other application screens.

Use the existing Bluetooth connection and monitoring services.

Respect operating system restrictions, notification permissions, background execution policies, and battery optimization requirements.

Do not claim that monitoring is active if the operating system has suspended the application or the vehicle connection has been lost.

Clearly display the current monitoring status:

- Monitoring Active.
- Monitoring Paused.
- Vehicle Disconnected.
- Bluetooth Disconnected.
- Background Monitoring Unavailable.

Sensor monitoring should use an appropriate sampling frequency independent of the 60-second DTC scanning interval.

Safety-critical sensor readings must not wait for the next scheduled diagnostic scan.

## 5. Notification Center UI/UX

Create or improve the existing notification center using a modern and professional design consistent with the driveScop design system.

Display:

- Notification title.
- Notification description.
- Associated vehicle.
- Severity level.
- Detection time.
- Sensor value, when applicable.
- Relevant DTC, when applicable.
- Recommended action.
- Read or unread status.

Support filtering notifications by vehicle, severity, category, and date.

Add subtle interactive animations and clear visual feedback without distracting the driver or negatively affecting application performance.

## 6. Vehicle Image Customization

Currently, vehicle images are retrieved automatically through an external API.

I want users to have the ability to replace the automatically retrieved vehicle image with a custom image.

Add an Edit Vehicle Image option to the existing vehicle card or vehicle settings interface.

### Supported Image Options

- Use the default image retrieved from the API.
- Select an image from the device gallery.
- Capture a new image using the device camera.
- Preview the selected image.
- Crop and adjust the image.
- Replace the current custom image.
- Restore the original API image.

### Image Management Requirements

- Associate each custom image with the correct Vehicle ID.
- Preserve the original API image.
- Give the custom image priority over the automatically retrieved image.
- Do not overwrite the user's custom image when refreshing API data.
- Persist the selected image across application restarts.
- Synchronize custom images through the Backend when supported.
- Implement image caching.
- Optimize image size and quality.
- Validate image formats and file sizes.
- Handle image upload failures.
- Request camera and gallery permissions only when necessary.
- Provide an appropriate fallback image when no image is available.

Maintain the existing vehicle card layout, manufacturer logo, vehicle name, model, manufacturing year, VIN, and odometer information.

## 7. Backend API Requirements

Review the existing Backend integrations and determine whether additional or modified endpoints are required for:

- Automatic Diagnostic Session Submission.
- Newly Detected Fault Recording.
- Vehicle Notification History.
- Notification Preferences.
- Notification Read Status.
- Vehicle-Specific Alert Thresholds.
- Vehicle Image Upload.
- Vehicle Image Update.
- Custom Vehicle Image Retrieval.
- Restoration of the Default API Image.

Reuse existing endpoints whenever possible.

Create a dedicated Markdown file named:

`VEHICLE_MONITORING_BACKEND_REQUIREMENTS.md`

For each required endpoint, document:

- Endpoint URL and HTTP Method.
- Authentication and Authorization Requirements.
- Request and Response Structures.
- Required and Optional Fields.
- Validation Rules.
- Error Responses.
- Request and Response Examples.
- Image Upload Requirements.
- Rate Limiting and Idempotency Requirements.
- Existing or New Endpoint Status.

Do not implement an unrelated Backend or redesign the server-side database.

## 8. Security, Performance, and Code Quality

The following requirements are mandatory:

- Analyze the existing implementation before making modifications.
- Do not delete anything without my prior explicit approval.
- Preserve all existing working functionality.
- Do not duplicate existing services, functions, or components.
- Reuse the existing Bluetooth, OBD, Live Data, Notification, and API services.
- Prevent duplicate background monitoring processes.
- Prevent memory leaks and uncontrolled timers.
- Properly manage asynchronous operations and subscriptions.
- Protect vehicle and user information.
- Validate image uploads and Backend responses.
- Prevent unauthorized access to vehicle images and records.
- Maintain clean, modular, organized, and maintainable code.
- Follow SOLID, DRY, and Separation of Concerns principles.
- Minimize battery consumption and unnecessary network requests.
- Do not modify the firmware unless technically necessary.
- Document all firmware modifications if any are required.

## 9. Testing and Final Deliverables

Test all implemented functionality, including:

- Automatic diagnostic scanning every 60 seconds.
- Critical fault sound notifications.
- High engine temperature alerts.
- Low fuel alerts.
- Abnormal battery voltage alerts.
- Duplicate notification prevention.
- Bluetooth disconnection and reconnection.
- Background monitoring.
- Multiple vehicle data isolation.
- Custom vehicle image selection.
- Camera and gallery integration.
- Image persistence and synchronization.
- Default image restoration.
- Application performance.
- Regression testing of existing functionality.

Create or update the following documentation files:

- `VEHICLE_MONITORING_IMPLEMENTATION.md`
- `VEHICLE_MONITORING_BACKEND_REQUIREMENTS.md`
- `CHANGELOG.md`
- `TEST_REPORT.md`

If firmware modifications are required, update:

`FIRMWARE_MODIFICATIONS.md`

Document all modified files, implemented features, security measures, test results, Backend dependencies, and remaining technical limitations.

Do not claim successful hardware or Backend testing unless it has actually been performed.

## Final Instructions

Begin by analyzing the existing project and identifying reusable functionality.

Proceed with actual implementation rather than stopping at analysis or UI mockups.

Preserve all existing functionality and maintain the application's visual identity, security, stability, and performance.

The final objective is to transform driveScop into a proactive vehicle health monitoring application that automatically detects problems, alerts users to abnormal vehicle conditions, and provides a personalized vehicle management experience.

Start implementation now.
