# Update the Vehicle Image API and Improve the Vehicle Selection and Registration Workflow

## 1. Replace the Existing Vehicle Image API

Replace the current Vehicle Image API with the following Wikimedia Commons API endpoint:

```text
https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrnamespace=6&gsrlimit=1&prop=imageinfo&iiprop=url&iiurlwidth=300&format=json&origin=*&gsrsearch={make} {model} {year} front -intitle:rear -intitle:interior filetype:bitmap
```

### API Integration Requirements

- Replace `{make}`, `{model}`, and `{year}` dynamically with the selected vehicle's manufacturer, model, and manufacturing year.
- Properly URL-encode the search query before sending the request.
- Extract the vehicle image URL from the API response.
- Display the retrieved image inside the existing Vehicle Information Card.
- Automatically update the image whenever the selected vehicle changes.
- Display a loading indicator while retrieving the image.
- Display the default vehicle placeholder if no image is found or the API request fails.
- Implement image caching to avoid unnecessary API requests.
- Prevent images from previously selected vehicles from appearing after switching vehicles.
- Respect Wikimedia Commons image licensing and attribution requirements.
- Preserve the existing vehicle image size, positioning, and card design.

## 2. Redesign the Vehicle Selection Interface

Simplify the current Vehicle Selection and Registration interface by separating vehicle selection from vehicle registration.

The default interface must be dedicated exclusively to selecting an existing vehicle.

### Vehicle Selection Interface

The interface must contain:

- A single title: **Select Vehicle**.
- A search input field.
- A list of registered vehicles retrieved from the existing database.
- An **Add New Vehicle** button located below the vehicle selection area.

Remove the combined "Vehicle Selection and Registration" title and do not display vehicle registration fields by default.

The search functionality must continue to support:

- Vehicle manufacturer (Make).
- Vehicle model (Model).
- Vehicle nickname.
- Vehicle Identification Number (VIN).

The Add New Vehicle button must always be available, regardless of whether the search returns matching results.

## 3. Add New Vehicle Interface

When the user presses the **Add New Vehicle** button, switch the interface from Vehicle Selection Mode to Vehicle Registration Mode.

Display only the vehicle registration fields and the Save Vehicle button.

### Registration Fields

- Vehicle Manufacturer (Make) — searchable dropdown.
- Vehicle Model (Model) — searchable dropdown.
- Manufacturing Year (Year) — dropdown.
- Vehicle Nickname — text input.
- Vehicle Identification Number (VIN) — text input.

The manufacturer, model, and manufacturing year must remain interconnected selection lists to prevent spelling errors and invalid vehicle information.

### Registration Mode Requirements

- Hide the vehicle search input.
- Hide the search button, if present.
- Hide the registered vehicle list and search results.
- Display only the vehicle registration form.
- Display a primary **Save Vehicle** button below the registration fields.
- Provide a back button to return to the Vehicle Selection interface.
- Validate all required fields before saving.
- Use the existing APIs and database services.
- Prevent duplicate VIN records.
- Display appropriate loading, validation, and error states.

Vehicle selection and vehicle registration must never be displayed simultaneously within the same interface.

## 4. Behavior After Successfully Adding a Vehicle

After the user presses the Save Vehicle button and the vehicle has been successfully registered in the database:

1. Display a brief success notification.
2. Close the vehicle registration form.
3. Automatically return to the Vehicle Selection interface.
4. Refresh the registered vehicle list.
5. Ensure that the newly registered vehicle appears in the available search results.
6. Allow the user to manually select the newly registered vehicle or any other registered vehicle.

Do not automatically assign the newly registered vehicle as the Active Vehicle.

The user must explicitly select a vehicle from the Vehicle Selection interface.

If the registration fails, keep the registration form open, preserve the entered information, and display an appropriate error message.

## 5. Behavior After Selecting a Vehicle

When the user selects a vehicle from the registered vehicle list:

- Immediately assign the selected vehicle as the Active Vehicle.
- Automatically close the Vehicle Selection bottom sheet or dialog.
- Update the Vehicle Information Card with the selected vehicle's details.
- Retrieve the vehicle image using the new Wikimedia Commons API.
- Automatically proceed to the next step of the existing application workflow.
- Enable the available diagnostic functionality after verifying that the Bluetooth connection is active.

### Important Requirements

- Do not display an additional confirmation window.
- Do not display another vehicle selection dialog.
- Do not display the vehicle registration form again.
- Do not require the user to press an additional confirmation or Continue button.
- Do not reopen the vehicle selection interface after a successful selection.
- Do not delay progression to the next step while waiting for the vehicle image to load.

Selecting a vehicle must be sufficient to complete the selection process and continue to the next step automatically.

## 6. Required User Workflow

### Selecting an Existing Vehicle

Open Vehicle Selection → Search for a Vehicle → Select Vehicle → Close Selection Interface → Proceed to the Next Step.

### Registering a New Vehicle

Open Vehicle Selection → Press Add New Vehicle → Display Registration Form → Enter Vehicle Information → Save Vehicle → Return to Vehicle Selection → Select Vehicle → Proceed to the Next Step.

## 7. General Implementation Requirements

- Implement only the modifications described in this prompt.
- Preserve the existing application color palette, typography, and design system.
- Maintain the existing Bluetooth connection requirements and diagnostic validation mechanisms.
- Reuse existing components, APIs, database services, and state management mechanisms.
- Do not create unnecessary screens, dialogs, or confirmation steps.
- Prevent duplicate requests and repeated navigation events.
- Ensure that the interface remains responsive and supports both Arabic RTL and English LTR layouts.
- Preserve all unrelated application functionality.

## Final Objective

Deliver a clean, intuitive, and streamlined vehicle selection and registration experience with clearly separated interfaces, fewer unnecessary interactions, automatic progression after vehicle selection, and vehicle image retrieval through the new Wikimedia Commons API.
