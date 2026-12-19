
# Smart Vehicle Parts Finder, Fluids Advisor, and Technical Specifications — DriveScope

## 1. Main Objective

Develop and integrate an advanced feature into the existing DriveScope application called:

**Smart Vehicle Parts Finder & Vehicle Specifications**

The objective is to create a comprehensive and intelligent automotive system capable of identifying compatible spare parts, original part numbers, aftermarket alternatives, engine oils, filters, operating fluids, and technical specifications based on the vehicle information already registered within the application.

Users must be able to identify the correct products and components required for vehicle maintenance and repairs without manually searching through multiple websites and catalogs.

The system must integrate with the existing DriveScope features, including:

- Vehicle Diagnostics.
- Vehicle Health History.
- Diagnostic History.
- Maintenance Center.
- AI Assistant.
- 3D Virtual Garage.
- Fleet Management.
- Smart Notifications.

The ultimate objective is to transform DriveScope from a vehicle diagnostic application into a comprehensive vehicle care, maintenance, and spare parts management platform.

---

## 2. Project Analysis Before Implementation

Before making any modifications:

- Perform a comprehensive analysis of the existing project and its software architecture.
- Review `DRIVESCOPE_COMPLETE_PROJECT_DOCUMENTATION.md`, if available.
- Understand the existing vehicle management system.
- Review the existing VIN decoding functionality.
- Review all currently integrated external services and APIs.
- Understand the existing DTC diagnostic and analysis systems.
- Review the Maintenance Center.
- Review the AI Assistant architecture.
- Review the Fleet Management system.
- Review the 3D Virtual Garage implementation.
- Understand the existing storage and Backend synchronization mechanisms.
- Identify all reusable services, functions, and components.
- Use all relevant available development, research, security, and UI/UX skills and tools.

Do not rebuild the application from scratch.

Do not delete any existing feature, function, service, component, or file without my prior explicit approval.

If equivalent functionality already exists, improve and extend it rather than creating duplicate implementations.

---

## 3. Automatic Vehicle Identification

The system must automatically retrieve the available information associated with the currently selected vehicle.

Use the following vehicle attributes whenever available:

- Vehicle ID.
- Manufacturer / Make.
- Model.
- Manufacturing Year.
- Model Year.
- Production Date.
- Generation.
- Trim Level.
- Body Type.
- Engine Code.
- Engine Displacement.
- Engine Power.
- Fuel Type.
- Transmission Type.
- Transmission Code.
- Drive Type.
- Market Region.
- Vehicle Identification Number (VIN).
- Manufacturer-specific equipment and option codes.

Reuse the existing vehicle profile and VIN decoding functionality.

Do not require users to re-enter information already registered within the application.

If important specifications are missing, request only the additional information required to identify compatible parts accurately.

Do not rely exclusively on the manufacturer, model, and manufacturing year, because vehicles with identical model names and production years may use different engines, transmissions, braking systems, and components.

Pay particular attention to vehicles commonly imported into Libya, including:

- European vehicles.
- American vehicles.
- Korean vehicles.
- Japanese vehicles.
- Chinese vehicles.
- Gulf-market vehicles.
- Older vehicle generations.

The system must support regional differences and manufacturer-specific configurations whenever the required information is available.

---

## 4. Automotive Data Provider and API Research

Conduct comprehensive research into legitimate automotive data providers and APIs.

Evaluate the following services and sources:

- NHTSA vPIC API.
- Fixaroo Parts API.
- eBay Browse API.
- TecDoc Web Service — TecAlliance.
- AutoPartsAPI.
- MOTOR Automotive Data.
- Olyslager.
- Kroon-Oil Connect.
- LIQUI MOLY Oil Guide.
- Castrol Oil Finder.
- MANN-FILTER Catalog.
- Bosch Automotive Catalog.
- MAHLE Catalog.
- NGK Catalog.
- Official vehicle manufacturer catalogs.
- Other suitable automotive data providers.

Research additional free, open-license, or commercially permitted automotive databases that may be suitable for DriveScope.

### Provider Evaluation Criteria

Compare each provider according to:

- Actual API availability.
- Official API documentation.
- Availability of a genuine free plan.
- Daily and monthly request limits.
- Supported manufacturers.
- Supported vehicle models.
- Supported manufacturing years.
- VIN lookup capabilities.
- Engine Code lookup capabilities.
- OEM and OE part number availability.
- Aftermarket part number availability.
- Cross-reference capabilities.
- Vehicle fitment information.
- Engine oil specifications.
- Fluid specifications and capacities.
- Filter compatibility information.
- Technical vehicle specifications.
- Product images.
- Data reliability.
- Data update frequency.
- Commercial usage permissions.
- Data caching and storage permissions.
- Redistribution permissions.
- Integration complexity.
- Subscription costs.
- Future scalability.

Prioritize free and commercially permitted data sources whenever possible.

Verify all service capabilities, pricing plans, limitations, and licensing requirements using official sources.

Do not assume that a publicly accessible catalog provides a public API or permits commercial data extraction.

Do not use fictional APIs, unauthorized private endpoints, or prohibited scraping techniques.

Do not activate paid subscriptions or billable services without my prior explicit approval.

---

## 5. Multi-Provider Smart Parts Engine

Develop a centralized and extensible system, tentatively named:

`SmartPartsMatchingEngine`

The system must support multiple automotive data providers rather than relying exclusively on a single external API.

Implement the following workflow:

1. Retrieve the selected vehicle's specifications.
2. Identify its exact engine, generation, trim, and transmission where possible.
3. Search the existing approved local or centralized database.
4. Search previously cached results where licensing permits.
5. Query available external automotive data providers.
6. Normalize results into a unified data structure.
7. Remove duplicate results.
8. Verify compatibility with the selected vehicle.
9. Resolve or clearly identify conflicting information.
10. Display verified results with their associated sources.
11. Record unavailable information and unsuccessful matching attempts.

Use a provider adapter architecture that allows new data providers to be added or replaced without rebuilding the entire system.

Implement appropriate:

- Provider prioritization.
- Request deduplication.
- Provider failover.
- Request caching.
- Rate limiting.
- Timeout handling.
- Error handling.
- Data normalization.

Only cache or permanently store provider information when permitted by its licensing terms.

---

## 6. Comprehensive Vehicle Parts Catalog

Create a comprehensive spare parts catalog organized according to vehicle systems and component categories.

### 6.1 Engine Components

Include available information for:

- Spark plugs.
- Ignition coils.
- Fuel injectors.
- Oil pumps.
- Timing belts.
- Timing chains.
- Timing components.
- Engine gaskets.
- Engine mounts.
- Drive belts.
- Pistons.
- Engine bearings.
- Other supported internal and external engine components.

### 6.2 Filters

Include:

- Engine oil filters.
- Engine air filters.
- Fuel filters.
- Cabin air filters.
- Transmission filters.
- Other available filtration components.

### 6.3 Cooling System

Include:

- Radiators.
- Water pumps.
- Thermostats.
- Coolant temperature sensors.
- Cooling fans.
- Coolant expansion tanks.
- Radiator caps.
- Coolant hoses.
- Other cooling system components.

### 6.4 Braking System

Include:

- Brake pads.
- Brake discs and rotors.
- ABS sensors.
- Brake calipers.
- Brake master cylinders.
- Brake hoses.
- Brake-related components.

### 6.5 Electrical System

Include:

- Batteries.
- Alternators.
- Starter motors.
- Fuses.
- Relays.
- Exterior lights.
- Interior lights.
- Electrical switches.
- Other supported electrical components.

### 6.6 Vehicle Sensors

Include:

- Oxygen Sensors.
- MAF Sensors.
- MAP Sensors.
- Crankshaft Position Sensors.
- Camshaft Position Sensors.
- Throttle Position Sensors.
- Engine Coolant Temperature Sensors.
- Fuel Pressure Sensors.
- Wheel Speed Sensors.
- Knock Sensors.
- Other compatible vehicle sensors.

### 6.7 Transmission System

Include:

- Transmission filters.
- Transmission gaskets.
- Transmission sensors.
- Clutch components.
- Transmission mounts.
- Other supported transmission components.

### 6.8 Suspension and Steering

Include:

- Shock absorbers.
- Struts.
- Control arms.
- Ball joints.
- Wheel bearings.
- Tie rods.
- Stabilizer links.
- Suspension bushings.
- Other steering and suspension components.

### 6.9 Fuel and Exhaust Systems

Include:

- Fuel pumps.
- Fuel injectors.
- Fuel pressure regulators.
- EGR valves.
- Catalytic converters.
- Diesel Particulate Filters (DPF).
- Exhaust sensors.
- Other available fuel and exhaust components.

The catalog must remain extensible and capable of supporting additional categories and components provided by future data sources.

---

## 7. Part Details Screen

When a user selects a spare part, display a professionally designed details screen containing all reliably available information.

### Part Information

Include:

- Part Name in Arabic.
- Part Name in English.
- Part Image.
- Original Equipment Number (OE).
- OEM Part Number.
- Manufacturer Part Number (MPN).
- Aftermarket Part Numbers.
- Brand.
- Part Category.
- Short Description.
- Component Function.
- Compatibility Status.
- Compatible Vehicle Models.
- Compatible Engine Codes.
- Technical Specifications.
- Physical Dimensions.
- Installation Location.
- Required Quantity.
- Previous Part Numbers.
- Superseded Part Numbers.
- Equivalent Replacement Numbers.
- Price, when available.
- Data Source.
- Last Updated Timestamp.

### Available User Actions

Allow users to:

- Copy the part number.
- Share part information.
- Add the part to Favorites.
- Add the part to a maintenance shopping list.
- Search for compatible alternatives.
- Open the original data source.
- Ask the AI Assistant about the part.
- View associated diagnostic faults.
- View the replacement history.

Keep all descriptions clear, concise, and practical.

Avoid unnecessary technical explanations and excessive amounts of text.

---

## 8. Smart Parts Compatibility Engine

Develop a centralized compatibility verification system.

Classify compatibility results into the following categories:

- **Verified Compatible:** Supported by verified vehicle fitment information.
- **Conditional Match:** Compatible only when specified conditions are satisfied.
- **Requires Verification:** Additional information or manual verification is required.
- **Not Compatible:** Confirmed incompatibility.
- **Unknown:** Insufficient information is available.

Verify compatibility using relevant information, including:

- Vehicle manufacturer.
- Model.
- Generation.
- Engine Code.
- Engine Displacement.
- Production Date.
- Model Year.
- Transmission Type.
- Transmission Code.
- Regional vehicle specifications.
- Manufacturer equipment codes.
- Physical dimensions.
- Installation position.
- Component-specific requirements.

Do not classify a part as compatible simply because the vehicle manufacturer, model, and year appear to match.

If data providers return conflicting results, clearly communicate the conflict and require further verification.

Do not generate unsupported compatibility confidence percentages.

Apply additional verification requirements to safety-critical components, including:

- Braking systems.
- Steering systems.
- Suspension systems.
- Airbags and restraint systems.
- Other safety-related components.

The system must prioritize accuracy and reliability over the number of search results.

---

## 9. Smart Oil and Fluids Advisor

Create a dedicated feature named:

**Oil & Fluids Advisor**

The feature must automatically identify the appropriate oils, lubricants, and operating fluids based on verified vehicle and engine specifications.

### 9.1 Engine Oil

Display the following information whenever reliably available:

- Recommended SAE viscosity grades.
- API specifications.
- ACEA specifications.
- Manufacturer-specific oil approvals.
- Recommended oil type.
- Engine oil capacity with filter replacement.
- Engine oil capacity without filter replacement.
- Compatible lubricant products.
- Original oil product number.
- Alternative approved products.
- Manufacturer-recommended replacement intervals.
- Operating condition requirements.
- Climate-related recommendations when officially documented.
- Severe-duty maintenance requirements when applicable.

Clearly distinguish between:

- Oil viscosity.
- Performance specification.
- Official manufacturer approval.
- Manufacturer product claims.

Do not determine oil compatibility based exclusively on viscosity.

Do not present a product claiming to meet a specification as officially manufacturer-approved unless that approval is verified.

### 9.2 Transmission Fluid

Display:

- Recommended transmission fluid type.
- Manufacturer fluid specification.
- Original fluid product number.
- Service refill capacity.
- Total transmission capacity.
- Compatible and approved alternative products.
- Replacement interval.
- Transmission filter part number.
- Relevant service requirements.

Support different transmission types, including:

- Automatic Transmission.
- Manual Transmission.
- CVT.
- DCT.
- DSG.

Clearly distinguish between the total transmission capacity and the amount required during a normal fluid replacement service.

### 9.3 Engine Coolant

Display:

- Recommended coolant type.
- Manufacturer coolant specification.
- Cooling system capacity.
- Mixing requirements when officially specified.
- Compatible coolant products.
- Replacement interval.

Do not determine coolant compatibility based exclusively on its color.

### 9.4 Additional Operating Fluids

Include available verified information for:

- Brake Fluid.
- Power Steering Fluid.
- Differential Oil.
- Transfer Case Fluid.
- Clutch Fluid.
- Air Conditioning Refrigerant.
- Air Conditioning Compressor Oil.
- AdBlue / Diesel Exhaust Fluid.
- Other manufacturer-specified operating fluids.

Never display guessed fluid specifications or capacities as official vehicle requirements.

When the required information cannot be verified, clearly indicate that it is unavailable.

---

## 10. Smart Filter Finder

Create a dedicated feature named:

`SmartFilterFinder`

The feature must automatically identify filters compatible with the user's selected vehicle.

Support:

- Engine Oil Filter.
- Engine Air Filter.
- Fuel Filter.
- Cabin Air Filter.
- Transmission Filter.

For each filter, display:

- Original OEM part number.
- OE reference numbers.
- Aftermarket part numbers.
- Manufacturer.
- Brand.
- Product image.
- Technical specifications.
- Physical dimensions.
- Compatibility status.
- Recommended replacement interval.
- Available alternative products.
- Price when available.

Evaluate data sources associated with brands such as:

- MANN-FILTER.
- Bosch.
- MAHLE.
- DENSO.
- FRAM.
- FILTRON.
- WIX.
- Other verified filter manufacturers.

Do not display a brand or product as compatible unless its fitment has been verified through reliable catalog information.

---

## 11. Vehicle Technical Specifications Center

Create a dedicated section named:

**Vehicle Technical Specifications**

The section must display practical technical information required for vehicle maintenance and ownership.

Include verified information such as:

### Battery Specifications

- Battery type.
- Battery capacity (Ah).
- Cold Cranking Amps (CCA).
- Battery voltage.
- Battery dimensions.
- Terminal orientation.
- Battery group size.
- AGM, EFB, or conventional battery requirements.
- Battery registration requirements, when applicable.

### Wheels and Tires

- Approved tire sizes.
- Recommended tire pressure.
- Wheel diameter.
- Wheel width.
- Bolt pattern.
- Wheel offset.
- Center bore diameter.
- Manufacturer-approved configurations.

### Ignition System

- Spark plug part number.
- Required spark plug quantity.
- Recommended spark plug gap.
- Spark plug material.
- Manufacturer specifications.
- Recommended replacement interval.

### Additional Specifications

- Exterior bulb types.
- Interior bulb types.
- Windshield wiper sizes.
- Fuel tank capacity.
- Engine oil capacity.
- Transmission fluid capacity.
- Coolant capacity.
- Refrigerant specifications.
- Manufacturer-specified torque values when supported by official technical references.

Do not use artificial intelligence to invent technical specifications that cannot be verified.

Clearly identify the source and applicability of all technical information.

---

## 12. Advanced Part Number Search

Implement a professional search engine supporting:

- Arabic part names.
- English part names.
- OEM Part Number.
- OE Number.
- Manufacturer Part Number (MPN).
- SKU.
- Barcode.
- EAN.
- GTIN.
- Brand.
- Component category.
- Technical specifications.

When a user enters a part number, display:

- Identified part name.
- Part function.
- Manufacturer.
- Technical specifications.
- Compatible vehicles.
- Equivalent part numbers.
- Alternative brands.
- Compatibility with the currently selected vehicle.

Clearly distinguish between:

- Original vehicle manufacturer part numbers.
- Aftermarket manufacturer part numbers.
- Retailer product identifiers.
- Barcodes.
- Internal catalog identifiers.

Support part number formatting differences, including spaces and hyphens, while preserving meaningful characters.

---

## 13. Smart Parts Scanner and Visual Recognition

Develop an optional feature named:

`SmartPartsScanner`

Allow users to:

- Scan product barcodes.
- Scan QR codes.
- Photograph printed part numbers.
- Extract part numbers using OCR.
- Photograph oil containers.
- Extract lubricant specifications from product labels.
- Photograph filter packaging.
- Search using extracted product information.

Evaluate the possibility of AI-assisted visual part recognition when suitable services are available.

The feature should be capable of attempting to identify:

- Component type.
- Visible manufacturer.
- Visible part number.
- Product label.
- Technical markings.
- Possible catalog matches.

If AI analysis is required, send the relevant information to the Backend.

The Backend must be responsible for communicating with Gemini or any other AI service.

Never expose AI service credentials inside the application.

Visual recognition and barcode scanning must not be treated as definitive proof of:

- Vehicle compatibility.
- Product authenticity.
- Product quality.
- Genuine OEM status.

All recognized products must undergo appropriate catalog and compatibility verification.

---

## 14. Integration with Vehicle Diagnostics

Integrate the Smart Parts Finder with the existing DTC diagnostic and AI analysis systems.

When a diagnostic fault is detected, allow users to view:

- Diagnostic Trouble Code.
- Short fault description.
- Affected vehicle system.
- Potentially associated components.
- Relevant component inspection recommendations.
- Original part numbers when verified.
- Compatible aftermarket alternatives.
- Component location when available.
- Related maintenance history.
- Links to detailed component information.

Add a contextual action inside existing diagnostic fault cards named:

**Related Parts**

Example:

If an oxygen sensor-related diagnostic fault is detected, the system should display applicable oxygen sensor information for the selected vehicle, including verified part numbers and sensor positions when available.

However, the existence of a diagnostic code must not automatically be interpreted as confirmation that a specific component is defective.

The system must recommend appropriate inspection or testing before suggesting replacement.

Do not automatically recommend purchasing replacement parts solely because they are associated with a DTC.

Never use Gemini to fabricate part numbers or unverified component compatibility.

Reuse the existing DTC analysis system rather than creating a duplicate diagnostic engine.

---

## 15. Integration with the Maintenance Center

Extend the existing Maintenance Center to automatically identify relevant products and components required for upcoming maintenance.

For example, when an engine oil change is approaching, display:

- Recommended oil specification.
- Required oil quantity.
- Compatible oil products.
- Original oil filter part number.
- Compatible aftermarket oil filters.
- Drain plug washer or seal when required and verified.
- Estimated cost when pricing information is available.
- Remaining distance before maintenance.
- Remaining time before maintenance.

### Maintenance Shopping List

Implement a feature named:

`MaintenanceShoppingList`

Allow users to automatically create a shopping list for a selected maintenance operation.

Supported maintenance operations may include:

- Engine Oil Service.
- Filter Replacement.
- Transmission Fluid Service.
- Brake Service.
- Cooling System Service.
- Spark Plug Replacement.
- Battery Replacement.
- Timing Belt Service.
- Other scheduled maintenance operations.

For each maintenance operation, generate a list containing:

- Required components.
- Required fluids.
- Verified part numbers.
- Recommended quantities.
- Compatible alternatives.
- Estimated costs when available.
- Purchase status.

Reuse the existing maintenance schedule and maintenance tracking services.

Do not create a separate maintenance management system.

Distinguish between manufacturer-recommended maintenance intervals and user-defined maintenance intervals.

---

## 16. Spare Parts Replacement History

Extend the existing vehicle maintenance records to support detailed spare parts replacement history.

For each replaced component, store:

- Part Name.
- OEM Part Number.
- Installed Part Number.
- Manufacturer.
- Brand.
- Installation Date.
- Odometer Reading at Installation.
- Replacement Reason.
- Associated Diagnostic Trouble Codes.
- Workshop Name, optional.
- Part Cost.
- Labor Cost.
- Total Cost.
- Warranty Duration.
- Warranty Expiration Date.
- Invoice or Supporting Documents.
- User Notes.

Allow users to:

- Review previous replacement records.
- Search replacement history.
- Filter by component category.
- View currently installed parts.
- Review previous component costs.
- Track warranty expiration.
- Identify repeatedly replaced components.
- Receive relevant warranty reminders.

Integrate this functionality with the existing Vehicle Health History and Maintenance Center.

Do not create duplicate maintenance records or unrelated storage systems.

---

## 17. AI Assistant Integration

Extend the existing vehicle-specific AI Assistant so users can ask questions such as:

- What engine oil is suitable for my vehicle?
- How many liters of engine oil does my vehicle require?
- What is the original oil filter part number?
- Is this spare part compatible with my vehicle?
- What alternative brands are available for this component?
- What battery specifications does my vehicle require?
- Which parts are required for my upcoming maintenance?
- What is the difference between these two products?
- Have I replaced this component before?
- Which components may be associated with the current diagnostic fault?
- Is this transmission fluid suitable for my vehicle?
- What filters should be replaced during my next service?

The application must collect the relevant vehicle information and verified catalog data before submitting the request to the Backend.

The Backend must analyze the request and communicate with Gemini when necessary.

AI responses must be:

- Concise.
- Clear.
- Practical.
- Relevant.
- Based on verified available data.
- Transparent about uncertainty.
- Supported by relevant source references whenever possible.

AI must be used to explain and organize automotive information, not to invent missing specifications or part numbers.

When reliable information is unavailable, clearly communicate that limitation.

Reuse the existing AI Assistant architecture.

Do not create a duplicate assistant or direct Gemini integration.

---

## 18. Integration with the 3D Virtual Garage

When the existing 3D Virtual Garage and selected vehicle model support component-level visualization, add an interactive feature named:

**3D Parts Explorer**

Allow users to:

- Explore available vehicle components.
- Highlight a selected component within the 3D model.
- View the component name.
- View its verified part number.
- View a short explanation of its function.
- Open detailed part information.
- View associated diagnostic faults.
- View maintenance-related components.
- Identify components associated with upcoming services.

Potential supported components include:

- Engine.
- Battery.
- Radiator.
- Oil Filter.
- Air Filter.
- Alternator.
- Brake Components.
- Fuel System Components.
- Suspension Components.
- Supported Sensors.

Evaluate the possibility of implementing an **Exploded View** for sufficiently detailed and appropriately licensed 3D models.

Do not present approximate or fictional component positions as verified real-world locations.

Reuse the existing 3D rendering engine.

Automatically hide unsupported component interactions.

The 3D Parts Explorer must remain a visualization feature and must not send control commands to the actual vehicle.

---

## 19. Fleet Management Integration

When Fleet Management functionality is available, extend the Smart Parts Finder to support authorized fleet-wide spare parts management.

Allow Fleet Owners and authorized managers to:

- Search parts for multiple fleet vehicles.
- Identify components shared by multiple vehicles.
- Compare oil and fluid requirements.
- Compare filter specifications.
- Generate combined maintenance shopping lists.
- Monitor component replacement costs.
- Identify repeatedly replaced components.
- Review spare parts warranties.
- Manage available parts inventory when supported.
- Receive low-stock notifications.
- Monitor fleet-wide maintenance requirements.
- Review upcoming parts purchasing needs.

Create or extend a suitable feature named:

`FleetPartsInventory`

Where appropriate, support:

- Product Name.
- Part Number.
- Brand.
- Available Stock.
- Minimum Stock Level.
- Purchase Price.
- Compatible Fleet Vehicles.
- Inventory Movement History.
- Assigned Maintenance Operations.

Respect the existing role-based permission system and multi-tenant data isolation.

Only allow users to access vehicle, inventory, and maintenance information for which they have explicit authorization.

---

## 20. UI/UX Design Requirements

Act as a professional UI/UX designer specializing in automotive applications.

Create a dedicated application section named:

**Parts & Specifications**

The main interface should include:

- Selected Vehicle Card.
- Smart Search Bar.
- Part Number Scanner.
- Oil & Fluids Advisor.
- Smart Filter Finder.
- Vehicle Parts Catalog.
- Vehicle Technical Specifications.
- Favorite Parts.
- Related Diagnostic Parts.
- Maintenance Shopping Lists.
- Parts Replacement History.

### Design Requirements

- Preserve the existing DriveScope visual identity.
- Preserve the existing application color palette.
- Support dynamic theme customization.
- Use professionally designed cards.
- Use rounded corners.
- Display high-quality product images when available and licensed.
- Include smooth interactive animations.
- Use Glassmorphism effects where appropriate.
- Implement intuitive navigation.
- Provide category-based browsing.
- Support search and filtering.
- Display compatibility status clearly.
- Provide appropriate loading states.
- Provide empty states.
- Provide clear error states.
- Support Arabic RTL.
- Support English LTR.
- Support Light Mode and Dark Mode.
- Support different phone and tablet screen sizes.
- Maintain accessibility and text readability.

### Part Compatibility Indicators

Use clear and consistent visual indicators for:

- Verified Compatible.
- Conditional Match.
- Requires Verification.
- Not Compatible.
- Information Unavailable.

Do not rely on color alone to communicate compatibility or safety-related information.

Keep the interface organized and avoid unnecessary text or excessive technical details.

Use all relevant available design skills and tools to deliver a professional, intuitive, and production-quality experience.

---

## 21. Backend Integration Requirements

Analyze all existing Backend endpoints and services before proposing additional functionality.

The Backend should be responsible for:

- External automotive data provider communication.
- Secure API credential management.
- Vehicle identification and matching.
- Parts compatibility verification.
- Data normalization.
- OEM part number lookup.
- Aftermarket part number lookup.
- Part number cross-references.
- Oil and fluid specifications.
- Filter compatibility information.
- Technical vehicle specifications.
- Data source attribution.
- Licensed data caching and storage.
- Favorite parts management.
- Maintenance shopping lists.
- Component replacement history.
- Fleet parts inventory.
- AI integration.
- Authorization enforcement.
- Request deduplication.
- Provider rate limits.
- Usage monitoring.
- Cost management.

### Backend Requirements Deliverable

Create a separate Markdown file named:

`SMART_VEHICLE_PARTS_BACKEND_REQUIREMENTS.md`

The file must include:

- Complete Backend integration requirements.
- Existing APIs that can be reused.
- Required new API endpoints.
- Endpoint paths.
- HTTP methods.
- Request parameters.
- Request headers.
- Request body schemas.
- Response body schemas.
- Authentication requirements.
- Authorization requirements.
- Validation rules.
- Error codes.
- Rate limits.
- Pagination requirements.
- JSON request examples.
- JSON response examples.
- Data provider integration requirements.
- Logical data model requirements.
- Vehicle-to-part relationships.
- OEM and aftermarket part relationships.
- Oil and fluid specification requirements.
- Data source tracking.
- Provider usage monitoring.
- Data caching requirements.
- Licensing requirements.
- Expected external service costs.
- Security and privacy requirements.

I will implement the required Backend functionality separately based on the documentation you provide.

Do not create a separate Backend or server-side database inside the mobile application.

Prepare the application integration layer and clearly identify missing Backend dependencies.

Do not fabricate successful API responses or claim unavailable integrations are fully operational.

---

## 22. Proposed Software Architecture

Implement a clean, modular, secure, and scalable architecture.

Potential components include:

- `VehiclePartsScreen`
- `PartsCatalogScreen`
- `PartDetailsScreen`
- `SmartPartsMatchingEngine`
- `PartsProviderAdapter`
- `VehiclePartsRepository`
- `PartsCompatibilityService`
- `OemPartLookupService`
- `PartsCrossReferenceService`
- `VehicleFluidSpecificationsService`
- `OilAdvisorScreen`
- `FilterFinderScreen`
- `TechnicalSpecificationsScreen`
- `PartsScannerScreen`
- `PartsScannerService`
- `MaintenanceShoppingListScreen`
- `PartsReplacementHistoryScreen`
- `DtcPartsIntegrationService`
- `PartsFavoritesService`
- `FleetPartsInventoryService`
- `PartsDataCacheManager`

These names are suggestions rather than mandatory class or file names.

Follow the project's existing architectural patterns and naming conventions.

Reuse existing services whenever equivalent functionality is available.

Maintain clear separation between:

- Vehicle identification.
- External data providers.
- Parts matching.
- Compatibility verification.
- Data normalization.
- Backend communication.
- Application state management.
- User interface.
- Data storage.
- AI integration.
- Maintenance integration.
- Fleet integration.

Do not introduce unnecessary dependencies or unused components.

---

## 23. Security, Privacy, and Data Quality

Implement appropriate security and data quality practices, including:

- Secure storage of external API credentials within the Backend.
- HTTPS communication.
- Authentication and authorization.
- Vehicle ownership verification.
- Fleet membership verification.
- Resource-level access control.
- Multi-tenant data isolation.
- Secure VIN handling.
- Input validation.
- API response validation.
- Rate limiting.
- Request abuse prevention.
- Data integrity verification.
- Source attribution.
- Data freshness tracking.
- Secure local caching.
- License compliance.
- Secure logging practices.

Do not transmit unnecessary personal information to external automotive data providers.

Every verified part number, compatibility result, or technical specification must retain appropriate source information.

Distinguish between:

- Official manufacturer data.
- Licensed automotive catalog data.
- Aftermarket manufacturer information.
- Retailer-provided data.
- User-provided information.
- AI-generated explanations.
- Unverified information.

Handle conflicting, outdated, incomplete, and unavailable data appropriately.

Never present AI-generated guesses as official automotive specifications.

---

## 24. Performance and Resource Optimization

The new system must not negatively affect existing DriveScope performance.

Implement:

- Lazy Loading.
- Pagination.
- Search debouncing.
- Request deduplication.
- Efficient product image loading.
- Licensed data caching.
- Controlled cache expiration.
- Provider timeout handling.
- Request cancellation.
- Efficient state management.
- Offline support for permitted cached information.
- Appropriate retry mechanisms.
- Prevention of unnecessary API requests.
- Monitoring of external request quotas.
- Secure cache isolation between accounts and vehicles.

Do not repeatedly query external providers for unchanged vehicle information.

Do not introduce additional OBD polling merely because the Parts & Specifications screen is open.

Ensure that existing monitoring, diagnostics, trip recording, and notification services continue operating without interference.

---

## 25. Implementation Phases

Implement the system progressively through clearly defined phases.

### Phase One — Research and Architecture

- Analyze the existing project.
- Identify reusable functionality.
- Research actual automotive data providers.
- Verify free API availability.
- Verify commercial licensing requirements.
- Evaluate geographic vehicle coverage.
- Compare integration options.
- Define the multi-provider architecture.
- Identify Backend requirements.

### Phase Two — Minimum Viable Product (MVP)

Implement a genuinely functional initial version containing:

1. Integration with the selected vehicle profile.
2. Automatic retrieval of available vehicle specifications.
3. At least one working and appropriately licensed automotive data integration, when credentials and access are available.
4. Vehicle parts search.
5. Display of available OEM and aftermarket part numbers.
6. Compatibility status.
7. Verified engine oil specifications when available.
8. Oil, air, fuel, and cabin filter lookup.
9. Part number search.
10. A professional user interface.
11. Loading and error handling.
12. Backend integration preparation.

If a required provider or API is unavailable, clearly communicate the limitation rather than introducing fake production data.

### Phase Three — Intelligent Application Integration

Implement:

- DTC-to-Parts Mapping.
- Maintenance Center integration.
- Maintenance Shopping Lists.
- Parts Replacement History.
- Warranty Tracking.
- AI Assistant integration.

### Phase Four — Advanced Features

Implement supported functionality, including:

- Barcode Scanner.
- OCR.
- AI-assisted Parts Recognition.
- Advanced Cross-Reference Search.
- Compatible Alternative Comparison.
- Price Comparison.
- Advanced Technical Specifications.
- 3D Parts Explorer.
- Fleet Parts Inventory.

### Phase Five — Optimization and Verification

Perform:

- Performance optimization.
- API request optimization.
- Security testing.
- Compatibility testing.
- Data quality validation.
- User interface refinement.
- Regression testing.
- Documentation.

Do not proceed to advanced phases without verifying the stability of previous implementations.

---

## 26. Testing and Acceptance Criteria

### Vehicle Identification Testing

Verify:

- Automatic retrieval of registered vehicle information.
- Accurate vehicle context selection.
- Engine-specific component matching.
- Transmission-specific component matching.
- Regional vehicle variations.
- Handling of missing vehicle specifications.
- Correct vehicle switching.

### Parts Catalog Testing

Verify:

- Part name search.
- OEM part number lookup.
- Aftermarket part number lookup.
- Cross-reference search.
- Component category browsing.
- Product information display.
- Duplicate result prevention.
- Compatibility classification.
- Handling conflicting provider information.
- Handling unavailable component data.

### Oil and Fluid Testing

Verify:

- Engine-specific oil recommendations.
- Correct distinction between viscosity and manufacturer approval.
- Engine oil capacity information.
- Transmission fluid specifications.
- Transmission refill capacity information.
- Coolant specifications.
- Handling unavailable fluid specifications.
- Prevention of unsupported recommendations.

### Integration Testing

Verify:

- DTC-to-Parts Mapping.
- Maintenance Center integration.
- Maintenance Shopping List generation.
- Parts Replacement History.
- Warranty notifications.
- AI Assistant integration.
- 3D Virtual Garage integration.
- Fleet Management integration.
- Account and vehicle data isolation.

### Reliability Testing

Verify:

- External API failures.
- Rate limit handling.
- Internet connection loss.
- Provider timeouts.
- Invalid provider responses.
- Missing vehicle data.
- Unsupported vehicle models.
- Offline cached data handling.
- Accurate source attribution.
- Request cancellation when switching vehicles.

### Security Testing

Verify:

- Protection of API credentials.
- Authorization enforcement.
- Vehicle data isolation.
- Fleet data isolation.
- Prevention of unauthorized resource access.
- Secure handling of VIN information.
- Input and response validation.

### Vehicle Coverage Testing

Test a representative selection of vehicles, including:

- Toyota.
- Hyundai.
- Kia.
- Volkswagen.
- BMW.
- Mercedes-Benz.
- Ford.
- Chevrolet.
- Nissan.
- Honda.
- Mazda.
- Other supported manufacturers.

Include older vehicles such as the Volkswagen Golf Mk4, model year 2002.

Test multiple engine variants of the same vehicle model to verify that compatibility results do not rely exclusively on manufacturer, model, and year.

### Regression Testing

Ensure that all existing DriveScope functionality remains operational:

- Bluetooth connectivity.
- ECU communication.
- OBD Diagnostics.
- Automatic DTC Scanning.
- Continuous Live Data Monitoring.
- Vehicle Health History.
- Vehicle Health Baseline.
- Maintenance Center.
- Smart Notifications.
- Trip Recording.
- GPS Tracking.
- Odometer Synchronization.
- AI Assistant.
- PDF Reports.
- 3D Virtual Garage.
- Real-Time 3D Vehicle Motion.
- Authentication.
- Fleet Management.
- Dynamic Theme Customization.

After implementation, build and run the application on the emulator.

Perform all applicable automated and manual tests.

Clearly distinguish between:

- Verified working functionality.
- Functionality tested using isolated test data.
- Functionality requiring Backend integration.
- Functionality requiring external API credentials.
- Functionality requiring licensed automotive data.
- Functionality requiring physical vehicle testing.

Do not claim successful testing for features that could not be verified.

---

## 27. Mandatory Development Rules

- Analyze the existing project before making modifications.
- Do not delete any existing feature, function, service, component, or file without my prior explicit approval.
- Do not duplicate existing functionality.
- Do not rebuild the application from scratch.
- Preserve the current application architecture.
- Preserve the existing visual identity.
- Preserve the existing color customization system.
- Preserve all existing diagnostic functionality.
- Reuse existing services and components.
- Use all relevant available skills and development tools.
- Maintain clean, modular, secure, and scalable code.
- Avoid unnecessary dependencies.
- Avoid unnecessary Backend API requests.
- Do not modify the Firmware for this feature.
- Do not introduce unnecessary OBD commands.
- Do not communicate directly with Gemini from the application.
- Do not expose external service credentials.
- Do not introduce fictional APIs.
- Do not use fake production data.
- Do not use unauthorized automotive databases.
- Do not violate provider licensing requirements.
- Do not fabricate part numbers.
- Do not fabricate oil specifications.
- Do not fabricate fluid capacities.
- Do not assume part compatibility.
- Do not automatically recommend replacement without appropriate diagnostic evidence.
- Do not activate paid services without my approval.
- Do not treat incomplete integrations as completed functionality.
- Do not generate images, videos, screenshots, or screen recordings for the implementation report.

---

## 28. Final Documentation and Deliverables

After completing the implementation, create the following Markdown files.

### 28.1 Implementation Report

Filename:

`SMART_VEHICLE_PARTS_IMPLEMENTATION_REPORT.md`

Include:

- Executive Summary.
- Implementation Overview.
- Software Architecture.
- Selected Data Providers.
- Provider Selection Reasons.
- Vehicle Identification Workflow.
- Parts Matching Architecture.
- Compatibility Verification Logic.
- Oil and Fluid Advisor Implementation.
- Filter Finder Implementation.
- Technical Specifications Implementation.
- Diagnostic Integration.
- Maintenance Integration.
- AI Assistant Integration.
- Fleet Management Integration.
- 3D Virtual Garage Integration.
- All Modified Files.
- All Newly Created Files.
- Technical Names of Screens and Components.
- Completed Features.
- Partially Implemented Features.
- Remaining Features.
- Missing Dependencies.
- Security Measures.
- Testing Results.
- Performance Considerations.
- Known Limitations.
- Production Readiness Assessment.

### 28.2 Backend Requirements

Filename:

`SMART_VEHICLE_PARTS_BACKEND_REQUIREMENTS.md`

Include:

- Complete Backend Integration Requirements.
- Existing APIs That Can Be Reused.
- Required New API Endpoints.
- Request and Response Schemas.
- JSON Examples.
- Logical Data Model Requirements.
- Vehicle-to-Part Matching Requirements.
- External Provider Integration.
- Authentication and Authorization.
- Data Storage Requirements.
- Data Caching Requirements.
- Source Attribution.
- Licensing Requirements.
- Security Requirements.
- Fleet Integration.
- AI Integration.
- Provider Usage Limits.
- Expected Operating Costs.

### 28.3 Automotive Data Providers Research

Filename:

`AUTOMOTIVE_DATA_PROVIDERS_RESEARCH.md`

Include:

- All Researched Automotive Data Providers.
- Official Website Links.
- Official API Documentation Links.
- Available Free Plans.
- Paid Subscription Plans.
- Request Limits.
- Authentication Requirements.
- Commercial Usage Permissions.
- Data Storage Permissions.
- Supported Vehicle Manufacturers.
- Supported Vehicle Models.
- Supported Production Years.
- Regional Coverage.
- OEM Part Number Availability.
- Aftermarket Part Number Availability.
- Compatibility Information.
- Oil and Fluid Information.
- Filter Information.
- Technical Specifications.
- Product Image Availability.
- Actual Integration Test Results.
- Known Provider Limitations.
- Estimated Operating Costs.
- Recommended Primary Provider.
- Recommended Secondary Providers.
- Recommended Fallback Strategy.
- Reasons for Final Provider Selection.

Clearly distinguish between providers that were researched and providers that were successfully integrated and tested.

### 28.4 UI Component Registry

Update the existing `UI_COMPONENT_REGISTRY.md`, if available.

Register all new screens, cards, buttons, dialogs, search components, panels, and reusable interface components.

Include their actual technical names and exact source file paths.

This must allow me to request future modifications by referencing specific component names.

---

## Final Instructions

I require a professional, intelligent, and scalable automotive parts and technical specifications system.

The application must automatically identify the user's registered vehicle and help determine:

- Original spare part numbers.
- Compatible aftermarket alternatives.
- Suitable engine oils.
- Manufacturer oil specifications.
- Required fluid capacities.
- Compatible oil filters.
- Compatible air filters.
- Compatible fuel filters.
- Compatible cabin filters.
- Battery specifications.
- Tire specifications.
- Relevant technical vehicle information.
- Components associated with diagnostic faults.
- Products and materials required for upcoming maintenance.
- Previously replaced components and their warranties.

The system must integrate naturally with the existing DriveScope diagnostic, maintenance, AI, fleet management, and 3D Virtual Garage functionality.

I do not want an isolated spare parts catalog that duplicates existing features.

I want an intelligent, centralized automotive care platform that connects:

**Vehicle Identification → Diagnostics → Component Information → Compatibility Verification → Maintenance → Replacement History.**

Prioritize:

- Accurate Automotive Data.
- Verified Part Compatibility.
- Free and Commercially Permitted Data Sources.
- Reliable Technical Specifications.
- Professional UI/UX.
- Security.
- Data Privacy.
- Clean Software Architecture.
- Performance.
- Scalability.
- Maintainability.
- Preservation of Existing Functionality.

Accuracy is more important than returning a large number of results.

Start by analyzing the existing project and researching legitimate automotive data providers.

Implement a functional MVP, verify its reliability, and progressively develop the advanced functionality.

Do not stop at analysis, planning, or theoretical recommendations.

Implement all technically achievable features, perform applicable testing, resolve implementation issues, and complete all required Markdown documentation.

**Start implementation now.**
