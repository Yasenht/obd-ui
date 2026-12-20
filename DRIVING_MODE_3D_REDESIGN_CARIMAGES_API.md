
# Driving Mode Redesign and CarImagesAPI Integration — DriveScope

## 1. Main Objective

Redesign and enhance the existing **Driving Mode** feature within the DriveScope application.

I am not satisfied with the current vehicle models, visual presentation, rendering quality, camera angles, movement animations, or environmental realism.

I want to replace the default 3D vehicle models currently used in Driving Mode with higher-quality vehicle models provided by:

**https://carimagesapi.com/**

The objective is to create a premium, realistic, and visually impressive virtual driving experience that makes users feel as though their actual vehicle exists inside the application and moves in synchronization with real-time vehicle data.

The existing Driving Mode must be improved and extended rather than creating a separate feature that duplicates current functionality.

---

## 2. Existing Project Analysis

Before making any modifications:

- Perform a comprehensive analysis of the existing DriveScope project.
- Review `DRIVESCOPE_COMPLETE_PROJECT_DOCUMENTATION.md`, if available.
- Analyze the existing Driving Mode implementation.
- Analyze the existing 3D Virtual Garage.
- Identify the current sources of 3D vehicle models.
- Review the existing 3D rendering engine.
- Understand the current real-time vehicle motion synchronization system.
- Review camera controllers, lighting, shadows, reflections, and driving environments.
- Analyze the current animation system.
- Review performance and resource management.
- Identify the reasons behind the current visual quality limitations.
- Identify reusable services, components, and existing functionality.

Provide a clear explanation of the identified problems, the proposed improvements, and the reasons behind each technical decision.

Do not rebuild the entire application.

Do not delete any existing feature, function, service, component, file, or vehicle model without my prior explicit approval.

The default vehicle model used in Driving Mode may be replaced while preserving the existing model source as a fallback.

---

## 3. Comprehensive CarImagesAPI Research

Visit and thoroughly explore the following official pages:

- https://carimagesapi.com/
- https://carimagesapi.com/docs
- https://carimagesapi.com/cars-3d
- https://carimagesapi.com/pricing

Read the complete technical documentation and explore all relevant interactive demonstrations, integrations, examples, and available features.

Use all relevant available research and development skills.

Use browser automation and Playwright MCP, if available, to explore the interactive demonstrations and evaluate the provider's capabilities.

Investigate the following features:

- Vehicle Catalog.
- Vehicle Search.
- Manufacturer Lookup.
- Model Lookup.
- Generation Lookup.
- Model Year Matching.
- Interactive 3D Vehicle Models.
- GLB Model API.
- REST API.
- JavaScript Loader.
- Signed URLs.
- Vehicle Image API.
- Camera Angles.
- Vehicle Paint Colors.
- Manufacturer Logos.
- Global CDN Delivery.
- Image Formats.
- Image Resolutions.
- Lighting Options.
- Background Options.
- Rotation Controls.
- Zoom Controls.
- Authentication Mechanisms.
- API Keys.
- API Secrets.
- Request Limits.
- Caching Policies.
- Licensing Requirements.
- Commercial Usage Rights.
- Free and Paid Subscription Plans.

Identify all features that could meaningfully improve DriveScope.

Use all relevant, documented, and technically supported capabilities without introducing unnecessary functionality.

Do not assume that every feature is available under the free subscription plan.

Do not use fictional APIs, undocumented integration endpoints, or unsupported functionality.

Do not activate any paid subscription or billable service without my prior approval.

---

## 4. Intelligent Vehicle Identification and Model Matching

The system must automatically retrieve the most appropriate vehicle model for the currently selected vehicle within DriveScope.

Use existing vehicle information, including:

- Vehicle ID.
- Manufacturer / Make.
- Model.
- Manufacturing Year.
- Model Year.
- Generation.
- Trim.
- Body Type.
- Exterior Color.
- Market Region, when available.

### Required Workflow

1. Identify the currently selected vehicle.
2. Retrieve its specifications from the existing vehicle management system.
3. Search for the manufacturer using CarImagesAPI.
4. Identify the corresponding vehicle model.
5. Resolve the appropriate vehicle generation and production year range.
6. Retrieve the available 3D vehicle model.
7. Verify the matching result.
8. Apply the registered vehicle color when supported.
9. Display the selected model inside Driving Mode.

The model must update automatically when the user switches vehicles.

Do not require users to re-enter vehicle information already registered in DriveScope.

Do not rely exclusively on fuzzy matching.

Clearly distinguish between:

- Exact Match.
- Generation Match.
- Approximate Match.
- Model Unavailable.
- Model Loading Failed.

Do not display a different vehicle while claiming it is an exact representation of the user's actual vehicle.

Inspect provider fallback responses and ensure that generic placeholder models are not presented as genuine matches.

---

## 5. GLB Model Integration

Evaluate and implement the integration of CarImagesAPI GLB vehicle models with the existing 3D rendering engine.

Use the official REST API and documented model retrieval mechanisms.

Analyze retrieved models according to:

- Geometry Quality.
- Polygon Count.
- Mesh Structure.
- Material Structure.
- Texture Quality.
- Model Scale.
- Model Orientation.
- Vehicle Proportions.
- Wheel Geometry.
- Separate Vehicle Components.
- Available Animations.
- Material Customization Capabilities.
- File Size.
- Rendering Performance.
- Memory Consumption.

Determine whether the models contain independently controllable components, including:

- Front Wheels.
- Rear Wheels.
- Doors.
- Headlights.
- Taillights.
- Hood.
- Trunk.
- Steering Wheel.
- Interior Components.

Do not assume that independently animated components are available simply because the provider supports interactive 3D rotation.

If the wheels are part of a single combined mesh and cannot be rotated correctly, do not distort the vehicle or introduce unrealistic wheel animations.

In such cases:

- Use suitable dynamic road and environmental movement.
- Disable unsupported component animations.
- Preserve the existing compatible driving model as a fallback when necessary.
- Document the limitations.

Do not remove, conceal, or circumvent watermarks embedded in models provided under the free plan.

Verify that model downloading, rendering, caching, and customization comply with the provider's licensing requirements.

---

## 6. Complete Driving Mode UI/UX Redesign

Act as a professional UI/UX designer specializing in automotive applications, digital vehicle experiences, and interactive 3D rendering.

Improve Driving Mode in the following areas:

- Vehicle Model Quality.
- Vehicle Size.
- Vehicle Positioning.
- Camera Composition.
- Lighting.
- Shadows.
- Reflections.
- Vehicle Movement.
- Environmental Realism.
- Road Design.
- Gauge Layout.
- Visual Effects.
- Interactive Animations.

### Vehicle Presentation Requirements

- Display the vehicle prominently within the viewing area.
- Preserve realistic vehicle proportions.
- Use professional and carefully selected camera angles.
- Ensure proper vehicle positioning relative to the road surface.
- Create realistic ground shadows.
- Improve paint and glass reflections.
- Use soft and believable lighting.
- Improve the visual relationship between the vehicle, road, and surrounding environment.
- Avoid excessive controls that obstruct the vehicle.
- Provide a full-screen visualization mode.
- Maintain the existing DriveScope visual identity.

The vehicle must not appear to be floating above the road.

The model must be correctly positioned, scaled, and aligned with the driving environment.

The overall experience should feel like a premium automotive visualization rather than a basic 3D model demonstration.

---

## 7. Professional Dynamic Driving Environments

Analyze and improve the existing Driving Mode environments.

Support professionally designed environments, including:

- Coastal Road.
- Modern Highway.
- Night City.
- Desert Road.
- Mountain Road.
- Minimal Driving Environment.

Each environment should include suitable combinations of:

- Animated 3D road surfaces.
- Road markings.
- Smooth environmental movement.
- Realistic ground shadows.
- Environmental lighting.
- Vehicle reflections.
- Appropriate background elements.
- Speed-dependent environmental movement.
- Optional Motion Blur.
- Smooth environmental transitions.

The vehicle and environment must remain visually consistent.

Road movement and environmental animation must respond appropriately to the actual vehicle speed.

Optimize all environments to avoid excessive CPU, GPU, memory, and battery consumption.

These environments represent virtual driving scenes and must not be presented as the actual geographical location or route of the user's vehicle.

---

## 8. Real-Time Vehicle Motion Synchronization

Preserve and improve the existing **Real-Time 3D Vehicle Motion** implementation to ensure compatibility with the newly integrated vehicle models.

When the actual vehicle starts moving:

- The virtual vehicle must automatically enter its driving state.
- The road surface must move according to actual vehicle speed.
- The surrounding environment must respond to speed changes.
- Wheels must rotate when independent wheel geometry is available.
- Movement must increase smoothly during acceleration.
- Movement must decrease smoothly during deceleration.
- Road and wheel movement must stop when the vehicle stops.
- Steering animations must respond to reliable steering angle readings when available.
- Subtle body movement may simulate acceleration and deceleration.
- Supported vehicle lighting states should synchronize with reliable actual data.

Use available data from the existing Freematics ONE+ Model B integration, including:

- Vehicle Speed.
- Engine RPM.
- Engine Running Status.
- Acceleration.
- Deceleration.
- Steering Angle, when available.
- Transmission Gear, when available.
- Brake Status, when available.
- Exterior Lighting Status, when available.

Reuse the existing centralized Live Data service.

Do not create a duplicate sensor polling system.

Do not introduce unnecessary OBD requests.

Do not generate fake sensor readings or assume unsupported vehicle parameters are available.

Use suitable interpolation, smoothing, and frame-independent animation techniques to maintain fluid movement despite irregular sensor update intervals.

When the connection is lost or live readings become outdated:

- Stop using stale speed values.
- Gradually stop the synchronized animation.
- Clearly communicate that Live Data is unavailable.
- Automatically resume synchronization after fresh, reliable data becomes available.

Visual effects that are not based on measured vehicle parameters must be treated as approximate simulations.

---

## 9. Advanced Camera System

Improve the existing camera system using the documented CarImagesAPI capabilities and the current rendering engine.

Support suitable camera positions, including:

- Front View.
- Rear View.
- Left Side View.
- Right Side View.
- Front Three-Quarter View.
- Rear Three-Quarter View.
- Chase Camera.
- Low-Angle View.
- Wheel Close-Up View.
- Top View, when supported.
- Cinematic View.
- Free Orbit View while stationary.

The camera system must support:

- Smooth animated camera transitions.
- Adjustable camera distance.
- Camera reset.
- Automatic camera positioning.
- Manual camera selection.
- Full-screen viewing.
- Optional automatic camera movement.

Changing the camera angle must not require reloading the complete 3D model.

Prevent camera movement that clips through the vehicle geometry.

Do not allow camera effects to obstruct critical vehicle information, warning indicators, or diagnostic alerts.

Allow users to configure their preferred default camera position.

Restrict distracting camera controls, customization features, and cinematic interactions appropriately while the vehicle is moving.

---

## 10. Vehicle Paint and Appearance Customization

Use the officially supported paint color capabilities provided by CarImagesAPI.

Support available colors, including:

- Silver.
- Black.
- Dark Grey.
- Blue.
- Red.
- White.
- Original Paint.

Automatically associate the displayed vehicle appearance with the exterior color registered in DriveScope.

If the exact color is unavailable:

- Use the original model color.
- Offer the nearest supported color for user approval.
- Clearly communicate any visual approximation.

Investigate the differences between:

- Paint customization supported by the 2D Image API.
- Paint customization supported by the 3D model.
- Runtime material customization using the existing rendering engine.
- Custom paint services offered by the provider.

Do not assume that the 2D image color parameter automatically changes the materials of the GLB model.

If the model supports suitable material separation, reuse the existing Virtual Garage customization system, provided the applicable license permits such modifications.

Do not overwrite the actual vehicle profile because of virtual appearance changes.

---

## 11. Integration of High-Quality 2D Vehicle Images

In addition to interactive 3D vehicle models, evaluate and use the high-quality studio vehicle images available through CarImagesAPI.

Potential applications include:

- Fallback images when 3D loading fails.
- Driving Mode loading screens.
- Vehicle previews before loading a 3D model.
- Vehicle selection lists within Driving Mode.
- Camera angle previews.
- Reduced-performance visualization modes.
- Devices that cannot render interactive 3D models efficiently.

Use transparent-background vehicle images when supported by the selected subscription plan.

Do not replace the genuine interactive 3D rendering engine with a collection of static images without clearly informing the user.

The primary objective must remain genuine interactive 3D visualization.

Do not overwrite user-uploaded vehicle images or modify vehicle images on unrelated application screens without my approval.

---

## 12. Driving Mode Digital Dashboard

Improve the presentation of real-time vehicle information alongside the 3D model.

Display available parameters, including:

- Vehicle Speed.
- Engine RPM.
- Engine Coolant Temperature.
- Battery Voltage.
- Fuel Level.
- Current Trip Distance.
- Driving Duration.
- Transmission Gear.
- Vehicle Connection Status.

Use professionally designed digital gauges and circular instruments that remain consistent with the existing DriveScope design system.

Include:

- Smooth value transitions.
- Clear numerical readings.
- Appropriate typography.
- Compact information cards.
- Consistent unit formatting.
- Clear warning indicators.
- Unavailable data states.
- Stale data indicators.

The dashboard must not obstruct the vehicle visualization unnecessarily.

Preserve existing critical alert colors and audible notifications.

Reuse the existing gauge components, sensor services, and notification architecture instead of creating duplicate implementations.

---

## 13. API Keys, Secrets, and Configuration Management

Thoroughly analyze the CarImagesAPI authentication requirements.

If integration requires any of the following:

- API Key.
- API Secret.
- Signed URL Configuration.
- Domain Restrictions.
- Backend Configuration.
- Subscription Configuration.
- Environment Variables.

Provide clear instructions explaining:

1. The name of each required credential.
2. Its purpose.
3. How to obtain it.
4. The official dashboard URL.
5. The exact configuration file or secret management location.
6. The required environment variable name.
7. Whether the credential belongs to the Backend or the application.
8. How to enable the integration.
9. How to test the configuration.
10. How to rotate or replace credentials without modifying source code.

Use clear environment variable names, such as:

```env
CARIMAGES_API_BASE_URL=https://carimagesapi.com
CARIMAGES_API_KEY=
CARIMAGES_API_SECRET=
CARIMAGES_ENABLED=true
```

These names are suggestions and should follow the existing project configuration standards.

Add the required variable names to `.env.example` without including actual credentials.

### Mandatory Credential Security Requirements

- Never hardcode API secrets into the source code.
- Never include API secrets in Dart, JavaScript, Kotlin, Swift, or other client-side source files.
- Never expose secret credentials in the compiled mobile application.
- Store sensitive credentials within the Backend environment or an appropriate secret management system.
- Ensure real secret configuration files are excluded from Git.
- Never expose credentials in application logs.
- Never include credentials in implementation reports.
- Avoid transmitting credentials through insecure communication channels.
- Support credential rotation without rebuilding the mobile application.

Use the provider's official authentication mechanisms.

Do not ask me to share private API secrets in the conversation or insert them directly into source code.

If actual credentials are required before completing integration testing, clearly explain which credentials are missing and where I should configure them securely.

---

## 14. Backend Integration Requirements

Analyze the existing Backend APIs and application integration architecture before proposing any new endpoints.

If DriveScope already contains vehicle image retrieval or 3D model management services, extend them to support CarImagesAPI rather than creating duplicate services.

The Backend should be responsible for:

- Communicating with CarImagesAPI.
- Protecting sensitive provider credentials.
- Vehicle identification.
- Manufacturer and model searches.
- Vehicle generation matching.
- Retrieving approved 3D model URLs.
- Retrieving vehicle image URLs.
- Retrieving or generating authorized Signed URLs.
- Managing Signed URL expiration.
- Validating matching results.
- Detecting provider fallback models.
- Enforcing provider request limits.
- Deduplicating requests.
- Preventing unauthorized API usage.
- Handling external provider errors.
- Managing permitted caching.
- Monitoring provider usage.
- Controlling operating costs.

Create a separate Markdown file named:

`CARIMAGES_API_BACKEND_REQUIREMENTS.md`

The file must include:

- Complete Backend Integration Requirements.
- Existing APIs That Can Be Reused.
- Required New API Endpoints.
- Endpoint Paths.
- HTTP Methods.
- Request Parameters.
- Request and Response Schemas.
- JSON Examples.
- Authentication Requirements.
- Authorization Requirements.
- External API Configuration.
- Required Environment Variables.
- Signed URL Management.
- Model Matching Workflow.
- Error Handling.
- Rate Limits.
- Cache Policies.
- License Compliance.
- Security Requirements.
- Integration Testing Instructions.
- Expected Operating Costs.

I will implement the Backend requirements separately based on the documentation you provide.

Do not create a separate Backend inside the mobile application.

Prepare the application integration layer and clearly identify any missing Backend dependencies.

Do not fabricate successful API responses or claim that unavailable integrations are operational.

---

## 15. Performance Optimization and API Usage Management

The new model integration must not negatively affect application performance or existing vehicle monitoring services.

A vehicle model should be loaded when the selected vehicle changes or when no valid reusable asset is available.

Do not send new requests to CarImagesAPI for:

- Every animation frame.
- Every speed update.
- Every RPM update.
- Every camera movement.
- Every road animation update.

Implement suitable optimization techniques, including:

- Lazy Loading.
- Request Deduplication.
- Model Cache Management.
- Texture Optimization.
- Adaptive Rendering Quality.
- GPU Resource Management.
- Memory Management.
- Frame-Independent Animation.
- Efficient Model Loading.
- Cancellation of Obsolete Requests.
- Signed URL Renewal.
- Provider Rate Limit Handling.
- Error Recovery.
- Appropriate Cache Invalidation.

Do not repeatedly download a 3D model simply because the camera orientation has changed.

Do not cache, permanently store, or redistribute vehicle assets beyond the permissions granted by the provider's license.

Target a smooth rendering frame rate of 60 FPS on capable devices.

Provide reduced graphical quality for lower-performance devices.

Stop unnecessary rendering and dispose of GPU resources when the user leaves Driving Mode.

Ensure the following services continue operating without interference:

- Bluetooth connectivity.
- ECU communication.
- Automatic DTC Scanning.
- Continuous Live Data Monitoring.
- Trip Recording.
- GPS Tracking.
- Smart Notifications.
- Maintenance Tracking.
- AI Assistant.
- Backend Synchronization.

The 3D rendering engine must not interfere with the existing centralized OBD command queue.

---

## 16. Fallback and Error Handling System

Implement a reliable fallback mechanism for unavailable models, failed downloads, unsupported devices, and external API errors.

Use the following priority order:

1. An appropriate verified CarImagesAPI 3D model.
2. A compatible model from the existing trusted model source.
3. An approximate model from the same generation, subject to user approval.
4. A suitable CarImagesAPI vehicle image.
5. The existing saved vehicle image.
6. A clear model-unavailable state.

Preserve the existing model library and source integrations.

Do not delete existing models or assets.

Never present generic fallback models as accurate representations of the user's actual vehicle.

Clearly distinguish between:

- Vehicle Not Found.
- Exact Model Unavailable.
- Approximate Match Available.
- 3D Model Not Supported.
- Model Download Failed.
- Invalid or Expired Signed URL.
- API Request Limit Exceeded.
- Authentication Error.
- Internet Connection Unavailable.

Provide appropriate retry actions and user-friendly messages.

When a valid cached asset is available and its usage is permitted, support offline visualization.

Do not display misleading loading percentages or fake progress indicators.

---

## 17. Proposed Software Architecture

Use a clean, modular, secure, and maintainable architecture.

Potential components include:

- `CarImagesApiProvider`
- `CarImagesVehicleResolver`
- `CarImagesModelRepository`
- `CarImagesImageRepository`
- `DrivingMode3DRenderer`
- `DrivingModeVehicleViewer`
- `VehicleModelCapabilityResolver`
- `DrivingModeCameraController`
- `DrivingEnvironmentController`
- `VehicleMotionSynchronizationController`
- `VehiclePaintController`
- `VehicleModelCacheManager`
- `DrivingModeLiveDataOverlay`
- `DrivingModePerformanceManager`
- `VehicleModelFallbackController`

These component names are suggestions rather than mandatory naming requirements.

Follow the existing project naming conventions and architectural patterns.

Clearly separate:

- External API integration.
- Vehicle identification.
- Model matching.
- Asset loading.
- Resource caching.
- Vehicle motion synchronization.
- Rendering.
- Camera management.
- Environment management.
- User interface.
- Error handling.
- Configuration management.

Reuse equivalent components and services already available inside DriveScope.

Do not create duplicate responsibilities or unnecessary architectural complexity.

---

## 18. Explain All Planned and Implemented Changes

I require a clear explanation of every meaningful modification you make.

### Before Implementation

Explain:

- Problems identified in the existing Driving Mode.
- Current vehicle model quality limitations.
- Differences between the existing vehicle model provider and CarImagesAPI.
- Available CarImagesAPI capabilities.
- Selected rendering integration approach.
- Reasons behind technical decisions.
- Vehicle model retrieval workflow.
- Vehicle matching strategy.
- Motion synchronization approach.
- Proposed camera improvements.
- Proposed visual improvements.
- Files and services requiring modification.
- Existing components that can be reused.
- Required Backend functionality.
- Required API credentials.
- Potential licensing restrictions.
- Known limitations.
- Expected operating costs.

### After Implementation

Explain:

- What was modified.
- Why each modification was necessary.
- How the new system works.
- Which existing services were reused.
- Which components were improved.
- Which new components were created.
- Which CarImagesAPI capabilities were successfully integrated.
- Which capabilities are unavailable.
- Which features remain incomplete.
- Reasons for incomplete functionality.
- Testing procedures.
- Testing results.
- Performance measurements.
- Known technical limitations.
- Remaining Backend requirements.

Do not make unexplained or arbitrary architectural changes.

Do not delete existing functionality, files, or services without my prior approval.

---

## 19. Testing and Acceptance Criteria

### Vehicle Matching Testing

Verify:

- Successful vehicle identification.
- Accurate manufacturer matching.
- Accurate model matching.
- Accurate generation matching.
- Appropriate production year matching.
- Vehicle switching.
- Approximate model handling.
- Generic fallback model detection.
- Unavailable vehicle handling.

### 3D Rendering Testing

Verify:

- Successful GLB model retrieval.
- Model loading.
- Model rendering.
- Vehicle proportions.
- Model scale.
- Vehicle orientation.
- Ground alignment.
- Lighting quality.
- Shadow quality.
- Reflections.
- Camera movement.
- Camera transitions.
- Vehicle color customization when supported.
- Full-screen visualization.

### Motion Synchronization Testing

Verify:

- Automatic activation when the actual vehicle moves.
- Road movement synchronization.
- Environmental movement synchronization.
- Wheel rotation when supported.
- Smooth acceleration.
- Smooth deceleration.
- Correct stopping behavior.
- Engine idle visualization where supported.
- Connection loss handling.
- Automatic synchronization after reconnection.
- Stale Live Data handling.

### API Integration Testing

Verify:

- Valid API authentication.
- Invalid credential handling.
- Successful model retrieval.
- Successful vehicle image retrieval.
- Signed URL retrieval.
- Signed URL expiration.
- Rate limit handling.
- Provider timeout handling.
- Failed request handling.
- Request deduplication.
- Permitted caching.
- Internet connection loss.

### Performance Testing

Evaluate:

- Frame Rate.
- Model Loading Time.
- CPU Consumption.
- GPU Consumption.
- Memory Consumption.
- Battery Consumption.
- Network Consumption.
- External API Request Frequency.
- Resource Disposal.
- Application Responsiveness.

### Vehicle Coverage Testing

Test a representative selection of modern and older vehicles, including:

- Hyundai Sonata.
- Kia Sportage.
- Toyota Camry.
- Volkswagen Golf Mk4.
- BMW 3 Series.
- Mercedes-Benz C-Class.

Do not assume that every vehicle or generation in this list is available before verifying the actual provider catalog.

### UI/UX Testing

Verify:

- Arabic RTL support.
- English LTR support.
- Light Mode.
- Dark Mode.
- Dynamic Theme Customization.
- Different screen sizes.
- Loading states.
- Error states.
- Accessibility.
- Smooth animations.
- Clear diagnostic and safety indicators.

### Regression Testing

Verify that all existing application functionality remains operational, including:

- Bluetooth connectivity.
- OBD Diagnostics.
- ECU Communication.
- Automatic DTC Scanning.
- Continuous Live Data.
- Vehicle Health History.
- Maintenance Center.
- Trip Recording.
- GPS Tracking.
- AI Assistant.
- Smart Notifications.
- Fleet Management.
- Smart Parts Finder.
- 3D Virtual Garage.
- Dynamic Theme Customization.

After implementation, build and run the application on the emulator.

Perform all applicable automated and manual tests.

Clearly identify tests that require:

- Actual CarImagesAPI credentials.
- Backend implementation.
- A physical mobile device.
- A real Freematics ONE+ Model B device.
- A real vehicle.
- Additional subscription permissions.

Do not claim functionality has been successfully verified when the required dependencies are unavailable.

---

## 20. Mandatory Development Rules

- Analyze the existing project before making modifications.
- Use all relevant available development, research, UI/UX, and performance optimization skills.
- Do not delete any existing feature, function, service, component, file, or model without my prior explicit approval.
- Do not duplicate existing functionality.
- Do not rebuild the entire application.
- Preserve the existing DriveScope architecture.
- Preserve all existing diagnostic functionality.
- Preserve the current visual identity and application colors.
- Preserve Arabic and English language support.
- Preserve Light and Dark Mode compatibility.
- Reuse existing services and rendering components whenever possible.
- Maintain clean, modular, secure, and maintainable code.
- Avoid unnecessary dependencies.
- Avoid unnecessary API requests.
- Do not modify the Firmware for this feature.
- Do not transmit vehicle control commands to the actual vehicle.
- Do not introduce fictional APIs.
- Do not expose API secrets inside the mobile application.
- Do not use unauthorized credentials.
- Do not circumvent provider rate limits.
- Do not remove or conceal provider watermarks.
- Do not violate licensing requirements.
- Do not activate paid services without my approval.
- Do not introduce fake production data.
- Do not present incomplete integrations as completed functionality.
- Do not generate images, videos, screenshots, or screen recordings for the implementation report.

---

## 21. Final Documentation and Deliverables

Create the following Markdown documentation files after completing the implementation.

### 21.1 Driving Mode Implementation Report

Filename:

`DRIVING_MODE_3D_REDESIGN_IMPLEMENTATION_REPORT.md`

Include:

- Executive Summary.
- Existing Driving Mode Problems.
- Previous Model Quality Limitations.
- New Design Overview.
- Selected Technologies.
- Architecture Improvements.
- CarImagesAPI Integration.
- Model Loading Workflow.
- Vehicle Matching Workflow.
- Motion Synchronization Implementation.
- Camera System Improvements.
- Lighting and Shadow Improvements.
- Environment System Improvements.
- All Modified Files.
- All Newly Created Files.
- Reused Services and Components.
- Performance Optimization.
- Implemented Features.
- Incomplete Features.
- Testing Results.
- Performance Measurements.
- Known Limitations.
- Remaining Dependencies.

### 21.2 Backend Requirements

Filename:

`CARIMAGES_API_BACKEND_REQUIREMENTS.md`

Include:

- Complete Backend Integration Requirements.
- Required API Endpoints.
- Existing APIs That Can Be Reused.
- Request and Response Schemas.
- Authentication Requirements.
- Environment Variables.
- API Credentials.
- Signed URL Management.
- Vehicle Matching.
- Asset Retrieval.
- Request Limits.
- Caching Policies.
- Security Requirements.
- Error Handling.
- Integration Testing Instructions.
- Expected Operating Costs.

### 21.3 CarImagesAPI Setup Guide

Filename:

`CARIMAGES_API_SETUP_GUIDE.md`

Include:

- How to Create a CarImagesAPI Account.
- Official Dashboard Links.
- How to Obtain an API Key.
- How to Obtain an API Secret.
- Required Environment Variables.
- Exact Configuration File Paths.
- Secure Credential Storage Instructions.
- Backend Configuration Instructions.
- Integration Activation Steps.
- Connection Testing Instructions.
- Credential Rotation Instructions.
- Subscription Plan Requirements.
- Free Plan Limitations.
- Request Limits.
- Licensing Considerations.
- Potential Operating Costs.
- Production Deployment Instructions.
- Troubleshooting Guide.

This document must clearly explain every step I need to complete manually.

### 21.4 CarImagesAPI Features Analysis

Filename:

`CARIMAGES_API_FEATURES_ANALYSIS.md`

Include:

- All Investigated CarImagesAPI Features.
- Official Documentation References.
- Free Plan Capabilities.
- Paid Plan Capabilities.
- Supported Vehicle Categories.
- Supported Image Formats.
- Supported 3D Model Formats.
- Vehicle Matching Capabilities.
- Paint Color Capabilities.
- Camera Angle Capabilities.
- Lighting and Background Capabilities.
- Model Customization Capabilities.
- Supported Animation Capabilities.
- Independent Wheel Availability.
- Independent Component Availability.
- Integration Test Results.
- Model Quality Assessment.
- Current Provider Limitations.
- Comparison Between Existing and New Vehicle Models.
- Successfully Integrated Features.
- Features Suitable for Future Integration.
- Final Technical Recommendations.

### 21.5 UI Component Registry

Update the existing file:

`UI_COMPONENT_REGISTRY.md`

Register all modified and newly implemented:

- Driving Mode Screens.
- 3D Viewers.
- Camera Controls.
- Environment Controls.
- Vehicle Cards.
- Digital Gauges.
- Settings.
- Buttons.
- Dialogs.
- Loading Components.
- Error Components.

Use their actual technical names and exact source file paths.

This must allow me to request future modifications by referring to a specific component name.

---

## Final Instructions

I do not want a superficial modification that simply changes a vehicle image or replaces a model URL.

I require a comprehensive and professional redesign of the existing Driving Mode experience, including:

- High-quality vehicle models.
- Realistic vehicle positioning.
- Improved camera angles.
- Professional lighting.
- Realistic shadows and reflections.
- Smooth vehicle movement.
- Dynamic driving environments.
- Real-time vehicle motion synchronization.
- Modern digital gauges.
- Efficient resource management.
- Intelligent vehicle matching.
- Reliable API integration.
- Secure credential management.

Use all relevant and officially supported CarImagesAPI capabilities to improve DriveScope.

The final result must provide a realistic, interactive, smooth, and premium 3D driving experience synchronized with actual vehicle data.

Preserve all existing functionality and improve the current implementation rather than replacing the entire application architecture.

Begin by analyzing the project, thoroughly researching CarImagesAPI, and explaining the proposed changes.

Then implement all technically achievable improvements, optimize performance, perform applicable tests, and complete the required Markdown documentation.

If API keys, API secrets, Backend endpoints, subscription changes, or other configuration requirements are needed, clearly explain what is required, where it must be configured, and how I can activate it securely.

Do not activate any paid service without my prior approval.

Do not stop at analysis, planning, or theoretical recommendations.

**Start implementation now.**
