# DriveScope — Tools Section Redesign, Bottom Navigation Enhancement, and Accent Color Improvement

## 1. Main Objective

Improve the DriveScope application by reorganizing the home screen Tools section, introducing a dedicated Tools navigation tab, and enhancing the application's visual identity through a vibrant and professionally selected accent color.

Before making any modifications, thoroughly analyze the existing project, architecture, UI components, navigation structure, services, and theme configuration.

Act as a senior UI/UX designer and professional application developer.

Use all relevant available skills, MCP servers, design tools, animation capabilities, and development resources.

Do not make random, unnecessary, or unjustified modifications.

Preserve all previously implemented improvements and existing application functionality.

## 2. Redesign the Home Screen Tools Section

Proposed component name:

`HomeQuickToolsSection`

Modify the existing home screen Tools section so that it displays only the following three tools, in this order:

1. Comprehensive Scan.
2. Maintenance Center.
3. Trips.

### Proposed Component Identifiers

- `ComprehensiveScanToolCard`
- `MaintenanceCenterToolCard`
- `TripsToolCard`

### Design Requirements

- Display the three tools using a professional and organized layout.
- Use consistent card sizes, rounded corners, borders, and spacing.
- Use recognizable icons representing each tool.
- Maintain clear and readable labels.
- Implement refined press animations and micro-interactions.
- Apply the new accent color selectively.
- Preserve the existing functionality of each tool.
- Support Arabic RTL and English LTR.
- Support Light Mode and Dark Mode.
- Maintain consistency with the existing home screen design.

Do not display the remaining nine tools within the home screen Tools section.

## 3. Add a View More Button

Component name:

`ViewAllToolsButton`

Add a View More button immediately after the three featured tools.

English label:

"View More"

Arabic label:

"عرض المزيد"

When pressed, the button must navigate to a dedicated screen displaying all 12 existing application tools.

Do not expand the remaining tools directly within the home screen.

Implement a smooth navigation transition and professional button interaction feedback.

## 4. All Tools Screen

Proposed component name:

`AllToolsScreen`

Reuse the existing All Tools screen if one already exists.

If necessary, create an appropriate presentation container while reusing the existing tools, navigation routes, services, and functionality.

The screen must display all 12 existing tools.

### Screen Requirements

- Use a professionally designed responsive grid layout.
- Display a recognizable icon and readable label for each tool.
- Preserve all existing tool functionality.
- Preserve existing navigation routes.
- Use refined cards, consistent spacing, rounded corners, and subtle shadows.
- Implement smooth press animations and interaction feedback.
- Apply the new accent color where appropriate.
- Maintain clear visual hierarchy and accessibility.
- Support Arabic RTL and English LTR.
- Support Light Mode and Dark Mode.

Analyze the actual project to identify all 12 existing tools and their responsibilities.

Do not invent additional tools or duplicate existing implementations.

## 5. Add a Tools Tab to the Bottom Navigation Bar

Proposed component name:

`ToolsNavigationTab`

Add a dedicated Tools navigation tab directly next to the existing Faults tab in the bottom navigation bar.

English label:

"Tools"

Arabic label:

"الأدوات"

Use a recognizable icon from the existing icon library, such as:

- Grid.
- Toolbox.
- Layout Grid.

Choose the icon that best matches the application's current visual language.

### Functional Requirements

- Navigate directly to AllToolsScreen when selected.
- Display the same 12 tools accessible through ViewAllToolsButton.
- Reuse the same navigation route and screen.
- Do not create duplicate All Tools screens.
- Implement smooth selected and unselected state transitions.
- Use the new accent color for the active navigation state where appropriate.
- Preserve all existing bottom navigation items and their functionality.
- Preserve the AI Assistant navigation tab.
- Preserve the History button in the top application bar.
- Preserve the persistent QuickAIConversationBar.

Review the available navigation bar space after introducing the new tab.

Prevent overcrowding, overlapping labels, inconsistent alignment, and inaccessible touch targets.

Adapt the layout professionally without removing existing navigation functionality.

## 6. Introduce a Vibrant Application Accent Color

Replace the existing dark accent color used for visually emphasizing buttons and important interactive elements with a brighter, more vibrant, and visually distinctive accent color.

The objective is not to replace the application's entire color palette.

The objective is to introduce a complementary accent color that clearly distinguishes important actions from the primary application color.

### Color Research Requirements

Use Color Hunt to research professional color combinations:

https://colorhunt.co/

Analyze the application's current theme and primary colors before selecting the new accent color.

Explore multiple suitable color options before making the final decision.

The selected accent color must be:

- Bright and vibrant.
- Visually distinct from the application's primary color.
- Professional and suitable for an automotive application.
- Harmonious with existing backgrounds and surfaces.
- Suitable for both Light Mode and Dark Mode.
- Appropriate for primary actions and interactive elements.
- Visually attractive without causing excessive visual discomfort.
- Compliant with relevant contrast and accessibility requirements.

Do not select colors randomly.

### Centralized Accent Color System

Integrate the accent color into the existing centralized theme and design system.

Use appropriate semantic color tokens, such as:

- `accentColor`
- `accentPressedColor`
- `accentContainerColor`
- `onAccentColor`
- `accentDisabledColor`
- `accentBorderColor`

Reuse equivalent existing theme tokens when available.

Do not distribute hardcoded HEX color values throughout individual UI components.

The accent color must remain configurable from a centralized source.

### Accent Color Application

Apply the new accent color selectively to:

- Primary buttons.
- Important action buttons.
- View More buttons.
- Selected interactive elements.
- Active navigation indicators.
- Interactive icons.
- Active switches.
- Selected borders and visual details.
- Other elements requiring appropriate visual emphasis.

Avoid applying the accent color indiscriminately throughout the application.

Maintain a clear visual hierarchy.

### Preserve Semantic Status Colors

Do not replace existing semantic colors used for:

- Critical faults and errors.
- Warning states.
- Successful operations.
- Normal vehicle operating conditions.
- Sensor anomaly indicators.
- Connection and disconnection states.
- Diagnostic severity indicators.

Do not replace Dark Mode backgrounds or all dark-colored application surfaces.

This requirement applies specifically to the existing dark accent color used for emphasizing actions and buttons.

Document the selected color palette, HEX values, research source, selection rationale, and contrast verification results.

## 7. Professional Animations and Micro-Interactions

Implement refined and meaningful animations for:

- Tool card press and release.
- View More button interactions.
- Navigation to AllToolsScreen.
- Tools tab selection.
- Active navigation indicator transitions.
- Interactive color transitions.
- Smooth content appearance.

Reuse the project's existing animation capabilities.

Target smooth 60 FPS interactions whenever supported by the device.

Respect Reduced Motion accessibility settings.

Avoid unnecessary continuous animations, excessive visual effects, and performance-intensive transitions.

Animations must not interfere with Bluetooth communication, OBD diagnostics, Live Data collection, automatic monitoring, or other existing services.

## 8. Mandatory UI Component Naming and Documentation

Every newly added or modified UI component must have a clear, descriptive, and stable technical identifier.

Use the following proposed component names:

| Component Name | Responsibility |
|---|---|
| HomeQuickToolsSection | Featured tools section on the home screen |
| QuickToolCard | Reusable featured tool card |
| ComprehensiveScanToolCard | Comprehensive Scan tool |
| MaintenanceCenterToolCard | Maintenance Center tool |
| TripsToolCard | Trips tool |
| ViewAllToolsButton | Navigation button to All Tools |
| AllToolsScreen | Dedicated screen displaying all tools |
| AllToolsGrid | Responsive grid displaying the 12 tools |
| ToolGridItem | Individual tool grid item |
| ToolsNavigationTab | Tools bottom navigation tab |
| BottomNavigationBar | Existing bottom navigation container |
| AppAccentColor | Centralized accent color configuration |

Reuse existing equivalent components instead of unnecessarily renaming or duplicating them.

Update:

`UI_COMPONENT_REGISTRY.md`

Document:

- Technical component name.
- Arabic and English descriptive names.
- Component responsibility.
- Application location.
- Source file path.
- Parent component.
- Related navigation routes.
- Associated services.
- Whether the component is new, modified, or reused.

The documentation must allow future modifications to be requested using a component's technical name directly.

Use text-based documentation only.

## 9. Mandatory Development Rules

- Thoroughly analyze the existing project before making modifications.
- Use all relevant available skills and development tools.
- Do not make random design or architectural changes.
- Do not delete existing files or functionality without my explicit approval.
- Do not duplicate components, services, business logic, or navigation routes.
- Reuse and improve existing implementations.
- Preserve all 12 existing application tools.
- Preserve the current vehicle card design.
- Preserve VehicleOverviewCarousel and its three pages.
- Preserve the existing AI Vehicle Assistant.
- Preserve QuickAIConversationBar.
- Preserve existing diagnostic functionality.
- Preserve maintenance and trip management functionality.
- Preserve Bluetooth and OBD communication.
- Preserve existing Backend integrations.
- Preserve automatic vehicle monitoring and notification services.
- Preserve existing semantic status colors.
- Preserve existing uncommitted project changes.
- Do not modify unrelated screens or functionality unnecessarily.
- Maintain clean, secure, modular, organized, and maintainable code.
- Follow SOLID, DRY, and Separation of Concerns principles.
- Maintain a Single Source of Truth for application state and theme configuration.

The requested improvements must not compromise application stability, diagnostic accuracy, security, or performance.

## 10. Mandatory Emulator Testing

After completing the implementation, build and launch the application on an available emulator or simulator.

Do not consider the task complete merely because the source code has been modified.

Perform actual visual inspection and functional testing.

### Required Test Scenarios

Verify:

- Only three tools appear in the home screen Tools section.
- Comprehensive Scan, Maintenance Center, and Trips appear in the required order.
- View More button functionality.
- All 12 tools appear in AllToolsScreen.
- All existing tools remain functional.
- ToolsNavigationTab appears directly next to the Faults tab.
- Tools navigation works correctly.
- Both access points navigate to the same All Tools screen.
- Correct active navigation states.
- Proper bottom navigation spacing and accessibility.
- Correct application of the new accent color.
- Color harmony with the existing visual identity.
- Preservation of semantic warning and critical status colors.
- Light Mode and Dark Mode compatibility.
- Arabic RTL and English LTR layouts.
- Responsive layouts across supported screen sizes.
- Smooth animations and interactions.
- Absence of layout overflow and overlapping elements.
- Preservation of the existing AI Assistant.
- Preservation of QuickAIConversationBar.
- Regression testing of existing application functionality.

Run applicable build, linting, type-checking, and automated test commands.

Fix identified issues and repeat the relevant tests.

Do not claim that any test has passed unless it has actually been executed successfully.

If emulator execution or physical vehicle testing is unavailable, clearly document the limitation.

## 11. Strict Image and Video Production Restrictions

Do not generate or capture any visual presentation materials during this task.

The following activities are prohibited:

- Image generation.
- External visual mockups.
- Screenshots.
- Emulator screenshots.
- Annotated screenshots.
- Screen recordings.
- Demonstration videos.
- Animation demonstration recordings.
- Promotional visual materials.

Do not spend time or resources producing images or videos.

Focus exclusively on actual implementation, UI/UX improvements, code quality, application performance, stability, and functional testing.

These restrictions do not prohibit the use of existing application images, icons, design assets, or in-app animations.

Perform direct visual inspection inside the emulator without capturing screenshots or recording videos.

## 12. Final Deliverables

Provide a text-only implementation report containing:

- Summary of implemented changes.
- List of modified files.
- List of newly created files, if applicable.
- List of reused components.
- Technical identifiers of all relevant UI components.
- Complete list of the 12 existing tools.
- Selected accent color and HEX values.
- Color selection rationale.
- Contrast and accessibility verification results.
- Executed test results.
- Remaining issues and technical limitations.

Update the existing documentation files where applicable:

- UI_COMPONENT_REGISTRY.md
- CHANGELOG.md
- TEST_REPORT.md

Do not include images, screenshots, videos, or screen recordings.

## Final Execution Instructions

Begin by thoroughly analyzing the existing DriveScope application, Tools section, navigation architecture, and centralized theme configuration.

Use all relevant available skills, tools, and creative capabilities.

Implement the three featured home screen tools, the View More navigation button, the dedicated All Tools screen, and the Tools navigation tab directly next to the Faults tab.

Replace the existing dark accent color with a professionally researched, vibrant, complementary accent color while preserving the application's primary visual identity and semantic status colors.

Do not make random modifications or duplicate existing implementations.

Preserve all existing functionality and previously implemented improvements.

Do not stop at planning, analysis, or recommendations.

Proceed with actual implementation, emulator execution, functional testing, visual inspection, bug fixing, and text-based documentation.

Do not generate images, capture screenshots, or record videos.

Start implementation now.
