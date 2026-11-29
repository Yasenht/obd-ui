# Implement AI-Powered Analysis for Saved Vehicle Health Records

## 1. Objective

Extend the existing Vehicle Health History functionality by allowing users to request AI-powered analysis of previously saved diagnostic records.

The application already retrieves and displays vehicle health records stored in the database, including diagnostic trouble codes, fault descriptions, diagnostic measurements, and other diagnostic information.

The new functionality must allow the user to submit an existing diagnostic record to the backend for comprehensive analysis using the existing Gemini integration.

This feature must be added without replacing or modifying the existing diagnostic history functionality.

## 2. Add an AI Analysis Button to the Diagnostic Record Details Page

When the user opens a previously saved Vehicle Health record, retrieve and display its information using the existing API and current interface.

After successfully retrieving the diagnostic record, display a new button within the record details page.

**English button label:** Analyze Record with AI

**Arabic button label:** تحليل السجل بالذكاء الاصطناعي

Display a short description explaining the purpose of this feature.

**English description:**

"Analyze this diagnostic record using artificial intelligence to identify potential root causes, relationships between detected faults, and recommended diagnostic procedures."

**Arabic description:**

"يمكنك تحليل سجل الفحص باستخدام الذكاء الاصطناعي لتحديد الأسباب المحتملة للأعطال والعلاقة بينها والحصول على توصيات للفحص والإصلاح."

### Button Requirements

- Use an appropriate AI or analysis icon.
- Follow the existing application design system.
- Display the button only after successfully retrieving the diagnostic record.
- Do not automatically initiate AI analysis when opening the record.
- Initiate analysis only when the user explicitly presses the button.
- Do not require an active Bluetooth connection.
- Do not perform a new vehicle diagnostic scan.
- Do not modify the original stored diagnostic information.

## 3. Collect the Existing Diagnostic Record Data

When the user presses the Analyze Record with AI button, collect all relevant diagnostic information from the currently displayed record.

The collected data must include all available information, such as:

- Diagnostic record ID.
- Vehicle ID.
- Vehicle manufacturer.
- Vehicle model.
- Manufacturing year.
- Diagnostic date and time.
- Vehicle health status.
- Stored Diagnostic Trouble Codes (DTCs).
- Detected Diagnostic Trouble Codes.
- Pending and permanent trouble codes.
- Existing trouble code descriptions.
- Existing fault explanations.
- ECU and control module information.
- Freeze Frame Data.
- Recorded Live Data.
- Sensor readings and measurement units.
- Diagnostic test results.
- System warnings.
- Any additional diagnostic information stored within the selected record.

Use the existing diagnostic record models and retrieved API response as the data source.

Do not collect data from another diagnostic record or from the vehicle's current live state.

Do not fabricate missing diagnostic information.

The purpose is to analyze the complete historical diagnostic record as a unified diagnostic case.

## 4. Send the Diagnostic Record to the Backend API

Prepare a structured request containing the diagnostic record data and send it to the backend analysis endpoint.

The request must include the diagnostic record ID, vehicle ID, preferred analysis language, and all relevant diagnostic information required by the backend API contract.

The backend should validate the submitted information against the original stored diagnostic record.

### Important Architecture Requirements

- The frontend is responsible for collecting and submitting the diagnostic record data.
- The backend is responsible for processing the request and communicating with Gemini.
- The frontend must never communicate directly with Gemini.
- Gemini API keys and credentials must remain exclusively within the backend.
- Reuse the existing API client, authentication mechanism, request models, and error handling services.
- Avoid sending unnecessary personal information or sensitive vehicle identifiers to Gemini.

## 5. Backend AI Analysis Using Gemini

The backend already contains an existing Gemini integration.

Reuse the existing Gemini service, configuration, credentials, and implementation.

The backend must prepare a comprehensive AI analysis prompt using the submitted diagnostic information and the authoritative diagnostic record stored in the database.

The purpose of the AI analysis is not simply to explain individual trouble codes. The existing diagnostic record already contains those explanations.

Instead, Gemini must analyze the relationship between all available diagnostic information to identify potential underlying problems.

### Required Analysis

The AI analysis should provide:

- An overall summary of the vehicle's diagnostic condition.
- Potential root causes of the detected problems.
- Relationships between different trouble codes.
- Potential common causes affecting multiple systems.
- Possible primary and secondary faults.
- Supporting evidence from diagnostic measurements.
- Abnormal sensor readings, when available.
- Possible electrical or mechanical problems.
- Recommended diagnostic procedures.
- Suggested inspection priorities.
- Potential repair recommendations.
- Relevant safety warnings.
- Additional information required to confirm the diagnosis.
- Limitations of the analysis.

The analysis must clearly distinguish confirmed diagnostic observations from possible causes.

AI-generated recommendations must not be presented as confirmed mechanical failures without supporting evidence.

## 6. Expected API Response

The frontend must be prepared to receive a structured JSON response from the backend.

The following is a proposed response structure that should be reviewed and adapted to the existing backend conventions.

```json
{
  "success": true,
  "message": "Diagnostic record analyzed successfully.",
  "data": {
    "analysis_id": "analysis_123",
    "record_id": "record_456",
    "vehicle_id": "vehicle_789",
    "status": "completed",
    "language": "en",
    "summary": "Overall diagnostic analysis.",
    "severity": "moderate",
    "possible_causes": [
      {
        "title": "Potential root cause",
        "description": "Detailed technical explanation.",
        "related_dtcs": ["P0300", "P0171"],
        "supporting_evidence": [],
        "confidence": "medium",
        "recommended_checks": []
      }
    ],
    "fault_relationships": [
      {
        "related_dtcs": ["P0300", "P0171"],
        "description": "Explanation of the possible relationship."
      }
    ],
    "recommended_tests": [],
    "repair_recommendations": [],
    "safety_warnings": [],
    "missing_information": [],
    "limitations": [],
    "generated_at": "2026-11-29T12:00:00Z"
  }
}
```

This structure is illustrative only and must not be treated as an existing or verified API response.

The final frontend implementation must follow the actual backend response contract.

## 7. Display the AI Analysis Results

After receiving a successful API response, display the analysis within a dedicated section on the existing diagnostic record details page.

**Section title:** AI Diagnostic Analysis

**Arabic title:** التحليل الذكي لسجل الفحص

The analysis section should appear below the existing diagnostic information.

Do not replace or hide the original diagnostic results.

### Display Requirements

Organize the response into clear sections:

1. Overall Diagnostic Summary.
2. Fault Severity.
3. Possible Root Causes.
4. Relationships Between Trouble Codes.
5. Supporting Diagnostic Evidence.
6. Recommended Diagnostic Procedures.
7. Repair Recommendations.
8. Safety Warnings.
9. Missing Diagnostic Information.
10. Analysis Limitations.

Use cards or expandable sections to present lengthy technical explanations.

- Display all available information returned by the backend.
- Do not display raw JSON to the user.
- Do not truncate technical explanations.
- Support Arabic and English.
- Support RTL and LTR layouts.
- Use the existing application color palette and typography.
- Clearly identify the content as AI-generated diagnostic analysis.

## 8. Loading and Error Handling

While the backend is processing the analysis request:

- Display a loading indicator.
- Disable the Analyze Record with AI button.
- Prevent duplicate analysis requests.
- Display an appropriate progress message.

**English message:**

"Analyzing your diagnostic record. Please wait..."

**Arabic message:**

"جاري تحليل سجل الفحص وتحديد الأسباب المحتملة للأعطال، يرجى الانتظار..."

Handle all applicable failure scenarios, including:

- Network connection failure.
- Request timeout.
- Invalid diagnostic record.
- Diagnostic record not found.
- Insufficient diagnostic information.
- Authentication or authorization failure.
- Gemini service failure.
- Invalid AI response.
- API rate limits.
- Internal server errors.

If the analysis fails, preserve the original diagnostic record, display an appropriate error message, and allow the user to retry.

Never display fabricated analysis results.

## 9. Save and Retrieve AI Analysis Results

When the backend successfully generates an analysis, associate the analysis with the original diagnostic record and save it using the existing database functionality where supported.

When the user opens the same diagnostic record again:

- Retrieve any previously saved AI analysis.
- Display the saved analysis without making another Gemini request.
- Preserve the original diagnostic information.
- Allow the user to explicitly request a new analysis using a Regenerate Analysis button.

Do not automatically generate a new analysis every time the diagnostic record is opened.

## 10. Review Existing Backend APIs

Before requesting any new endpoint, review all existing API documentation, services, and backend capabilities.

Determine whether an existing endpoint already supports:

- Comprehensive diagnostic record analysis.
- Gemini-powered diagnostic analysis.
- Submission of complete diagnostic datasets.
- Storage of AI analysis results.
- Retrieval of previously generated analysis.

Reuse existing endpoints whenever possible.

If an existing endpoint partially supports the required functionality, document the required modifications instead of requesting a duplicate endpoint.

## 11. Create Backend Requirements Documentation

Create a Markdown file in the project root directory named exactly:

`updata_api.md`

If this file already exists, update it without removing unrelated requirements.

The file must clearly explain the backend functionality required to support AI analysis of previously saved Vehicle Health records.

### Proposed Analysis Endpoint

If no suitable endpoint exists, propose the following endpoint:

**Method:** POST

**Path:** `/api/vehicles/{vehicle_id}/health-records/{record_id}/ai-analysis`

### Endpoint Responsibilities

- Receive the diagnostic record data from the frontend.
- Validate authentication and authorization.
- Verify vehicle and diagnostic record ownership.
- Validate the submitted diagnostic information against the stored record.
- Collect the authoritative diagnostic data.
- Prepare the comprehensive analysis prompt.
- Send the diagnostic information to the existing Gemini service.
- Process and validate the Gemini response.
- Convert the analysis into a structured JSON response.
- Save the analysis with the original diagnostic record.
- Return the analysis results to the frontend.

### Required Backend Documentation

For each genuinely missing or modified endpoint, document:

- Endpoint purpose.
- HTTP method.
- Endpoint path.
- Authentication requirements.
- Required request headers.
- Path parameters.
- Request body.
- Required and optional fields.
- Data types.
- Validation rules.
- Complete JSON request example.
- Complete successful JSON response example.
- Complete failure JSON response examples.
- HTTP status codes.
- Gemini integration requirements.
- Expected response structure.
- Database storage requirements.
- Analysis retrieval requirements.
- Timeout and retry behavior.
- Duplicate request prevention.
- Frontend integration instructions.

If the existing diagnostic record details endpoint can return the saved AI analysis, reuse or extend it rather than requesting an unnecessary additional endpoint.

Clearly distinguish existing verified endpoints from proposed backend requirements.

## 12. Required User Workflow

The complete user workflow must be:

1. Select a registered vehicle.
2. Open Vehicle Health History.
3. Select a previously saved diagnostic record.
4. Retrieve and display the diagnostic record using the existing API.
5. Display the Analyze Record with AI button.
6. The user presses the analysis button.
7. Collect the diagnostic record data.
8. Send the data to the backend analysis endpoint.
9. The backend processes the data using Gemini.
10. The backend returns the structured AI analysis.
11. Display the analysis below the existing diagnostic record information.
12. Save the analysis for future review.

The entire workflow must operate using previously stored diagnostic information without requiring Bluetooth connectivity or a new diagnostic scan.

## 13. Testing and Acceptance Criteria

Verify that:

- The existing diagnostic history functionality continues to work.
- Previously saved diagnostic records are retrieved correctly.
- The AI analysis button appears after the record is successfully loaded.
- AI analysis is initiated only when requested by the user.
- The correct diagnostic record data is submitted.
- Data from different vehicles or diagnostic sessions is never mixed.
- The frontend correctly processes successful and failed API responses.
- The complete AI analysis is displayed correctly.
- Previously saved analysis can be retrieved.
- Duplicate analysis requests are prevented.
- Analysis works without Bluetooth connectivity.
- Arabic and English layouts work correctly.
- Missing backend requirements are documented in `updata_api.md`.

## 14. Important Implementation Instructions

- Implement this feature as an addition to the existing diagnostic record details page.
- Do not create an unnecessary separate diagnostic workflow.
- Do not remove or replace existing features.
- Do not modify the original diagnostic record data.
- Do not modify existing Bluetooth communication or diagnostic commands.
- Do not replace the existing individual DTC explanation functionality.
- Do not automatically analyze every diagnostic record.
- Reuse existing components, services, models, and APIs.
- Reuse the existing Gemini backend integration.
- Do not implement Gemini communication directly in the frontend.
- Do not invent API endpoints or simulate successful responses.
- If the required backend endpoint is unavailable, prepare the frontend integration structure and document the missing requirements in `updata_api.md`.
- Clearly identify functionality that remains blocked until backend implementation is completed.
- Preserve the existing application architecture and design system.

## 15. Final Deliverables

After completing the implementation, provide:

- A summary of the implemented functionality.
- The location of the new AI analysis button.
- The diagnostic data collection mechanism.
- The API request and response handling implementation.
- The AI analysis results interface.
- A list of existing APIs and services reused.
- A list of created and modified files.
- The completed `updata_api.md` file for the backend developer.
- Test and build results.
- Any remaining backend dependencies or implementation limitations.

## Final Objective

Allow users to open any previously saved Vehicle Health record and request comprehensive AI-powered analysis by pressing a dedicated button.

The frontend must submit the existing diagnostic record data to the backend, where the existing Gemini integration will analyze potential root causes, relationships between faults, and relevant diagnostic recommendations.

The returned analysis must be displayed clearly within the existing diagnostic record details page while preserving all original diagnostic information and existing application functionality.
