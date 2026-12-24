# DriveScope — Interactive Vehicle Overview Carousel and Home Screen Enhancement

## 1. Main Objective

Improve the section located directly below the vehicle card on the DriveScope home screen by implementing a professional interactive carousel containing three horizontally swipeable pages.

The new section must provide an exceptional user experience, professional visual design, smooth animations, and complete consistency with the application's existing visual identity and color palette.

Do not make random or unjustified modifications.

Begin by thoroughly analyzing the existing project, understanding its architecture, components, services, and functionality before implementing any changes.

Use all relevant available skills, tools, MCP servers, UI/UX design capabilities, interaction design techniques, animation tools, and development resources to achieve the highest possible quality.

## 2. Interactive Vehicle Overview Carousel

Create a new section directly below the existing vehicle card named:

`VehicleOverviewCarousel`

This section must contain three pages that users can navigate between by swiping horizontally in either direction.

### Design and Interaction Requirements

- Smooth horizontal swipe gestures.
- Automatic page snapping after swipe completion.
- Animated page indicators.
- Professional page transition animations.
- Refined and meaningful interaction effects.
- Consistent spacing, rounded corners, borders, and shadows.
- Preservation of the existing application color palette.
- Arabic RTL and English LTR support.
- Light Mode and Dark Mode compatibility.
- Proper handling of horizontal and vertical scroll gestures.
- No automatic page rotation without user interaction.
- Smooth rendering without negatively affecting live vehicle monitoring.

The carousel must contain the following three pages in the specified order.

## 3. Page One — Favorite Live Data Gauges

Component name:

`FavoriteLiveGaugesPage`

Display all sensors and gauges that the user has marked as favorites using the star icon in the existing Live Data screen.

### Requirements

- Retrieve favorite sensors from the existing favorites system.
- Display favorite sensors as interactive digital gauges.
- Reuse the gauge designs already available in the Live Data screen.
- Display the sensor name, current reading, and measurement unit.
- Update sensor readings automatically in real time.
- Animate gauge value changes smoothly.
- Display sensor status using the existing semantic color and status systems.
- Automatically update the displayed gauges when sensors are added to or removed from favorites.
- Use a responsive layout that accommodates different numbers of favorite sensors.
- Provide a professionally designed empty state when no favorite sensors have been selected.
- Provide an appropriate action to open the Live Data screen and select favorite sensors.

### Data Collection Requirements

Reuse the existing centralized Live Data service and state management architecture.

Do not create:

- A duplicate sensor collection service.
- Additional OBD polling timers.
- Duplicate Bluetooth subscriptions.
- Duplicate sensor data requests.
- Independent Live Data state management.

Opening the home screen must not trigger redundant OBD requests or interfere with continuous vehicle monitoring.

The gauges must consume sensor data that is already being collected automatically by the existing centralized monitoring service.

When vehicle communication is unavailable, clearly distinguish between unavailable readings, stale readings, and historical readings.

Never represent outdated sensor readings as live data.

## 4. Page Two — Vehicle Health Status

Component name:

`VehicleHealthStatusPage`

Move or reuse the existing Vehicle Health Status section so that it becomes the second page of the interactive carousel.

### Mandatory Requirements

- Preserve the existing Vehicle Health Status design exactly as it currently appears.
- Preserve its existing colors, icons, indicators, and visual identity.
- Preserve all displayed information.
- Preserve the existing vehicle health calculation logic.
- Preserve all existing functionality and interactions.
- Do not redesign this section from scratch.
- Do not duplicate the existing vehicle health assessment logic.

Only make necessary sizing and spacing adjustments to ensure compatibility with the new carousel container.

The section must continue displaying the actual health status of the currently selected vehicle using the existing services and data sources.

## 5. Page Three — Maintenance Center Overview

Component name:

`MaintenanceOverviewPage`

Create a professional maintenance overview page using information from the existing Maintenance Center.

Organize the displayed maintenance information into three primary categories.

### Overdue Maintenance

Component name:

`OverdueMaintenanceSummary`

Display maintenance items that have exceeded their scheduled date or mileage interval.

Clearly highlight maintenance items that require attention.

### Upcoming Maintenance

Component name:

`UpcomingMaintenanceSummary`

Display maintenance items approaching their scheduled maintenance date or mileage interval.

Include remaining mileage or remaining time when reliable information is available.

### Healthy Maintenance

Component name:

`HealthyMaintenanceSummary`

Display maintenance items that are still within their recommended maintenance intervals and do not currently require action.

### Maintenance Display Requirements

- Use actual information from the existing Maintenance Center.
- Reuse the existing maintenance status classification system.
- Display the number of maintenance items in each category.
- Display important maintenance items using a compact and organized layout.
- Prioritize overdue maintenance, followed by upcoming maintenance.
- Reuse existing semantic colors and icons.
- Display progress indicators when supported by reliable data.
- Automatically synchronize displayed information with changes made in the Maintenance Center.
- Do not independently recalculate maintenance status using duplicate business logic.
- Do not display fabricated maintenance records.
- Provide appropriate empty and insufficient-data states.

Missing maintenance information must not automatically be classified as healthy.

### View More Button

Add a button at the bottom of the maintenance overview page named:

`ViewMoreMaintenanceButton`

English label: View More.

Arabic label: عرض المزيد.

When pressed, the button must navigate directly to the existing Maintenance Center.

Do not create a separate maintenance page or duplicate existing maintenance functionality.

## 6. Remove Unnecessary Home Screen Buttons

Remove the following buttons from the home screen:

- Connection Details button.
- Scan button.

This requirement applies exclusively to their visual presence on the home screen.

Do not remove or modify their underlying functionality unnecessarily.

Preserve:

- Connection management functionality.
- Vehicle scanning and diagnostics.
- Bluetooth services.
- OBD services.
- Existing navigation routes used elsewhere.
- Automatic diagnostic scanning.
- Continuous vehicle monitoring.
- Connection status indicator.
- The connection button displayed in the welcome card when disconnected.

Ensure that connection and diagnostic functionality remains accessible through the appropriate existing application screens.

Do not delete the underlying services, methods, routes, or reusable components merely because their home screen buttons are being removed.

## 7. Professional Animations and Micro-Interactions

The new carousel must provide a distinctive, premium, fluid, and responsive interaction experience.

Do not settle for a generic horizontal scrolling container.

Design and implement meaningful animations for:

- Horizontal swipe gestures.
- Page transitions.
- Page snapping.
- Page indicator transitions.
- Gauge appearance.
- Live sensor value updates.
- Maintenance progress indicators.
- Button press and release feedback.
- Content appearance.
- Dynamic content updates.

Use carefully controlled animation durations, easing curves, and spring-based transitions where appropriate.

Animations must be consistent with the existing application design system.

### Performance Requirements

- Target smooth 60 FPS rendering whenever device capabilities allow.
- Avoid unnecessary component re-rendering.
- Avoid expensive continuous animations.
- Avoid excessive GPU and CPU usage.
- Properly manage animation controllers and subscriptions.
- Respect Reduced Motion accessibility settings.
- Maintain responsive touch interactions.
- Prevent animation-related memory leaks.

Animations must never interfere with Bluetooth communication, OBD requests, automatic diagnostic scanning, or sensor collection.

Review existing animation capabilities and dependencies before introducing additional libraries.

## 8. Integration with Existing Application Systems

Before implementation, thoroughly analyze the existing:

- Live Data service.
- Favorite sensor management system.
- Digital gauge components.
- Vehicle Health Status components.
- Maintenance Center.
- State management architecture.
- Navigation architecture.
- Notification services.
- Application design system.
- Theme and color configuration.
- Bluetooth services.
- Automatic vehicle monitoring services.

The new carousel must consume information from existing services and centralized data sources.

Maintain a Single Source of Truth throughout the implementation.

Do not duplicate:

- Services.
- Business logic.
- State management.
- Data models.
- API requests.
- OBD requests.
- Sensor subscriptions.
- Maintenance calculations.
- Vehicle health calculations.

Ensure that all displayed information belongs to the currently selected vehicle.

When switching between vehicles, prevent stale or unrelated vehicle data from being displayed.

## 9. Mandatory UI Component Naming and Documentation

This is an essential requirement.

Every newly added or modified section, card, button, and interactive component must have a clear, descriptive, and stable technical identifier.

The objective is to allow me to request future modifications by referring directly to a component's name without having to explain its location again.

Use the following proposed component names, adapting them only when necessary to comply with the existing project's naming conventions.

| Component Name               | Responsibility                              |
| ---------------------------- | ------------------------------------------- |
| VehicleOverviewCarousel      | Main interactive vehicle overview carousel  |
| VehicleOverviewPageIndicator | Animated carousel page indicator            |
| FavoriteLiveGaugesPage       | Favorite Live Data gauges page              |
| FavoriteSensorGaugeCard      | Individual favorite sensor gauge            |
| FavoriteGaugesEmptyState     | Empty state for favorite gauges             |
| OpenLiveDataButton           | Navigation button to the Live Data screen   |
| VehicleHealthStatusPage      | Existing vehicle health status page         |
| MaintenanceOverviewPage      | Maintenance Center summary page             |
| OverdueMaintenanceSummary    | Overdue maintenance summary                 |
| UpcomingMaintenanceSummary   | Upcoming maintenance summary                |
| HealthyMaintenanceSummary    | Healthy maintenance summary                 |
| MaintenanceItemCard          | Individual maintenance item card            |
| ViewMoreMaintenanceButton    | Navigation button to the Maintenance Center |

Do not unnecessarily rename existing components.

If an equivalent component already exists under a different name, reuse it and document its actual technical identifier.

### UI Component Registry

Create or update a dedicated Markdown documentation file named:

`UI_COMPONENT_REGISTRY.md`

For every relevant component, document:

- Technical component name.
- Arabic descriptive name.
- English descriptive name.
- Component responsibility.
- Location within the application.
- Source file path.
- Parent component.
- Associated services.
- Associated data sources.
- Related buttons and actions.
- Whether the component is new, modified, or reused.

Include an annotated screenshot of the completed home screen, with numbered references identifying each component and its corresponding technical name.

For example, I should be able to request a future modification using instructions such as:

- Modify VehicleOverviewCarousel.
- Improve FavoriteSensorGaugeCard.
- Change the animation of VehicleOverviewPageIndicator.
- Redesign ViewMoreMaintenanceButton.

Maintain this registry whenever relevant UI components are added or modified.

## 10. Mandatory Development Rules

- Analyze the existing project before making any modifications.
- Do not make random or unjustified changes.
- Use all relevant available skills and development tools.
- Preserve the application's existing colors and visual identity.
- Preserve all existing functionality.
- Do not delete any existing files or functionality without my explicit approval.
- Do not duplicate existing components, services, or business logic.
- Reuse and improve existing implementations wherever possible.
- Preserve the existing vehicle card design.
- Preserve the existing Vehicle Health Status design.
- Preserve Bluetooth and OBD functionality.
- Preserve existing Backend integrations.
- Preserve automatic monitoring and notification services.
- Do not modify unrelated screens without necessity and approval.
- Maintain clean, modular, secure, organized, and maintainable code.
- Follow SOLID, DRY, and Separation of Concerns principles.
- Preserve existing uncommitted project changes.

The objective is to improve the home screen without compromising the application's existing architecture, functionality, security, diagnostic accuracy, or performance.

## 11. Mandatory Emulator Testing and Visual Verification

After completing the implementation, build and launch the application on an available emulator or simulator.

Do not consider the task complete merely because the code has been implemented successfully.

You must visually inspect and interact with the actual application.

### Required Testing Scenarios

Verify:

- Correct positioning of the carousel below the vehicle card.
- Horizontal navigation between all three pages.
- Smooth swipe gestures and page transitions.
- Correct page indicator behavior.
- Favorite gauge rendering.
- Real-time sensor value updates.
- Adding and removing favorite sensors.
- Empty favorite sensor states.
- Preservation of the existing Vehicle Health Status design.
- Correct maintenance information.
- Correct overdue, upcoming, and healthy maintenance categories.
- View More button functionality.
- Removal of the Connection Details and Scan buttons from the home screen.
- Continued availability of connection and diagnostic functionality in their designated screens.
- Vehicle switching.
- Connected and disconnected states.
- Arabic RTL layouts.
- English LTR layouts.
- Light Mode.
- Dark Mode.
- Different supported screen sizes.
- Horizontal and vertical scrolling compatibility.
- Absence of layout overflow.
- Animation smoothness.
- Existing functionality regression testing.

Run applicable build, lint, type-checking, formatting, and automated test commands.



Fix identified problems and repeat the relevant tests.

Clearly distinguish emulator-based tests from tests requiring a physical Freematics device and real vehicle communication.

Do not claim that a test has passed unless it has actually been executed successfully.

If the emulator is unavailable, document the limitation and do not falsely report successful visual verification.

## 12. Final Deliverables

After completing the implementation, provide:

- A summary of all implemented changes.
- A list of modified files.
- A list of newly created files.
- A list of reused components.
- A complete list of technical UI component identifiers.
- The updated UI_COMPONENT_REGISTRY.md file.
- Annotated screenshots identifying the new components.
- Screenshots of all three carousel pages.
- A short animation demonstration video, when possible.
- Executed test results.
- Identified technical limitations.
- Remaining issues, if any.

Update the existing CHANGELOG.md and TEST_REPORT.md documentation where applicable.

## Final Execution Instructions

Begin by thoroughly analyzing the existing DriveScope application and understanding all related components, services, and functionality.

Use the full extent of your available creative and technical capabilities to produce a premium, polished, smooth, and distinctive user experience.

Do not implement a generic or visually unrefined carousel.

The new section must feel like a carefully designed, integrated part of the existing application.

Preserve the current visual identity, color palette, vehicle card, Vehicle Health Status design, and all existing functionality.

Reuse existing components and centralized services rather than creating duplicate implementations.

Do not stop at analysis, planning, design recommendations, or mockups.

Proceed with actual implementation, emulator execution, interactive testing, visual verification, bug fixing, and documentation.

Ensure that every relevant UI component has a documented technical identifier for future maintenance and modification requests.

Start implementation now.
