# Automatic Live Data Collection, Continuous Vehicle Monitoring, and Intelligent Sensor Anomaly Detection

## 1. Objective

Improve the existing Live Data system in the driveScop application so that vehicle sensor data collection starts automatically immediately after a successful connection to the Freematics ONE+ Model B device and successful establishment of vehicle ECU communication.

Currently, I need to manually initiate a scan or open the Live Data screen before sensor data collection begins.

I want this behavior to be completely automatic.

Additionally, the collected sensor readings must be continuously monitored to detect abnormal values, unexpected fluctuations, unstable behavior, and significant deviations from normal operating conditions.

When an abnormal condition is detected, the application must automatically notify the user through the existing notification service.

The objective is to transform the Live Data system from a passive sensor visualization tool into a proactive vehicle health monitoring system.

---

## 2. Automatic Live Data Collection

Implement the following workflow:

1. Establish a Bluetooth connection with the Freematics device.
2. Automatically detect the vehicle communication protocol.
3. Verify successful ECU communication.
4. Automatically discover supported PIDs and sensors.
5. Immediately start collecting available live vehicle data.

7. Continuously evaluate collected sensor readings.
8. Detect abnormal values and unexpected sensor behavior.
9. Trigger appropriate notifications through the existing notification service.

The user must not be required to press a Start Scan or Start Monitoring button.

When the user opens the Live Data screen, previously collected sensor readings and historical chart data should already be available and continue updating in real time.

---

## 3. Centralized Live Data Management

Live data collection must not depend on the lifecycle of the Live Data screen.

Implement or improve a centralized monitoring service responsible for:

- Continuous sensor data collection.
- Maintaining the latest sensor readings.
- Maintaining recent historical readings for charts.
- Recording sensor timestamps.
- Managing supported PIDs.
- Managing sensor polling intervals.
- Sharing live data across application screens.
- Monitoring abnormal sensor readings.
- Detecting abnormal sensor fluctuations.
- Evaluating sensor operating conditions.
- Comparing current and historical readings.
- Triggering smart vehicle notifications.
- Providing sensor data to the existing Vehicle Health Baseline system.

Reuse the existing Live Data service and state management architecture.

Do not create a duplicate sensor collection service.

Opening or closing the Live Data screen must not start or stop the monitoring process.

---

## 4. Continuous Sensor Monitoring

Automatically collect all supported and accessible vehicle parameters, including:

- Vehicle Speed.
- Engine RPM.
- Engine Coolant Temperature.
- Battery Voltage.
- Control Module Voltage.
- Fuel Level.
- Engine Load.
- Engine Oil Temperature.
- Engine Oil Pressure, when supported.
- Intake Air Temperature.
- Transmission Temperature.
- Fuel Pressure.
- Short-Term Fuel Trim.
- Long-Term Fuel Trim.
- Mass Air Flow — MAF.
- Manifold Absolute Pressure — MAP.
- Throttle Position.
- Oxygen Sensor Readings.
- Fuel Consumption.
- Turbo Boost Pressure, when supported.
- Tire Pressure, when supported.
- Other supported vehicle sensors.

Use adaptive polling intervals based on sensor importance, vehicle protocol, and device capabilities.

Prioritize safety-critical parameters.

Do not continuously request unsupported PIDs.

Clearly distinguish between measured values, calculated values, estimated values, and unavailable data.

---

## 5. Intelligent Sensor Anomaly Detection

Implement or improve an intelligent anomaly detection mechanism that continuously evaluates collected sensor readings.

The system must not simply display sensor values. It must monitor their behavior and detect potentially abnormal operating conditions.

### 5.1. Supported Anomaly Types

Detect the following conditions wherever technically applicable:

- Values exceeding normal operating limits.
- Values falling below normal operating limits.
- Abnormal fluctuations.
- Sudden unexpected increases.
- Sudden unexpected decreases.
- Persistent abnormal readings.
- Unstable sensor behavior.
- Gradual performance degradation.
- Significant deviations from historical readings.
- Significant deviations from the Vehicle Health Baseline.
- Unexpected relationships between related sensor readings.
- Abnormal rates of change.
- Sensors reporting potentially invalid or frozen values.

An abnormal sensor reading must not automatically be interpreted as a defective sensor.

The underlying cause may be related to another vehicle system, operating conditions, communication errors, or measurement limitations.

### 5.2. Sensor Monitoring Examples

**Engine Coolant Temperature**

Detect:

- Abnormally high coolant temperature.
- Rapid and unexpected temperature increases.
- Persistent overheating conditions.
- Abnormal temperature fluctuations.
- Significant deviations from the vehicle's normal temperature behavior.

**Battery and Charging System Voltage**

Detect:

- Abnormally low voltage.
- Abnormally high voltage.
- Significant voltage fluctuations.
- Persistent voltage instability.
- Potential charging system abnormalities.

Consider whether the engine is running, starting, or stopped before evaluating voltage readings.

**Engine RPM**

Detect:

- Abnormal RPM fluctuations during stable idle conditions.
- Unstable engine idle.
- Unexpected RPM changes under comparable operating conditions.
- Persistent deviations from normal idle behavior.

Do not classify normal acceleration or gear changes as abnormal behavior.

**Fuel Level**

Detect:

- Low fuel level.
- Critically low fuel level.
- Unusual fuel level changes after accounting for normal consumption, vehicle movement, and refueling.

**Fuel Pressure**

Detect:

- Abnormally low fuel pressure.
- Abnormally high fuel pressure.
- Unexpected pressure fluctuations.
- Differences between requested and actual pressure when both parameters are available.

**Fuel Trim Values**

Detect:

- Persistent abnormal Short-Term Fuel Trim readings.
- Persistent abnormal Long-Term Fuel Trim readings.
- Significant changes compared with historical readings.
- Potential air-fuel mixture abnormalities.

**Engine Oil Pressure**

When supported, detect:

- Critically low oil pressure.
- Abnormal pressure fluctuations.
- Pressure readings inconsistent with engine operating conditions.

**Other Supported Sensors**

Apply appropriate monitoring rules to all other technically accessible vehicle sensors.

Do not limit anomaly detection exclusively to the sensors listed above.

---

## 6. Vehicle-Specific Normal Operating Conditions

Do not use a single universal set of normal sensor values for all vehicles.

Evaluate sensor readings using the most reliable available information, including:

- Vehicle manufacturer specifications.
- Vehicle model.
- Manufacturing year.
- Engine type.
- Fuel type.
- Current engine operating conditions.
- Ambient temperature.
- Engine operating temperature.
- Engine RPM.
- Engine load.
- Historical sensor readings.
- Vehicle Health Baseline.
- Existing diagnostic trouble codes.
- Previously detected abnormalities.

Distinguish between operating conditions such as:

- Ignition On — Engine Off.
- Engine Starting.
- Cold Start.
- Engine Warm-Up.
- Normal Operating Temperature.
- Idle.
- Acceleration.
- Constant-Speed Driving.
- High Engine Load.
- Deceleration.
- Engine Shutdown.

Normal sensor changes caused by acceleration, braking, engine warm-up, electrical loads, or gear changes must not automatically trigger abnormal behavior notifications.

If reliable vehicle-specific thresholds are unavailable, use carefully validated fallback rules where appropriate and clearly communicate their limitations.

Do not invent manufacturer specifications or unsupported normal operating ranges.

---

## 7. Integration with Vehicle Health Baseline

Integrate anomaly detection with the existing Vehicle Health Baseline functionality.

Reuse the existing baseline service and available Backend integration.

Compare current sensor readings against:

- Vehicle-specific reference values.
- Previous sensor readings.
- Historical operating ranges.
- Historical sensor behavior.
- Previously recorded fluctuations.
- Comparable operating conditions.

The system should detect:

- Significant baseline deviations.
- Gradual changes in sensor behavior.
- Potential performance degradation.
- Repeated abnormal operating conditions.
- Potential early indicators of vehicle problems before a DTC appears.

Do not establish a reliable baseline using insufficient or invalid data.

Do not automatically normalize gradual vehicle degradation by continuously updating the baseline.

If advanced baseline analysis is handled by the Backend, preserve the existing architecture.

Critical local alerts must not depend exclusively on Backend availability or Gemini analysis.

---

## 8. Mandatory Integration with the Existing Notification Service

This is a critical requirement.

The application already contains a notification service.

You must thoroughly analyze the existing notification architecture before implementing sensor anomaly alerts.

Do not create a new or separate notification service.

Instead:

- Reuse the existing notification service.
- Extend its functionality where necessary.
- Reuse existing notification models.
- Reuse existing notification categories.
- Reuse existing sound notification mechanisms.
- Reuse existing notification preferences.
- Reuse existing notification history.
- Reuse existing notification UI components.
- Reuse existing Backend notification integrations.
- Preserve all previously implemented notification functionality.

All newly detected sensor abnormalities must be processed through the existing centralized notification system.

There must be a single source of truth for vehicle notifications.

Do not create separate notification systems for DTCs, sensor abnormalities, maintenance reminders, and Vehicle Health Baseline deviations.

### 8.1. Notification Information

Each sensor anomaly notification should include, where applicable:

- Notification ID.
- Vehicle ID.
- Vehicle Name.
- Notification Category.
- Sensor Name.
- PID or Sensor Identifier.
- Current Sensor Value.
- Measurement Unit.
- Expected Operating Range, when available.
- Previous Sensor Value.
- Baseline Reference Value.
- Detected Deviation.
- Anomaly Type.
- Severity Level.
- Detection Timestamp.
- Operating Conditions.
- Abnormal Condition Duration.
- User-Friendly Explanation.
- Recommended Action.
- Related Diagnostic Trouble Codes, when available.
- Anomaly Status.

The notification should allow the user to navigate directly to the relevant sensor details, historical chart, diagnostic record, or vehicle system.

### 8.2. Notification Severity Levels

Reuse the existing severity classification system.

Support appropriate behavior for:

- Informational.
- Low.
- Medium.
- High.
- Critical.

Severity must be determined by the type of abnormal condition, persistence, operating context, available evidence, and potential consequences.

Do not classify every minor fluctuation as a critical fault.

### 8.3. Audible Notifications

When a critical vehicle condition is detected:

- Immediately trigger a high-priority notification.
- Play the existing critical warning sound, subject to device permissions and operating system restrictions.
- Display a clear warning message.
- Provide an appropriate safety recommendation.
- Record the event in the existing notification history.

Critical alerts should be generated locally whenever reliable local detection rules are available.

Do not delay critical notifications while waiting for Backend or Gemini analysis.

---

## 9. False Alert Prevention and Notification Optimization

The system must intelligently distinguish genuine abnormal conditions from normal sensor fluctuations, temporary noise, and invalid readings.

Implement or improve:

- Threshold Hysteresis.
- Debouncing.
- Moving Average Analysis.
- Rolling Window Analysis.
- Persistence Checks.
- Sensor Reading Validation.
- Rate-of-Change Detection.
- Duplicate Notification Prevention.
- Notification Cooldown.
- Alert Escalation.
- Condition Recovery Detection.
- Operating Condition Awareness.
- Minimum Data Requirements.

Use these mechanisms where appropriate rather than applying every technique indiscriminately to every sensor.

### Alert Lifecycle

Support the following anomaly states:

1. Normal.
2. Potential Anomaly.
3. Confirmed Anomaly.
4. Persistent Anomaly.
5. Escalated Anomaly.
6. Recovered.

For example, if the engine temperature remains abnormally high for several minutes, the application must not generate a new identical notification every time the sensor is updated.

Notify the user when:

- An abnormal condition is first confirmed.
- The severity increases.
- The condition persists beyond an appropriate reminder interval.
- The condition returns after recovery.
- The condition returns to normal, when recovery notifications are appropriate.

For genuinely critical conditions, do not introduce unnecessary confirmation delays that could compromise safety.

Preserve raw sensor readings and do not allow filtering or smoothing to hide critical values.

---

## 10. Sensor Anomaly History

Detected abnormalities should be associated with the correct vehicle and integrated with existing vehicle health history and notification records.

Record available information such as:

- Sensor Identifier.
- Anomaly Type.
- First Detection Time.
- Last Detection Time.
- Maximum Observed Deviation.
- Minimum Recorded Value.
- Maximum Recorded Value.
- Average Recorded Value.
- Anomaly Duration.
- Number of Occurrences.
- Operating Conditions.
- Related DTCs.
- Related Diagnostic Sessions.
- Severity Level.
- Recovery Time.
- Current Anomaly Status.

Reuse existing storage and Backend synchronization mechanisms.

Do not create duplicate records for every individual reading belonging to the same ongoing abnormal condition.

Make historical anomaly information available to the existing AI Vehicle Assistant and historical diagnostic analysis features through the appropriate Backend integrations.

This will allow the AI system to analyze relationships between sensor abnormalities, historical faults, and maintenance records.

---

## 11. Integration with Automatic Diagnostics and Smart Alerts

Ensure that automatic live data collection works correctly alongside the existing automatic DTC scanning system, which runs every 60 seconds.

- Prevent conflicts between diagnostic requests and sensor polling.
- Reuse the existing centralized OBD command queue.
- Prevent overlapping or conflicting requests.
- Prioritize critical sensor readings.
- Automatically detect abnormal vehicle conditions.
- Trigger temperature, fuel level, battery voltage, and other supported sensor alerts.
- Trigger audible warnings for critical conditions.
- Do not require the Live Data screen to be open for notifications to work.
- Correlate sensor abnormalities with existing DTCs whenever possible.
- Preserve the existing automatic diagnostic scanning schedule.
- Prevent duplicate alerts when a DTC and sensor abnormality represent the same detected condition.

Live sensor monitoring must operate independently of the periodic DTC scanning interval.

Do not wait for the next 60-second DTC scan before evaluating critical sensor readings.

---

## 12. Connection Lifecycle Management

The monitoring system must:

- Start automatically after successful vehicle ECU communication.
- Continue running while the user navigates between application screens.
- Support background monitoring whenever permitted by the operating system.
- Suspend polling when vehicle communication is lost.
- Automatically resume monitoring after reconnection.
- Prevent multiple monitoring instances from running simultaneously.
- Properly manage timers, subscriptions, and asynchronous operations.
- Prevent memory leaks and unnecessary battery consumption.
- Clear or isolate previous sensor data when switching vehicles.
- Clearly distinguish current, historical, stale, and unavailable readings.
- Prevent notifications based on invalid or outdated sensor readings.
- Reset or revalidate anomaly detection state when reconnecting.
- Preserve appropriate historical information without treating it as live data.

Do not display Bluetooth connectivity alone as successful vehicle communication.

Clearly inform the user when continuous monitoring is unavailable due to connection loss, operating system restrictions, or unsupported vehicle capabilities.

---

## 13. Live Data Screen UI/UX

Improve the existing Live Data screen so that:

- Previously collected sensor readings appear immediately when the screen opens.
- Charts display data collected before the screen was opened.
- Digital gauges update smoothly in real time.
- Sensor values continue updating automatically.
- Minimum, maximum, and average readings are available where appropriate.
- The last update time is displayed.
- Monitoring status is clearly visible.
- Unavailable and outdated readings are clearly identified.
- No unnecessary loading or manual initialization is required.

### Sensor Status Indicators

Each supported sensor should display an appropriate status, such as:

- Normal.
- Monitoring.
- Abnormal Fluctuation.
- Below Expected Range.
- Above Expected Range.
- Warning.
- Critical.
- Insufficient Data.
- Unavailable.
- Stale Data.

Use clear visual indicators, appropriate semantic colors, icons, and subtle animations.

Do not rely exclusively on colors to communicate sensor severity.

When an abnormal sensor condition is detected, allow the user to view:

- Current Reading.
- Historical Chart.
- Reference Range, when available.
- Detected Deviation.
- Related Notification.
- Anomaly Explanation.
- Related DTCs.
- Recommended Diagnostic Actions.

Reuse existing UI components and preserve the application's design system.

Use a bounded historical data buffer to prevent uncontrolled memory consumption.

Preserve interactive animations, Arabic RTL support, and Light/Dark Mode compatibility.

---

## 14. Backend Integration Requirements

Review the existing Backend API integrations.

Determine whether the existing endpoints can support:

- Sensor Anomaly Recording.
- Historical Anomaly Retrieval.
- Vehicle-Specific Sensor Thresholds.
- Sensor Monitoring Preferences.
- Anomaly Notification Synchronization.
- Vehicle Health Baseline Comparisons.
- Historical Sensor Behavior Analysis.
- AI Vehicle Assistant Integration.
- Sensor Anomaly and DTC Correlation.

Reuse existing endpoints whenever possible.

Do not send every individual live sensor reading to the Backend unnecessarily.

Use appropriate batching, summaries, and event-based synchronization.

If new or modified endpoints are required, create a dedicated Markdown file named:

`LIVE_DATA_MONITORING_BACKEND_REQUIREMENTS.md`

Document:

- Existing Endpoint Reuse.
- Required Endpoint Modifications.
- New Required Endpoints.
- Request and Response Structures.
- Authentication and Authorization Requirements.
- Validation Rules.
- Sensor Anomaly Data Models.
- Notification Integration Requirements.
- Vehicle Health Baseline Integration Requirements.
- Historical Data Access Requirements.
- Error Handling.
- Rate Limiting.
- Idempotency Requirements.
- Request and Response Examples.

Do not build a new Backend or redesign the server-side database.

Do not integrate Gemini directly into the application.

---

## 15. Mandatory Development Rules

- Analyze the existing implementation before making any modifications.
- Identify why live data collection currently depends on manual scanning or screen initialization.
- Fix the underlying architectural issue.
- Do not delete any existing functionality without my prior explicit approval.
- Do not duplicate existing services, functions, or components.
- Reuse and improve the existing Bluetooth, OBD, Live Data, and notification services.
- Do not create a separate notification system.
- Preserve all existing diagnostic functionality.
- Preserve existing notification functionality.
- Preserve existing Backend API integrations.
- Maintain clean, modular, secure, and organized code.
- Follow SOLID, DRY, and Separation of Concerns principles.
- Avoid unnecessary Backend API requests.
- Avoid uncontrolled background processes.
- Do not use fabricated sensor readings.
- Do not modify firmware_v5 unless technically necessary.
- Document any firmware modifications if required.

---

## 16. Testing and Acceptance Criteria

Verify the following scenarios:

### Automatic Live Data Collection

- Live data collection starts automatically after vehicle connection.
- Sensor data is collected without opening the Live Data screen.
- Previously collected data appears immediately when opening the screen.
- Historical charts contain readings collected before opening the screen.
- Monitoring continues when navigating to other screens.
- Automatic DTC scanning and live data monitoring operate without conflicts.

### Sensor Anomaly Detection

- Abnormal high sensor readings are detected.
- Abnormal low sensor readings are detected.
- Persistent abnormal fluctuations are detected.
- Significant baseline deviations are detected.
- Normal operating fluctuations do not generate unnecessary alerts.
- Invalid sensor readings do not generate misleading alerts.
- Unsupported sensors are handled correctly.
- Critical conditions are detected without unnecessary delays.
- Gradual sensor behavior changes are detected when sufficient historical data is available.

### Notification Integration

- Sensor anomaly alerts use the existing notification service.
- Smart alerts work without opening the Live Data screen.
- Critical conditions trigger audible notifications.
- Duplicate notifications are prevented.
- Alert escalation works correctly.
- Condition recovery is handled correctly.
- Notifications reference the correct vehicle and sensor.
- Existing DTC and maintenance notifications remain operational.
- No duplicate notification services are created.

### Stability and Performance

- Monitoring resumes automatically after reconnection.
- Switching vehicles does not mix sensor readings or notifications.
- No duplicate timers or monitoring processes are created.
- Stale readings do not trigger new abnormal condition alerts.
- Memory consumption remains controlled.
- Bluetooth communication remains stable.
- Existing functionality remains operational.

Clearly document any operating system limitations affecting background monitoring.

Do not claim successful physical vehicle or hardware testing unless it has actually been performed.

---

## 17. Required Documentation

After implementation, create or update:

- `AUTOMATIC_LIVE_DATA_COLLECTION_IMPLEMENTATION.md`
- `SENSOR_ANOMALY_DETECTION.md`
- `LIVE_DATA_MONITORING_BACKEND_REQUIREMENTS.md`, if Backend changes are required.
- `CHANGELOG.md`
- `TEST_REPORT.md`

If firmware modifications are necessary, update:

- `FIRMWARE_MODIFICATIONS.md`

Document:

- All modified files.
- Newly created files.
- Reused existing services.
- Live data architecture.
- Sensor monitoring rules.
- Anomaly detection mechanisms.
- Threshold sources.
- Notification integration.
- Alert severity classification.
- False alert prevention mechanisms.
- Performance improvements.
- Security considerations.
- Backend dependencies.
- Test results.
- Remaining limitations.

Do not create duplicate documentation if equivalent files already exist.

---

## Final Instructions

Do not stop at analysis or theoretical recommendations.

Implement the required changes, perform applicable tests, and provide a summary of all modified files, architectural improvements, test results, and remaining limitations.

The final objective is to make live vehicle monitoring an automatic, continuous, centralized, and intelligent application service.

The system must continuously collect vehicle sensor readings, detect abnormal values and unexpected fluctuations, compare readings with appropriate normal operating conditions, and notify the user through the existing notification service.

The monitoring and notification mechanisms must operate independently of the currently displayed application screen.

Reuse and extend existing services instead of creating duplicate implementations.

Preserve all existing functionality, maintain application performance, and prioritize vehicle safety.
You can use Gemini to determine the correct numerical values ​​for any vehicle—for instance, identifying what constitutes a normal, abnormal, or critical reading.
Simply ask for these values, and you can then save and compare them. Feel free to do so if needed.

Start implementation now.
