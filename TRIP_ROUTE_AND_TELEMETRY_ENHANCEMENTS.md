# DriveScope — Advanced Trip Route Tracking, Odometer Recording, Fuel Consumption, Automatic Trip Finalization, and Contextual Page Information

## 1. Main Objective

Enhance the existing DriveScope trip management system into a comprehensive vehicle trip recording and analysis platform.

Each recorded trip must preserve all available relevant information, including:

- Actual geographical trip route.
- Starting and ending locations.
- Distance traveled.
- Vehicle odometer at trip start.
- Vehicle odometer at trip end.
- Fuel level before the trip.
- Fuel level after the trip.
- Fuel consumed during the trip.
- Trip duration.
- Trip termination reason.
- Data completeness and reliability.

Additionally, improve the application's information architecture by relocating explanatory notes and operational policies from the bottom of relevant screens into dedicated contextual information buttons in their top application bars.

Before making any modifications, thoroughly analyze the existing project, architecture, services, components, data models, firmware, and API integrations.

Use all relevant available skills, MCP servers, development tools, UI/UX capabilities, and technical resources.

Do not make random or unjustified modifications.

Reuse and extend existing implementations instead of creating duplicate systems.

## 2. Analyze the Existing Trip Management System

Thoroughly investigate:

- Trip initiation logic.
- Trip completion logic.
- Vehicle movement detection.
- Distance calculation.
- Trip duration calculation.
- Existing fuel consumption calculations.
- Live Data integration.
- Bluetooth communication.
- OBD communication.
- Connection loss detection.
- Local trip persistence.
- Trip-related API endpoints.
- Trip data models.
- Existing odometer synchronization.
- Maintenance Center integration.
- Backend synchronization.

Identify existing capabilities, missing functionality, technical limitations, and opportunities for reuse.

Extend the current trip management architecture rather than replacing it with a new independent system.

## 3. Verify Freematics ONE+ Model B GNSS Capabilities

The hardware currently used by the project is:

Freematics ONE+ Model B.

Investigate its actual GPS/GNSS capabilities and the firmware currently used by the application.

Inspect the existing firmware directory:

`Freematics-master/firmware_v5`

Identify the actual firmware variant and configuration used by the physical device.

Do not rely solely on the theoretical capabilities of the official hardware.

### Official References

- https://freematics.com/pages/products/freematics-one-plus-model-b/
- https://github.com/stanleyhuangyc/Freematics
- https://github.com/stanleyhuangyc/Freematics/tree/master/firmware_v5/datalogger
- https://github.com/stanleyhuangyc/Freematics/tree/master/firmware_v5/telelogger

### Required Investigation

Verify:

- Availability of the GNSS module in the actual hardware revision.
- Whether GNSS is enabled in the current firmware.
- GNSS initialization mechanisms.
- Location data acquisition.
- GPS Fix availability.
- Bluetooth access to location information.
- Existing BLE commands, characteristics, or telemetry interfaces.
- Location payload format.
- Location update frequency.
- Location quality and accuracy indicators.
- Compatibility with simultaneous OBD communication.
- Firmware-side location buffering or logging capabilities, if supported.

Identify whether the following information is available:

- Latitude.
- Longitude.
- Altitude.
- GPS Speed.
- Timestamp.
- Satellite Count.
- GPS Fix Status.
- Location Accuracy or available quality indicators.
- Heading.

The presence of a GNSS module does not automatically prove that the currently installed firmware exposes location data to the application.

Verify the actual firmware implementation and received telemetry before claiming successful integration.

## 4. Automatic Trip Route Recording

Proposed service identifier:

`TripRouteTrackingService`

If the current hardware and firmware support location telemetry, integrate it into the existing trip management system.

Automatically begin collecting geographical route points when a trip starts.

Continue recording throughout the trip independently of whether the Trip History screen is open.

### Route Point Data

Persist available fields such as:

- Trip ID.
- Vehicle ID.
- Latitude.
- Longitude.
- Timestamp.
- Speed.
- Altitude.
- Heading.
- Location accuracy.
- GPS Fix status.
- Location source.

### Recording Requirements

- Use an appropriate configurable location sampling interval.
- Prefer reliable Freematics GNSS data.
- Reject invalid coordinates.
- Reject outdated location samples.
- Filter implausible geographical jumps.
- Prevent unnecessary duplicate route points.
- Preserve chronological ordering.
- Record trip start and end locations.
- Preserve already recorded route points during connection loss.
- Persist route points incrementally during active trips.
- Prevent data loss during application crashes or unexpected termination.
- Support long trips with bounded memory usage.
- Avoid unnecessary CPU, battery, and bandwidth consumption.
- Avoid interference with OBD polling, automatic diagnostics, and Live Data collection.

Use efficient batching and existing synchronization mechanisms rather than sending a separate API request for every location point.

## 5. Alternative Location Source

If the current firmware does not expose GNSS data, first investigate whether existing official firmware capabilities can be enabled or extended.

Only modify firmware when technically necessary.

Keep modifications minimal and compatible with all existing functionality.

Document firmware modifications in:

`FIRMWARE_MODIFICATIONS.md`

Do not flash or upload modified firmware to the physical device without my explicit approval.

A phone-based GPS fallback may be evaluated when Freematics location data is unavailable.

Requirements include:

- Appropriate user consent.
- Required location permissions.
- Clear location source identification.
- Android and iOS background execution compatibility.
- Battery efficiency.
- Reuse of existing location services.
- No duplicate location tracking systems.

Never represent phone-derived location information as Freematics-derived telemetry.

Do not fabricate routes when location data is unavailable.

Trip recording must continue for other available telemetry even when GPS is unavailable.

## 6. Display Recorded Trip Routes

Proposed component identifier:

`TripRouteMap`

Integrate a map into the existing Trip Details screen.

Display the actual recorded geographical route using a Polyline constructed from valid, chronologically ordered location points.

### Map Requirements

- Display the recorded trip route.
- Clearly identify the starting location.
- Clearly identify the ending location.
- Support map zooming and panning.
- Automatically fit the map viewport to the recorded route.
- Provide a dedicated fit-route action.
- Display trip distance and duration.
- Support Light Mode and Dark Mode where supported.
- Preserve the application's existing color palette and accent color.
- Support Arabic RTL and English LTR.
- Provide appropriate unavailable and incomplete-route states.

When GNSS coverage is incomplete, clearly identify missing route segments.

Do not draw misleading continuous paths across substantial unrecorded gaps.

Do not fabricate road paths or use routing algorithms to represent an assumed journey as the actual recorded journey.

Add a button named:

`ViewTripRouteButton`

English label: View Route.

Arabic label: عرض المسار.

The button must open the recorded route associated with the selected trip.

Reuse existing mapping services when available.

If no mapping service exists, evaluate suitable mapping providers based on cost, licensing, privacy, performance, and platform compatibility.

Do not activate paid services or billing accounts without explicit approval.

## 7. Record Start and End Odometer Readings

This is a mandatory requirement.

Every new trip record must preserve the vehicle's total recorded odometer reading at both the beginning and end of the trip.

### At Trip Start

Retrieve the latest valid odometer reading associated with the selected vehicle.

Persist it as an immutable trip-start reference:

`startOdometer`

The initial reading may originate from:

- Manual user entry.
- Existing Backend data.
- Previously accumulated trip mileage.
- A supported and reliable direct vehicle odometer reading.

Do not retrospectively overwrite the stored trip-start odometer when vehicle information changes later.

### During the Trip

Continue calculating traveled distance using the existing trip distance service.

Persist accumulated distance periodically to prevent data loss when communication is interrupted.

### At Trip End

Calculate the final recorded odometer:

End Odometer = Start Odometer + Trip Distance.

Persist:

- `startOdometer`
- `endOdometer`
- `tripDistance`

### Example

- Start Odometer: 129,204 km.
- Trip Distance: 35.7 km.
- End Odometer: 129,239.7 km.

After finalization, update the vehicle's centralized recorded odometer using the existing odometer synchronization mechanism.

When a reliable direct vehicle odometer reading is available, apply the existing reconciliation rules to prevent duplicate mileage accumulation.

The requested functionality concerns application and Backend records only.

Do not write to or modify the physical vehicle odometer or ECU mileage values.

## 8. Integration with the Existing Odometer Synchronization System

Review and follow the requirements in:

`SMART_WELCOME_AND_ODOMETER_SYNCHRONIZATION.md`

Reuse the services and components previously implemented according to that specification.

Integrate trip finalization with existing functionality, including:

- OdometerSynchronizationService.
- TripOdometerUpdateHandler.
- OdometerUpdateHistory.
- OdometerConflictResolver.
- Maintenance Center.
- Notification services.
- Centralized vehicle state management.

Apply each trip's mileage exactly once.

Reuse the existing Trip ID and idempotency mechanisms.

Do not create another independent odometer update service.

Preserve previous manual corrections and reference reading reconciliation.

When no valid initial odometer reading exists, preserve the trip distance without assuming a zero-mileage vehicle.

Represent unavailable odometer values accurately.

## 9. Automatic Trip Finalization on Device Disconnection

The system must finalize and persist the active recorded trip even when it does not end through the normal trip completion workflow.

Support finalization when:

- The Freematics device is unplugged.
- Bluetooth communication is lost.
- Device communication is interrupted.
- ECU communication is lost and the existing lifecycle logic confirms the recording session has ended.
- The engine stops according to existing trip detection rules.
- The user manually ends the trip, where supported.
- The application unexpectedly terminates and recovers a previously persisted active trip.

### Finalization Workflow

After confirmed connection loss:

1. Retrieve the latest valid persisted trip information.
2. Determine the final reliable recording timestamp.
3. Preserve accumulated trip distance.
4. Calculate the end odometer.
5. Preserve the last available fuel information.
6. Persist all recorded geographical route points.
7. Calculate the recorded trip duration.
8. Record the termination reason.
9. Close the active trip session.
10. Persist the finalized trip locally.
11. Apply eligible trip mileage exactly once.
12. Trigger existing maintenance updates.
13. Synchronize with Backend when available.

A partially recorded journey must not be discarded merely because the device was disconnected before normal completion.

Treat the recording session as finalized and completed from a lifecycle perspective.

Distinguish finalized trip records from fully recorded real-world journeys.

If the vehicle continues moving after communication is lost, do not assume that the unrecorded distance has been captured.

Use an appropriate configurable connection-loss debounce to prevent transient Bluetooth interruptions or individual missed telemetry packets from prematurely ending trips.

Once a trip has been finalized, subsequent valid travel must be recorded according to the existing new-trip initiation rules.

## 10. Trip Termination Reason and Completeness

Extend the existing trip model to preserve the reason a recording session ended.

Potential identifiers include:

- NORMAL_COMPLETION.
- DEVICE_DISCONNECTED.
- BLUETOOTH_CONNECTION_LOST.
- ECU_CONNECTION_LOST.
- ENGINE_STOPPED.
- MANUAL_STOP.
- APP_RECOVERY.

Adapt these identifiers to existing project conventions.

Display appropriate localized descriptions, such as:

- Trip completed normally.
- Trip ended due to device disconnection.
- Partial trip successfully saved.
- Route data incomplete.
- Fuel data unavailable.

Do not confuse trip lifecycle completion with complete telemetry coverage.

A finalized partial trip must remain accessible in Trip History.

## 11. Record Fuel Information Before and After Every Trip

Enhance the existing trip model to preserve fuel-related telemetry.

### At Trip Start

Persist the latest valid available fuel level:

`startFuelLevel`

When reliable tank capacity and sufficient supporting data are available, persist the estimated fuel volume:

`startFuelVolume`

### At Trip End

Persist the latest valid available fuel level:

`endFuelLevel`

When supported by sufficient information, persist:

`endFuelVolume`

### Fuel Consumption

Record:

- `fuelConsumedLiters`
- `averageFuelConsumption`

Support L/100 km and existing configured measurement units where applicable.

### Illustrative Example

- Initial Fuel Level: 65%.
- Final Fuel Level: 60%.
- Fuel Consumed: 3 liters, based on a valid measurement or estimation method.
- Trip Distance: 35.7 km.
- Average Consumption: approximately 8.4 L/100 km.

These values are illustrative only.

Do not hardcode assumptions or fabricated fuel readings.

## 12. Fuel Consumption Accuracy and Calculation Strategy

Analyze the actual supported vehicle sensors and existing fuel calculation logic.

Evaluate supported data sources, including:

- Engine Fuel Rate — PID 0x5E.
- Fuel Level Input — PID 0x2F.
- Mass Air Flow — PID 0x10.
- Vehicle Speed — PID 0x0D.
- Manufacturer-specific fuel injection data.
- Validated fuel tank capacity.
- Fuel type.
- Engine configuration.
- Existing trip fuel consumption services.

Prioritize reliable direct fuel consumption or fuel-rate information when available.

When engine fuel rate is available in liters per hour, calculate consumed fuel by integrating valid fuel-rate samples over elapsed time.

Handle sampling gaps appropriately.

Do not rely exclusively on start-to-end fuel level percentage differences as an exact fuel consumption measurement.

Fuel level readings can be affected by:

- Vehicle movement.
- Road inclination.
- Fuel sloshing.
- Refueling during a trip.
- Sensor limitations.
- Fuel tank geometry.
- Nonlinear sensor readings.

Do not convert fuel percentages to liters without a validated tank capacity and an appropriate conversion method.

Only use indirect estimation methods when technically suitable for the actual engine and fuel type.

Document estimation assumptions and reliability.

Distinguish data provenance using appropriate classifications:

- Direct Measurement.
- Calculated.
- Estimated.
- Unavailable.

If fuel information is insufficient, display an unavailable state instead of fabricated values.

Reuse existing centralized Live Data collection.

Do not introduce duplicate OBD polling timers, sensor subscriptions, or additional requests for already collected telemetry.

## 13. Enhance the Existing Trip Details Screen

Improve the existing Trip Details screen while preserving current functionality and the application's visual identity.

Add or extend the following sections.

### Trip Summary

Component:

`TripSummaryCard`

Display:

- Trip date.
- Start time.
- End time.
- Recorded duration.
- Recorded distance.
- Average and maximum speed when available.
- Trip status.

### Trip Route

Component:

`TripRouteMap`

Display the recorded route, starting location, ending location, and available route controls.

### Odometer Summary

Component:

`TripOdometerSummaryCard`

Display:

- Start odometer.
- End odometer.
- Distance applied to the odometer.
- Odometer reading source.

### Fuel Summary

Component:

`TripFuelSummaryCard`

Display:

- Initial fuel percentage.
- Final fuel percentage.
- Initial fuel volume when available.
- Final fuel volume when available.
- Fuel consumed.
- Average fuel consumption.
- Calculation method.
- Data reliability.

### Data Completeness

Component:

`TripDataCompletenessIndicator`

Display:

- Recording completion status.
- Trip termination reason.
- GNSS availability.
- Fuel data availability.
- Synchronization status.

Reuse existing cards, icons, design tokens, semantic colors, and visual patterns.

Preserve the current application color palette and accent color.

## 14. Extend Existing Trip Data Models

Analyze the existing trip data model before introducing additional fields.

Support the following information where necessary:

- tripId.
- vehicleId.
- startTime.
- endTime.
- duration.
- tripDistance.
- startOdometer.
- endOdometer.
- odometerSource.
- startFuelLevel.
- endFuelLevel.
- startFuelVolume.
- endFuelVolume.
- fuelConsumedLiters.
- averageFuelConsumption.
- fuelCalculationMethod.
- routePoints or routeReference.
- startLocation.
- endLocation.
- locationSource.
- terminationReason.
- dataCompleteness.
- tripStatus.
- syncStatus.
- createdAt.
- updatedAt.

These identifiers are proposed and must be adapted to existing models and naming conventions.

Reuse equivalent existing fields.

Do not create duplicate trip entities.

Maintain backward compatibility with historical trip records.

Do not fabricate historical routes, mileage readings, or fuel consumption information for previously recorded trips.

Preserve all existing records even when newly introduced fields are unavailable.

## 15. Backend and Existing API Integration

Thoroughly analyze existing APIs responsible for:

- Trip creation.
- Trip updates.
- Trip completion.
- Trip persistence.
- Trip History.
- Trip Details.
- Vehicle odometer updates.
- Vehicle synchronization.
- Historical vehicle telemetry.
- Fuel consumption data.

The highest priority is to reuse existing API endpoints.

Extend existing integration where the current API contract supports the required functionality.

Do not introduce duplicate endpoints unnecessarily.

If additional Backend functionality is required, create:

`TRIP_ROUTE_AND_TELEMETRY_BACKEND_REQUIREMENTS.md`

The document must include:

- Existing API endpoints analyzed.
- Endpoints that can be reused.
- Identified API limitations.
- Required data model extensions.
- Route point storage requirements.
- Geographical route persistence.
- Start and end odometer requirements.
- Fuel telemetry persistence.
- Partial trip finalization.
- Request and response examples.
- Batch synchronization.
- Trip idempotency.
- Odometer update idempotency.
- Offline synchronization.
- Concurrent update handling.
- Route compression when appropriate.
- Pagination.
- Authentication and authorization.
- Vehicle and trip ownership validation.
- Location privacy requirements.
- Backward compatibility.
- Error handling.
- Required Backend tests.

Do not create a separate Backend within the application.

Do not modify the independent Backend project or database without explicit approval.

Document additional Backend requirements for the responsible Backend developer.

Do not claim complete server-side support for capabilities that are not implemented.

## 16. Offline Recording and Data Recovery

Trip recording must continue without internet connectivity while valid device or approved location telemetry remains available.

Incrementally persist:

- Route points.
- Accumulated trip distance.
- Odometer references.
- Fuel telemetry.
- Trip start timestamp.
- Latest valid telemetry timestamp.
- Active trip state.

Reuse existing local storage and offline synchronization mechanisms.

Automatically synchronize eligible pending records when connectivity returns.

Prevent:

- Lost trips.
- Lost route points.
- Duplicate trips.
- Duplicate location records.
- Duplicate odometer updates.
- Cross-vehicle data contamination.
- Older information silently overwriting newer reliable information.

Recover persisted trip sessions after unexpected application termination.

Do not rely exclusively on in-memory state for active trip persistence.

Ensure finalization and synchronization are idempotent and crash-safe.

## 17. Location Privacy and Security

Geographical route histories are sensitive personal information.

Implement appropriate protections, including:

- Strict user and vehicle data isolation.
- Trip ownership validation.
- Appropriate location permissions.
- Clear user consent and location tracking controls.
- Secure local storage and transmission.
- No unnecessary location collection outside active trips.
- No unnecessary location sharing with AI services.
- Compatibility with existing privacy and data deletion mechanisms.

Do not expose geographical coordinates or private route histories in unsecured debug logs.

Reuse existing authentication and authorization services.

## 18. Relocate Page Notes and Operational Policies

Remove static explanatory notes, operational descriptions, and policy text currently displayed at the bottom of relevant application pages.

Relocate this information into a dedicated contextual information button in each relevant screen's top application bar.

Proposed component:

`PageInformationButton`

### Placement

Position the button on the left side of the top application bar in Arabic RTL layouts.

Mirror the placement appropriately for English LTR layouts while respecting the existing navigation structure.

Use a recognizable information or circled exclamation icon.

The icon must not be visually confused with critical vehicle fault indicators.

### Behavior

When pressed, open an organized dialog or bottom sheet containing the current page's relevant explanatory information.

Proposed component:

`PageInformationSheet`

### Content

Include applicable existing information, such as:

- Feature operating instructions.
- Operational policies.
- Usage notes.
- Data availability conditions.
- Data accuracy limitations.
- Connection requirements.
- GNSS requirements.
- Distance calculation explanations.
- Fuel consumption calculation explanations.
- Permission information.
- Non-critical explanatory notices.
- Existing page-specific documentation.

Preserve the meaning and completeness of all relocated content.

Do not delete existing explanatory information.

Each information sheet must display content specific to its associated page.

Do not display unrelated global policies inside every information sheet.

## 19. Apply the Contextual Information System Across Relevant Screens

Audit the entire application to identify pages that currently contain static notes, operating policies, or explanatory content at the bottom.

Include relevant screens such as:

- Trips.
- Trip Details.
- Live Data.
- Diagnostics.
- Faults.
- Vehicle Health.
- Vehicle Health Baseline.
- Maintenance Center.
- Reports.
- Connection Management.
- AI Vehicle Assistant.
- Other existing tool screens.

Create or reuse a centralized, reusable contextual information component.

Do not create separate inconsistent dialog implementations for every screen.

Use a page-specific configuration or content registry where appropriate.

### Critical Exceptions

Do not hide:

- Critical vehicle warnings.
- Serious diagnostic faults.
- Connection failure messages.
- Actual operational errors.
- Safety-critical information.
- Mandatory consent requirements.
- Information requiring immediate user action.

Such information must remain visible in its appropriate context.

Only relocate explanatory notes and operational policies that do not require immediate attention.

## 20. Information Button UI/UX Requirements

The contextual information components must provide:

- Professional and consistent design.
- Recognizable information iconography.
- Accessible independent touch targets.
- Appropriate spacing and alignment.
- Existing theme and accent color integration.
- Smooth opening and closing animations.
- Support for long explanatory content.
- Vertical scrolling.
- Clear section headings.
- Arabic RTL support.
- English LTR support.
- Light Mode support.
- Dark Mode support.
- Reduced Motion compatibility.
- Screen reader accessibility.

Do not add unnecessary information buttons to pages without relevant explanatory content.

Preserve existing top application bar functionality and navigation controls.

## 21. Mandatory Component and Service Naming

Use the following proposed technical identifiers where equivalent implementations do not already exist:

| Identifier | Responsibility |
|---|---|
| TripRouteTrackingService | Centralized geographical route tracking |
| FreematicsGNSSService | Freematics location telemetry integration |
| TripLocationPoint | Recorded geographical location model |
| TripRouteStorage | Persistent route point storage |
| TripRouteMap | Recorded route map |
| TripStartMarker | Trip starting location marker |
| TripEndMarker | Trip ending location marker |
| ViewTripRouteButton | Open recorded trip route |
| FitTripRouteButton | Fit complete route within map viewport |
| TripSummaryCard | General trip information |
| TripOdometerSummaryCard | Start and end odometer information |
| TripFuelSummaryCard | Trip fuel information |
| TripFuelConsumptionCalculator | Validated fuel consumption calculation |
| TripFinalizationHandler | Centralized trip completion processing |
| TripDisconnectHandler | Device disconnection handling |
| TripTerminationReason | Recorded trip termination classification |
| TripDataCompletenessIndicator | Telemetry completeness and availability |
| TripSyncStatusIndicator | Trip synchronization status |
| PageInformationButton | Contextual page information action |
| PageInformationSheet | Reusable contextual information interface |
| PageOperationPolicyContent | Page-specific operational information |

Adapt these identifiers to existing project naming conventions.

Reuse existing equivalent components and services.

Do not unnecessarily rename existing implementations.

Update:

`UI_COMPONENT_REGISTRY.md`

Document actual technical identifiers, source file paths, responsibilities, associated services, data sources, and component relationships.

Use text-based documentation only.

## 22. Mandatory Development Rules

- Analyze the existing project before making modifications.
- Use all relevant available skills and development resources.
- Do not make random or unjustified changes.
- Do not delete existing files or functionality without explicit approval.
- Do not duplicate components, services, or business logic.
- Reuse the existing trip management system.
- Reuse the existing odometer synchronization system.
- Reuse centralized Live Data services.
- Reuse existing APIs whenever possible.
- Preserve all historical trip records.
- Preserve the current home screen and vehicle card.
- Preserve the Maintenance Center.
- Preserve existing notification services.
- Preserve the existing AI Vehicle Assistant.
- Preserve Bluetooth and OBD communication.
- Preserve automatic diagnostic scanning.
- Preserve continuous vehicle monitoring.
- Preserve existing Backend integrations.
- Do not modify firmware unless technically necessary.
- Do not flash firmware without explicit approval.
- Preserve existing uncommitted project changes.
- Preserve the existing visual identity and accent color system.
- Maintain strict vehicle-specific data isolation.
- Maintain clean, modular, secure, and maintainable code.
- Maintain application performance and stability.

## 23. Mandatory Emulator Testing and Functional Verification

After completing the implementation, build and launch the application on an available emulator or simulator.

Perform actual functional testing and direct visual inspection.

Test scenarios must include:

### Route Tracking

- Starting a new trip.
- Recording valid route points.
- Incremental route persistence.
- Displaying the recorded route.
- Displaying start and end markers.
- Missing GNSS data.
- GNSS signal loss during an active trip.
- Invalid location points.
- Duplicate location points.
- Long trip recording.
- Approved alternative location sources.

### Odometer

- Recording the start odometer.
- Calculating the end odometer.
- Manual reference readings.
- Missing initial odometer values.
- Automatic vehicle odometer updates.
- Prevention of duplicate mileage application.
- Integration with existing maintenance calculations.

### Fuel

- Recording initial fuel level.
- Recording final fuel level.
- Fuel consumption calculations.
- Unsupported fuel sensors.
- Missing fuel data.
- Refueling during a trip.
- Estimated fuel consumption classification.
- Connection loss before the final fuel sample.

### Trip Finalization

- Normal trip completion.
- Physical device disconnection simulation.
- Temporary Bluetooth interruption.
- Confirmed Bluetooth connection loss.
- ECU communication loss.
- Partial trip finalization.
- Duplicate finalization events.
- Unexpected application termination.
- Active trip recovery.
- Offline recording.
- Synchronization after internet connectivity returns.

### User Interface

- Trip Details layout.
- Route map interaction.
- Odometer summary.
- Fuel summary.
- Trip termination information.
- Contextual information buttons.
- Page-specific operational policies.
- Preservation of critical warnings.
- Arabic RTL.
- English LTR.
- Light Mode.
- Dark Mode.
- Responsive layout.
- Existing application regression testing.

Run applicable build, linting, type-checking, unit tests, and integration tests.

Fix discovered issues and repeat relevant tests.

Clearly distinguish simulated telemetry tests from tests involving a physical Freematics device and a real vehicle.

Do not claim successful GNSS reception, Bluetooth hardware testing, or real vehicle communication unless those tests have actually been performed.

Document unavailable testing capabilities and remaining limitations.

## 24. Strict Image and Video Production Restrictions

Do not generate, capture, or produce any visual presentation materials.

The following activities are prohibited:

- Image generation.
- External visual mockups.
- Screenshots.
- Annotated screenshots.
- Emulator screenshots.
- Screen recordings.
- Demonstration videos.
- Animation demonstration recordings.

Focus exclusively on actual implementation, data accuracy, UI/UX quality, code quality, security, performance, stability, and testing.

Perform direct visual inspection inside the emulator without capturing screenshots or recording videos.

These restrictions do not prohibit existing in-app images, icons, map rendering, or interactive animations.

## 25. Final Deliverables

Provide a comprehensive text-only implementation report containing:

- Existing trip management analysis.
- Freematics GNSS capability findings.
- Current firmware investigation results.
- Actual location telemetry integration method.
- Route recording and storage architecture.
- Start and end odometer implementation.
- Fuel consumption calculation strategy.
- Trip disconnection and finalization workflow.
- Duplicate mileage prevention strategy.
- Reused API endpoints.
- Additional Backend requirements, if applicable.
- Pages whose notes and policies were relocated.
- Modified files.
- Newly created files.
- Reused services and components.
- Technical identifiers.
- Executed test results.
- Remaining technical limitations.
- Unresolved issues.

Create or update:

- `TRIP_ROUTE_AND_TELEMETRY_IMPLEMENTATION.md`
- `UI_COMPONENT_REGISTRY.md`
- `CHANGELOG.md`
- `TEST_REPORT.md`

Create only when required:

- `TRIP_ROUTE_AND_TELEMETRY_BACKEND_REQUIREMENTS.md`
- `FIRMWARE_MODIFICATIONS.md`

## Final Execution Instructions

Begin by thoroughly analyzing the existing DriveScope application, trip management architecture, odometer synchronization, Live Data collection, Bluetooth communication, firmware, GNSS capabilities, and Backend API integrations.

Verify whether the actual Freematics ONE+ Model B firmware exposes location telemetry to the application.

Implement geographical trip route recording and persistent route visualization.

Record and preserve the vehicle's odometer at both the beginning and end of every trip.

Record available initial fuel level, final fuel level, and consumed fuel using validated calculation methods.

Automatically finalize and preserve recorded trips when confirmed device disconnection or communication loss occurs, even when the recorded journey is partial.

Integrate trip finalization with the existing odometer synchronization and maintenance services.

Relocate existing explanatory notes and operational policies from the bottom of relevant application screens into reusable contextual information buttons within their top application bars.

Reuse existing components, services, APIs, and business logic.

Use the full extent of your available technical and creative capabilities.

Do not introduce duplicate implementations or unnecessary architectural changes.

Do not stop at analysis, planning, or recommendations.

Proceed with actual implementation, emulator execution, functional testing, visual inspection, bug fixing, and text-based documentation.

Do not generate images, capture screenshots, or record videos.

Start implementation now.
