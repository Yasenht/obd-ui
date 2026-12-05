# Professional Intelligent Vehicle Diagnostics & Vehicle Health Management System

## 1. Project Overview

I have an existing vehicle diagnostics and health management application that I want to improve, extend, and transform into a professional, comprehensive, and production-ready system for vehicle diagnostics, fault analysis, health monitoring, preventive maintenance, and AI-powered diagnostic analysis.

### Current Technical Information

- **Hardware:** Freematics ONE+ Model B.
- **Communication Method:** Bluetooth.
- **Current Firmware:** firmware_v5.
- **Firmware Source Directory:** Freematics-master.
- **DTC Analysis:** Existing Backend API.
- **AI Provider:** Gemini, integrated through the Backend.

All implementations must consider the actual capabilities of the hardware, firmware, vehicle, and supported communication protocols.

The scope of this task is to develop and improve the existing application, modify the firmware when necessary, and prepare the required Backend API integrations.

Backend development and server-side database architecture are explicitly outside the scope of this task.

I will prepare a separate specification for Backend development and database architecture based on the API requirements you document.

---

## 2. Mandatory Development Rules and Initial Project Analysis

Act as a senior software engineer and automotive diagnostics specialist with expertise in:

- Software Architecture.
- Automotive Diagnostics.
- OBD-II Protocols.
- CAN Bus Communication.
- ECU Communication.
- Bluetooth Communication.
- Embedded Systems.
- Firmware Development.
- API Integration.
- UI/UX Design.
- AI-Powered Vehicle Diagnostics.
- Application Performance and Security.

### 2.1. Analyze the Existing Project Before Implementation

Before making any modifications, you must:

- Analyze the entire existing project.
- Understand the current software architecture and technology stack.
- Review all existing files, functions, services, models, and components.
- Review the existing Bluetooth communication implementation.
- Review communication between the application and the Freematics firmware.
- Review the existing OBD-II implementation.
- Review the existing Backend API integration.
- Review existing local storage and data management mechanisms.
- Review all existing user interfaces and application screens.
- Identify technical, logical, architectural, and functional issues.
- Identify completed, incomplete, broken, and missing features.
- Identify potential performance and stability issues.
- Understand dependencies between existing features before modifying them.

### 2.2. Preserve All Existing Functionality

The following rules are mandatory throughout the entire development process:

- Do not remove any existing working functionality.
- Do not delete any file, feature, service, or component without informing me and obtaining my explicit approval.
- Do not break existing functionality while implementing new features.
- Do not introduce unnecessary architectural changes.
- Maintain compatibility with existing application functionality and data.
- Fix and improve existing implementations instead of removing them.
- Preserve the existing visual identity and design language unless changes are necessary.
- Do not use fabricated or simulated data as genuine vehicle data.
- Do not replace functional implementations with placeholders.
- Do not implement UI-only features without connecting them to their actual functionality.

### 2.3. Strict No-Duplication Policy

This is a critical requirement.

Before creating any new function, service, component, class, model, utility, or screen, search the existing project thoroughly to determine whether an equivalent implementation already exists.

If the required functionality already exists:

- Do not create a duplicate implementation.
- Review the existing implementation.
- Fix any existing issues.
- Improve its performance and reliability.
- Extend it with the missing functionality.
- Reuse existing services and components.
- Maintain compatibility with other parts of the project.

Apply this rule to:

- Functions.
- Classes.
- Services.
- Controllers.
- Models.
- API Clients.
- Bluetooth Services.
- OBD Services.
- Diagnostic Services.
- State Management.
- UI Components.
- Screens.
- Utilities.
- Firmware Commands.
- Data Parsers.
- Event Handlers.
- Background Processes.
- Data Collection Mechanisms.

Follow established software engineering principles, including:

- DRY — Don't Repeat Yourself.
- Single Source of Truth.
- Separation of Concerns.
- Modular Architecture.
- Maintainability.
- Reusability.

If duplicate implementations already exist in the project, document them and propose a consolidation strategy.

Do not delete any existing implementation without my explicit approval.

I do not want the project to end up with separate legacy and new systems performing the same functionality.

### 2.4. Initial Project Analysis Report

Before implementation, provide a comprehensive report covering:

1. Existing project architecture.
2. Existing technologies and dependencies.
3. Existing functionality.
4. Working features.
5. Features requiring improvement.
6. Missing features.
7. Duplicate implementations.
8. Identified technical issues.
9. Bluetooth communication status.
10. Current firmware architecture and capabilities.
11. Hardware limitations.
12. Proposed implementation plan.
13. Potential risks.
14. Recommended additional features.

---

## 3. Bluetooth Communication with Freematics

The application communicates with the Freematics ONE+ Model B device through Bluetooth.

Review and improve the existing Bluetooth communication system rather than creating a separate or duplicate communication system.

Determine whether the current implementation uses Bluetooth Low Energy (BLE) or Bluetooth Classic by analyzing the application and firmware source code.

### 3.1. Connection Management

Support and improve:

- Discovery of available Freematics devices.
- Device connection.
- Device identification.
- Device association with the appropriate vehicle.
- Automatic reconnection.
- Connection state management.
- Bluetooth permission management.
- Handling disabled Bluetooth.
- Handling out-of-range devices.
- Handling vehicle ignition shutdown.
- Handling device restarts.
- Firmware version detection.
- Device capability discovery.
- Vehicle connection status.
- ECU communication status.
- Clear distinction between Bluetooth device connectivity and actual vehicle communication.

### 3.2. Command and Data Management

Review and improve the communication protocol between the application and firmware.

Support:

- Command Queue.
- Request/Response Matching.
- Timeout Management.
- Error Handling.
- Automatic Reconnection.
- Retry Mechanism.
- Connection State Management.
- Data Parsing.
- Message Framing.
- Fragmented Message Handling.
- Incomplete Response Handling.
- Concurrent Request Management.
- Prevention of command conflicts.
- Prevention of excessive request accumulation.
- Adaptive data transmission rates.
- Prevention of interference between diagnostic scans and live data collection.

Ensure that diagnostic operations and live sensor readings do not cause application freezing, connection instability, or data loss.

---

## 4. Comprehensive Vehicle Diagnostics System

Develop or improve a comprehensive diagnostic system capable of detecting all vehicle faults that can actually be accessed using the device, firmware, and supported vehicle protocols.

The diagnostic system must not be limited to Check Engine faults.

Support the following systems whenever technically available:

- Engine Control Module — ECM.
- Powertrain Control Module — PCM.
- Transmission Control Module — TCM.
- Anti-lock Braking System — ABS.
- Airbag / Supplemental Restraint System — SRS.
- Electronic Stability Program — ESP.
- Electronic Stability Control — ESC.
- Traction Control System — TCS.
- Electric Power Steering — EPS.
- Tire Pressure Monitoring System — TPMS.
- Fuel System.
- Ignition System.
- Emissions Control System.
- Cooling System.
- Electrical System.
- Battery and Charging System.
- Body Control Module — BCM.
- Other accessible Electronic Control Units — ECUs.

### 4.1. ECU Discovery and Enhanced Diagnostics

Implement or improve the ability to discover accessible vehicle control modules and display their actual diagnostic status.

Support DTC classifications:

- P Codes — Powertrain.
- B Codes — Body.
- C Codes — Chassis.
- U Codes — Network Communication.

Investigate and implement support where technically possible for:

- Standard OBD-II Diagnostics.
- Enhanced Diagnostics.
- Manufacturer-Specific Diagnostics.
- CAN Bus Diagnostics.
- ISO-TP.
- UDS Diagnostics.
- Additional protocols supported by the hardware.

Dynamically determine which systems are supported by each vehicle.

Do not assume that every vehicle supports the same diagnostic features.

Do not assume that CAN Bus support automatically provides access to every ECU.

If a system cannot be accessed through the current hardware or firmware, investigate possible firmware improvements and document the technical limitations.

Never display unsupported, inaccessible, or untested systems as healthy or fault-free.

---

## 5. OBD-II Diagnostic Modes

Support all applicable OBD-II diagnostic modes according to vehicle, protocol, and device capabilities.

| Mode | Functionality |
|---|---|
| Mode 01 | Current live data and system status |
| Mode 02 | Freeze Frame diagnostic data |
| Mode 03 | Stored and confirmed diagnostic trouble codes |
| Mode 04 | Clearing DTCs and associated diagnostic information |
| Mode 05 | Oxygen sensor test results where applicable |
| Mode 06 | On-board monitoring test results |
| Mode 07 | Pending diagnostic trouble codes |
| Mode 08 | Supported control and component tests |
| Mode 09 | Vehicle identification and information |
| Mode 0A | Permanent diagnostic trouble codes |

### 5.1. Fault Classification

Classify faults according to their actual reported status:

- Active Faults.
- Confirmed Faults.
- Stored Faults.
- Pending Faults.
- Permanent Faults.
- Historical Faults.
- Intermittent Faults, when supported by sufficient evidence.

Important requirements:

- Mode 02 must be used for Freeze Frame data, not as a stored DTC list.
- Associate Freeze Frame records with the correct DTC and ECU whenever supported.
- Do not classify all stored faults as currently active.
- Use manufacturer-specific fault status information when available.
- Clearly distinguish ECU-reported historical faults from faults tracked through the application's diagnostic history.

Any operation that clears faults or executes control commands must require explicit user confirmation.

Diagnostic operations must be read-only by default.

Do not perform active component tests or operations affecting safety-critical systems while the vehicle is moving.

---

## 6. DTC Analysis System

I already have an existing Backend API for DTC analysis.

Review and improve the current integration instead of creating duplicate API services.

The application's responsibility is to collect diagnostic information, normalize it, organize it, send it to the Backend, and display the returned analysis.

### 6.1. Fault Analysis Information

Each fault analysis should include the following information when provided by the Backend:

- DTC Code.
- Fault Name.
- Clear Fault Description.
- Affected Vehicle System.
- Reporting ECU.
- Fault Status.
- Possible Causes.
- Most Likely Cause, when supported by sufficient evidence.
- Expected Symptoms.
- Severity Level.
- Driving Safety Recommendations.
- Potential Consequences of Ignoring the Fault.
- Recommended Diagnostic Tests.
- Recommended Troubleshooting Steps.
- Recommended Repair Actions.
- Related Components and Sensors.
- Potentially Related DTCs.
- Associated Freeze Frame Data.
- Relevant Live Sensor Data.
- Analysis Confidence Level.
- Supporting Evidence.

### 6.2. Severity Classification

Support the following severity levels:

- Critical.
- High.
- Medium.
- Low.
- Informational.

Clearly distinguish confirmed causes from possible causes.

A DTC must not automatically be treated as proof that a specific component is defective.

Do not guarantee vehicle safety based solely on an AI-generated analysis.

---

## 7. Vehicle Health History

Develop or improve a comprehensive health history system for each vehicle.

Every vehicle must have an independent health profile and historical record.

The application is responsible for collecting data, sending it to the Backend, retrieving historical records, and displaying them.

Permanent server-side storage and database architecture are Backend responsibilities.

Reuse existing local storage mechanisms where necessary.

### 7.1. Vehicle Information

Support the following information:

- Vehicle ID.
- VIN.
- Manufacturer.
- Model.
- Manufacturing Year.
- Engine Type.
- Fuel Type.
- Engine Displacement.
- Transmission Type.
- Odometer Reading.
- Odometer Data Source.
- Vehicle Registration Date within the Application.
- Last Connection Date.
- Last Diagnostic Scan Date.
- Supported Protocols.
- Supported Vehicle Systems.
- Detected Vehicle Capabilities.

### 7.2. Diagnostic Sessions

Create or improve the concept of an independent Diagnostic Session for every vehicle scan.

Each session should include:

- Session ID.
- Vehicle ID.
- Scan Date and Time.
- Odometer Reading at the Time of the Scan.
- All Detected DTCs.
- Confirmed DTCs.
- Pending DTCs.
- Permanent DTCs.
- Reporting ECU for Each DTC.
- Freeze Frame Records.
- Relevant Sensor Readings.
- Vehicle System Status.
- Readiness Monitor Results.
- Raw Diagnostic Data when Necessary.
- DTC Analysis Results.
- Possible Causes.
- Maintenance Recommendations.
- Repair Recommendations.
- Fault Severity.
- User Notes.
- Device Connection Status.
- Scan Completion Status.
- Successfully Scanned Systems.
- Inaccessible Systems.
- Unsupported Systems.
- Firmware Version Used During the Scan.

### 7.3. Fault Lifecycle Tracking

Support tracking faults across multiple diagnostic sessions.

The tracked information should include:

- First Detection Date and Time.
- Last Detection Date and Time.
- Number of Occurrences.
- Odometer Reading at First Detection.
- Odometer Reading at Last Detection.
- Whether the Fault Is New.
- Whether the Fault Is Recurring.
- Whether the Fault Disappeared in Later Scans.
- Whether the Fault Was Manually Cleared.
- Whether the Fault Returned After Clearing.
- Whether the Fault Returned After Repair.
- Recorded Repair Date.
- Potentially Related Faults.

Do not confuse the time the application first detected a fault with the actual time the fault occurred unless the ECU provides that information.

Preserve historical diagnostic records even after DTCs are cleared from the vehicle.

Do not treat fault disappearance or manual clearing as proof that a repair was successful.

---

## 8. Multi-Session AI-Powered Diagnostic Analysis

Implement an advanced feature allowing users to select multiple historical diagnostic sessions and submit them for combined analysis.

For example, the user selects the first, second, and third diagnostic sessions.

The application must aggregate the selected records, organize them chronologically, and send them to the Backend API.

### 8.1. Analysis Objectives

The combined analysis should help users:

- Compare previous and current diagnostic sessions.
- Identify recurring faults.
- Identify potential relationships between DTCs.
- Analyze the chronological progression of vehicle problems.
- Identify potential root causes.
- Determine whether a current fault may be related to a previous fault.
- Identify sensor performance degradation.
- Detect faults that returned after repairs.
- Prioritize necessary repairs.
- Recommend appropriate diagnostic tests.
- Identify potential future problems when sufficient evidence exists.
- Generate a comprehensive vehicle health analysis.

### 8.2. Expected Analysis Example

"A previous diagnostic session detected a fault related to the air-fuel mixture. The current session detected an engine misfire. Available data suggests a potential relationship between these faults. Inspecting intake air leaks and fuel pressure is recommended before replacing components."

The analysis must be based on available evidence and clearly communicate uncertainty.

Potential relationships must not be presented as confirmed causal relationships without sufficient supporting evidence.

### 8.3. Mandatory AI Integration Architecture

Do not integrate Gemini API directly into the application.

The required architecture is:

Application → Backend API → Gemini → Backend API → Application

### Application Responsibilities

1. Read diagnostic data through Bluetooth.
2. Normalize and organize diagnostic data.
3. Submit diagnostic sessions to the Backend.
4. Retrieve historical diagnostic sessions.
5. Allow users to select multiple sessions.
6. Aggregate selected diagnostic records.
7. Organize the records chronologically.
8. Send the aggregated data to the Backend.
9. Receive structured analysis results.
10. Display the analysis through professional user interfaces.
11. Submit or associate the analysis results with the appropriate vehicle history.

### Backend Responsibilities

- Gemini integration.
- AI prompt generation.
- AI processing.
- DTC analysis.
- Historical diagnostic analysis.
- Fault correlation analysis.
- Root cause analysis.
- Permanent data storage.
- Returning structured JSON responses.

Do not implement Backend AI processing logic inside the application.

Do not expose or store Gemini API keys inside the application.

Support:

- Network failure handling.
- API timeout handling.
- Retry mechanisms.
- Duplicate request prevention.
- Analysis request status.
- Invalid response handling.
- Partial response handling.
- Appropriate loading and error states.

---

## 9. Real-Time Vehicle Data and Sensor Monitoring

Develop or improve a professional Real-Time Live Data Dashboard.

Display all sensors and vehicle parameters that can actually be accessed through the device and supported vehicle protocols.

### 9.1. Driving Information

- Vehicle Speed.
- Engine RPM.
- Accelerator Pedal Position.
- Throttle Position.
- Engine Load.
- Engine Torque, when available.
- Transmission Gear, when available.

### 9.2. Temperature Information

- Engine Coolant Temperature.
- Engine Oil Temperature.
- Intake Air Temperature.
- Ambient Air Temperature.
- Transmission Fluid Temperature.
- Catalytic Converter Temperature.

### 9.3. Electrical System Information

- Battery Voltage.
- Control Module Voltage.
- Charging System Voltage.
- Battery Condition Indicators, when sufficient data is available.
- Alternator Information, when supported.
- Low Voltage Monitoring.
- High Voltage Monitoring.

Clearly identify the source of each voltage measurement.

Do not assume that ECU voltage and direct battery voltage measurements are identical.

### 9.4. Engine and Fuel Information

- Fuel Level.
- Instantaneous Fuel Consumption.
- Average Fuel Consumption.
- Fuel Pressure.
- Fuel Rail Pressure.
- Short-Term Fuel Trim — STFT.
- Long-Term Fuel Trim — LTFT.
- Ignition Timing.
- Mass Air Flow — MAF.
- Manifold Absolute Pressure — MAP.
- Air-Fuel Ratio.
- Oxygen Sensor Readings.
- Turbo Boost Pressure, when available.
- Engine Run Time.
- Barometric Pressure.
- Fuel System Status.
- Other supported engine parameters.

### 9.5. Emissions and Additional Vehicle Systems

- EGR Status.
- EVAP Status.
- DPF Information, when supported.
- Catalytic Converter Status.
- Readiness Monitors.
- Available ABS Data.
- Individual Wheel Speed, when supported.
- Tire Pressure, when supported.
- Hybrid Vehicle Information, when supported.
- Electric Vehicle Information, when supported.
- Other accessible manufacturer-specific parameters.

### 9.6. Live Data Requirements

- Professional digital gauges.
- Real-time charts.
- Historical charts.
- Appropriate refresh rates.
- Correct measurement units.
- Minimum, maximum, and average values.
- Favorite sensor selection.
- Customizable dashboards.
- Live data recording.
- Submission of recorded data to the Backend.
- Comparison between historical and current readings.
- Individual sensor charts.
- Last update timestamps.
- Identification of stale data.
- Identification of unavailable data.
- Abnormal reading alerts.
- Dynamic Supported PID discovery.
- Efficient sensor polling.
- Prevention of unnecessary requests to unsupported sensors.
- Optimized Bluetooth communication.
- Reduced pressure on the vehicle communication bus.

Use an adaptive polling strategy that prioritizes important parameters instead of attempting to read every sensor at maximum frequency simultaneously.

Normal operating ranges must consider vehicle characteristics and operating conditions whenever sufficient information is available.

Do not apply arbitrary universal thresholds to every vehicle.

---

## 10. Maintenance Management System

Develop or improve an intelligent vehicle maintenance management system based on:

- Vehicle mileage.
- Elapsed time.
- Vehicle condition.
- Maintenance history.
- Manufacturer recommendations.

### 10.1. Supported Maintenance Categories

- Engine Oil Replacement.
- Oil Filter Replacement.
- Air Filter Replacement.
- Fuel Filter Replacement.
- Cabin Air Filter Replacement.
- Transmission Fluid Replacement.
- Spark Plug Replacement.
- Coolant Replacement.
- Brake Fluid Replacement.
- Brake System Maintenance.
- Battery Maintenance.
- Tire Replacement.
- Tire Rotation.
- Belt Replacement.
- Custom Maintenance Items.

### 10.2. Maintenance Scheduling

Example:

If the engine oil was replaced at 100,000 km and the maintenance interval is 5,000 km, the next oil replacement is due at 105,000 km.

The application should display:

- Current Mileage.
- Mileage at Last Maintenance.
- Next Maintenance Mileage.
- Remaining Distance.
- Estimated Maintenance Date.
- Maintenance Interval Progress.
- Maintenance Status.
- Upcoming Maintenance.
- Overdue Maintenance.
- Previous Maintenance Records.

Allow users to configure maintenance intervals according to their vehicle requirements and manufacturer recommendations.

### 10.3. Odometer Reading

I want the application to retrieve actual vehicle mileage whenever technically possible.

Investigate access through:

- Supported Standard OBD-II PIDs.
- Manufacturer-Specific PIDs.
- ECU Data.
- Additional supported diagnostic protocols.

If direct odometer access is unavailable, provide alternatives:

- Manual odometer entry.
- User-provided mileage updates.
- GPS-based distance estimation, when available.
- Distance calculation from recorded vehicle speed or trips.

Clearly distinguish between:

- Actual ECU-reported odometer readings.
- Manually entered mileage.
- Estimated mileage.

Never present the distance traveled since DTC clearing as the vehicle's total odometer reading.

Send maintenance and mileage information to the Backend according to the documented API contracts.

---

## 11. Vehicle Health Score

Develop a Vehicle Health Score feature that represents the observed condition of the vehicle using a score between 0 and 100.

The score may consider:

- Number of Detected Faults.
- Fault Severity.
- Recurring Faults.
- Engine Condition Indicators.
- Battery Condition Indicators.
- Abnormal Sensor Readings.
- Cooling System Condition Indicators.
- Maintenance Status.
- Diagnostic Coverage.
- Previous Diagnostic Results.
- Vehicle Health Baseline Deviations.

Document the data required by the Backend to calculate the score.

The application must retrieve and display the calculated result.

Display:

- Overall Vehicle Health Score.
- Available System Health Scores.
- Factors Affecting the Score.
- Recommended Improvement Actions.
- Historical Score Changes.
- Diagnostic Coverage.
- Score Confidence Level.

Unsupported systems must not be treated as healthy systems.

Insufficient data must not produce a misleading health score.

The Vehicle Health Score is an informational indicator, not a certification that the vehicle is safe or free of faults.

---

## 12. Vehicle Health Baseline

This is a mandatory feature.

I want the system to establish an individual health baseline for each vehicle based on its actual historical sensor readings and typical operating behavior.

The system must not rely exclusively on generic reference values shared across all vehicles.

### 12.1. Objective

Establish a vehicle-specific reference profile that can be used to:

- Compare current readings with historical behavior.
- Detect abnormal deviations.
- Identify gradual performance degradation.
- Detect potential problems before DTCs appear, when sufficient evidence is available.
- Improve preventive maintenance.
- Support more accurate diagnostic analysis.

### 12.2. Baseline Data

Collect applicable parameters such as:

- Engine RPM.
- Engine Load.
- Coolant Temperature.
- Engine Oil Temperature.
- Intake Air Temperature.
- Battery Voltage.
- Control Module Voltage.
- Short-Term Fuel Trim.
- Long-Term Fuel Trim.
- Fuel Pressure.
- MAF.
- MAP.
- Oxygen Sensor Readings.
- Throttle Position.
- Fuel Consumption.
- Engine Run Time.
- Vehicle Speed.
- Transmission Data.
- Additional supported sensor readings.

### 12.3. Operating Condition Classification

Sensor readings must be associated with their operating conditions.

Examples:

- Cold Start.
- Engine Warm-Up.
- Normal Operating Temperature.
- Idle.
- Constant-Speed Driving.
- Acceleration.
- High Engine Load.
- Air Conditioning Operation, when detectable.
- Different Ambient Temperature Conditions.

Do not compare readings collected under substantially different operating conditions in a way that creates misleading conclusions.

### 12.4. Baseline Workflow

1. Collect actual sensor readings during normal vehicle operation.
2. Associate readings with the relevant operating conditions.
3. Validate and organize the collected information.
4. Send the required data to the Backend.
5. Allow the Backend to establish and update the vehicle-specific baseline.
6. Submit new readings for comparison.
7. Receive baseline comparison and deviation analysis results.
8. Display detected abnormalities and degradation indicators.
9. Associate the results with the vehicle health history.

### 12.5. Example Use Cases

- Detect an increase in engine operating temperature compared with historical readings under similar conditions.
- Detect gradual charging voltage degradation.
- Detect increased fuel consumption compared with previous behavior.
- Detect changes in Fuel Trim values.
- Detect unstable idle RPM.
- Detect abnormal sensor behavior before a corresponding DTC appears, when supported by sufficient data.

### 12.6. Additional Baseline Requirements

- Do not establish a definitive baseline using insufficient data.
- Display baseline completeness.
- Display confidence levels.
- Exclude invalid sensor readings.
- Do not treat data collected during known faults as a healthy reference without evaluation.
- Preserve previous baseline versions through the Backend.
- Support pre-maintenance and post-maintenance comparisons.
- Prevent automatic baseline updates from normalizing gradual vehicle degradation.
- Distinguish deviations from confirmed faults.
- Support comparisons across comparable operating conditions.

### 12.7. Vehicle Health Baseline Interface

Develop or extend an interface displaying:

- Baseline Status.
- Baseline Completeness.
- Reference Sensor Values.
- Current Sensor Values.
- Deviation Percentages.
- Historical Charts.
- Sensors Showing Abnormal Behavior.
- Severity Levels.
- Confidence Levels.
- Recommended Actions.
- Last Baseline Update.
- Pre-Repair and Post-Repair Comparisons.

The Backend is responsible for permanent baseline storage, baseline generation, and advanced analytical processing.

The application is responsible for data collection, data submission, result retrieval, and visualization.

---

## 13. Alerts and Notifications

Develop or improve a comprehensive vehicle notification system.

Support notifications for:

- Newly Detected Faults.
- Recurring Faults.
- Critical Faults.
- High Engine Temperature.
- Low Battery Voltage.
- Abnormal Sensor Readings.
- Upcoming Oil Replacement.
- Upcoming Maintenance.
- Overdue Maintenance.
- Potential Charging System Problems.
- Bluetooth Device Disconnection.
- Vehicle Communication Loss.
- Vehicle Health Score Degradation.
- Significant Vehicle Health Baseline Deviations.

### Additional Requirements

- Notification History.
- Severity Classification.
- Notification Preferences.
- Duplicate Notification Prevention.
- Notification Rate Limiting.
- Association with the relevant fault, sensor, vehicle, or diagnostic session.
- Direct navigation to the corresponding issue details.

Clearly distinguish notifications that can be detected locally from notifications requiring Backend analysis.

---

## 14. Trip Logging System

Implement or improve a Trip Logging System whenever supported by the application and device capabilities.

Record applicable information such as:

- Trip Start Time.
- Trip End Time.
- Trip Duration.
- Distance Traveled.
- Average Speed.
- Maximum Speed.
- Fuel Consumption.
- Engine Temperature During the Trip.
- Engine Run Time.
- Idle Time.
- DTCs Detected During the Trip.
- Abnormal Sensor Readings.
- GPS Information, when available and authorized by the user.

Associate recorded trips with the vehicle health history to improve analysis of the conditions surrounding detected faults.

Investigate the availability and potential use of GPS and accelerometer capabilities according to the actual hardware configuration.

If the application is not continuously connected to the device, investigate whether the firmware can record and retrieve data independently.

Do not display incomplete trip records as fully recorded trips.

---

## 15. Vehicle Diagnostic PDF Reports

Implement a professional PDF reporting system that allows users to generate, save, preview, print, and share vehicle diagnostic reports.

Reports should be suitable for sharing with:

- Vehicle Owners.
- Mechanics.
- Repair Workshops.
- Service Centers.
- Potential Vehicle Buyers.

### 15.1. Report Types

Support:

- Quick Diagnostic Report.
- Comprehensive Diagnostic Report.
- DTC Report.
- AI Diagnostic Analysis Report.
- Multi-Session Comparison Report.
- Vehicle Health Report.
- Maintenance Report.
- Vehicle Health Baseline Report.
- Pre-Repair and Post-Repair Comparison Report.

### 15.2. Vehicle Information

Include applicable information such as:

- Vehicle Name.
- Manufacturer.
- Model.
- Manufacturing Year.
- VIN.
- Odometer Reading.
- Odometer Data Source.
- Diagnostic Scan Date and Time.
- Report Identification Number.
- Diagnostic Device Information.
- Firmware Version.

### 15.3. Vehicle Condition Summary

Include:

- Vehicle Health Score.
- Number of Scanned Systems.
- Number of Detected Faults.
- Number of Critical Faults.
- Number of Pending Faults.
- Number of Permanent Faults.
- Diagnostic Coverage.
- Inaccessible or Unsupported Systems.

### 15.4. Fault Details

Include:

- DTC Code.
- Fault Description.
- Reporting ECU.
- Fault Status.
- Severity.
- Possible Causes.
- Expected Symptoms.
- Recommended Diagnostic Tests.
- Repair Recommendations.
- Freeze Frame Data.
- Relevant Sensor Readings.

### 15.5. Live Data Information

Include:

- Important Sensor Readings.
- Abnormal Sensor Readings.
- Relevant Charts.
- Comparisons with Reference Values.
- Data Collection Timestamps.

### 15.6. AI Analysis Results

Include:

- Analysis Summary.
- Potentially Related Faults.
- Potential Root Causes.
- Supporting Evidence.
- Analysis Confidence.
- Repair Priorities.
- Final Recommendations.

### 15.7. Vehicle Health Baseline and Maintenance

Include:

- Baseline Status.
- Detected Deviations.
- Upcoming Maintenance.
- Overdue Maintenance.
- Maintenance Recommendations.

### 15.8. PDF Design Requirements

- Professional document layout.
- Consistency with the application's visual identity.
- Arabic and English support according to the application's supported languages.
- Proper RTL support.
- Correct Arabic font rendering and text shaping.
- Multiple-page support.
- Well-organized tables and charts.
- Page numbering.
- Proper text wrapping.
- Prevention of clipped text and tables.
- Visual severity indicators.
- Report creation timestamps.
- Clear identification of untested systems.
- Clear identification of missing data.
- Clear explanation that the report reflects available information at the time of the scan.

### 15.9. Report Management

Support:

- Report Generation.
- Report Preview.
- Report Download.
- Report Sharing.
- Report Printing.
- Report Type Selection.
- Single Diagnostic Session Selection.
- Multiple Diagnostic Session Selection.
- Selection of Information to Include.
- Optional hiding of personal information and VIN.
- Retrieval of previous reports when supported by the Backend.

Before creating a PDF service, determine whether the project already contains an existing PDF library or report generation mechanism.

Reuse and improve existing functionality instead of creating duplicate services.

All reports must contain genuine vehicle data and actual Backend analysis results.

---

## 16. User Interface and User Experience

I do not want only technical functionality.

Every new or improved feature must have a complete, functional, and professional user interface.

Maintain the application's existing visual identity and design system while improving usability and presentation where necessary.

Before creating a new screen, determine whether an existing screen already performs the same functionality.

### 16.1. Vehicle Dashboard

Display:

- Vehicle Information.
- Overall Vehicle Health Score.
- Bluetooth Connection Status.
- Vehicle Communication Status.
- Current Detected Faults.
- Important Notifications.
- Upcoming Maintenance.
- Live Data Summary.
- Last Diagnostic Scan.
- Vehicle Health Baseline Status.
- Quick Access to Essential Tools.

### 16.2. Diagnostic Scanner

Provide:

- Start Diagnostic Scan.
- Scan Progress.
- Current System Being Scanned.
- Detected Faults Grouped by System.
- Fault Severity Indicators.
- Detailed Fault Information.
- DTC Analysis Requests.
- Diagnostic Session Saving through the Backend.
- PDF Report Generation.
- Fault Clearing with Explicit User Confirmation.

### 16.3. Live Data Dashboard

Provide:

- Real-Time Gauges.
- Real-Time Charts.
- Sensor Categories.
- Favorite Sensors.
- Live Data Recording.
- Individual Sensor Status.
- Historical and Current Reading Comparisons.
- Customizable Data Display.

### 16.4. Vehicle Health History

Provide:

- Historical Diagnostic Sessions.
- Fault Timeline.
- Filtering by Date.
- Filtering by System.
- Filtering by Severity.
- DTC Search.
- Diagnostic Session Comparison.
- Multi-Session Selection.
- Combined AI Analysis.
- Individual Session Details.
- PDF Report Generation from Selected Sessions.

### 16.5. AI Analysis Screen

Provide:

- Diagnostic Session Selection.
- Preview of Selected Analysis Data.
- Analysis Submission.
- Analysis Request Status.
- Analysis Results.
- Potential Relationships Between Faults.
- Possible Root Causes.
- Supporting Evidence.
- Analysis Confidence.
- Recommended Actions.
- Repair Priorities.
- Report Saving.
- PDF Report Sharing.

### 16.6. Maintenance Center

Provide:

- Maintenance Schedule.
- Upcoming Maintenance.
- Overdue Maintenance.
- Add Maintenance Record.
- Configure Maintenance Intervals.
- Maintenance History.
- Remaining Distance.
- Maintenance Progress Indicators.

### 16.7. Vehicle Systems Screen

Display each vehicle system using accurate status classifications:

- No Faults Detected.
- Fault Detected.
- Inspection Required.
- Unsupported.
- Communication Failed.
- Not Scanned.

Never present an unsupported or untested system as healthy.

### 16.8. Vehicle Health Baseline Screen

Display:

- Vehicle-Specific Health Baseline.
- Baseline Completeness.
- Reference Values.
- Current Values.
- Detected Deviations.
- Historical Performance.
- Sensor Trends.
- Analysis Results.
- Confidence Levels.

### 16.9. Reports Center

Provide access to:

- Diagnostic Reports.
- DTC Reports.
- Maintenance Reports.
- AI Analysis Reports.
- Health Baseline Reports.
- Report Preview.
- PDF Saving.
- PDF Sharing.
- PDF Printing.

### 16.10. Device Management

Display:

- Bluetooth Connection Status.
- Device Information.
- Device Name.
- Firmware Version.
- Communication Protocol.
- ECU Communication Status.
- Reconnection Options.
- Communication Errors.
- Detected Device Capabilities.
- Communication Diagnostic Information.

### 16.11. Mandatory UI States

All relevant interfaces must support:

- Loading State.
- Empty State.
- Error State.
- Offline State.
- Disconnected State.
- Unsupported State.
- Partial Scan State.
- Insufficient Data State.
- Pending Analysis State.

Support Arabic and RTL layouts according to the application's existing localization architecture.

Do not create placeholder interfaces disconnected from actual functionality.

---

## 17. Freematics Firmware Analysis and Development

### Hardware Information

Device:

Freematics ONE+ Model B.

Current Firmware:

firmware_v5.

Firmware Source Directory:

Freematics-master.

You are authorized to modify the firmware if required to support the requested functionality.

However, all firmware modifications must comply with the mandatory preservation and no-duplication rules.

Do not remove existing firmware functionality without my explicit approval.

### 17.1. Analyze the Existing Firmware

Review:

- firmware_v5 Architecture.
- Existing Firmware Source Files.
- Existing Libraries and Dependencies.
- Bluetooth Communication.
- Commands Received from the Application.
- Firmware Response Formats.
- OBD-II Communication.
- CAN Bus Communication.
- ECU Communication.
- PID Reading.
- DTC Reading.
- Freeze Frame Reading.
- VIN Reading.
- Voltage Reading.
- Error Handling.
- Memory Management.
- Connection Management.
- Reconnection Mechanisms.
- GPS Capabilities, when available.
- Accelerometer Capabilities, when available.
- Local Data Logging.
- Enhanced Diagnostic Capabilities.

Identify the actual firmware source directory and build target currently used by the project.

Do not accidentally modify unrelated examples or alternative firmware versions inside Freematics-master.

### 17.2. Hardware and Firmware Capability Analysis

Determine actual support for:

- OBD-II Communication.
- CAN Bus Communication.
- Supported Vehicle Protocols.
- ECU Communication.
- Standard PIDs.
- Custom PIDs.
- Manufacturer-Specific Commands.
- ISO-TP.
- UDS Diagnostics.
- Bluetooth Communication.
- GPS.
- Accelerometer.
- Data Logging.
- Sensor Reading Rates.
- Communication Throughput.
- Memory Limitations.
- Hardware Limitations.

Create a Capability Matrix identifying:

- Features Supported Directly.
- Vehicle-Dependent Features.
- Features Requiring Firmware Modifications.
- Features Requiring Additional Libraries.
- Features Requiring Manufacturer-Specific Data.
- Features Requiring Additional Hardware.
- Features Not Technically Feasible with the Current Configuration.

Do not claim hardware or protocol support without verifying it against the actual firmware, hardware capabilities, and available documentation.

### 17.3. Firmware Improvements When Required

If the existing firmware does not support the required functionality, extend it within the actual limitations of the device.

Potential improvements include:

- Improved Bluetooth Stability.
- Improved DTC Reading.
- Pending DTC Support.
- Permanent DTC Support.
- Freeze Frame Support.
- Improved Supported PID Discovery.
- Improved Protocol Discovery.
- Improved ECU Discovery.
- Enhanced Diagnostics.
- ISO-TP Support, where feasible.
- UDS Read-Only Diagnostics, where feasible.
- Improved Live Data Collection.
- Additional Sensor Support.
- Improved OBD Request Management.
- Improved Communication Throughput.
- Improved Response Formatting.
- Firmware Version Reporting.
- Device Capability Reporting.
- Improved Memory Management.
- Improved Resource Management.
- Improved Error Handling.
- Improved Reconnection Mechanisms.

These modifications are not mandatory when equivalent functionality already exists and works correctly.

Improve existing functions instead of duplicating them.

### 17.4. Application and Firmware Compatibility

Preserve compatibility with:

- Existing Bluetooth Commands.
- Existing Response Formats.
- Existing Features.
- Existing Libraries.
- Existing Device Configuration.
- Previous Application Versions, where technically feasible.

If changes to the communication protocol are required:

- Explain the reason for the change.
- Document existing and new commands.
- Introduce protocol versioning where necessary.
- Implement capability discovery.
- Handle incompatible versions gracefully.
- Preserve backward compatibility wherever possible.
- Clearly document breaking changes before implementation.

Do not remove existing commands or introduce breaking behavioral changes without justification and my explicit approval.

### 17.5. Firmware Safety Requirements

- Do not send arbitrary commands to vehicle ECUs.
- Do not perform aggressive ECU address scanning.
- Do not perform ECU Coding.
- Do not perform ECU Programming.
- Do not modify the vehicle odometer.
- Do not bypass manufacturer security mechanisms.
- Do not automatically execute ECU write operations.
- Do not perform unsafe operations affecting brakes, airbags, steering, or other safety-critical systems.
- Do not perform active control tests while the vehicle is moving.
- Prioritize safe, read-only diagnostic operations.
- Use appropriate request rate limits and protocol-specific timeouts.

### 17.6. Firmware Build and Testing

After modifying the firmware:

- Review existing build configurations.
- Identify the actual target board configuration.
- Document required libraries and dependency versions.
- Verify that the modified firmware builds successfully.
- Fix compilation errors.
- Review memory usage.
- Review firmware stability.
- Test application-to-firmware communication where possible.
- Document tests requiring physical hardware.
- Document tests requiring a real vehicle.

If the physical device is unavailable, clearly state that hardware validation has not been performed.

Do not claim successful hardware testing without actual test evidence.

Do not flash modified firmware onto a physical device without my explicit approval.

Provide a clear rollback procedure for restoring the previous firmware version.

---

## 18. Firmware Modification Documentation

Create a dedicated Markdown file named:

`FIRMWARE_MODIFICATIONS.md`

This file must document all modifications made to firmware_v5.

### Required Documentation

1. Overview of the original firmware.
2. Reasons for the modifications.
3. Firmware version before modification.
4. Firmware version after modification.
5. List of modified files and their paths.
6. List of newly created files.
7. Explanation of every significant modification.
8. Fixed functionality.
9. Newly implemented functionality.
10. Bluetooth communication improvements.
11. OBD-II communication improvements.
12. Diagnostic improvements.
13. Live data improvements.
14. Modified existing commands.
15. Newly introduced commands.
16. Request and response structures.
17. Communication protocol changes.
18. Backward compatibility information.
19. Required libraries and dependencies.
20. Development environment setup instructions.
21. Firmware build instructions.
22. Firmware flashing and upload instructions.
23. Required device configuration.
24. Installation verification procedures.
25. Test results.
26. Known issues and remaining limitations.
27. Rollback instructions.

### Bluetooth Protocol Documentation

If Bluetooth commands are added or modified, create or update:

`BLUETOOTH_PROTOCOL_SPECIFICATION.md`

Include:

- Protocol Version.
- Command Name.
- Command ID, when applicable.
- Command Description.
- Request Format.
- Response Format.
- Parameters.
- Data Types.
- Response Status.
- Error Codes.
- Timeout Requirements.
- Retry Behavior.
- Request Examples.
- Response Examples.
- Compatibility Notes.

The documentation must accurately match the actual implementation in both the application and firmware.

If firmware modifications are unnecessary, create or update the firmware documentation to explain why the current implementation is sufficient and identify the supported functionality.

---

## 19. Performance, Security, and Stability Requirements

The application must be suitable for real-world production use rather than being a demonstration or prototype.

Implement or improve:

- Reliable Bluetooth Connection Management.
- Automatic Reconnection.
- Timeout Management.
- Concurrent OBD Request Management.
- Prevention of Diagnostic Command Conflicts.
- Invalid Response Handling.
- Non-Blocking User Interface Operations.
- Memory Management.
- Resource Management.
- Battery Consumption Optimization.
- Structured Logging.
- Error and Exception Handling.
- API Key Protection.
- User Data Protection.
- Vehicle Data Protection.
- Backend Response Validation.
- Duplicate API Request Prevention.
- Offline Functionality, where possible.
- Temporary storage of unsent data using existing local storage mechanisms.
- Submission of pending data when connectivity returns.
- Backward Compatibility.
- Prevention of interference between diagnostic scans and live sensor monitoring.
- Prevention of duplicate background services.
- Prevention of unsafe automatic write or control commands.

### Error Classification

Clearly distinguish between:

- Bluetooth Connection Error.
- Device Communication Error.
- OBD Connection Error.
- ECU Communication Error.
- Unsupported Command.
- Unsupported PID.
- Invalid Response.
- Timeout.
- Backend API Error.
- Internet Connection Error.
- Firmware Compatibility Error.
- Insufficient Diagnostic Data.

Provide meaningful, user-friendly error messages rather than displaying raw technical errors only.

---

## 20. Backend API Requirements Documentation

After developing the application, create or update a Markdown file named:

`BACKEND_API_REQUIREMENTS.md`

This document must contain all Backend API requirements needed by the application.

I will use this document to prepare a separate Backend development specification, including server-side architecture and database design.

### 20.1. Explicit Scope Restrictions

Do not:

- Build the Backend.
- Design the Backend database.
- Create server-side database tables.
- Create server-side database migrations.
- Implement Gemini directly in the application.
- Implement Backend AI processing inside the application.
- Create an alternative Backend.
- Replace existing working Backend integrations unnecessarily.

### 20.2. Application Integration Responsibilities

You must:

- Review existing Backend integrations.
- Review existing API endpoints.
- Reuse existing endpoints whenever appropriate.
- Identify endpoints requiring modifications.
- Identify genuinely missing endpoints.
- Prepare application-side API integration services.
- Prepare request and response models.
- Prepare API contracts.
- Prepare application interfaces for returned data.
- Document all data required from the Backend.
- Document all data submitted by the application.

### 20.3. Required Documentation for Each Endpoint

For every required endpoint, document:

- Endpoint Name.
- Endpoint URL.
- HTTP Method.
- Description.
- Authentication Requirements.
- Required Headers.
- Path Parameters.
- Query Parameters.
- Request Body.
- Response Body.
- JSON Schema.
- Required Fields.
- Optional Fields.
- Data Types.
- Validation Rules.
- HTTP Status Codes.
- Error Responses.
- Request Examples.
- Response Examples.
- Retry Behavior.
- Pagination Requirements, when applicable.
- Idempotency Requirements, when applicable.

### 20.4. Vehicle Management Requirements

Investigate API requirements for:

- Registering Vehicle Information.
- Updating Vehicle Information.
- Retrieving Vehicle Information.
- Updating Vehicle Mileage.
- Updating Detected Vehicle Capabilities.

### 20.5. Diagnostic Requirements

Investigate API requirements for:

- Submitting Diagnostic Scan Results.
- Submitting DTCs.
- Submitting Freeze Frame Data.
- Single DTC Analysis.
- Multiple DTC Analysis.
- Complete Diagnostic Session Analysis.
- Fault Status Updates.
- Retrieving Fault Details.

### 20.6. Vehicle Health History Requirements

Investigate API requirements for:

- Saving Diagnostic Sessions.
- Retrieving Historical Sessions.
- Retrieving Individual Session Details.
- Retrieving Fault History.
- Comparing Previous and Current Scans.
- Multi-Session Historical Analysis.
- Retrieving Analysis Results.

### 20.7. Vehicle Health Baseline Requirements

Investigate API requirements for:

- Submitting Baseline Collection Data.
- Retrieving the Vehicle Health Baseline.
- Submitting New Readings for Comparison.
- Retrieving Baseline Deviations.
- Retrieving Baseline Confidence and Completeness.
- Comparing Vehicle Performance Over Time.

### 20.8. Vehicle Health Score Requirements

Investigate API requirements for:

- Requesting Vehicle Health Evaluation.
- Retrieving Vehicle Health Scores.
- Retrieving Historical Health Scores.
- Retrieving Factors Affecting Health Scores.
- Retrieving Diagnostic Coverage and Confidence.

### 20.9. Maintenance Requirements

Investigate API requirements for:

- Submitting Maintenance Information.
- Retrieving Maintenance Schedules.
- Recording Maintenance Activities.
- Updating Maintenance Intervals.
- Retrieving Upcoming Maintenance.
- Retrieving Overdue Maintenance.
- Retrieving Maintenance History.

### 20.10. Live Data and Trip Requirements

Investigate API requirements for:

- Submitting Recorded Sensor Data.
- Submitting Live Data Summaries.
- Retrieving Historical Sensor Readings.
- Submitting Trip Records.
- Retrieving Trip History.

### 20.11. Notifications and Reporting Requirements

Investigate API requirements for:

- Retrieving Notifications.
- Updating Notification Status.
- Retrieving AI Analysis Reports.
- Saving and Retrieving Reports, when necessary.
- Retrieving Information Required for PDF Report Generation.

These are proposed service capabilities and do not necessarily require individual endpoints.

Organize endpoints according to the existing Backend architecture and avoid unnecessary duplication.

### 20.12. Endpoint Status Classification

Classify each endpoint as:

- Existing and Working.
- Existing but Requires Modification.
- New Endpoint Required.
- Optional Endpoint.

Do not assume that newly proposed endpoints are already available.

Handle unavailable endpoints gracefully within the application.

Do not present simulated API responses as production Backend responses.

Ensure that all documented API contracts match the actual application-side implementation.

---

## 21. Testing and Quality Assurance

After implementation, test existing and newly developed functionality.

### 21.1. Bluetooth Communication Tests

- Device Discovery.
- Bluetooth Connection.
- Connection Loss.
- Automatic Reconnection.
- Fragmented Data Handling.
- Timeout Handling.
- Invalid Response Handling.
- Vehicle Ignition Shutdown.
- Device Restart.
- Application-to-Firmware Compatibility.

### 21.2. Diagnostic Tests

- Vehicle Without Detected Faults.
- Vehicle With Multiple Faults.
- Newly Detected Faults.
- Recurring Faults.
- Freeze Frame Reading.
- Pending DTC Reading.
- Permanent DTC Reading.
- Supported ECU Communication.
- Unsupported ECU Handling.
- Incomplete Diagnostic Scan Handling.
- Accurate Fault Classification.

### 21.3. Live Data Tests

- Sensor Reading.
- Real-Time Chart Updates.
- Unsupported Sensor Handling.
- Invalid Sensor Reading Handling.
- Stale Data Handling.
- Concurrent Diagnostic and Live Data Operations.
- Performance Under Multiple Sensor Requests.

### 21.4. Vehicle Health and Maintenance Tests

- Diagnostic Session Submission.
- Diagnostic Session Retrieval.
- Separation of Different Vehicle Records.
- Historical Session Comparison.
- Multi-Session Analysis.
- Maintenance Schedule Display.
- Odometer Updates.
- Notification Handling.
- Missing Data Handling.

### 21.5. Vehicle Health Baseline Tests

- Baseline Data Submission.
- Baseline Result Retrieval.
- Baseline Visualization.
- Historical Reading Comparisons.
- Insufficient Data Handling.
- Deviation Visualization.
- Analysis Result Display.
- Operating Condition Classification.

### 21.6. PDF Report Tests

- PDF Generation.
- Arabic Language Rendering.
- RTL Layout.
- Report Data Accuracy.
- Multiple-Page Reports.
- Table Rendering.
- Chart Rendering.
- Report Preview.
- Report Saving.
- Report Sharing.
- Report Printing.

### 21.7. Backend API Integration Tests

- Request Submission.
- Response Handling.
- Analysis Result Retrieval.
- Connection Failure.
- Request Timeout.
- Retry Behavior.
- Invalid Responses.
- Unavailable Endpoints.
- Offline Operation.
- Duplicate Request Prevention.

### 21.8. Regression Testing

Perform regression tests to ensure that newly implemented features do not break existing working functionality.

Add or improve:

- Unit Tests.
- Integration Tests.
- API Contract Tests.
- Firmware Build Tests.
- Communication Protocol Tests.

Clearly distinguish between:

- Software Tests.
- Simulation Tests.
- Backend Contract Tests.
- Firmware Compilation Tests.
- Physical Hardware Tests.
- Real Vehicle Tests.

Do not claim that physical hardware or real vehicle testing has been completed unless such testing was actually performed.

Document all unverified functionality.

---

## 22. Final Deliverables and Documentation

After implementation, provide the improved project and the following Markdown documentation files.

If equivalent documentation files already exist, update them instead of creating duplicates.

### PROJECT_ANALYSIS.md

Include:

- Existing Project Architecture.
- Existing Functionality.
- Identified Issues.
- Duplicate Implementations.
- Technical Limitations.
- Improvement Opportunities.

### IMPLEMENTATION_PLAN.md

Include:

- Proposed Implementation Strategy.
- Development Phases.
- Priorities.
- Dependencies.
- Risks.
- Implementation Status.

### BACKEND_API_REQUIREMENTS.md

Include:

- Existing API Integrations.
- Required Backend Endpoints.
- Request and Response Contracts.
- Required Data Structures.
- Backend Integration Requirements.
- Endpoint Implementation Status.

### DEVICE_CAPABILITIES.md

Include:

- Freematics ONE+ Model B Capabilities.
- Hardware Limitations.
- Firmware Capabilities.
- Supported Protocols.
- Supported Diagnostic Features.
- Vehicle-Dependent Functionality.
- Capability Matrix.

### FIRMWARE_MODIFICATIONS.md

Include:

- All firmware_v5 Modifications.
- Modified Files.
- Reasons for Each Modification.
- Existing and New Functionality.
- Build Instructions.
- Flashing Instructions.
- Testing Results.
- Rollback Instructions.

### BLUETOOTH_PROTOCOL_SPECIFICATION.md

Include:

- Application-to-Firmware Communication Protocol.
- Existing Commands.
- Modified Commands.
- New Commands.
- Request Formats.
- Response Formats.
- Error Codes.
- Protocol Versioning.
- Compatibility Information.

### CHANGELOG.md

Include:

- Implemented Improvements.
- Fixed Issues.
- Added Functionality.
- Modified Functionality.
- Firmware Changes.
- Compatibility Changes.

### TEST_REPORT.md

Include:

- Executed Tests.
- Passed Tests.
- Failed Tests.
- Unverified Functionality.
- Known Issues.
- Tests Requiring Physical Hardware.
- Tests Requiring a Real Vehicle.
- Tests Requiring Backend Implementation.

### FEATURE_RECOMMENDATIONS.md

Include:

- Recommended Future Features.
- Expected Benefits.
- Technical Feasibility.
- Hardware Requirements.
- Firmware Requirements.
- Backend Requirements.
- Implementation Complexity.
- Suggested Priorities.

### Final Implementation Summary

Clearly identify:

- Modified Files.
- Newly Created Files.
- Fixed Functions.
- Improved Functions.
- Reused Existing Functions.
- Identified Duplicate Implementations.
- Fully Implemented Features.
- Firmware Modifications.
- Backend-Dependent Features.
- Features Requiring Manufacturer-Specific Data.
- Features Requiring Physical Testing.
- Unimplemented Features.
- Reasons for Unimplemented Features.
- Remaining Technical Limitations.

---

## 23. Implementation Workflow

Follow a structured development process.

### Phase 1 — Existing Project Analysis

Analyze the existing application, architecture, services, functionality, and user interfaces.

### Phase 2 — Firmware and Bluetooth Analysis

Analyze Freematics-master, firmware_v5, hardware capabilities, and the existing Bluetooth communication protocol.

### Phase 3 — Technical Assessment and Planning

Identify hardware limitations, duplicate implementations, existing issues, missing features, and prepare the implementation plan.

### Phase 4 — Existing Functionality Improvements

Fix and improve existing functionality without removing or duplicating it.

### Phase 5 — Firmware Development

Modify firmware_v5 only where required and improve application-to-device integration.

### Phase 6 — Vehicle Diagnostics

Improve comprehensive vehicle diagnostics, ECU discovery, DTC reading, and supported diagnostic modes.

### Phase 7 — Vehicle Health History

Implement or improve diagnostic sessions, fault lifecycle tracking, and historical records.

### Phase 8 — Live Data

Develop and improve real-time sensor monitoring, data collection, recording, and visualization.

### Phase 9 — Maintenance, Notifications, and Trips

Develop and improve maintenance scheduling, vehicle alerts, and trip logging.

### Phase 10 — Vehicle Health Intelligence

Implement Vehicle Health Baseline collection and visualization, Vehicle Health Score integration, and historical performance comparisons.

### Phase 11 — Backend Integration

Implement or improve multi-session data aggregation, API request structures, and analysis result handling.

### Phase 12 — PDF Reporting

Develop or improve professional diagnostic report generation, preview, saving, printing, and sharing.

### Phase 13 — User Interface Development

Build or improve all required user interfaces and ensure they are connected to actual functionality.

### Phase 14 — Testing and Optimization

Perform testing, regression testing, performance optimization, stability improvements, and security reviews.

### Phase 15 — Final Documentation

Prepare or update all required documentation and provide the final implementation summary.

---

## 24. Acceptance Criteria

The task must not be considered complete merely because new files, functions, or user interfaces have been created.

The final implementation must satisfy the following acceptance criteria:

- Preserve all existing working functionality.
- Do not delete functionality without my explicit approval.
- Do not introduce duplicate functions or services.
- Improve the reliability of Bluetooth communication.
- Maintain compatibility between the application and firmware.
- Utilize the actual diagnostic capabilities of the Freematics device.
- Correctly retrieve and classify accessible DTCs.
- Retrieve Freeze Frame data whenever supported.
- Retrieve all technically accessible sensor readings.
- Handle unsupported systems accurately.
- Provide comprehensive vehicle health history functionality.
- Support multi-session AI analysis through the Backend.
- Support maintenance management.
- Support Vehicle Health Baseline functionality.
- Support Vehicle Health Score integration.
- Support professional PDF report generation.
- Provide functional user interfaces for all implemented features.
- Document all Backend API requirements.
- Document all firmware modifications.
- Document the Bluetooth communication protocol.
- Pass applicable software and firmware build tests.
- Clearly identify Backend-dependent functionality.
- Clearly identify functionality requiring physical hardware validation.
- Clearly identify unsupported hardware and vehicle capabilities.
- Never present fabricated data as actual vehicle data.
- Never claim successful implementation or testing without supporting evidence.
- Maintain a clear and maintainable architecture.
- Avoid unnecessary technical complexity.

---

## 25. Final Project Objective

The objective is to transform the existing application into a comprehensive and professional:

**Intelligent Vehicle Diagnostics & Vehicle Health Management System**

The application must become significantly more than a traditional OBD-II code reader.

It should function as an intelligent vehicle care platform capable of:

- Comprehensive Vehicle Diagnostics.
- DTC Detection and Analysis.
- Multi-System Vehicle Monitoring.
- Real-Time Sensor Monitoring.
- Historical Diagnostic Tracking.
- AI-Powered Historical Fault Analysis.
- Vehicle Health Evaluation.
- Vehicle Health Baseline Monitoring.
- Preventive Maintenance Management.
- Early Detection of Potential Problems.
- Trip Logging.
- Professional Diagnostic Reporting.
- Intelligent Vehicle Notifications.

Each vehicle should have a comprehensive digital health profile containing:

- Fault History.
- Diagnostic Sessions.
- Diagnostic Analysis Results.
- Live Sensor Data.
- Maintenance History.
- Vehicle Health Baseline.
- Vehicle Health Score.
- Trip History.
- AI Analysis Results.
- Diagnostic Reports.
- Preventive Maintenance Recommendations.

I want to achieve the maximum technically feasible utilization of the Freematics ONE+ Model B and firmware_v5 within the actual capabilities of the hardware and vehicle.

Recommend additional useful features that could improve the project, even if they are not explicitly listed in this specification.

For each recommendation, explain:

- Its purpose.
- Its expected benefits.
- Its technical feasibility.
- Hardware requirements.
- Firmware requirements.
- Backend requirements.
- Implementation complexity.
- Suggested priority.

Do not introduce unrelated features, unnecessary complexity, or major architectural changes without discussing them with me first.

---

## 26. Final Instructions Before Starting

Begin by thoroughly analyzing the existing application and the Freematics-master directory, including firmware_v5.

Understand how the entire system currently works before making modifications.

Review existing functions, services, components, screens, Bluetooth commands, API integrations, and firmware implementations before creating anything new.

If a requested feature already exists, improve and extend the existing implementation instead of creating a duplicate.

Do not delete any functionality, file, command, or component without explaining the reason and obtaining my explicit approval.

Modify firmware_v5 only when necessary to support the required functionality, and document every significant modification.

Do not develop the Backend or design its database. Prepare only the required application-side integrations and comprehensive Backend API documentation.

Do not integrate Gemini directly into the application.

Do not stop at analysis, recommendations, or UI mockups. After completing the initial analysis and planning, proceed with the permitted implementation while preserving all existing functionality.

The final result must be a reliable, maintainable, professional, and production-oriented vehicle diagnostics and health management application.

Start with the complete project analysis now.
