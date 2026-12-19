
# Smart 3D Virtual Garage — DriveScope

## 1. Main Objective

Develop and integrate an advanced feature into the existing DriveScope application called:

**3D Virtual Garage**

The objective is to create a realistic, interactive digital experience that allows users to view their own vehicles as three-dimensional models, interact with them, explore their details, and customize their appearance.

The system must utilize actual vehicle information registered in the user's account and automatically identify the most suitable 3D model based on the vehicle's specifications.

I expect an experience comparable in quality to premium virtual automotive showrooms and modern automotive applications, focusing on visual realism, smooth interactions, usability, and professional UI/UX design.

I do not want a static vehicle image or simulated rotation using multiple images. The feature must use a genuine interactive 3D rendering engine.

---

## 2. Project Analysis Before Implementation

Before making any modifications:

- Perform a comprehensive analysis of the existing application and its software architecture.
- Review `DRIVESCOPE_COMPLETE_PROJECT_DOCUMENTATION.md`, if available, and verify its accuracy against the current source code.
- Understand the existing vehicle management system and user data architecture.
- Understand how vehicle information is stored and synchronized with the Backend.
- Review the existing design system, color management, state management, and navigation architecture.
- Determine the most appropriate approach for integrating a 3D rendering engine into the existing architecture.
- Review existing libraries and dependencies before introducing new ones.
- Use all relevant available skills and tools related to UI/UX design, software development, 3D rendering, security, and performance optimization.

Do not rebuild the entire application or replace its existing framework without a clearly justified technical necessity.

Do not delete any existing feature, function, component, service, or file without my prior explicit approval.

If an existing implementation can be reused, improve and extend it instead of creating duplicate functionality.

---

## 3. Integration with the Vehicle Management System

Integrate the Virtual Garage with the existing vehicle management system.

When a previously registered vehicle is selected, automatically retrieve all available vehicle information, including:

- Vehicle ID.
- Manufacturer (Make).
- Model.
- Manufacturing Year.
- Generation.
- Trim Level.
- Body Type.
- Exterior Color.
- Interior Color.
- Wheel Size.
- Wheel Design.
- Wheel Color.
- Vehicle Identification Number (VIN).
- Additional available vehicle specifications.

Example:

```json
{
  "vehicleId": "vehicle_001",
  "make": "Toyota",
  "model": "Camry",
  "year": 2023,
  "trim": "XSE",
  "bodyType": "Sedan",
  "exteriorColor": "#FFFFFF",
  "interiorColor": "#171717",
  "wheelSize": 19,
  "wheelColor": "#222222"
}
```

Reuse the existing VIN decoding system, if available, to retrieve additional vehicle specifications that can be reliably identified.

Do not assume that VIN decoding provides complete information about exterior colors, interior finishes, equipment packages, or wheel configurations.

If certain specifications are unavailable, allow users to complete them manually without requiring them to re-enter existing vehicle information.

Each registered vehicle must have its own independent 3D model association, configuration, and customization settings.

---

## 4. Smart Vehicle Model Matching Engine

Develop a centralized system called:

**Smart Vehicle Model Matching Engine**

This system must identify the most appropriate 3D model based on the registered vehicle specifications.

The matching process must follow this priority order:

1. An exact match for the manufacturer, model, year, trim, and body type.
2. A matching generation, year, and body type with minor equipment differences.
3. A model belonging to the same generation within a compatible production year range.
4. An approximate model, subject to user approval.
5. A request to obtain or create an unavailable vehicle model.

Classify matching results into the following categories:

- **Exact Match:** A model matching verified vehicle specifications.
- **Generation Match:** A model corresponding to the same vehicle generation.
- **Approximate Match:** A visually similar but non-identical model.
- **Model Under Review:** A model awaiting verification and approval.
- **Unavailable:** No suitable model is currently available.

Never display a different vehicle while claiming it is an exact representation of the user's actual vehicle.

When an approximate model is available, clearly explain known differences and allow the user to accept or reject it.

Vehicle generation matching must not depend exclusively on manufacturing year, particularly when regional variations, different trim levels, or facelift versions exist.

The matching architecture must be capable of supporting thousands of vehicle models in the future.

---

## 5. Intelligent 3D Model Acquisition and Management

Design a scalable 3D model acquisition system based on the following priority levels.

### Level 1 — Existing Model Library

- Search the existing centralized model library.
- Search locally cached models.
- Reuse approved base models across multiple users.
- Avoid duplicate model storage.
- Use intelligent caching to reduce repeated downloads and operating costs.

### Level 2 — External Licensed Model Providers

Research legitimate and appropriately licensed 3D model providers that can be integrated into the application.

Potential sources to evaluate include:

- Sketchfab.
- CGTrader.
- TurboSquid.
- Specialized commercial automotive 3D model libraries.
- Open-license 3D model repositories.
- Companies specializing in automotive digital assets.

Evaluate each provider according to:

- Actual API availability.
- Programmatic integration capabilities.
- Commercial application usage rights.
- Redistribution and caching permissions.
- Model quality.
- Vehicle manufacturer coverage.
- Model, generation, and production year coverage.
- Model acquisition costs.
- Subscription costs.
- Trademark and intellectual property licensing conditions.

Do not assume that every provider offers a suitable API or permits downloading, caching, and redistributing models inside a commercial application.

Do not use fictional services, invalid model URLs, or unauthorized assets.

### Level 3 — AI-Generated 3D Models

Evaluate the feasibility of integrating AI-powered 3D model generation services, such as Meshy, Tripo, or other suitable providers verified during implementation.

All generation requests must be processed through the Backend, never directly from the mobile application.

Generated models must follow a controlled workflow:

1. Create a generation request.
2. Process the generation request.
3. Review the generated model's quality.
4. Verify vehicle appearance and specifications.
5. Optimize geometry and materials.
6. Verify licensing and usage rights.
7. Approve and publish the model.

Never present an AI-generated model as an exact vehicle match before appropriate verification.

Approved models should be stored in the centralized model library for future reuse, reducing repeated generation costs.

Do not purchase models, activate paid subscriptions, or execute billable generation requests without my prior approval.

---

## 6. Virtual Garage UI/UX Design

Act as a professional UI/UX designer specializing in automotive applications and interactive 3D experiences.

Create a premium, modern, intuitive interface while preserving the existing DriveScope visual identity, design system, and application color customization features.

### 6.1 Vehicle 3D Viewer

The main viewing area must include:

- A large, prominently displayed vehicle positioned at the center of the screen.
- A default front three-quarter camera angle of approximately 45 degrees.
- An elegant circular display platform.
- Professional studio backgrounds.
- Soft and realistic lighting.
- Realistic paint and glass reflections.
- Ground shadows.
- Accurate vehicle proportions without visual distortion.
- Smooth camera and environment transitions.

### 6.2 Vehicle Identity Bar

Display:

- Manufacturer logo, when available.
- Saved vehicle name.
- Manufacturer and model.
- Manufacturing year.
- Trim level.
- Model matching status.

### 6.3 Garage Control Bar

Create an organized control bar providing access to:

- Camera viewing angles.
- Vehicle customization.
- Environment selection.
- Interactive vehicle features.
- Full-screen mode.
- Camera reset.

Use expandable menus, Bottom Sheets, and contextual controls to avoid overcrowding the interface.

### 6.4 Design Requirements

- Premium Glassmorphism effects where appropriate.
- Rounded corners.
- Responsive button animations.
- Haptic feedback where appropriate.
- Smooth transitions.
- Professional typography and spacing.
- Light Mode and Dark Mode support.
- Integration with the existing application theme customization system.
- Arabic RTL support.
- English LTR support.
- Responsive layouts for different phone and tablet sizes.
- Accessibility support.
- Respect for reduced-motion preferences.

Avoid adding visual effects that significantly reduce performance or interfere with vehicle visibility.

The interface should be visually impressive without becoming unnecessarily complicated.

---

## 7. Genuine Interactive 3D Controls

Implement a professional 3D camera and interaction system supporting:

- Full 360-degree horizontal rotation using touch gestures.
- Controlled vertical viewing angles.
- Pinch-to-zoom functionality.
- Camera movement within appropriate boundaries.
- Smooth inertial rotation.
- Automatic rotation with enable and disable controls.
- Resetting the camera to its default position.
- Full-screen viewing.
- Smooth animated transitions between camera positions.

### Preset Camera Views

Provide the following predefined camera views:

- Front View.
- Rear View.
- Right Side View.
- Left Side View.
- Front Three-Quarter View.
- Rear Three-Quarter View.
- Top View.
- Interior View, when supported.

Implement camera boundaries to prevent the camera from moving through the vehicle model or excessively far away from it.

Optionally provide a **Free Orbit Mode** for users who want greater control over the camera orientation.

All interactions must manipulate the actual 3D geometry rather than switching between static images.

---

## 8. Vehicle Customization Studio

Create an interactive customization system allowing users to modify their vehicle's virtual appearance in real time.

### 8.1 Exterior Paint Customization

Support:

- Original manufacturer colors when reliable color information is available.
- Additional custom colors.
- Interactive Color Picker.
- HEX color input.
- Glossy paint.
- Matte paint.
- Metallic paint.
- Satin paint.
- Pearl paint when supported by the rendering engine and materials.

### 8.2 Wheel Customization

Support:

- Changing wheel colors.
- Changing wheel designs when compatible models are available.
- Visual wheel size customization.
- Changing wheel finishes.

### 8.3 Window Customization

Support:

- Adjusting window tint.
- Controlling glass transparency within suitable rendering limits.

### 8.4 Interior Customization

When the model includes suitable interior geometry and materials, support:

- Changing seat colors.
- Changing seat materials.
- Changing interior colors.
- Customizing supported interior details.

### 8.5 Customization Management

The system must support:

- Real-time material and color updates without reloading the complete model.
- Independent customization settings for each vehicle.
- Undoing the most recent customization.
- Previewing changes before saving.
- Restoring the original vehicle appearance.
- Comparing original and customized appearances.
- Saving and restoring user preferences.

Maintain a clear distinction between actual vehicle specifications and virtual customization settings.

Do not modify the actual vehicle profile unless the user explicitly confirms the changes.

Virtual customizations are visual representations only and must not be presented as confirmation of physical vehicle compatibility or modification feasibility.

---

## 9. Advanced Vehicle Interactions

When the selected model supports separate components and corresponding animations, implement:

- Opening and closing vehicle doors.
- Opening and closing the hood.
- Opening and closing the trunk.
- Opening and closing the sunroof.
- Turning headlights on and off.
- Turning taillights on and off.
- Activating turn signals.
- Activating hazard lights.
- Rotating the steering wheel.
- Visually rotating vehicle wheels.
- Entering the vehicle interior.
- Exploring the interior in 360 degrees.

### Model Capability Detection

Develop a centralized capability detection system called:

**Model Capability Detection**

The system must automatically identify:

- Available model components.
- Customizable materials.
- Available animations.
- Supported interactions.
- Supported camera positions.
- Interior availability.
- Lighting capabilities.

Automatically hide controls that are unsupported by the currently selected model.

Do not display non-functional controls or simulated features that are not genuinely implemented.

All interactions must remain within the virtual 3D environment.

Under no circumstances should virtual interactions send commands to the actual vehicle, OBD device, or ECU modules.

---

## 10. Garage Environment System

Allow users to select different vehicle display environments, including:

- Luxury Black Studio.
- Modern White Studio.
- Industrial Garage.
- Luxury Showroom.
- Modern Home Garage.
- Coastal Road at Sunset.
- Night City.
- Desert Environment.
- Minimal Showroom.

The selected environment must influence:

- Lighting direction.
- Lighting intensity.
- Environmental reflections.
- Ground shadows.
- Ambient lighting.
- Vehicle material appearance.

Use HDRI environment lighting and physically based rendering (PBR) where supported.

Additional environments must be loaded on demand to minimize application size, network consumption, and memory usage.

The environment system must be extensible so new environments can be added without modifying the core rendering engine.

---

## 11. Intelligent Integration with Existing DriveScope Features

The Virtual Garage must not operate as an isolated graphical feature.

Integrate it with the existing vehicle diagnostics, maintenance, live data, and AI systems to create a more useful and differentiated user experience.

### 11.1 3D Vehicle Health Map

When reliable diagnostic information and suitable model geometry are available, display interactive vehicle health indicators associated with relevant vehicle systems, including:

- Engine.
- Cooling system.
- Battery.
- Braking system.
- Transmission.
- Fuel system.
- Exhaust system.

Use interactive 3D hotspots positioned on supported vehicle regions.

When a hotspot is selected, display:

- System health status.
- Associated diagnostic trouble codes.
- Diagnostic severity.
- Existing AI diagnostic analysis summary.
- Relevant maintenance information, when available.
- A navigation action to the corresponding diagnostic or detail screen.

All displayed health information must be based on actual diagnostic records and available vehicle data.

Do not identify a specific component as defective solely because a diagnostic code is associated with a broader vehicle system.

Clearly distinguish between:

- Current faults.
- Historical faults.
- Pending faults.
- Recently resolved faults.
- Unavailable information.
- Outdated diagnostic information.

Do not invent vehicle health information or diagnostic results.

### 11.2 Live Data Integration

When an active ECU connection is available, display a compact selection of live vehicle parameters, such as:

- Vehicle speed.
- Engine RPM.
- Engine coolant temperature.
- Battery voltage.
- Fuel level.

Reuse the existing centralized Live Data service and state management system.

Do not create a duplicate sensor collection service.

Do not send additional OBD requests merely because the Virtual Garage screen has been opened.

Use existing live readings and accurately communicate unavailable or outdated values.

### 11.3 Maintenance Center Integration

When appropriate maintenance information is available, provide interactive maintenance indicators displaying:

- Upcoming maintenance.
- Overdue maintenance.
- Completed maintenance.
- Remaining distance before scheduled maintenance.
- Relevant maintenance records.

Reuse the existing Maintenance Center functionality and data sources.

Do not create a separate maintenance tracking system.

### 11.4 AI Assistant Integration

Allow users to navigate to the existing vehicle-specific AI Assistant while passing the appropriate vehicle context and selected system information.

For example, selecting the engine hotspot could allow the user to ask the AI Assistant about an existing engine-related diagnostic issue.

Reuse the existing AI Assistant and Backend integration.

Do not create a duplicate assistant or a new direct Gemini integration.

All advanced integrations must remain conditional upon available vehicle data and supported model capabilities.

### 11.5 Driver Safety

Ensure that advanced vehicle customization and immersive interactions are intended for use while the vehicle is parked.

Avoid encouraging distracting interactions while driving.

Reuse reliable vehicle movement information, when available, to restrict nonessential immersive interactions appropriately.

---

## 12. Technology Selection and Software Architecture

Select the most appropriate technology after analyzing the existing application architecture.

Do not select a rendering technology based on personal preference without technical evaluation.

Evaluate relevant options, including:

- Three.js.
- React Three Fiber.
- Babylon.js.
- Native 3D Rendering.
- Filament.
- Flutter-compatible 3D rendering libraries.
- Model Viewer.
- Unity, only when technically justified.

Compare potential solutions according to:

- Compatibility with the current application framework.
- Android and iOS support.
- Runtime material customization support.
- Animation support.
- Separate vehicle component manipulation.
- GPU and memory consumption.
- Battery consumption.
- Application size impact.
- Integration complexity.
- Long-term maintainability.
- Performance on mid-range and low-end devices.
- Licensing requirements.
- Implementation and operating costs.

### Required Rendering Capabilities

Support the following technologies where technically appropriate:

- GLB.
- glTF 2.0.
- Physically Based Rendering (PBR).
- HDRI Environment Lighting.
- Model Animations.
- Material Mapping.
- Draco or Meshopt geometry compression.
- KTX2 texture compression.
- Level of Detail (LOD).

Clearly document any limitations of the selected rendering solution.

### Proposed Modular Architecture

Separate responsibilities into independent, reusable modules, such as:

- `VirtualGarageScreen`
- `Vehicle3DViewer`
- `VehicleModelMatchingService`
- `VehicleModelRepository`
- `ModelDownloadManager`
- `ModelCacheManager`
- `VehicleMaterialController`
- `GarageCameraController`
- `GarageEnvironmentController`
- `VehicleInteractionController`
- `ModelCapabilityResolver`
- `GarageCustomizationService`
- `VehicleHealthOverlay`
- `GarageStateManager`

These names are suggestions rather than mandatory class names.

Follow the project's existing naming conventions and architectural patterns.

Reuse existing components and services whenever possible.

Maintain clear separation between:

- Rendering engine.
- Model matching engine.
- Model repository.
- Download management.
- Caching.
- Customization.
- User interface.
- Backend integration.
- Vehicle health integration.

---

## 13. Performance and Resource Optimization

The Virtual Garage must not negatively affect the performance of other application features or vehicle diagnostic services.

Implement appropriate optimization mechanisms, including:

- Targeting 60 FPS on capable devices.
- Providing a reduced-quality mode for low-end devices.
- Adaptive rendering quality.
- Lazy Loading.
- On-demand loading of models and textures.
- Level of Detail (LOD), where supported.
- Geometry and texture compression.
- Bounded model caching.
- Avoiding unnecessary continuous rendering.
- Automatically pausing animations when appropriate.
- Stopping unnecessary rendering when the user leaves the screen.
- Correct disposal of GPU resources.
- Correct memory management.
- Cancellation of obsolete downloads when switching vehicles.
- Prevention of duplicate model downloads.
- Adjustable shadow and reflection quality.
- Recovery from rendering context loss.
- Prevention of unnecessary background processing.

### Loading and Error States

Implement professional loading and fallback experiences:

- Display actual download progress when available.
- Use an indeterminate loading indicator when progress cannot be accurately measured.
- Provide a retry action.
- Support offline access to appropriately cached models.
- Display the existing vehicle image as a fallback when 3D rendering is unavailable.
- Clearly distinguish between unavailable models and failed model downloads.
- Handle corrupted or unsupported model files gracefully.

Ensure that existing services continue operating without interference, including:

- Bluetooth connectivity.
- ECU communication.
- Live Data monitoring.
- Automatic DTC scanning.
- Smart notifications.
- Trip recording.
- Maintenance synchronization.

The 3D engine must not interfere with the centralized OBD command queue or existing monitoring services.

---

## 14. Backend and Data Management Requirements

Analyze existing Backend APIs before proposing new endpoints or services.

The system must support a centralized 3D model library, allowing approved base models to be reused across multiple vehicles and users.

Relevant model metadata may include:

- Model ID.
- Make.
- Model.
- Generation.
- Year From.
- Year To.
- Market Region.
- Trim.
- Body Type.
- Model Asset URL.
- Thumbnail URL.
- Model Format.
- Model Version.
- File Size.
- File Checksum.
- Available Materials.
- Material Mapping.
- Supported Animations.
- Supported Features.
- Supported Camera Views.
- Model Source.
- License Information.
- Verification Status.
- Publication Status.

Maintain a clear separation between:

1. Actual vehicle information.
2. Base 3D model information.
3. User-specific virtual customizations.
4. Model matching and verification information.
5. Local caching and download information.

Do not create a separate Backend database inside the mobile application.

Do not modify the actual Backend architecture or database structure without my authorization.

### Backend Requirements Deliverable

Create a separate Markdown file named:

`3D_VIRTUAL_GARAGE_BACKEND_REQUIREMENTS.md`

The file must contain:

- Complete Backend integration requirements.
- Existing APIs that can be reused.
- Required new API endpoints.
- HTTP methods.
- Authentication requirements.
- Request schemas.
- Response schemas.
- Proposed data models.
- Model metadata requirements.
- Model asset storage requirements.
- CDN and caching recommendations.
- Model version management.
- Vehicle matching workflow.
- User customization storage and retrieval.
- Missing vehicle model request management.
- AI-based model generation integration requirements.
- Authorization and permission requirements.
- Error handling.
- Synchronization mechanisms.
- Administration panel requirements.
- Required external services.
- Estimated external service costs.
- Required API credentials and configuration.

All external service credentials must remain securely stored within the Backend.

Do not expose them in the mobile application.

If required Backend endpoints are unavailable, prepare the integration layer and clearly document the missing dependencies.

Do not fabricate successful API responses or claim incomplete integrations are operational.

---

## 15. Administration Panel Requirements

Document the requirements for adding a dedicated Virtual Garage management section to the existing administration panel.

Administrators should be able to:

- Upload new 3D models.
- Preview models before publishing.
- Associate models with manufacturers, models, generations, years, and trim levels.
- Specify supported markets and production year ranges.
- Define customizable components.
- Configure material mappings.
- Define supported animations.
- Configure available interactions.
- Manage model versions.
- Manage display environments.
- Review requests for unavailable vehicle models.
- Review AI-generated models.
- Approve or reject models.
- Publish or unpublish approved assets.
- Manage licensing information.
- Monitor model sizes and downloads.
- Monitor external service usage and costs.

If the administration panel is not available within the current project, document all requirements in the Backend requirements file rather than creating an unrelated administration panel inside the mobile application.

---

## 16. Security and Privacy Requirements

Implement appropriate security and privacy measures, including:

- Secure handling of API credentials.
- Authentication and authorization.
- Verification of user ownership and access to vehicle data.
- Protection against unauthorized access to other users' vehicle customizations.
- Validation of model URLs and asset sources.
- Validation of model file formats.
- Validation of file sizes and contents before processing.
- Prevention of unauthorized external asset loading.
- HTTPS communication.
- Appropriate file size and resource consumption limits.
- Protection against corrupted or malicious 3D assets.
- Protection against excessive GPU, memory, and CPU consumption caused by untrusted assets.
- File integrity verification.
- Secure local caching.
- Protection of VIN and personally identifiable information.
- Avoiding unnecessary transmission of vehicle information to third-party services.
- Verification of model, texture, and environment licensing.
- Usage limits and cost controls for AI generation services.

If an embedded WebView-based renderer is selected, restrict navigation, external resource loading, and communication bridges to explicitly authorized functionality.

The rendering engine must never have unauthorized access to vehicle controls, OBD command execution, or ECU communication.

---

## 17. Implementation Phases

Implement the feature progressively through clearly defined phases.

### Phase 1 — Project Analysis and Technology Selection

- Analyze the current application architecture.
- Evaluate suitable rendering technologies.
- Review existing services and dependencies.
- Identify legitimate 3D model providers.
- Evaluate licensing requirements.
- Identify associated costs and limitations.
- Define the integration architecture.
- Identify files and services requiring modifications.

### Phase 2 — Minimum Viable Product (MVP)

Implement a fully functional initial version containing:

- A genuine, licensed GLB or glTF vehicle model.
- A working interactive 3D rendering engine.
- Integration within the existing application.
- Full 360-degree touch rotation.
- Zoom functionality.
- Real-time vehicle color customization.
- Suitable lighting and shadows.
- A professional studio environment.
- Integration with registered vehicle information.
- Saving and restoring customization preferences.
- Loading and error handling.

If an exact licensed model is unavailable, use a clearly identified licensed demonstration model or display a model-unavailable state.

Never present a demonstration model as an exact representation of the user's vehicle.

### Phase 3 — Intelligent Vehicle Model System

Implement:

- Smart vehicle model matching.
- Centralized model library integration.
- Model downloading.
- Model caching.
- Available Backend integration.
- Model version management.
- Unavailable vehicle model requests.

### Phase 4 — Advanced Customization and Interactions

Implement supported features, including:

- Advanced paint materials.
- Wheel customization.
- Interior customization.
- Door animations.
- Lighting interactions.
- Preset camera angles.
- Environment switching.
- Advanced camera controls.

### Phase 5 — Intelligent DriveScope Integration

Implement:

- 3D Vehicle Health Map.
- Interactive diagnostic hotspots.
- Live Data integration.
- Maintenance Center integration.
- Vehicle-specific AI Assistant integration.

### Phase 6 — Optimization and Testing

Perform:

- Rendering performance optimization.
- Memory consumption testing.
- Battery consumption evaluation.
- UI/UX refinement.
- Loading and caching optimization.
- Error handling improvements.
- Security verification.
- Compatibility testing with existing application features.

Do not proceed to an advanced phase before verifying the stability of the previous phase.

Implement all technically achievable functionality without claiming that unavailable external integrations are complete.

---

## 18. Testing and Acceptance Criteria

Verify the following scenarios:

### Functional Testing

- Opening the Virtual Garage from the application.
- Selecting a registered vehicle.
- Automatically identifying the appropriate 3D model.
- Correctly distinguishing exact and approximate matches.
- Genuine 360-degree model rotation.
- Zooming in and out.
- Changing vehicle colors without reloading the model.
- Saving and restoring customizations.
- Switching vehicles without mixing models or preferences.
- Displaying only supported interactions.
- Switching viewing environments.
- Restoring the default vehicle appearance.
- Resetting the camera position.

### Reliability Testing

- Handling internet connection loss.
- Handling failed model downloads.
- Handling corrupted or unsupported model files.
- Loading cached models offline.
- Cancelling obsolete loading operations.
- Preventing duplicate downloads.
- Repeatedly opening and closing the Virtual Garage.
- Correct recovery from rendering failures.

### UI/UX Testing

- Arabic RTL compatibility.
- English LTR compatibility.
- Light Mode compatibility.
- Dark Mode compatibility.
- Dynamic application theme compatibility.
- Accessibility.
- Different screen sizes.
- Smooth gesture interactions.
- Appropriate loading and error states.

### Performance Testing

- Frame rate.
- CPU consumption.
- GPU consumption.
- Memory consumption.
- Battery consumption.
- Model loading time.
- Texture loading time.
- Application responsiveness.
- Resource disposal after leaving the screen.

### Regression Testing

Verify that the new feature does not interfere with:

- Bluetooth connectivity.
- OBD communication.
- ECU communication.
- Automatic diagnostics.
- Continuous Live Data monitoring.
- Smart notifications.
- Trip recording.
- Vehicle management.
- Maintenance Center.
- Vehicle Health History.
- Diagnostic History.
- AI Assistant.
- Existing Backend integrations.

After implementation, build and run the application on the emulator and perform all applicable tests.

Test performance on actual devices when available.

Do not treat emulator results as sufficient evidence that 60 FPS can be achieved on every physical device.

Clearly document all tests that could not be completed and the reasons.

---

## 19. Mandatory Development Rules

- Do not delete any existing feature, function, file, service, or component without my prior explicit approval.
- Do not duplicate existing functionality.
- Preserve the existing application architecture.
- Preserve the current visual identity and design system.
- Reuse existing services and state management mechanisms.
- Use all relevant available skills and development tools.
- Maintain clean, modular, secure, scalable, and maintainable code.
- Do not modify OBD communication unnecessarily.
- Do not modify the Firmware to implement this feature.
- Do not communicate directly with Gemini or model generation services from the application.
- Do not introduce fictional APIs or external services.
- Do not use invalid model URLs.
- Do not use unauthorized or unlicensed models.
- Do not activate paid services without my approval.
- Do not introduce fake production data.
- Do not create unnecessary dependencies.
- Do not introduce unused or duplicate code.
- Do not modify actual vehicle specifications as a result of virtual customization.
- Do not generate images, videos, screenshots, or screen recordings for the implementation report.
- Preserve all existing application features.
- Ensure that the Virtual Garage remains isolated from real vehicle control operations.
- Follow appropriate security and privacy practices throughout the implementation.

---

## 20. Final Documentation and Deliverables

After completing the implementation, create the following Markdown documentation files.

### 20.1 Implementation Report

Filename:

`3D_VIRTUAL_GARAGE_IMPLEMENTATION_REPORT.md`

The report must contain:

- Executive summary.
- Selected rendering technology.
- Reasons for selecting the technology.
- Technology comparison results.
- Implemented software architecture.
- All modified files.
- All newly created files.
- Completed features.
- Partially implemented features.
- Remaining features and dependencies.
- Technical names of screens, components, classes, and functions.
- Model sources.
- Model licensing information.
- Backend integration status.
- Security measures.
- Testing results.
- Performance measurements.
- Known issues.
- Technical limitations.
- Instructions for adding additional vehicles and models.
- Recommendations for future improvements.

### 20.2 Backend Requirements

Filename:

`3D_VIRTUAL_GARAGE_BACKEND_REQUIREMENTS.md`

The file must contain all requirements related to:

- Backend architecture.
- API endpoints.
- Database requirements.
- Model metadata.
- Asset storage.
- Model matching.
- User customizations.
- Administration panel.
- Model generation services.
- Licensing management.
- Authentication and authorization.
- Security.
- External integrations.
- Estimated operating costs.

### 20.3 Vehicle Asset Specifications

Filename:

`3D_VEHICLE_ASSET_SPECIFICATIONS.md`

The file must define:

- Supported 3D file formats.
- Model quality requirements.
- Recommended geometry complexity.
- File size limits.
- Texture size limits.
- Texture compression requirements.
- Unit and scale conventions.
- Vehicle orientation conventions.
- Coordinate system conventions.
- Component naming conventions.
- Material naming conventions.
- Material Mapping requirements.
- Separate vehicle component requirements.
- Animation requirements.
- Camera compatibility requirements.
- Interior requirements.
- Interactive hotspot requirements.
- Model capability metadata.
- Licensing and attribution requirements.
- Model validation procedures.
- Model optimization procedures.
- Model publication and approval procedures.

### 20.4 UI Component Registry

Update the existing `UI_COMPONENT_REGISTRY.md` file, if available.

Register all newly implemented screens, controls, cards, panels, and reusable components using their actual technical names and source file paths.

This must allow future modifications to be requested by referencing the specific technical name of a component.

---

## Final Instructions

I do not want a conventional implementation, a superficial demonstration, or a static graphical interface.

I require a professional, production-quality, scalable Virtual Garage that represents a meaningful and distinctive addition to DriveScope.

The user should feel that their actual vehicle exists inside a personal virtual garage, where they can:

- Explore its appearance.
- Interact with its supported components.
- Customize its visual characteristics.
- View its health information.
- Access diagnostic details.
- Monitor relevant live vehicle information.
- Review maintenance requirements.
- Interact with the existing vehicle-specific AI Assistant.

The system must establish a strong foundation for a future automotive Digital Twin experience.

Start by analyzing the current project, selecting the most suitable technology, and implementing a fully functional MVP.

Verify the MVP before progressively implementing advanced features according to technical feasibility, available assets, and existing Backend capabilities.

Do not stop at analysis, planning, architectural recommendations, or theoretical explanations.

Implement all achievable functionality, perform applicable testing, resolve discovered implementation issues, and provide the required documentation.

**Start implementation now.**
