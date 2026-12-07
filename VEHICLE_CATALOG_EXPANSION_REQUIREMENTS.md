# Expand Vehicle Brands, Models, and Vehicle Selection System

## 1. Objective

Improve the existing vehicle management system in the driveScop application by expanding the supported vehicle manufacturers, models, generations, manufacturing years, engine configurations, and vehicle categories.

The objective is to allow users to register a wider range of vehicles, including both legacy and modern vehicles from different international markets.

## 2. Expand Vehicle Manufacturer Coverage

Add support for as many vehicle manufacturers as possible, including but not limited to:

### German Manufacturers
- Volkswagen, BMW, Mercedes-Benz, Audi, Porsche, Opel, and MINI.

### Japanese Manufacturers
- Toyota, Nissan, Honda, Mazda, Mitsubishi, Suzuki, Subaru, Lexus, Infiniti, Isuzu, and Daihatsu.

### Korean Manufacturers
- Hyundai, Kia, Genesis, KGM (SsangYong), and Daewoo.

### American Manufacturers
- Ford, Chevrolet, GMC, Dodge, Jeep, Chrysler, Cadillac, Lincoln, Buick, RAM, and Tesla.

### French Manufacturers
- Peugeot, Renault, Citroën, and DS Automobiles.

### Italian Manufacturers
- Fiat, Alfa Romeo, Ferrari, Maserati, Lamborghini, and Lancia.

### British Manufacturers
- Land Rover, Range Rover, Jaguar, Bentley, Rolls-Royce, MG, and Aston Martin.

### Chinese Manufacturers
- Chery, Geely, BYD, Haval, Great Wall, Changan, JAC, GAC, Jetour, Dongfeng, BAIC, Hongqi, Tank, Exeed, and others.

### Other Manufacturers
- Škoda, SEAT, CUPRA, Volvo, Dacia, Lada, Tata, Mahindra, Proton, and other available manufacturers.

Do not limit the vehicle selection system to the manufacturers listed above.

Pay particular attention to vehicles commonly available in Libya, North Africa, and Middle Eastern markets.

## 3. Vehicle Models and Specifications

For each manufacturer, provide available information such as:

- Vehicle Model.
- Model Generation.
- Manufacturing Year.
- Trim Level.
- Engine Type.
- Engine Displacement.
- Engine Code, when available.
- Fuel Type.
- Transmission Type.
- Body Type.
- Drive Type.
- Manufacturer Logo.
- Vehicle Image.
- Production Market, when available.

Include older and newer vehicle models whenever reliable data is available.

Support gasoline, diesel, hybrid, plug-in hybrid, and electric vehicles.

Do not assume that all vehicles of the same model and manufacturing year have identical engine configurations or diagnostic capabilities.

## 4. Vehicle Data API Integration

Research and integrate a reliable free or open vehicle data API or dataset that provides extensive international vehicle coverage.

Evaluate available sources based on:

- Manufacturer Coverage.
- Model Coverage.
- Manufacturing Year Coverage.
- Legacy Vehicle Coverage.
- European, Asian, American, and Middle Eastern Market Coverage.
- Data Accuracy.
- API Availability.
- Rate Limits.
- Commercial Usage Terms.
- Offline Data Availability.

Prefer extending the existing vehicle data service rather than introducing a duplicate service.

Implement local caching to reduce unnecessary API requests and improve vehicle selection performance.

Do not hardcode the entire vehicle catalog inside UI components.

If a single data source does not provide sufficient international coverage, evaluate combining multiple reliable sources through a centralized vehicle data service.

Document all selected data sources and their limitations.

## 5. VIN Decoding and Manual Vehicle Registration

Improve the existing vehicle registration process.

Support:

- Automatic VIN decoding, when available.
- Automatic manufacturer identification.
- Automatic model identification.
- Automatic manufacturing year identification.
- Automatic retrieval of available vehicle specifications.
- Manual vehicle registration.
- Manual correction of incorrectly decoded information.
- Manual entry of manufacturers and models that are unavailable in the catalog.

Users must be able to register their vehicles even when VIN decoding fails or their vehicle is not included in the available dataset.

Never prevent vehicle registration solely because the external vehicle API does not recognize the vehicle.

## 6. Vehicle Selection UI/UX

Improve the existing Add Vehicle interface.

Use an intuitive selection workflow:

1. Select Manufacturer.
2. Select Vehicle Model.
3. Select Manufacturing Year.
4. Select Generation or Trim, when available.
5. Select Engine Configuration.
6. Select Fuel Type.
7. Select Transmission Type.
8. Enter or retrieve VIN.
9. Confirm Vehicle Information.

Provide:

- Searchable manufacturer lists.
- Manufacturer logos.
- Searchable model lists.
- Alphabetical sorting.
- Frequently selected manufacturers.
- Responsive dropdowns.
- Automatic filtering of related fields.
- Smooth interactive animations.
- Loading indicators.
- Offline support, where possible.
- Manual entry options.
- Clear error handling.

Preserve Arabic RTL, English LTR, Light Mode, and Dark Mode support.

## 7. Vehicle Images and Manufacturer Logos

Integrate the expanded vehicle catalog with the existing vehicle image and manufacturer logo services.

- Automatically retrieve the correct manufacturer logo.
- Automatically retrieve an appropriate vehicle image based on the manufacturer, model, generation, and manufacturing year when available.
- Reuse existing image caching mechanisms.
- Preserve user-selected custom vehicle images.
- Never overwrite custom images during automatic vehicle information updates.
- Provide fallback images when an accurate vehicle image is unavailable.
- Do not display an unrelated vehicle image as an exact model match.

## 8. Integration with Vehicle Diagnostics

Ensure that newly registered vehicles integrate correctly with all existing driveScop features, including:

- Bluetooth Communication.
- Automatic OBD Protocol Detection.
- Manual Protocol Selection.
- ECU Communication.
- DTC Diagnostics.
- Live Data Monitoring.
- Automatic Diagnostic Scanning.
- Smart Notifications.
- Sensor Anomaly Detection.
- Vehicle Health History.
- Vehicle Health Baseline.
- Vehicle Health Score.
- Maintenance Management.
- AI Vehicle Assistant.
- PDF Reports.

Adding a vehicle to the catalog must not automatically imply that all its diagnostic systems are supported.

Actual diagnostic capabilities must continue to be determined dynamically through the Freematics ONE+ Model B device and supported vehicle protocols.

## 9. Mandatory Development Rules

- Analyze the existing vehicle management system before implementation.
- Do not delete any existing functionality or vehicle information without my prior explicit approval.
- Do not duplicate existing services, functions, models, or components.
- Reuse and improve existing implementations.
- Preserve all previously registered vehicles.
- Maintain compatibility with existing vehicle records.
- Prevent duplicate manufacturers and models.
- Normalize manufacturer names and aliases, such as VW and Volkswagen.
- Maintain clean, secure, modular, and organized code.
- Avoid unnecessary API requests and dependencies.
- Preserve existing Backend integrations.
- Do not modify the firmware unless technically necessary.

## 10. Backend Requirements and Documentation

If new or modified Backend endpoints are required, create a dedicated Markdown file named:

`VEHICLE_CATALOG_BACKEND_REQUIREMENTS.md`

Document:

- Required API Endpoints.
- Vehicle Catalog Data Structures.
- Manufacturer and Model Identifiers.
- VIN Decoding Requirements.
- Search and Filtering Requirements.
- Pagination.
- Caching Requirements.
- Request and Response Examples.
- Authentication and Authorization.
- Validation Rules.
- Error Handling.
- Existing Endpoint Reuse.
- New Backend Dependencies.

Do not redesign the Backend database or create a separate Backend system.

Also create or update:

- `VEHICLE_CATALOG_IMPLEMENTATION.md`
- `CHANGELOG.md`
- `TEST_REPORT.md`

Document all modifications, selected data sources, coverage limitations, and test results.

## Final Instructions

Start by analyzing the existing vehicle catalog, vehicle registration workflow, API services, and user interfaces.

Expand the available vehicle manufacturers, models, generations, manufacturing years, and specifications as extensively as technically possible.

Improve the vehicle selection experience while preserving all existing functionality and registered vehicle records.

Do not stop at recommendations. Proceed with actual implementation, integration, testing, and documentation.

Start implementation now.
