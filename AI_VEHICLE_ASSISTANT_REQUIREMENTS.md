# AI Vehicle Assistant — Technical Requirements and Implementation Specification

## 1. Feature Overview and Objective

I want to introduce a new feature into the existing application called:

**AI Vehicle Assistant — Personalized Intelligent Vehicle Assistant**

The objective is to provide a dedicated AI-powered assistant for every registered vehicle within the application.

Users should be able to ask questions about their vehicles and receive personalized answers, diagnostic insights, explanations, and maintenance recommendations based on actual vehicle data and historical records.

I do not want a generic automotive chatbot that provides general information about vehicles. I want an intelligent assistant that understands the specific vehicle's condition, diagnostic history, maintenance records, sensor readings, and overall health.

Each vehicle must have its own independent conversation history and diagnostic context.

Information belonging to one vehicle must never be mixed with information belonging to another vehicle.

---

## 2. Mandatory Development Rules

Before starting implementation, thoroughly analyze the existing project and understand all current functionality related to:

- Vehicle Management.
- Vehicle Diagnostics.
- DTC Analysis.
- Artificial Intelligence Integration.
- Vehicle Health History.
- Maintenance Management.
- Live Sensor Data.
- Vehicle Health Baseline.
- Backend API Integration.
- User Interface and Navigation.
- Existing Application Architecture.

The following rules are mandatory throughout the development process:

- Do not delete any existing file, function, service, component, or feature without informing me beforehand and obtaining my explicit approval.
- Do not remove or disable any existing working functionality.
- Do not introduce duplicate implementations.
- If a required feature already exists, improve and extend it instead of creating a duplicate.
- Reuse existing API services.
- Reuse existing models and UI components.
- Reuse existing DTC analysis functionality.
- Reuse existing historical diagnostic analysis functionality.
- Reuse the existing Vehicle Health Baseline system.
- Preserve the existing application architecture.
- Preserve the application's visual identity and design language.
- Do not present fabricated or simulated information as genuine vehicle data.
- Do not integrate Gemini API directly into the application.
- Do not build a new Backend.
- Do not design or modify the Backend database.
- Do not introduce unnecessary architectural changes.
- Do not modify the firmware unless a genuine technical requirement makes it necessary.

The scope of this task is application-side development, preparation of Backend API integrations, and comprehensive documentation of all Backend requirements.

---

## 3. AI Vehicle Assistant Concept

Every registered vehicle must have a dedicated AI assistant associated with its unique Vehicle ID.

When a user opens the assistant for a particular vehicle, all questions and answers must be associated with that specific vehicle.

The assistant must use the actual available vehicle information whenever relevant, while also being able to provide general automotive knowledge when necessary.

Clearly distinguish between:

- Vehicle-specific information.
- General automotive knowledge.
- Confirmed diagnostic information.
- Historical vehicle information.
- AI-generated interpretations.
- Potential causes.
- Unverified assumptions.
- Unavailable information.

The assistant must support multi-turn conversations so users can ask follow-up questions without repeating the entire problem or providing the same information again.

---

## 4. Vehicle Data Sources

The assistant must be able to utilize all relevant information available for the selected vehicle, subject to user authorization and Backend capabilities.

### 4.1. Basic Vehicle Information

- Vehicle ID.
- VIN.
- Manufacturer.
- Model.
- Model Year.
- Engine Type.
- Engine Displacement.
- Fuel Type.
- Transmission Type.
- Odometer Reading.
- Odometer Data Source.
- Supported Diagnostic Protocols.
- Supported ECUs.
- Supported Vehicle Systems.
- Supported PIDs.
- Detected Vehicle Capabilities.

### 4.2. Diagnostic Trouble Codes — DTCs

- Current Faults.
- Active Faults.
- Confirmed Faults.
- Stored Faults.
- Pending DTCs.
- Permanent DTCs.
- Historical Faults.
- Recurring Faults.
- Faults That Disappeared.
- Previously Cleared Faults.
- Faults That Returned After Repairs.
- Fault Severity.
- Possible Fault Causes.
- Previous DTC Analysis Results.
- Reporting Electronic Control Units.
- Related Vehicle Systems.

### 4.3. Freeze Frame Data

- Sensor readings recorded when a fault was captured.
- Vehicle Speed.
- Engine RPM.
- Engine Temperature.
- Engine Load.
- Fuel Pressure.
- Fuel Trim Values.
- Control Module Voltage.
- Vehicle Operating Conditions.
- Any additional available Freeze Frame information.

### 4.4. Vehicle Health History

- Previous Diagnostic Sessions.
- Diagnostic Session Dates and Times.
- Historical Diagnostic Results.
- Previous AI Analysis Results.
- First Detection Date of Each Fault.
- Last Detection Date of Each Fault.
- Fault Occurrence History.
- Fault Progression Over Time.
- Potential Relationships Between Faults.
- Historical Comparison Results.
- Successfully Scanned Systems.
- Unsupported Vehicle Systems.
- Inaccessible Vehicle Systems.

### 4.5. Maintenance History

- Previous Maintenance Records.
- Last Engine Oil Replacement Date.
- Mileage at Last Maintenance.
- Configured Maintenance Intervals.
- Upcoming Maintenance.
- Overdue Maintenance.
- Previously Replaced Components.
- Recorded Repairs.
- User Maintenance Notes.
- Pre-Repair Diagnostic Results.
- Post-Repair Diagnostic Results.

### 4.6. Live and Historical Sensor Data

Utilize available current and historical sensor information, including:

- Vehicle Speed.
- Engine RPM.
- Coolant Temperature.
- Engine Oil Temperature.
- Battery Voltage.
- Control Module Voltage.
- Engine Load.
- Fuel Pressure.
- Fuel Consumption.
- Fuel Level.
- Short-Term Fuel Trim — STFT.
- Long-Term Fuel Trim — LTFT.
- Mass Air Flow — MAF.
- Manifold Absolute Pressure — MAP.
- Oxygen Sensor Readings.
- Throttle Position.
- Intake Air Temperature.
- Transmission Temperature.
- Other supported vehicle sensors.

### 4.7. Vehicle Health Baseline

Integrate with the Vehicle Health Baseline system and utilize:

- Vehicle-Specific Reference Readings.
- Current Sensor Readings.
- Detected Deviations.
- Gradual Sensor Performance Changes.
- Vehicle Operating Conditions.
- Baseline Completeness.
- Baseline Confidence Level.
- Pre-Maintenance Comparisons.
- Post-Maintenance Comparisons.
- Historical Performance Trends.

### 4.8. Additional Vehicle Information

- Vehicle Health Score.
- Trip History.
- Current and Historical Notifications.
- Diagnostic Reports.
- Previous AI Analysis Reports.
- Vehicle Mileage.
- Fuel Consumption Indicators.
- Battery Condition Indicators.
- Charging System Information.
- Readiness Monitors.
- Any other genuine vehicle information available within the existing system.

The assistant must never assume that unavailable or unsupported information represents a healthy vehicle condition.

---

## 5. Supported Question Categories

Users must be able to ask questions naturally without requiring technical knowledge of DTCs, sensors, or automotive diagnostic terminology.

### 5.1. Diagnostic Questions

Examples:

- What is currently wrong with my vehicle?
- Why is the Check Engine light on?
- What caused the P0300 fault code?
- Is the current fault related to a previous fault?
- Why did this fault return after the vehicle was repaired?
- What is the potential root cause of the current problems?
- Which faults should be repaired first?
- Is any detected fault affecting fuel consumption?

### 5.2. Maintenance Questions

Examples:

- When should I replace my engine oil?
- How many kilometers remain before my next maintenance?
- Which maintenance services are overdue?
- What maintenance do you recommend for my vehicle?
- Does my battery require inspection?
- Are there any indications that my cooling system requires inspection?

### 5.3. Live Data Questions

Examples:

- Is my current engine temperature normal?
- Is my battery voltage normal?
- Why has my fuel consumption increased?
- Are my sensor readings normal?
- Why is my engine RPM unstable while idling?
- Are there any indications of a charging system problem?
- Has any sensor's performance changed compared with previous readings?

### 5.4. Vehicle Health History Questions

Examples:

- Has my vehicle's condition improved compared with last month?
- Which faults occur most frequently?
- Have any new problems appeared since the last maintenance?
- What is the difference between the latest diagnostic scan and the previous scan?
- Did the last repair resolve the problem?
- Are there any indications of gradual vehicle performance degradation?

### 5.5. Safety and Repair Priority Questions

Examples:

- Can I continue driving my vehicle?
- How serious is this fault?
- Which problems require immediate attention?
- What should I tell my mechanic?
- Which diagnostic tests should be performed before replacing components?

Responses must be based on available evidence, clearly communicate diagnostic limitations, and never guarantee vehicle safety solely based on AI analysis or incomplete vehicle information.

---

## 6. Context-Aware Multi-Turn Conversations

The assistant must support continuous conversations while preserving relevant conversation context.

### Example Conversation

**User:**

Why is my vehicle consuming more fuel?

**Assistant:**

Your vehicle's diagnostic history indicates elevated fuel trim readings and a previously detected air-fuel mixture fault. These findings may be associated with an intake air leak, inaccurate airflow measurements, or fuel pressure problems.

**User:**

Which sensor should I inspect first?

**Assistant:**

Based on your vehicle's recorded sensor readings and our previous discussion, I recommend inspecting the MAF sensor, checking for intake air leaks, and verifying fuel pressure before replacing any components.

**User:**

Has this problem existed for a long time?

**Assistant:**

According to the available diagnostic history, the first indications appeared during an earlier diagnostic session and were detected again in subsequent scans.

The assistant must understand follow-up questions and maintain relevant conversation context rather than treating every message as an independent request.

### 6.1. Conversation Management

Support:

- Creating New Conversations.
- Associating Conversations with Specific Vehicles.
- Retrieving Previous Conversations.
- Continuing Existing Conversations.
- Displaying Message Timestamps.
- Retrying Failed Messages.
- Regenerating AI Responses.
- Copying Responses.
- Sharing Responses.
- Searching Conversations, when supported.
- Renaming Conversations.
- Deleting Conversations after explicit user confirmation.

Permanent conversation storage and management are Backend responsibilities.

Never mix conversation context or vehicle information between different vehicles.

---

## 7. Live Vehicle Context Integration

I want users to be able to interact with the assistant while the application is connected to the Freematics ONE+ Model B device through Bluetooth.

When the device is connected to the vehicle, users should be able to attach current sensor readings or a recorded set of readings to their questions.

Examples:

- Analyze my current engine temperature.
- Is my current battery voltage normal?
- Analyze my current fuel trim readings.
- Why is my engine running unstably?
- Compare my current sensor readings with my vehicle's health baseline.

### 7.1. Required Workflow

1. Collect the required live vehicle data through the existing OBD services.
2. Record the timestamp of every sensor reading.
3. Identify the measurement source and unit.
4. Identify relevant vehicle operating conditions when available.
5. Aggregate the information relevant to the user's question.
6. Send the question and selected information to the Backend.
7. Allow the Backend to perform the analysis through Gemini.
8. Receive and display the structured response.

### 7.2. Mandatory Live Data Requirements

- Reuse the existing Live Data service.
- Do not create duplicate sensor collection services.
- Do not send every available sensor unnecessarily.
- Do not continuously stream all vehicle data to Gemini.
- Support individual Sensor Snapshots.
- Support summarized readings from a selected recording period.
- Support minimum, maximum, and average readings when available.
- Include recording start and end timestamps.
- Clearly distinguish live readings from historical readings.
- Do not present stale readings as current readings.
- Do not interrupt existing diagnostic functions while collecting data.
- Prevent interference between Bluetooth communication, live data monitoring, and diagnostic scans.
- Do not allow the AI assistant to send arbitrary commands to vehicle ECUs.
- Do not allow ECU modifications through the conversation interface.

If the vehicle is not connected, the assistant must continue operating using available historical information.

Clearly inform the user that live vehicle data is currently unavailable.

---

## 8. Intelligent Historical Vehicle Analysis

The assistant must be able to correlate different sources of vehicle information rather than simply explaining individual DTCs.

The system should support:

- Fault Correlation.
- Root Cause Analysis.
- Historical Fault Analysis.
- Maintenance Correlation.
- Sensor Trend Analysis.
- Vehicle Health Baseline Comparison.
- Repair Verification.
- Preventive Maintenance Recommendations.
- Potential Failure Indicators.
- Historical Vehicle Performance Comparisons.

### Example of Advanced Analysis

Assume that the vehicle's available history contains:

- A previous air-fuel mixture fault.
- Gradually increasing Long-Term Fuel Trim readings.
- A current engine misfire fault.
- Increased fuel consumption.
- No recorded repair for the previous fault.

The assistant should be capable of identifying potential relationships between these observations, explaining the supporting evidence, and recommending appropriate diagnostic tests to investigate the possible root cause.

Potential relationships must not be presented as confirmed causes without sufficient supporting evidence.

The Backend is responsible for performing this intelligent analysis.

The application is responsible for submitting relevant information and displaying the returned results.

---

## 9. Evidence-Based AI Responses

This is a critical feature.

Whenever the assistant provides an answer based on vehicle-specific information, it must be able to identify the actual data supporting that answer.

Possible evidence sources include:

- A Specific Diagnostic Session.
- A Related DTC.
- A Recorded Sensor Reading.
- A Freeze Frame Record.
- A Previous Maintenance Record.
- A Vehicle Health Baseline Comparison.
- A Historical AI Analysis Report.
- A Vehicle Health Score Result.
- A Recorded Trip.

The Backend should return structured references that can be linked to existing records within the application.

### 9.1. Evidence Visualization Requirements

Support:

- Displaying Records Used in the Analysis.
- Displaying Data Collection Dates.
- Displaying Related DTCs.
- Displaying Relevant Sensors.
- Displaying Supporting Sensor Readings.
- Displaying Evidence Sufficiency.
- Displaying Analysis Confidence when available.
- Opening Referenced Diagnostic Sessions.
- Opening Referenced DTC Details.
- Opening Referenced Maintenance Records.
- Opening Relevant Sensor Charts.
- Opening Referenced Health Baseline Results.

Clearly distinguish between:

- Confirmed Vehicle Data.
- Historical Vehicle Information.
- Possible Causes.
- AI-Generated Interpretations.
- General Automotive Knowledge.
- Missing or Unavailable Information.

The assistant must never invent diagnostic sessions, fault codes, maintenance records, or sensor readings.

If the available information is insufficient, the assistant must clearly explain the limitation and recommend the additional information or diagnostic tests required.

---

## 10. Dynamic Smart Suggested Questions

Implement intelligent suggested questions based on the selected vehicle's actual condition.

I do not want every vehicle to display the same fixed questions.

The application should support dynamic suggestions received from the Backend based on available vehicle information.

### Examples

#### When a Vehicle Has an Active Fault

- What could have caused this fault?
- Is this fault related to previous problems?
- Which diagnostic tests should be performed?

#### When Engine Oil Replacement Is Approaching

- How many kilometers remain before my next oil replacement?
- What additional maintenance should be performed?

#### When a Health Baseline Deviation Is Detected

- Why has this sensor's performance changed?
- Could this deviation indicate a potential problem?

#### When the Vehicle Health Score Is Low

- Why has my vehicle's health score decreased?
- How can I improve my vehicle's condition?

#### When a Fault Returns After a Repair

- Why has this fault returned?
- Could the previous repair be related to the current problem?

Provide a set of general fallback questions when insufficient vehicle-specific information is available.

---

## 11. Integration with Existing Application Tools

The AI Vehicle Assistant must be integrated with the application's existing features.

For example, when displaying the details of a diagnostic trouble code, provide an action named:

**Ask AI Assistant**

When selected, open the assistant associated with the current vehicle and automatically attach the relevant fault context.

Investigate adding contextual assistant access to:

- Vehicle Dashboard.
- Diagnostic Scanner.
- DTC Details.
- Freeze Frame Details.
- Vehicle Health History.
- Diagnostic Session Details.
- Live Data Dashboard.
- Sensor Details.
- Maintenance Center.
- Vehicle Health Baseline.
- Vehicle Health Score.
- Notifications.
- Trip Details.
- PDF Reports.

### Integration Examples

From a DTC Details screen:

"Explain this fault using my vehicle's diagnostic history."

From a Sensor Details screen:

"Analyze this sensor and compare its current readings with historical readings."

From the Maintenance Center:

"Why is this maintenance important for my specific vehicle?"

From the Vehicle Health Baseline screen:

"Explain this deviation from my vehicle's normal performance."

Reuse the existing navigation architecture, components, screens, and services.

Do not create duplicate implementations.

---

## 12. AI Suggested Actions

The assistant should be able to recommend useful actions within the application based on the conversation and available diagnostic information.

Examples:

- Start a New Diagnostic Scan.
- View DTC Details.
- Open a Previous Diagnostic Session.
- Open the Live Data Dashboard.
- Record Readings from a Specific Sensor.
- Compare Multiple Diagnostic Sessions.
- View the Vehicle Health Baseline.
- Open the Maintenance Schedule.
- Add a Maintenance Record.
- Generate a PDF Diagnostic Report.
- Open Notification Details.
- View Historical Sensor Readings.

Suggested actions should be returned by the Backend using structured response objects.

The application must map these actions to existing approved functionality.

### 12.1. Mandatory Action Safety Requirements

- Supported actions must be predefined and allowlisted within the application.
- Never execute arbitrary commands returned by the AI.
- Never execute AI-generated content as application code.
- Never allow the assistant to directly send arbitrary ECU commands.
- Never automatically clear diagnostic trouble codes.
- Never automatically modify maintenance information.
- Never automatically modify vehicle information.
- Require explicit user confirmation before actions that modify data.
- Validate all action types and action parameters.
- Verify that referenced data belongs to the selected vehicle and authorized user.
- Respect existing application safety requirements before starting diagnostic operations.

The assistant recommends actions, the application validates them, and the user confirms actions when necessary.

---

## 13. AI Assistant User Interface and User Experience

Develop a professional, modern, and user-friendly conversation interface consistent with the application's existing design language.

Before creating any new screen or component, determine whether an equivalent implementation already exists.

Reuse and improve existing components instead of creating duplicates.

### 13.1. AI Assistant Home Screen

Display:

- AI Assistant Name.
- Selected Vehicle Name.
- Vehicle Image, when available.
- Vehicle Model.
- Vehicle Health Score.
- Number of Currently Detected Faults.
- OBD Device Connection Status.
- Live Data Availability.
- Last Diagnostic Scan Date.
- Dynamic Suggested Questions.
- Start New Conversation Button.
- Access to Previous Conversations.

### 13.2. Conversation Interface

Support:

- User Messages.
- AI Assistant Messages.
- Markdown Formatting.
- Headings.
- Lists.
- Tables.
- DTC Code Display.
- Fault Severity Indicators.
- Sensor Reading Visualization.
- Evidence Source References.
- Suggested Action Buttons.
- Request Processing Indicators.
- Streaming Responses.
- Response Cancellation, when supported.
- Retry Failed Requests.
- Regenerate Responses.
- Copy Responses.
- Share Responses.
- Appropriate Automatic Scrolling.

### 13.3. Context Attachments

Allow users to attach relevant vehicle information to their messages.

Supported attachments should include:

- A Single Diagnostic Session.
- Multiple Diagnostic Sessions.
- A Single DTC.
- Multiple DTCs.
- Freeze Frame Records.
- Selected Sensors.
- Live Data Snapshots.
- Recorded Sensor Data.
- Maintenance Records.
- Vehicle Health Baseline Reports.
- Previous AI Analysis Results.
- Trip Records.
- Diagnostic Reports.

Clearly display attached information before submitting the user's message.

Allow users to remove selected attachments before sending the request.

### 13.4. Interactive Response Components

When structured information is returned by the Backend, display it using appropriate components, such as:

- DTC Cards.
- Sensor Reading Cards.
- Maintenance Cards.
- Severity Indicators.
- Diagnostic Session References.
- Historical Charts.
- Recommended Action Cards.
- Vehicle Health Summaries.

Reuse existing components whenever possible.

### 13.5. Mandatory UI States

Support all applicable interface states:

- Loading State.
- Empty State.
- Error State.
- Offline State.
- Streaming State.
- Insufficient Data State.
- Backend Unavailable State.
- Live Data Unavailable State.
- Vehicle Not Selected State.
- Conversation Not Found State.
- Request Cancelled State.

Support Arabic and English according to the application's existing localization architecture.

Ensure proper RTL support for Arabic content and correct rendering of mixed Arabic, English, DTC codes, and numerical sensor readings.

---

## 14. Streaming AI Responses

I want AI responses to appear progressively while being generated whenever the Backend supports streaming.

Investigate the appropriate integration mechanism, including:

- Server-Sent Events — SSE.
- WebSocket.
- HTTP Streaming.
- Standard HTTP Responses as a fallback.

Choose the appropriate mechanism according to the existing application and Backend architecture.

### Streaming Requirements

- Display generated content progressively.
- Display request processing status.
- Handle network interruptions.
- Handle incomplete responses.
- Support response cancellation when available.
- Prevent duplicate messages during reconnection.
- Preserve message ordering.
- Handle request timeouts.
- Handle stream termination errors.
- Support standard non-streaming HTTP responses when streaming is unavailable.

Do not create a duplicate streaming infrastructure if the application already contains a suitable implementation.

Document all streaming requirements within the dedicated Backend requirements file.

---

## 15. Mandatory AI Integration Architecture

I currently use Gemini through the Backend.

Do not integrate Gemini API directly into the application.

The required architecture is:

Application → Backend API → Vehicle Context Retrieval → Gemini → Backend API → Application

### 15.1. Application Responsibilities

The application is responsible for:

- Identifying the selected vehicle.
- Identifying the selected conversation.
- Receiving the user's question.
- Managing selected context attachments.
- Collecting live vehicle data when requested.
- Submitting selected diagnostic record identifiers.
- Submitting relevant vehicle information.
- Submitting the user's question to the Backend.
- Receiving the AI response.
- Receiving evidence references.
- Receiving suggested actions.
- Receiving suggested follow-up questions.
- Displaying conversations.
- Displaying analysis results.
- Retrieving conversation history.
- Handling errors.
- Integrating with existing application tools.
- Managing application-side request state.

### 15.2. Backend Responsibilities

The Backend is responsible for:

- Conversation Management.
- Permanent Message Storage.
- Vehicle Ownership Verification.
- User Authorization.
- Vehicle Profile Retrieval.
- Diagnostic History Retrieval.
- DTC History Retrieval.
- Maintenance History Retrieval.
- Historical Sensor Data Retrieval.
- Vehicle Health Baseline Retrieval.
- Relevant Context Aggregation.
- Conversation Context Management.
- Gemini API Integration.
- AI Prompt Construction.
- AI Processing.
- Diagnostic Data Analysis.
- Evidence Reference Generation.
- Structured Response Generation.
- Dynamic Question Suggestions.
- Suggested Action Generation.
- Token Usage Optimization.
- Streaming Response Management.
- API Key Protection.
- Permanent Storage of Conversations and Analysis Results.

Do not implement Backend responsibilities inside the application.

Do not design or modify the Backend database.

I will prepare a separate Backend development specification based on the requirements file you deliver.

---

## 16. Vehicle Context Management and Token Optimization

I do not want the application to send the complete vehicle history with every user message.

Sending all vehicle information repeatedly would unnecessarily increase request sizes, AI token consumption, processing costs, and response latency.

The application should primarily submit:

- Vehicle ID.
- Conversation ID.
- User Message.
- Selected Diagnostic Session IDs.
- Selected Maintenance Record IDs.
- Selected DTC References.
- Selected Sensor References.
- Optional Live Data Snapshot.
- Optional Screen Context.
- User Language.
- Unique Request ID.

The Backend should retrieve the information relevant to the user's question from the selected vehicle's existing records.

If relevant information is only available locally and has not yet been synchronized with the Backend, the application may submit that information when necessary.

Such information must include its source, collection timestamp, and synchronization status.

Document the requirements for:

- Context Retrieval.
- Relevant Data Selection.
- Conversation Context Management.
- Conversation Summarization.
- Context Summarization.
- Token Optimization.
- Historical Data Retrieval.
- Duplicate Data Prevention.

The objective is to improve AI response quality while reducing unnecessary Gemini usage and processing costs.

---

## 17. Security, Privacy, and Response Accuracy

The following requirements are mandatory:

- Isolate information belonging to different vehicles.
- Isolate information belonging to different users.
- Verify user authorization for the selected vehicle.
- Prevent unauthorized access to conversations.
- Protect Gemini API keys.
- Never store sensitive AI service credentials inside the application.
- Reuse the existing authentication mechanism.
- Use HTTPS for Backend communication.
- Validate all Backend responses.
- Never execute returned content as code.
- Never execute arbitrary AI-generated commands.
- Safely handle user notes and attached textual information.
- Prevent cross-vehicle context leakage.
- Prevent unauthorized access to referenced records.
- Never fabricate missing vehicle information.
- Clearly indicate the age of the data used in an answer.
- Clearly indicate insufficient information.
- Distinguish potential causes from confirmed causes.
- Never guarantee vehicle safety based solely on AI-generated recommendations.
- Recommend professional physical inspection when serious problems or insufficient diagnostic evidence exist.

The Backend must treat user messages, notes, and retrieved record contents as untrusted input.

Document requirements for preventing prompt injection and unauthorized access to vehicle information.

All diagnostic recommendations must be grounded in available evidence whenever possible.

---

## 18. AI Response Feedback System

Provide users with the ability to evaluate AI-generated responses.

Support feedback categories such as:

- Helpful.
- Not Helpful.
- Incorrect Information.
- Missing Information.
- Optional Written Feedback.

Submit feedback to the Backend using the appropriate identifiers:

- Vehicle ID.
- Conversation ID.
- Message ID.
- Feedback Type.
- Optional Feedback Comment.

The objective is to improve assistant quality and identify recurring issues with AI-generated diagnostic analysis.

If the project already contains a feedback or rating mechanism, reuse and extend it rather than creating a duplicate service.

---

## 19. Mandatory Backend API Requirements Documentation

After completing the application-side implementation, create a separate Markdown file named:

`AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`

This file is a mandatory deliverable.

I will provide this document to the Backend developer to implement all required services and Gemini integrations.

The document must be independent, comprehensive, technically detailed, and suitable for direct use as a Backend implementation specification.

Do not merely list endpoint names.

Document the complete API contracts required by the application.

### 19.1. Required Backend Service Capabilities

Investigate and document requirements for:

- Creating Vehicle-Specific Conversations.
- Submitting User Messages.
- Receiving AI Responses.
- Streaming AI Responses.
- Cancelling Analysis Requests.
- Retrieving Conversations for a Selected Vehicle.
- Retrieving Conversation Details.
- Retrieving Conversation Messages.
- Renaming Conversations.
- Deleting Conversations.
- Regenerating AI Responses.
- Retrieving Dynamic Suggested Questions.
- Submitting Live Vehicle Data.
- Submitting Diagnostic Session References.
- Submitting DTC References.
- Submitting Maintenance Record References.
- Retrieving Evidence Sources.
- Retrieving Suggested Actions.
- Submitting User Feedback.
- Retrieving Request Processing Status.

These are proposed service capabilities and do not necessarily require individual endpoints.

Review existing Backend API integrations and reuse existing endpoints whenever appropriate.

### 19.2. Proposed API Endpoints

Investigate the following proposed endpoints:

```text
POST   /vehicles/{vehicleId}/assistant/conversations
GET    /vehicles/{vehicleId}/assistant/conversations

GET    /assistant/conversations/{conversationId}
PATCH  /assistant/conversations/{conversationId}
DELETE /assistant/conversations/{conversationId}

GET    /assistant/conversations/{conversationId}/messages
POST   /assistant/conversations/{conversationId}/messages
POST   /assistant/conversations/{conversationId}/messages/stream

POST   /assistant/messages/{messageId}/regenerate
POST   /assistant/messages/{messageId}/feedback

GET    /vehicles/{vehicleId}/assistant/suggestions

GET    /assistant/requests/{requestId}
POST   /assistant/requests/{requestId}/cancel
```

These endpoint paths are preliminary suggestions.

Adapt them to the existing Backend API architecture, naming conventions, authentication mechanisms, and application integration patterns.

Avoid unnecessary duplication.

### 19.3. Required Documentation for Every Endpoint

For each required endpoint, document:

- Endpoint Name.
- Endpoint URL.
- HTTP Method.
- Description.
- Authentication Requirements.
- Authorization Requirements.
- Required Headers.
- Path Parameters.
- Query Parameters.
- Request Body.
- Response Body.
- JSON Schema.
- Data Types.
- Required Fields.
- Optional Fields.
- Validation Rules.
- HTTP Status Codes.
- Error Codes.
- Error Response Structures.
- Request Examples.
- Response Examples.
- Timeout Requirements.
- Retry Behavior.
- Pagination Requirements.
- Rate Limiting Requirements.
- Idempotency Requirements.
- Streaming Events, when applicable.
- Cancellation Behavior, when applicable.

The documented contracts must match the actual application-side models and API integration code.

### 19.4. Example Message Request Structure

The following is a preliminary example for submitting a user message:

```json
{
  "vehicleId": "vehicle_123",
  "conversationId": "conversation_456",
  "requestId": "unique_request_id",
  "message": "Why is my vehicle consuming more fuel?",
  "language": "ar",
  "context": {
    "source": "vehicle_dashboard",
    "diagnosticSessionIds": [
      "session_001",
      "session_002"
    ],
    "maintenanceRecordIds": [],
    "faultReferences": [],
    "sensorReferences": []
  },
  "liveData": {
    "available": true,
    "capturedAt": "ISO-8601 timestamp",
    "operatingCondition": "idle",
    "readings": [
      {
        "parameter": "engine_rpm",
        "value": 850,
        "unit": "rpm",
        "source": "obd",
        "sampledAt": "ISO-8601 timestamp"
      },
      {
        "parameter": "coolant_temperature",
        "value": 92,
        "unit": "celsius",
        "source": "obd",
        "sampledAt": "ISO-8601 timestamp"
      }
    ]
  }
}
```

### 19.5. Example Structured AI Response

```json
{
  "success": true,
  "data": {
    "messageId": "message_789",
    "conversationId": "conversation_456",
    "vehicleId": "vehicle_123",
    "status": "completed",
    "answer": "Based on your vehicle's diagnostic history, there may be a relationship between increased fuel consumption and previously detected fuel mixture faults.",
    "severity": "medium",
    "confidenceLevel": "moderate",
    "dataSufficiency": "partial",
    "sources": [
      {
        "type": "diagnostic_session",
        "id": "session_001"
      },
      {
        "type": "dtc",
        "id": "fault_001",
        "code": "P0171"
      }
    ],
    "suggestedActions": [
      {
        "type": "VIEW_DTC_DETAILS",
        "label": "View fault details",
        "targetId": "fault_001"
      },
      {
        "type": "VIEW_LIVE_DATA",
        "label": "Inspect live sensor readings"
      }
    ],
    "followUpQuestions": [
      "Which sensors should I inspect?",
      "Is this problem related to a previous fault?"
    ],
    "limitations": [
      "Additional diagnostic tests may be required."
    ],
    "createdAt": "ISO-8601 timestamp"
  }
}
```

These examples are illustrative and are not final API contracts.

Define the final structures according to the existing project architecture.

Ensure compatibility with the application's implemented models, services, state management, and user interfaces.

### 19.6. Vehicle Context Retrieval Requirements

The Backend requirements document must explain which existing vehicle information the Backend needs to retrieve to answer user questions.

Include requirements for accessing:

- Vehicle Profile.
- Diagnostic History.
- DTC History.
- Freeze Frame Records.
- Maintenance History.
- Historical Sensor Data.
- Live Data Snapshots.
- Vehicle Health Baseline.
- Vehicle Health Score.
- Trip History.
- Previous AI Reports.
- Conversation History.
- Vehicle Capabilities.

Document the required data access and context retrieval behavior without designing database tables or implementing Backend logic.

### 19.7. Endpoint Status Classification

Classify every required endpoint as:

- Existing and Working.
- Existing but Requires Modification.
- New Endpoint Required.
- Optional Endpoint.

Do not assume that newly proposed endpoints are already available.

Clearly identify which application features depend on Backend implementation.

Handle unavailable endpoints gracefully.

---

## 20. Testing and Quality Assurance

After implementation, perform all applicable tests for the AI Vehicle Assistant feature.

### 20.1. Conversation Tests

- Creating Conversations.
- Sending Messages.
- Receiving AI Responses.
- Continuing Previous Conversations.
- Retrieving Conversation History.
- Retrying Failed Requests.
- Regenerating Responses.
- Cancelling Requests.
- Displaying Errors.
- Submitting Response Feedback.

### 20.2. Vehicle Context Tests

- Submitting the Correct Vehicle ID.
- Preventing Cross-Vehicle Data Leakage.
- Switching Vehicles While Using the Assistant.
- Preventing Responses from Appearing in the Wrong Vehicle's Conversation.
- Handling Vehicles Without Diagnostic History.
- Handling Vehicles Without Sensor History.
- Handling Missing Data.
- Handling Historical Data.
- Handling Unsynchronized Records.
- Handling Unauthorized Vehicle References.

### 20.3. Live Data Tests

- Attaching Sensor Snapshots.
- Submitting Live Sensor Data.
- Validating Sensor Reading Timestamps.
- Handling Bluetooth Disconnection.
- Handling Unsupported Sensors.
- Handling Stale Sensor Readings.
- Handling Incomplete Sensor Data.
- Preserving Existing Live Data Functionality.
- Preventing Diagnostic Communication Conflicts.

### 20.4. Backend API Integration Tests

- Successful Request Submission.
- Connection Failure.
- Request Timeout.
- Invalid Responses.
- Unauthorized Access.
- Rate Limiting.
- Streaming Interruptions.
- Duplicate Requests.
- Request Cancellation.
- Backend Unavailability.
- Invalid Evidence References.
- Unsupported Suggested Actions.

### 20.5. User Interface Tests

- Arabic Text Rendering.
- RTL Layout.
- English Text Rendering.
- Markdown Rendering.
- Table Rendering.
- Evidence Source Visualization.
- DTC Card Rendering.
- Sensor Card Rendering.
- Suggested Action Rendering.
- Navigation to Referenced Records.
- Long Conversation Handling.
- Long AI Response Handling.
- Loading and Error States.
- Vehicle Switching.

### 20.6. Regression Testing

Ensure that implementing the AI Vehicle Assistant does not negatively affect existing functionality, particularly:

- Bluetooth Communication.
- OBD Diagnostics.
- DTC Analysis.
- Live Data.
- Vehicle Health History.
- Maintenance Management.
- Vehicle Health Baseline.
- Vehicle Health Score.
- Historical AI Analysis.
- PDF Report Generation.
- Vehicle Management.
- Existing Backend API Integrations.

Mock responses may be used for software testing only.

They must be clearly identified as simulated responses and must never be presented as genuine production responses.

Do not claim successful Backend integration unless the required endpoints are available and the integration has actually been verified.

---

## 21. Final Deliverables and Documentation

After completing the implementation, provide the updated application source code and the following documentation files.

### 21.1. AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md

A complete and independent Backend requirements document containing:

- All Required Backend Endpoints.
- Existing Endpoint Reuse Opportunities.
- Request and Response Contracts.
- Authentication Requirements.
- Authorization Requirements.
- Conversation Management Requirements.
- Vehicle Context Retrieval Requirements.
- Live Data Integration Requirements.
- Historical Data Retrieval Requirements.
- Gemini Integration Requirements.
- Structured AI Response Requirements.
- Evidence Reference Requirements.
- Suggested Action Requirements.
- Dynamic Question Suggestion Requirements.
- Feedback Requirements.
- Streaming Requirements.
- Error Handling Requirements.
- Rate Limiting Requirements.
- Token Optimization Requirements.
- Endpoint Implementation Status.

This is the primary document that will be provided to the Backend developer.

### 21.2. AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md

Include:

- Analysis of Existing Functionality.
- Feature Architecture.
- Implementation Overview.
- Reused Existing Services.
- Reused Existing Functions.
- Reused Existing UI Components.
- Newly Created Files.
- Modified Files.
- Conversation Management Workflow.
- Vehicle Context Aggregation Workflow.
- Context Attachment Mechanism.
- AI Response Visualization.
- Evidence Source Visualization.
- Suggested Action Handling.
- Integration with Existing Tools.
- Security Considerations.
- Technical Limitations.
- Backend Dependencies.
- Remaining Implementation Requirements.

### 21.3. CHANGELOG.md

Update the existing changelog to document all changes introduced by the AI Vehicle Assistant implementation.

Include:

- Added Functionality.
- Improved Functionality.
- Modified Files.
- New Components.
- New Services.
- Reused Existing Services.
- Fixed Issues.
- Backend Integration Changes.

### 21.4. TEST_REPORT.md

Update the existing test report with:

- Executed Tests.
- Passed Tests.
- Failed Tests.
- Regression Test Results.
- API Contract Test Results.
- Mock Integration Test Results.
- Actual Backend Integration Test Results, when available.
- Unverified Functionality.
- Known Issues.
- Tests Requiring Backend Implementation.
- Tests Requiring Physical Vehicle Data.

### 21.5. IMPLEMENTATION_PROGRESS.md

If this file already exists, update it instead of creating duplicate documentation.

Track all requirements using the following statuses:

- Pending.
- In Progress.
- Implemented.
- Tested.
- Requires Backend Implementation.
- Requires Integration Testing.
- Blocked.

Each requirement should include its current status and supporting implementation or testing evidence.

Do not mark a requirement as completed without actual implementation and supporting evidence.

Do not create duplicate documentation files when equivalent files already exist.

---

## 22. Acceptance Criteria

The AI Vehicle Assistant feature must not be considered complete merely because a conversation interface has been created.

The final implementation must satisfy the following acceptance criteria:

- A dedicated AI assistant exists for each vehicle.
- Vehicle context is correctly isolated.
- Multi-turn conversations are supported.
- Previous conversations can be retrieved when Backend support is available.
- User questions are associated with the selected vehicle.
- Diagnostic history can be used as conversation context.
- Maintenance history can be used as conversation context.
- Historical sensor information can be used as conversation context.
- Live sensor information can be attached to questions.
- Freeze Frame information can be used.
- Vehicle Health Baseline integration is supported.
- Vehicle Health Score integration is supported.
- Historical fault correlation is supported through the Backend.
- Multiple diagnostic records can be attached.
- Dynamic suggested questions are supported.
- Evidence-based responses are supported.
- Referenced vehicle records can be opened.
- Structured suggested actions are supported.
- Suggested actions are validated before execution.
- A professional and functional user interface is provided.
- Arabic and English are supported.
- RTL layouts are supported.
- Streaming responses are supported when available.
- All existing working functionality is preserved.
- No duplicate functions, services, or components are introduced.
- Gemini is not integrated directly into the application.
- No Backend database architecture is designed.
- All required Backend API contracts are documented.
- All significant application changes are documented.
- All applicable tests are executed.
- Backend-dependent functionality is clearly identified.
- Unverified functionality is clearly identified.
- Fabricated data is never presented as genuine vehicle information.

---

## 23. Final Instructions Before Implementation

Begin by thoroughly analyzing the existing project and understanding all functionality related to:

- Artificial Intelligence Integration.
- Diagnostic Trouble Code Analysis.
- Historical Diagnostic Analysis.
- Vehicle Health History.
- Maintenance Management.
- Live Sensor Data.
- Vehicle Health Baseline.
- Vehicle Health Score.
- Backend API Integration.
- Existing User Interfaces.

Prepare a clear implementation plan before making significant modifications.

Then proceed with actual application-side implementation.

If equivalent functionality already exists, reuse, improve, and extend it instead of creating duplicate implementations.

Do not delete any existing file, function, service, or feature without informing me beforehand and obtaining my explicit approval.

Do not build a new Backend.

Do not design or modify the Backend database.

Do not integrate Gemini API directly into the application.

Implement all technically feasible application-side functionality and prepare the complete API contracts required for Backend integration.

After completing the implementation, provide the following mandatory file:

`AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`

This file must contain all information necessary for the Backend developer to implement the required endpoints, Gemini integration, conversation management, vehicle context retrieval, structured AI responses, evidence references, suggested actions, and streaming functionality.

Do not stop after analyzing the project, preparing a plan, or creating UI mockups.

Proceed with actual implementation, integration preparation, testing, and documentation while preserving all existing working functionality.

If any feature cannot be completed because of unavailable Backend services or technical limitations, document the exact reason, required dependencies, and proposed solution.

Continue implementing all remaining feasible requirements.

---

## Final Feature Objective

The objective is to create a professional, personalized, context-aware AI Vehicle Assistant that understands each vehicle's actual condition and historical information.

The assistant should help users:

- Understand Vehicle Problems.
- Interpret Diagnostic Trouble Codes.
- Understand Sensor Readings.
- Identify Potential Relationships Between Faults.
- Investigate Potential Root Causes.
- Monitor Vehicle Health.
- Understand Maintenance Requirements.
- Detect Potential Performance Degradation.
- Compare Historical Diagnostic Results.
- Evaluate Recorded Repairs.
- Understand Vehicle Health Baseline Deviations.
- Prioritize Diagnostic Tests and Repairs.
- Make Better-Informed Vehicle Maintenance Decisions.

The assistant must provide personalized, evidence-based recommendations using actual vehicle data rather than generic automotive information alone.

The application must remain responsible for data collection, interaction, visualization, and Backend communication.

The Backend must remain responsible for data retrieval, permanent storage, conversation management, AI processing, and Gemini integration.

The final implementation must be reliable, secure, maintainable, scalable, and consistent with the existing application architecture.

Begin the project analysis and implementation now.
