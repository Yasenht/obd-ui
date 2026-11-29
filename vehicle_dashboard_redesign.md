# Main Dashboard Redesign – Vehicle Diagnostics Application

I want you to completely redesign the application's main dashboard while preserving the existing project architecture, core functionality, Bluetooth communication system, database, and existing APIs.

Implement the following requirements carefully and ensure that all changes are fully integrated into the existing project.

## 1. Analyze the Existing Project

Before making any changes:

- Analyze the existing project structure and understand how the application works.
- Review the current main dashboard and its components.
- Review the Bluetooth connection and communication system.
- Review the database structure and vehicle-related tables.
- Review all existing APIs, services, controllers, and state management mechanisms.
- Identify reusable components and services.
- Avoid code duplication and unnecessary architectural changes.
- Follow the existing coding standards and project conventions.

## 2. Move the Existing Dashboard to a New Page

- Create a new page named **"مؤقت" (Temporary)**.
- Move all existing main dashboard content to this new page.
- Preserve the existing design, functionality, components, and business logic.
- Make the new page accessible through the application's existing navigation system.
- Do not delete or break any existing functionality during the migration.
- Rebuild the main dashboard according to the requirements below.

## 3. Welcome Section

Keep the existing welcome section at the top of the new main dashboard.

- Do not modify the existing welcome message.
- Do not change its design, styling, layout, or behavior.
- Preserve all existing dynamic data and functionality associated with this section.

## 4. Bluetooth Connection Section

Keep the existing Bluetooth connection section directly below the welcome section.

- Do not modify the current Bluetooth connection UI.
- Do not change the existing connection or communication logic.
- Reuse the existing Bluetooth services, methods, and state management.
- Always rely on the actual Bluetooth connection status rather than a simulated UI state.
- Continuously monitor connection and disconnection events.
- Ensure that the Bluetooth connection state remains consistent throughout the application.

## 5. Vehicle Information Card

Create a new vehicle information card directly below the Bluetooth connection section.

The card must have a modern, clean, professional, and responsive design that matches the application's existing visual identity.

### Card Components

The card must contain:

- A medium-sized vehicle image that is neither too large nor too small.
- Vehicle manufacturer (Make).
- Vehicle model (Model).
- Manufacturing year (Year).
- Vehicle nickname (Vehicle Nickname).
- A button to select or change the vehicle.

### Card Layout

- Position the vehicle image on one side of the card.
- Display the vehicle information next to the image.
- Position the vehicle selection button alongside the vehicle information in a clean and accessible layout.
- Maintain proper spacing, alignment, and visual hierarchy.
- Ensure the card adapts correctly to different screen sizes.
- Avoid overcrowding the card with unnecessary elements.

### Default State

When no vehicle has been selected:

- Display a default vehicle placeholder image.
- Display the message "No vehicle selected."
- Display a "Select Vehicle" button.
- Disable the vehicle selection button until a successful Bluetooth connection has been established.
- Clearly communicate why the button is disabled.

## 6. Vehicle Selection Bottom Sheet

When the user presses the "Select Vehicle" or "Change Vehicle" button, open a bottom sheet from the bottom of the screen.

### Bottom Sheet Components

The bottom sheet must contain:

- A clear title: "Select Vehicle."
- A search input field.
- A list of vehicles stored in the existing database.
- A scrollable results area.
- A close or dismiss button.
- Loading, error, and empty states.

### Vehicle Search Functionality

The search functionality must support searching by:

- Vehicle manufacturer (Make).
- Vehicle model (Model).
- Vehicle nickname.
- Vehicle Identification Number (VIN).

### Search Requirements

- Retrieve vehicle data from the actual database using the existing APIs and services.
- Support partial text matching.
- Update search results dynamically as the user types.
- Implement debouncing where necessary to prevent excessive API requests.
- Handle loading and network errors appropriately.
- Do not use mock or hardcoded vehicle records.

### Search Results

Each vehicle displayed in the search results must include:

- Manufacturer.
- Model.
- Manufacturing year.
- Vehicle nickname.
- VIN.

The search results must have a clean, readable, and selectable layout.

### Vehicle Selection Behavior

When the user selects a vehicle:

1. Close the bottom sheet.
2. Update the vehicle information card immediately.
3. Set the selected vehicle as the Active Vehicle.
4. Retrieve the corresponding vehicle image using the vehicle image API.
5. Associate all subsequent diagnostic operations with the selected vehicle.
6. Enable the available diagnostic features only after verifying that the Bluetooth connection is still active.

## 7. Vehicle Image API Integration

After selecting a vehicle, retrieve its image using an external Vehicle Image API that I will provide.

The API requires the following vehicle information:

- Make: Vehicle manufacturer.
- Model: Vehicle model.
- Year: Manufacturing year.

### API Integration Requirements

- Review the provided API documentation before implementing the integration.
- Send the selected vehicle's Make, Model, and Year to the API.
- Display the returned vehicle image inside the vehicle information card.
- Display a loading indicator while retrieving the image.
- Use a default placeholder image if the API fails or no image is available.
- Maintain the original image aspect ratio.
- Avoid stretching or distorting the vehicle image.
- Implement image caching where appropriate to reduce unnecessary API requests.
- Automatically retrieve the correct image whenever the selected vehicle changes.
- Prevent outdated API responses from displaying an image belonging to a previously selected vehicle.
- Handle API errors, timeouts, and invalid responses gracefully.

### Vehicle Image API Documentation

[INSERT VEHICLE IMAGE API URL, DOCUMENTATION, AND REQUIRED CONFIGURATION HERE]

Do not invent API endpoints, authentication credentials, request parameters, or response structures.

If the API documentation has not been provided yet, prepare the necessary integration layer without preventing the rest of the application from functioning.

## 8. Add New Vehicle

When the vehicle search returns no matching results, display an appropriate empty state containing:

- A message: "No matching vehicles found."
- An "Add New Vehicle" button.

The button should only appear when the search has successfully completed and no matching vehicles exist, rather than when an API request fails.

### Add Vehicle Form

When the user presses the "Add New Vehicle" button, open a vehicle creation interface containing the following fields:

- Vehicle manufacturer (Make).
- Vehicle model (Model).
- Manufacturing year (Year).
- Vehicle nickname (Vehicle Nickname).
- Vehicle Identification Number (VIN).

### Validation and Database Requirements

- Validate all required fields before submission.
- Validate the manufacturing year.
- Validate the VIN according to the existing project's validation rules.
- Prevent duplicate vehicle records with the same VIN.
- Use the existing vehicle creation APIs and database services.
- Store the new vehicle permanently in the actual database.
- Display a loading indicator during the saving process.
- Prevent duplicate submissions.
- Handle validation, network, and database errors appropriately.
- Display clear success and error messages.
- Do not consider the vehicle successfully created until the database operation has been confirmed.

### After Successful Vehicle Creation

- Automatically select the newly created vehicle.
- Set it as the Active Vehicle.
- Close the vehicle creation interface.
- Update the vehicle information card.
- Retrieve the vehicle image using the Vehicle Image API.
- Enable diagnostic functionality only if the Bluetooth connection is still active.

## 9. Modify the Live Data Section

Preserve the existing Live Data section, including its visual design, data retrieval mechanism, and update behavior.

However, remove the following parameters from the main dashboard:

- Long-Term Fuel Trim (LTFT).
- Short-Term Fuel Trim (STFT).
- Total Fuel Trim (Sum).

The Live Data section must display exactly four parameters:

| Parameter | Unit |
|---|---|
| Vehicle Speed | km/h |
| Coolant Temperature | °C |
| Battery Voltage | V |
| Engine Speed | RPM |

### Live Data Requirements

- Rearrange the remaining four parameters into a balanced and organized layout.
- Preserve the existing visual design as much as possible.
- Reuse the existing Live Data components and services.
- Retrieve actual vehicle data using the existing APIs and diagnostic communication services.
- Do not display randomly generated, simulated, or hardcoded values as real vehicle data.
- Display an appropriate unavailable state when a parameter cannot be retrieved.
- Do not start Live Data polling until both mandatory preconditions have been satisfied.
- Immediately stop Live Data polling when the Bluetooth connection is lost.
- Prevent stale values from being presented as current vehicle readings.

Removing parameters from the main dashboard must not delete their underlying functionality if they are used elsewhere in the application.

## 10. Modify the Quick Scan Section

Preserve the existing Quick Scan section, including its current design and remaining functionality.

Remove the following two buttons from the main dashboard:

- VIN button.
- Live Data button.

### Requirements

- Keep all other existing Quick Scan buttons and functionality unchanged.
- Rearrange the remaining buttons into a clean and balanced layout.
- Avoid unnecessary empty spaces after removing the buttons.
- Preserve the underlying VIN and Live Data services because they may be used by other pages.
- Do not remove associated APIs, methods, or diagnostic commands unless they are confirmed to be unused.
- Apply the mandatory diagnostic preconditions to all remaining Quick Scan actions.

## 11. Mandatory Preconditions for Diagnostic Operations

**This is a critical and non-negotiable requirement.**

No vehicle scan, diagnostic operation, Live Data request, vehicle data reading, or diagnostic command may be executed unless both of the following conditions are satisfied:

1. An actual, active Bluetooth connection to the diagnostic device has been established.
2. A valid vehicle has been selected and assigned as the Active Vehicle.

The required workflow must be:

**Connect to Bluetooth → Select Vehicle → Enable Diagnostic Operations**

### State 1: Bluetooth Disconnected

When the diagnostic device is not connected:

- Disable vehicle selection.
- Disable vehicle search and creation from the main dashboard.
- Disable all diagnostic and scanning functionality.
- Disable Live Data requests.
- Stop any active Live Data polling.
- Prevent diagnostic commands from being sent to the device.
- Display a clear message instructing the user to connect to the diagnostic device first.

Bluetooth connection and initialization operations required to establish the connection must remain available.

### State 2: Bluetooth Connected, No Vehicle Selected

When the Bluetooth connection is active but no vehicle has been selected:

- Enable the vehicle selection button.
- Allow the user to search for existing vehicles.
- Allow the user to add a new vehicle.
- Keep all scanning and diagnostic operations disabled.
- Keep Live Data polling disabled.
- Prevent vehicle diagnostic commands from being sent.
- Display a clear message instructing the user to select a vehicle first.

### State 3: Bluetooth Connected and Vehicle Selected

When both mandatory conditions are satisfied:

- Enable the available diagnostic operations.
- Enable Quick Scan functionality.
- Enable Live Data polling.
- Allow the required diagnostic commands to be sent to the connected device.
- Associate diagnostic operations and results with the selected Active Vehicle.
- Use the selected vehicle's identifier whenever required by existing APIs.

### State 4: Bluetooth Disconnection During an Operation

If the Bluetooth connection is lost during a diagnostic operation:

- Safely stop or cancel ongoing diagnostic operations where possible.
- Immediately stop Live Data polling.
- Cancel pending diagnostic requests where supported.
- Prevent new diagnostic commands from being sent.
- Immediately disable diagnostic and scanning functionality.
- Display a clear Bluetooth disconnection message.
- Prevent incomplete diagnostic results from being treated as successful results.
- Do not automatically resume interrupted operations without revalidating the required conditions.

### Centralized Diagnostic Guard

Do not rely exclusively on disabling buttons in the user interface.

Implement or reuse a centralized validation mechanism (Centralized Guard) that checks the following conditions before every diagnostic operation:

- Bluetooth connection is active.
- A valid Active Vehicle exists.

Apply this validation across:

- User interface components.
- Business logic.
- Controllers and state management.
- Diagnostic services.
- API request handlers where applicable.
- Bluetooth diagnostic command execution.
- Live Data polling.
- Quick Scan operations.
- The new Temporary page.
- Other diagnostic entry points within the application.

The user must not be able to bypass these requirements through navigation, direct method calls, or alternative diagnostic interfaces.

Ensure that the validation mechanism does not interfere with the Bluetooth connection process itself or the vehicle selection process required to satisfy the preconditions.

## 12. Existing API and Service Integration

Use the existing APIs and services whenever the application needs to retrieve, create, update, or process data.

### Requirements

- Review all existing API endpoints before implementing new functionality.
- Reuse existing vehicle management APIs.
- Reuse existing vehicle search and creation services.
- Reuse existing diagnostic APIs.
- Reuse existing Live Data services.
- Reuse existing Bluetooth communication services.
- Do not create duplicate APIs or services when equivalent functionality already exists.
- Do not invent endpoints or response structures.
- Do not use mock data as a substitute for actual API responses.
- Preserve existing authentication and authorization mechanisms.
- Maintain compatibility with existing API request and response formats.
- Handle loading, errors, timeouts, and unavailable data appropriately.
- Avoid unnecessary network requests.
- Do not modify the database schema unless absolutely necessary.
- Preserve all existing database records.
- If a required API is missing, identify the missing functionality and document it clearly.

## 13. Final Main Dashboard Structure

The new main dashboard must follow this exact vertical order:

1. Existing Welcome Section — unchanged.
2. Existing Bluetooth Connection Section — unchanged.
3. New Vehicle Information Card.
4. Live Data Section — exactly four parameters.
5. Quick Scan Section — without the VIN and Live Data buttons.

All other content from the original dashboard must remain available on the newly created Temporary page.

Do not add unrelated sections or unnecessary features to the new main dashboard.

## 14. UI/UX Design Requirements

The redesigned dashboard must provide a professional, modern, clean, and intuitive user experience.

### Design Guidelines

- Maintain the application's existing visual identity.
- Preserve the existing color palette, typography, and design system.
- Use consistent spacing, padding, margins, and border radii.
- Maintain a clear visual hierarchy.
- Use responsive layouts that adapt to different screen sizes.
- Avoid oversized images and unnecessary visual elements.
- Ensure that all text remains readable.
- Support Arabic RTL layouts where applicable.
- Preserve existing localization functionality.
- Support Light Mode and Dark Mode if already available.
- Maintain consistent component styling.
- Display appropriate loading, error, empty, and disabled states.
- Clearly communicate why unavailable actions are disabled.
- Avoid excessive animations and unnecessary visual effects.
- Maintain smooth navigation and application performance.

## 15. State Management and Performance

- Use the existing state management architecture.
- Maintain a consistent source of truth for Bluetooth connection status.
- Maintain a consistent source of truth for the Active Vehicle.
- Ensure that all diagnostic components respond correctly to changes in connection status and vehicle selection.
- Prevent duplicate Live Data polling processes.
- Properly dispose of timers, subscriptions, listeners, and pending requests when necessary.
- Prevent memory leaks and unnecessary component rebuilds.
- Prevent outdated asynchronous responses from overriding current vehicle information.
- Ensure that switching vehicles does not associate diagnostic results with the wrong vehicle.
- Revalidate all mandatory preconditions before starting new diagnostic operations.
- Preserve application responsiveness and performance.

## 16. Testing and Acceptance Criteria

After implementing the changes, verify the following scenarios:

### Dashboard and Navigation

- The new main dashboard displays all required sections in the correct order.
- The existing welcome section remains unchanged.
- The existing Bluetooth connection section remains unchanged.
- The Temporary page contains all original dashboard content.
- Existing navigation works correctly.
- Other application pages remain unaffected.

### Bluetooth and Diagnostic Preconditions

- Opening the application without a Bluetooth connection.
- Attempting to select a vehicle without a Bluetooth connection.
- Attempting to start a diagnostic operation without a Bluetooth connection.
- Connecting to Bluetooth without selecting a vehicle.
- Attempting to start a diagnostic operation without selecting a vehicle.
- Connecting to Bluetooth and selecting a valid vehicle.
- Successfully executing diagnostic operations after satisfying both conditions.
- Disconnecting Bluetooth during a diagnostic operation.
- Disconnecting Bluetooth during Live Data polling.
- Reconnecting Bluetooth and revalidating the required conditions.
- Attempting to bypass the diagnostic guard from another page.

### Vehicle Management

- Searching by vehicle manufacturer.
- Searching by vehicle model.
- Searching by vehicle nickname.
- Searching by VIN.
- Searching using partial text.
- Searching for a vehicle that does not exist.
- Displaying the Add New Vehicle button when no matching results are found.
- Creating and permanently saving a new vehicle.
- Preventing duplicate VIN records.
- Handling vehicle creation errors.
- Selecting an existing vehicle.
- Automatically selecting a newly created vehicle.
- Changing the Active Vehicle.
- Updating the vehicle information card correctly.

### Vehicle Image API

- Successfully retrieving a vehicle image.
- Displaying a loading state.
- Handling API errors.
- Handling unavailable images.
- Displaying the fallback image.
- Retrieving the correct image after changing vehicles.
- Preventing outdated image responses from overriding the current image.

### Live Data and Quick Scan

- Displaying exactly four Live Data parameters.
- Confirming that LTFT, STFT, and Total Fuel Trim are removed from the main dashboard.
- Confirming that VIN and Live Data buttons are removed from the Quick Scan section.
- Confirming that the remaining Quick Scan functions work correctly.
- Retrieving actual Live Data values.
- Preventing Live Data polling before satisfying both mandatory conditions.
- Stopping Live Data polling when Bluetooth disconnects.
- Confirming that removed dashboard functionality remains available wherever it is required elsewhere in the application.

## 17. Implementation Instructions

- Implement all required changes directly within the existing project.
- Do not provide only explanations, pseudocode, or isolated code examples.
- Follow the existing framework, programming language, architecture, and coding conventions.
- Do not rebuild the entire application from scratch.
- Do not introduce unnecessary dependencies.
- Do not modify unrelated functionality.
- Do not delete existing services, APIs, or components that are used elsewhere.
- Preserve backward compatibility wherever possible.
- Use reusable, modular, and maintainable components.
- Follow clean code principles and separation of concerns.
- Ensure that all new components are fully integrated with the existing application.
- Ensure that the application builds and runs successfully.
- Run the available tests, static analysis, and linting tools.
- Resolve any errors introduced by the implementation.
- Do not claim that a feature is complete unless it has actually been implemented and verified.

## 18. Final Implementation Report

After completing the implementation, provide a concise technical report containing:

- Summary of the implemented changes.
- List of newly created files.
- List of modified files.
- List of newly created components.
- Existing components and services that were reused.
- APIs and database services used.
- Vehicle Image API integration details.
- Vehicle selection and Active Vehicle management details.
- Explanation of the centralized diagnostic guard.
- Explanation of Bluetooth disconnection handling.
- Live Data changes.
- Quick Scan changes.
- Test results.
- Build and validation results.
- Any remaining issues, missing APIs, limitations, or incomplete requirements, including the reasons.

## Final Objective

Deliver a fully functional, professional, modern, and reliable main dashboard for the vehicle diagnostics application.

The application must enforce the following workflow at all times:

**Step 1:** Establish an actual Bluetooth connection with the diagnostic device.

**Step 2:** Select an existing vehicle or create a new vehicle and assign it as the Active Vehicle.

**Step 3:** Retrieve and display the selected vehicle's information and image.

**Step 4:** Enable Live Data, Quick Scan, and other diagnostic operations.

Under no circumstances should any vehicle diagnostic operation be executed before both mandatory preconditions have been satisfied.

Preserve the existing application's functionality, use the actual database and existing APIs, and ensure that the redesigned dashboard is fully integrated, stable, maintainable, and production-ready.
