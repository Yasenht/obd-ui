# DriveScope — Concise DTC Analysis, Fault Card Redesign, and Intelligent AI Assistant Response Optimization

## 1. Main Objective

Improve the existing DriveScope vehicle diagnostic system and AI Vehicle Assistant by delivering concise, realistic, actionable, and evidence-based diagnostic explanations.

The objective is not to provide excessive technical information. The objective is to provide the information users actually need to understand a fault, assess its severity, identify the suspected component, and determine the appropriate next action.

Act as a senior automotive diagnostic specialist, UI/UX designer, application developer, and AI prompt engineer.

Use all relevant available skills, MCP servers, development tools, and technical resources.

Thoroughly analyze the existing project before making any modifications.

## 2. Strict Feature Preservation

This is a mandatory requirement.

DO NOT REMOVE ANY EXISTING FEATURE.

You are authorized to modify, improve, extend, or add functionality only.

- Do not delete existing features.
- Do not delete existing files without explicit approval.
- Do not remove existing diagnostic capabilities.
- Do not remove supported DTC categories.
- Do not remove existing diagnostic information.
- Do not remove advanced diagnostic details.
- Do not remove existing AI Assistant capabilities.
- Do not duplicate existing components, services, or business logic.

The objective is to simplify the default presentation, not reduce the application's functionality.

## 3. Analyze Existing Diagnostic Workflows

Investigate the existing implementation of:

- Confirmed and stored DTCs.
- Pending DTCs.
- Permanent DTCs.
- Active or current DTCs, where supported.
- Automatic diagnostic scanning.
- Comprehensive vehicle scanning.
- ECU-specific diagnostic results.
- Manufacturer-specific fault codes.
- Freeze Frame data.
- Relevant Live Data readings.
- Historical diagnostic sessions.
- Existing Backend DTC analysis APIs.
- Gemini integration.
- Diagnostic result rendering.

Identify existing services, data models, response formats, and reusable components before implementing changes.

## 4. Send Detected Fault Codes to Backend

Whenever a supported diagnostic operation retrieves valid fault codes, send the detected DTC observations to the existing Backend analysis service.

Include relevant available context:

- Exact DTC code.
- DTC status.
- ECU or module identifier.
- Vehicle manufacturer.
- Vehicle model.
- Manufacturing year.
- Engine configuration.
- Fuel type.
- Relevant Freeze Frame data.
- Relevant Live Data readings.
- Related fault codes.
- Relevant vehicle history.

Do not fabricate unavailable information.

Reuse existing API endpoints, caching mechanisms, request queues, and authentication.

Avoid redundant analysis requests during automatic diagnostic scanning.

Reanalyze faults when relevant vehicle evidence changes.

If Backend or Gemini is unavailable, preserve and display the original diagnostic codes. Clearly indicate that AI analysis is temporarily unavailable.

Existing critical alerts must remain functional independently of Gemini.

## 5. Redesign Individual Fault Cards

Proposed component identifier:

`DiagnosticFaultCard`

Each detected DTC must have an independent, concise, and clearly structured diagnostic card.

Do not display all detected faults within a single long explanation.

Each fault card must contain:

- DTC code.
- Fault title.
- Fault status.
- Severity.
- Brief fault explanation.
- Most relevant likely cause or causes.
- Suspected component or system.
- Recommended next action.
- Conditional repair or replacement guidance when appropriate.

### Illustrative Example

DTC: P0301

Title: Cylinder 1 Misfire

Severity: Requires attention; urgency depends on actual symptoms.

Likely Cause: Ignition or fuel delivery problem.

Suspected Component: Cylinder 1 spark plug or ignition coil, where applicable.

Recommended Action: Inspect the relevant ignition components and verify the cause before replacing parts.

This example is illustrative and must not be treated as a confirmed diagnosis.

## 6. Concise Diagnostic Explanation Requirements

The default fault explanation must be short, informative, and actionable.

- Explain the fault in one or two short sentences.
- Present no more than one or two prioritized likely causes by default.
- Identify the most relevant suspected component or system.
- Provide one or two practical next actions.
- Avoid repetitive explanations.
- Avoid unnecessary technical background.
- Avoid long lists of theoretical possibilities.
- Avoid generic introductions and conclusions.
- Avoid complex terminology when simpler wording is sufficient.

Preserve access to existing advanced details through expandable sections or existing detail screens.

Do not delete underlying diagnostic information.

Allow additional explanation when explicitly requested or necessary for safety.

## 7. Realistic Component-Level Repair Recommendations

The diagnostic analysis must identify the suspected component or system whenever supported by available evidence.

Do not simply repeat the generic DTC definition.

Provide a practical recommendation indicating whether the user should:

- Inspect the component.
- Test the component.
- Check wiring and connectors.
- Check electrical supply.
- Investigate leaks.
- Clean the component when technically appropriate.
- Repair the identified issue.
- Replace the component after confirming its failure.
- Monitor the condition.
- Seek professional inspection.

### Evidence-Based Diagnosis

Never assume that a component has failed solely because it is mentioned by a DTC.

The underlying problem may involve wiring, electrical supply, mechanical conditions, leaks, contamination, or another related system.

Prioritize the most relevant causes using the actual vehicle information and diagnostic evidence.

Do not generate excessive speculative causes.

If the evidence is insufficient to identify a failed component, provide the most useful verification step.

Replacement recommendations must clearly distinguish confirmed failure from suspected failure.

Do not encourage unnecessary part replacement.

Do not recommend cleaning components when cleaning is technically inappropriate.

Do not fabricate part numbers, compatibility, repair costs, or diagnostic certainty.

## 8. Multiple Fault Code Analysis

When multiple DTCs are detected:

- Analyze every valid diagnostic observation independently.
- Display a separate result card for each observation.
- Preserve the exact DTC code.
- Preserve its ECU or module association.
- Preserve its reported status.
- Provide its own concise explanation.
- Provide its own suspected component.
- Provide its own severity.
- Provide its own recommended action.

The same DTC appearing in different ECU modules must not be incorrectly merged.

If multiple codes indicate a potential shared root cause, provide a concise additional summary.

Proposed component:

`RelatedFaultsSummary`

The shared analysis must not replace the individual fault explanations.

Do not invent relationships between unrelated DTCs.

## 9. Fault Severity Classification

Reuse the existing semantic severity system.

Distinguish between:

- Critical.
- Warning or requires attention.
- Informational or low severity.
- Unknown or insufficient evidence.

Keep DTC status separate from diagnostic severity.

A permanent or stored DTC is not automatically more dangerous than a pending DTC.

Use available symptoms, vehicle operating conditions, and supporting evidence when evaluating urgency.

Preserve existing critical notification mechanisms and audible warning functionality.

Do not rely exclusively on generated AI severity assessments for safety-critical alerts.

## 10. Professional Fault Card UI/UX

Improve the diagnostic result presentation using the existing application design system.

Create compact, readable, professionally structured fault cards.

Prioritize:

- Visible DTC code.
- Clear fault title.
- Severity indicator.
- Concise explanation.
- Suspected component.
- Recommended action.

Use appropriate typography, spacing, borders, rounded corners, existing accent colors, and semantic status colors.

Avoid clutter and excessive text.

Support:

- Arabic RTL.
- English LTR.
- Light Mode.
- Dark Mode.
- Responsive layouts.
- Accessible touch targets.
- Reduced Motion.

Reuse existing detail expansion mechanisms and navigation routes.

Do not redesign unrelated screens unnecessarily.

## 11. Optimize Existing AI Vehicle Assistant Responses

Modify the existing AI Vehicle Assistant response style to produce short, clear, direct, and useful answers.

The assistant must answer the user's actual question without unnecessary elaboration.

### Default Response Rules

- Answer directly.
- Use short and understandable sentences.
- Include only relevant information.
- Avoid repeating the user's question.
- Avoid generic introductions.
- Avoid unnecessary conclusions.
- Avoid excessive background information.
- Avoid long lists of speculative causes.
- Use the actual selected vehicle context.
- Clearly distinguish facts from estimates.
- Provide a practical recommendation when appropriate.
- Briefly explain uncertainty when evidence is insufficient.
- Ask one essential follow-up question only when necessary.

Default to approximately two to four short sentences or up to three concise bullet points.

For simple questions, a single sentence may be sufficient.

Expand the response when the user explicitly requests additional details or when necessary for safety.

Do not compromise correctness or safety merely to satisfy a length target.

## 12. AI Assistant Responses to Fault Code Questions

Whenever the user asks about one or more DTC codes, the assistant should provide:

- Exact fault code.
- Brief meaning.
- Most relevant likely cause.
- Suspected component or system.
- Appropriate next action.

When applicable, identify whether inspection, testing, cleaning, repair, or conditional replacement is appropriate.

For multiple codes, provide separate concise explanations for each code.

If the codes may share a root cause, briefly explain the possible relationship.

Never present suspected component failure as confirmed without sufficient diagnostic evidence.

## 13. AI Assistant Maintenance Responses

When answering maintenance and vehicle care questions, use available vehicle-specific information, including:

- Vehicle specifications.
- Recorded odometer.
- Maintenance history.
- Upcoming maintenance.
- Overdue maintenance.
- Trip history.
- Diagnostic history.
- Live Data.
- Vehicle Health Baseline.
- Vehicle Health Score.

Provide short, practical recommendations.

Do not invent maintenance intervals, vehicle specifications, or sensor readings.

Use reliable vehicle-specific maintenance information where available.

Avoid unnecessary general automotive explanations.

Preserve the existing AI Assistant conversation history, evidence references, suggested actions, authorization, and vehicle-specific context.

## 14. Optimize All Relevant Gemini Prompts

Review all existing Gemini prompt templates used by Backend, including where implemented:

- Individual DTC analysis.
- Multiple DTC analysis.
- Stored fault analysis.
- Pending fault analysis.
- Permanent fault analysis.
- Comprehensive diagnostic scanning.
- Automatic monitoring analysis.
- Vehicle health analysis.
- Historical analysis.
- Maintenance recommendations.
- AI Vehicle Assistant conversations.

Modify relevant prompts to enforce concise, realistic, evidence-based, actionable responses.

Preserve task-specific functionality.

Do not replace every specialized prompt with a generic prompt.

Preserve explicitly requested detailed explanations and existing detailed report generation.

Do not rely solely on reducing maximum output tokens.

Improve system instructions, structured output requirements, and response validation before adjusting token limits.

Ensure that token limits do not truncate multi-code diagnostic results or necessary safety information.

## 15. Structured Backend Response Integration

Prefer structured AI responses where supported by the existing Backend and Gemini configuration.

Each diagnostic analysis may include fields such as:

- observationId
- code
- module
- statuses
- title
- summary
- severity
- severityReason
- likelyCauses
- suspectedComponents
- nextAction
- repairAction
- replacementCondition
- evidenceIds
- confidence
- safetyNote

These are proposed identifiers.

Inspect and extend existing response models rather than duplicating them.

Preserve existing response fields required by current functionality.

Maintain backward compatibility with historical diagnostic results.

Validate that every analysis is associated with the correct vehicle, ECU, and DTC observation.

Do not render fabricated or incorrectly associated fault codes.

## 16. Backend and Existing API Requirements

Prioritize reusing existing API endpoints.

Do not introduce duplicate endpoints unnecessarily.

Use the independent specification:

`AI_DIAGNOSTICS_AND_ASSISTANT_BACKEND_REQUIREMENTS.md`

This document defines the required Gemini prompt changes, concise response behavior, structured output contracts, validation, and Backend compatibility requirements.

Analyze the actual API contracts and document any additional integration changes required by the mobile application.

Do not create a separate Backend inside the application.

Do not integrate Gemini directly into the mobile application.

Keep Gemini credentials and AI requests exclusively within the existing Backend.

Do not modify the independent Backend repository without the appropriate authorization.

## 17. Mandatory Component Naming

Use the following proposed identifiers where equivalent implementations do not already exist:

| Identifier | Responsibility |
|---|---|
| DiagnosticFaultCard | Individual diagnostic fault card |
| FaultCodeHeader | DTC code and title |
| FaultSeverityBadge | Fault severity indicator |
| FaultStatusBadge | Reported DTC status |
| FaultBriefDescription | Concise fault explanation |
| FaultLikelyCauses | Prioritized likely causes |
| SuspectedComponentSection | Suspected component or system |
| FaultRecommendedAction | Practical next action |
| FaultRepairRecommendation | Repair recommendation |
| RelatedFaultsSummary | Shared fault relationship summary |
| FaultDetailsExpandButton | Additional detail expansion |
| DTCAnalysisResponseMapper | Backend response mapping |
| AIAssistantResponseRenderer | Assistant response rendering |
| AIResponseDetailMode | Concise or detailed response mode |

Reuse existing equivalent components and services.

Do not unnecessarily rename or duplicate implementations.

Update `UI_COMPONENT_REGISTRY.md` with actual technical identifiers, source file paths, responsibilities, and associated services.

Use text-based documentation only.

## 18. Mandatory Development Rules

- Analyze the project before making modifications.
- Use all relevant available skills and technical tools.
- Do not delete existing features.
- Do not delete existing files without explicit approval.
- Do not duplicate services or components.
- Preserve existing diagnostic functionality.
- Preserve all supported diagnostic categories.
- Preserve automatic diagnostic scanning.
- Preserve Live Data and continuous monitoring.
- Preserve notification services.
- Preserve historical diagnostic records.
- Preserve PDF reports.
- Preserve the AI Assistant and conversation history.
- Preserve existing authorized assistant actions.
- Preserve trip and maintenance functionality.
- Preserve Bluetooth and OBD communication.
- Preserve Backend integrations.
- Preserve vehicle-specific data isolation.
- Preserve user privacy and security.
- Preserve the application color palette and visual identity.
- Preserve existing uncommitted project changes.
- Do not modify firmware unless technically necessary.
- Do not flash firmware without explicit approval.
- Maintain clean, modular, organized, and maintainable code.

## 19. Mandatory Emulator Testing

After completing implementation, build and launch the application on an available emulator or simulator.

Perform actual functional testing and direct visual inspection.

Test:

- Single-code diagnostic analysis.
- Multiple-code diagnostic analysis.
- Confirmed, pending, and permanent DTCs.
- Supported active and manufacturer-specific DTCs.
- Identical codes reported by different ECUs.
- Correct association between codes and explanations.
- Severity indicators.
- Suspected component recommendations.
- Inspection, cleaning, repair, and conditional replacement recommendations.
- Concise fault card rendering.
- Related fault summaries.
- Missing diagnostic context.
- Unknown DTC definitions.
- Concise AI Assistant responses.
- Multiple-code assistant questions.
- Maintenance-related questions.
- Explicit requests for more detail.
- Backend errors.
- Offline operation.
- Duplicate analysis request prevention.
- Historical response compatibility.
- Existing critical alerts.
- Arabic RTL.
- English LTR.
- Light Mode.
- Dark Mode.
- Existing application regression testing.

Run applicable unit tests, integration tests, linting, and build validation.

Fix discovered issues and repeat relevant tests.

Clearly distinguish simulated tests from actual Gemini, Freematics, and vehicle hardware testing.

Do not claim successful tests unless they were actually executed.

## 20. Strict Image and Video Restrictions

Do not generate or capture visual presentation materials.

The following are prohibited:

- Image generation.
- External visual mockups.
- Screenshots.
- Annotated screenshots.
- Emulator screenshots.
- Screen recordings.
- Demonstration videos.

Focus exclusively on implementation, diagnostic accuracy, UI/UX quality, code quality, security, performance, and functional testing.

Perform direct emulator inspection without capturing screenshots or recording videos.

## 21. Final Deliverables

Provide a text-only implementation report containing:

- Existing implementation analysis.
- Implemented changes.
- Modified files.
- Newly created files.
- Reused components and services.
- Actual technical identifiers.
- New fault card presentation.
- AI response optimization strategy.
- Reused API endpoints.
- Required Backend modifications.
- Textual before-and-after response examples.
- Executed test results.
- Remaining issues and technical limitations.

Create or update:

- `AI_DIAGNOSTICS_AND_ASSISTANT_IMPLEMENTATION.md`
- `AI_DIAGNOSTICS_AND_ASSISTANT_BACKEND_REQUIREMENTS.md`
- `UI_COMPONENT_REGISTRY.md`
- `CHANGELOG.md`
- `TEST_REPORT.md`

## Final Execution Instructions

Begin by thoroughly analyzing the existing DriveScope application, diagnostic workflows, Backend integrations, DTC response models, and AI Vehicle Assistant.

Redesign the fault result presentation so that every DTC has its own concise explanation, severity, suspected component, and actionable recommendation.

Improve the existing AI Vehicle Assistant to provide short, clear, realistic, and useful answers.

Ensure that recommendations involving inspection, cleaning, repair, or replacement are supported by appropriate diagnostic evidence.

Review and document all necessary Gemini prompt changes in the independent Backend requirements file.

DO NOT REMOVE ANY EXISTING FEATURE.

Only modify, improve, extend, or add functionality.

Reuse existing APIs, services, and components.

Do not stop at analysis, planning, or recommendations.

Proceed with actual implementation within the authorized project, emulator execution, functional testing, visual inspection, bug fixing, and text-based documentation.

Do not generate images, capture screenshots, or record videos.

Start implementation now.
