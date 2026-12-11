DriveScope — Home Screen Hero Card Redesign and Interactive Connection Animation
1. Role and Objective
Act as a senior UI/UX designer, mobile application developer, and interaction and motion design specialist.

Redesign the upper section of the DriveScope home screen using the attached screenshot as the primary visual reference for the vehicle card layout, element placement, and connected and disconnected states.

Deliver a polished, modern, intuitive, and responsive automotive interface with meaningful animations and carefully crafted visual details.

Use all relevant available skills, design tools, MCP servers, development tools, and testing capabilities. Do not settle for generic templates or arbitrary design decisions.
2. Project Analysis and Implementation Rules
Before modifying any code:
- Analyze the existing home screen, shared UI components, theme, localization, navigation, vehicle state management, and connection lifecycle.
- Inspect the existing design tokens, typography, colors, spacing, and animation mechanisms.
- Identify reusable components and services before introducing new ones.
- Use the attached screenshot as a layout reference, not as a replacement for real application data or functionality.
- Preserve all existing functionality, Backend integrations, Bluetooth communication, OBD diagnostics, and security mechanisms.
- Do not delete existing files, components, services, or functions without my prior explicit approval.
- Do not duplicate existing implementations or unnecessarily modify unrelated screens or business logic.
- Keep the implementation modular, maintainable, secure, and consistent with the existing technology stack.
Proceed with actual implementation after analyzing the project. This instruction authorizes the specified home screen changes only. Obtain explicit approval before making significant changes outside this scope.
3. Preserve the Existing Color Palette
This is a mandatory requirement.
- Preserve the application's current primary, secondary, accent, background, and semantic colors.
- Reuse existing theme variables and design tokens.
- Do not introduce a new color palette or change the application's visual identity.
- Improve contrast, spacing, shadows, borders, corner radii, and visual hierarchy using the existing color system.
- Maintain Light Mode and Dark Mode compatibility.
The attached screenshot is a reference for layout and interaction. The existing application theme remains the authority for colors.
4. Application Header
Preserve the existing header functionality and improve its visual organization where necessary.

The header must include:
- DriveScope application name.
- Bluetooth or diagnostic connection status badge.
- Notification icon and existing unread notification count.
Clearly represent disconnected, connecting, connected, and failed connection states using the actual connection lifecycle. Do not represent Bluetooth pairing alone as successful ECU communication if the badge indicates vehicle readiness.
5. Vehicle Card — Full-Bleed Hero Image
Make the vehicle image the first element inside the vehicle card, using a Full-Bleed Hero Image Card layout.
Image requirements
- Use a wide horizontal image that fills the entire card width from edge to edge.
- Apply rounded upper corners consistent with the existing design system.
- Preserve the original image proportions without stretching or distorting the vehicle.
- Use appropriate image fitting, cropping, and positioning to keep the vehicle body clearly visible.
- Add a transparent dark gradient that gradually increases in opacity toward the bottom edge to maintain white text readability over bright images.
- Keep the existing image API, caching, custom image selection, and fallback behavior functional.
- Always display the selected vehicle's actual saved image or appropriate existing fallback.
Vehicle identity overlay
For Arabic RTL, place the following in the bottom-right corner of the image:
- The saved vehicle nickname in prominent bold white typography, for example, «بوي».
- The manufacturer and model directly underneath in smaller white typography, for example, Hyundai Sonata.
Mirror the placement appropriately for English LTR. Use actual vehicle data rather than hardcoded example values.
Image action buttons
For Arabic RTL, place two independent action buttons in the upper-left corner of the hero image:
- Switch Vehicle: use a bidirectional arrow icon and preserve the existing vehicle selection functionality.
- Edit Vehicle Image: use a pencil icon and preserve the existing image editing functionality.
Use compact square buttons with rounded corners, dark translucent backgrounds, clear icons, accessible independent touch targets, and subtle press/release animations. Mirror their placement appropriately for English LTR.
6. Vehicle Information Layout
Display vehicle information immediately below the hero image in the following order.
First row — Manufacturing year and odometer
Use two equally balanced information cards. In Arabic RTL, display the manufacturing year on the right and the odometer on the left. Mirror the order appropriately for English LTR.

Emphasize the values more strongly than the labels. Example values: 2011 and 129,204 km.

Use the actual selected vehicle's stored or measured mileage and preserve existing mileage source handling. Never fabricate missing readings.
Second row — Vehicle Identification Number (VIN)
Use a full-width row with a clear VIN label, the actual VIN value, and a functional copy button. Display the VIN in LTR direction in both languages. Provide accessible copy feedback and prevent clipping on smaller screens.
Third row — Vehicle specifications
Display engine configuration, displacement, fuel type, transmission, and drivetrain in a compact, readable row. Example: 4 cyl · 2.0L · Gasoline · Automatic · FWD.

Use the selected vehicle's actual information and localize applicable labels. Allow wrapping or an adaptive layout when necessary. Preserve existing specification editing functionality, including the edit action if present.
History actions
Keep the two existing buttons below the vehicle details:
- Health History.
- Diagnostic History.
Preserve their navigation destinations and functionality. Improve their visual consistency, spacing, and interaction feedback without introducing duplicate screens.
7. Disconnected, Connecting, and Failed Connection States
When the diagnostic device is disconnected, display a compact welcome card between the application header and the vehicle hero card.

The welcome card must include:
- A localized welcome title, such as “Welcome to DriveScope”.
- A short explanation, such as “Connect your diagnostic device to read your vehicle data”.
- A clear “Connect to Device” button with an appropriate Bluetooth icon.
The saved vehicle image and information must remain visible below the welcome card, even when disconnected. Do not hide or clear saved vehicle information simply because the device is unavailable.

When the user presses the connection button, use the existing connection workflow. Display the actual connecting state and prevent duplicate connection requests. Keep the welcome card visible until the relevant connection succeeds.

If connection fails, keep the welcome card visible, show a clear localized error message where appropriate, and change the action to “Retry”. Do not display a false connected state.
8. Successful Connection — Interactive Collapse Animation
Implement a coordinated transition when the existing connection service confirms successful connection and the appropriate vehicle readiness state.

Target duration: approximately 350 milliseconds.

The animation must combine the following effects:
- Gradually fade out the welcome card content.
- Smoothly collapse the welcome card's height and surrounding spacing to zero.
- Create a subtle scale-and-translation effect that makes the welcome card appear to shrink toward the connection status badge in the header.
- Transition the connection badge smoothly to its connected state.
- Move the entire vehicle card upward simultaneously until it sits directly beneath the application header with the appropriate existing spacing.
The motion must look like a single coordinated transition, not several disconnected animations.
Important animation constraints
- The welcome card or its visual transition layer is the element that shrinks toward the connection badge. The vehicle hero image itself must retain its size, aspect ratio, crop, and internal vehicle positioning during the movement.
- Use the actual badge location as the animation destination so it works correctly in both RTL and LTR layouts and across screen sizes.
- Prevent layout jumps, flickering, clipping, image distortion, and unwanted blank space.
- Do not introduce artificial delays or block Bluetooth, OBD, or live data operations.
- Trigger the animation from actual connection state changes, not arbitrary timers or button presses alone.
- Prevent repeated animations caused by unnecessary re-rendering or duplicate connection events.
- Handle rapid connection changes and interrupted animations safely.
- If the connection is lost, restore the welcome card using a smooth reverse or coordinated entrance transition while keeping the vehicle data visible.
- Respect the operating system's Reduced Motion preference and provide an appropriate simplified transition.
Use the existing animation framework or native capabilities wherever possible. Avoid introducing unnecessary dependencies.
9. Arabic RTL and English LTR Support
Implement both language directions properly using the existing localization architecture.
- Arabic: RTL layout, right-aligned vehicle identity, appropriate Arabic typography, and mirrored controls.
- English: LTR layout with logically mirrored element placement and navigation.
- Keep VIN values in LTR direction regardless of the selected language.
- Preserve readable mixed-language technical information and units.
- Localize button labels, connection states, accessibility labels, and error messages.
- Make animation direction and destination responsive to the current layout direction.
- Do not hardcode user-facing strings inside UI components.
10. UI/UX Quality and Performance
Use all relevant available UI/UX, frontend, accessibility, animation, and testing skills to deliver a premium result.

Focus on:
- Professional typography and clear information hierarchy.
- Balanced spacing, alignment, and card proportions.
- Refined rounded corners, subtle shadows, and translucent image controls.
- Smooth button micro-interactions and meaningful motion.
- Accessible touch targets and readable contrast.
- Responsive layouts for supported mobile screen sizes.
- Stable rendering during connection changes and live data updates.
- Efficient animations and controlled resource usage.
- Preservation of the existing visual identity and application functionality.
Do not introduce decorative effects that reduce readability or distract the user. Keep unrelated home screen sections and navigation unchanged unless a minimal adjustment is necessary for layout consistency.
11. Emulator Testing — Mandatory After Implementation
After completing the implementation, do not stop at code changes or static screenshots.
- Run the applicable formatting, linting, type-checking, build, and automated test commands for the existing project.
- Launch an available Android emulator or iOS simulator appropriate to the project's supported platforms.
- Build, install, and launch the updated application on the emulator or simulator.
- Open the actual home screen and visually inspect the implemented interface.
- Test the Arabic RTL and English LTR layouts.
- Test Light Mode and Dark Mode.
- Test different available screen sizes and verify that text, buttons, images, and cards are not clipped or overlapping.
- Test vehicle switching, vehicle image editing, VIN copying, and the Health History and Diagnostic History buttons.
- Verify disconnected, connecting, connected, failed connection, retry, and reconnection states.
- Observe the approximately 350 ms welcome card collapse animation and confirm that it visually shrinks toward the connection badge while the vehicle card moves upward without resizing or distorting its image.
- Capture screenshots of both connected and disconnected states in Arabic and English, and record a short demonstration of the transition where recording is supported.
- Inspect runtime logs for crashes, layout errors, animation issues, and regressions.
- Fix identified problems and rerun the relevant tests.
If real Bluetooth or vehicle ECU communication cannot be tested on the emulator, use existing mock services, test fixtures, or isolated development-only simulated connection states. Do not introduce fabricated connection states into production behavior. Clearly distinguish simulated tests from physical device tests.

If the emulator or simulator is unavailable or cannot be launched, document the actual blocker, the attempted commands, and the remaining unverified scenarios. Do not claim that testing has passed unless it was actually performed successfully.
12. Final Deliverables and Acceptance Criteria
Provide the following after implementation:
- A fully implemented home screen redesign matching the attached layout reference while retaining the current color palette.
- Arabic RTL and English LTR interfaces.
- Connected and disconnected states, including connecting and failure handling.
- A working full-bleed vehicle hero card and organized vehicle information section.
- A smooth, coordinated connection animation targeting approximately 350 ms.
- Verified existing button actions and navigation.
- Emulator screenshots and a short animation demonstration where available.
- A concise summary of all modified and newly created files, reused components, test commands and results, and any remaining technical limitations.
Update the existing changelog and test documentation where appropriate. Do not create duplicate documentation unnecessarily.
Final Execution Instructions
Use the full extent of your available relevant skills and tools. Analyze the project, implement the requested changes, refine the visual details, and test the actual application on an emulator or simulator.

Preserve the current colors, existing functionality, architecture, security, and vehicle communication mechanisms. Do not modify unrelated features or delete anything without my explicit approval.

Do not stop at planning, mockups, or theoretical recommendations. Complete the actual implementation, launch the application, inspect the results, fix any identified issues, and report verified outcomes honestly.

Begin implementation now.