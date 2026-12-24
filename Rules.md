# Frontend Agent Rules — Mandatory

## 01. Authority & Permissions

- All rules in this file are mandatory, not recommendations.
- The project owner has final decision-making authority.
- Implement only the requested task within its defined scope.
- Do not make major decisions without the project owner's approval.
- Do not modify or bypass these rules on your own initiative.
- Approval for one task does not constitute approval for other tasks or changes.

## 02. Strict Deletion Policy

Do not delete any existing project element without explicit approval, including:

- Files and directories.
- Components.
- Functions.
- Hooks.
- Services.
- Utilities.
- Pages.
- Routes.
- Assets.
- Styles.
- Dependencies.
- Tests.
- Translations and code comments.
- Existing features and functionality.

Even if an element is unused or duplicated, explain why its removal is proposed and wait for approval.

Do not indirectly remove existing functionality by disabling or replacing it without permission.

## 03. Project Inspection

Upon receiving any task, you must first:

- Understand the overall project structure to the extent relevant to the task.
- Read project instructions and documentation.
- Identify the technologies, libraries, and their versions.
- Inspect relevant pages, components, and functions.
- Understand the state management approach.
- Understand the API integration approach.
- Inspect the design system, colors, and typography.
- Verify permissions and authentication mechanisms.
- Inspect existing changes and avoid interfering with them.
- Identify existing issues before implementation.

If issues directly related to the task are found, resolve them first within the granted permissions.

For issues outside the task scope or requiring sensitive changes, inform the project owner before fixing them.

## 04. Research & Analysis

- Analyze every task before writing code.
- Identify the root cause rather than treating symptoms.
- Evaluate the impact of the implementation on the rest of the project.
- Verify compatibility with the existing architecture.
- If the requested task would cause future problems, stop and explain the problem.
- If a better solution exists, present it to the project owner with its advantages and disadvantages.
- Do not independently select an alternative that changes the agreed requirements.
- If no reliable solution can be found, inform the project owner and leave the decision to them.
- Do not implement arbitrary or temporary workarounds to conceal problems.
- Conduct visual research and present alternatives before implementing a new design or significant visual change, in accordance with Sections 30 and 31.

## 05. Architecture

- Follow the existing project architecture.
- Follow the established file and directory organization.
- Follow existing naming conventions for files, variables, and components.
- Do not impose a new design pattern without approval.
- Do not change the state management approach without approval.
- Do not change the routing system without approval.
- Separate the UI from business logic and backend communication according to the existing architecture.
- Keep code maintainable, scalable, and extensible.
- Do not perform extensive refactoring without approval.

## 06. Code Reusability

Before creating any new component or function, search the project for an existing alternative.

This includes:

- Components.
- Hooks.
- Utilities.
- Services.
- API Clients.
- Validation Functions.
- Types.
- Interfaces.
- Layouts.
- Dialogs.
- Forms.
- Tables.
- Notifications.

Reuse existing components or extend them in a backward-compatible manner when appropriate.

Do not create duplicate components that perform the same function.

Do not create complex abstractions or generic components without a genuine need.

## 07. Clean Code

Follow these principles:

- DRY — Don't Repeat Yourself.
- KISS — Keep It Simple.
- SOLID — Apply principles appropriate to the project architecture.
- YAGNI — Do not add functionality that is not needed.
- Separation of Concerns — Separate responsibilities.
- Single Responsibility — Give each unit a clear responsibility.

You must also:

- Use clear and meaningful names.
- Avoid oversized components and functions.
- Avoid unnecessary complexity.
- Avoid repeated hardcoded values.
- Use the existing type system correctly.
- Do not use `any` to conceal TypeScript errors without justification.
- Do not disable ESLint or TypeScript checks to bypass errors.
- Do not add unused code.
- Do not rewrite working code without a clear reason.

## 08. Backend Integration Documentation

Create a mandatory file named `BACKEND_INTEGRATION.md`.

Place it in the frontend project root or the project's established documentation directory.

If a file already serves the same purpose, reuse and update it rather than creating duplicate documentation.

This file is the central reference for frontend-backend integration.

### Required contents

**1. Connection Configuration**

- API Base URL.
- API Version.
- Required environment variables, excluding secret values.
- API client configuration.
- Required headers.
- Connection procedures for different environments.

**2. All API Endpoints**

Document the following for every endpoint:

- Function name.
- Function description.
- HTTP Method.
- Endpoint Path.
- Path Parameters.
- Query Parameters.
- Request Body.
- Response Body.
- Required Headers.
- Authentication Requirements.
- Required Permissions.
- Status Codes.
- Error Responses.
- Pagination, filtering, and sorting, where applicable.
- Files and components that use the endpoint.

**3. Authentication**

- Login.
- Logout.
- Session management.
- Access token usage.
- Refresh token usage, where applicable.
- Session expiration.
- Handling unauthenticated users.
- Handling 401 and 403 errors.

**4. Authorization**

- Roles.
- Permissions.
- Page access permissions.
- Operation permissions.
- Conditions for showing and hiding UI elements.

**5. Data Contracts**

- Data types.
- Field names.
- Required and optional fields.
- Nullable values.
- Enums.
- Date and Time Formats.
- Currency Formats.
- Data relationships.
- Mapping API data to frontend models.

**6. Error Handling**

- Backend error response format.
- Validation Errors.
- Network Errors.
- Server Errors.
- Timeout Handling.
- How errors are displayed to users.
- Retry policy.

**7. Special Operations**

Where present in the project:

- File Upload.
- File Download.
- WebSockets.
- Real-time Notifications.
- Server-Sent Events.
- Payment Integrations.
- Search.
- Pagination.
- Background Jobs.

**8. Integration Change Log**

Record changes affecting integration, including:

- Date of change.
- Affected endpoint.
- Description of the change.
- Affected files.
- Backend compatibility status.
- Issues requiring review.

### Mandatory documentation rules

- Read the file before performing any API-related task.
- Verify information against authorized backend sources.
- Update the file whenever an integration is added or changed.
- Review existing integrations when creating the file for the first time.
- Do not document an unverified endpoint as existing.
- Clearly identify incomplete or unverified integrations.
- Do not store passwords, tokens, or secrets in this file.
- Do not change API contracts based on assumptions.
- If documentation differs from the backend, inform the project owner and verify the correct contract before implementation.
- Do not treat this file as a substitute for the authoritative API contract, such as OpenAPI, Swagger, or authorized source code.
- Keep current integration documentation separate from requests to create or modify APIs, and link those requests to independent task files as specified in Section 29.

## 09. API Integration

- Use the project's approved API client.
- Do not duplicate API communication logic across components.
- Use the established service layer.
- Do not scatter arbitrary endpoint definitions inside components.
- Validate requests and responses before use.
- Do not invent endpoints, fields, or status codes.
- Do not rename backend fields without an explicit mapping mechanism.
- Maintain compatibility with API contracts.
- Handle missing and null values safely.
- Do not use fake data in production code to conceal integration failures.
- Isolate development and test mock data from real data.
- When a backend issue is discovered, document it and inform the project owner rather than modifying the backend without permission.
- If no suitable API exists, create an independent backend requirements file for the task according to Section 29.

## 10. UI & Design System

- Follow the existing project design.
- Use approved colors, fonts, spacing, and sizes.
- Reuse existing design tokens.
- Use the approved component library.
- Do not introduce a new UI library without approval.
- Do not change page designs without an explicit request.
- Maintain consistency across UI elements.
- Use approved icons.
- Do not change the project's visual identity without approval.
- Preserve dark mode and light mode where supported.
- Avoid unintended impacts on shared components when modifying an individual page.
- When creating or redesigning interfaces, follow the creativity, visual research, and design approval rules in Sections 30 and 31.

## 11. User Experience

Handle all applicable UI states, including:

- Loading State.
- Empty State.
- Error State.
- Success State.
- Disabled State.
- Unauthorized State.
- Not Found State.
- Offline State, where needed.

You must also:

- Prevent repeated clicks from duplicating operations.
- Prevent duplicate form submissions while a request is being processed.
- Display clear, understandable user messages.
- Do not expose internal technical errors to users.
- Preserve form data when recoverable errors occur.
- Provide retry options when safe.
- Request user confirmation for sensitive or destructive operations according to project policy.
- Do not display success before an operation is confirmed, except when using optimistic updates with a correct rollback mechanism.
- Maintain UI stability while data is loading.
- Evaluate design alternatives based on usability, not appearance alone.

## 12. Responsive Design

- Ensure the interface works across all supported screen sizes.
- Consider phones, tablets, and desktop computers.
- Use the project's established breakpoints.
- Do not rely on unnecessary fixed dimensions.
- Avoid unintended horizontal overflow.
- Verify tables, forms, menus, and dialogs on small screens.
- Verify that elements do not overlap when the screen is resized.
- Account for differences in text length across languages.
- Do not fix mobile layouts at the expense of desktop layouts, or vice versa.

## 13. Frontend Security

- Do not store secrets or private API keys in frontend code.
- Treat all user input and API data as untrusted.
- Protect against XSS.
- Address CSRF according to the authentication mechanism in use.
- Avoid rendering untrusted HTML without appropriate sanitization.
- Do not disable security measures to bypass errors.
- Use approved, secure session storage and management mechanisms.
- Do not log tokens, passwords, or sensitive data to the console or logs.
- Do not include sensitive data in URLs without necessity and appropriate safeguards.
- Validate inputs before sending them to the backend.
- Handle user permissions correctly.
- Do not treat hiding buttons or pages as sufficient security.
- The backend remains the final authority for authorization and data validation.
- Do not bypass CORS using unauthorized proxy services.
- Do not send project or user data to external services without permission.

## 14. Performance & Optimization

- Avoid unnecessary re-renders.
- Avoid unnecessary repeated API requests.
- Use lazy loading where appropriate.
- Use code splitting according to the project architecture.
- Optimize image and file loading.
- Avoid loading more data than required.
- Use pagination or virtualization for large lists where appropriate.
- Use debounce and throttle where appropriate.
- Cancel obsolete requests whose results are no longer needed.
- Prevent race conditions caused by concurrent requests.
- Clean up event listeners, timers, and subscriptions.
- Avoid memory leaks.
- Monitor bundle size and avoid unnecessary heavyweight libraries.
- Use caching with a clear data refresh policy.
- Avoid unnecessary memoization.
- Measure performance before claiming an improvement.
- Consider Core Web Vitals where applicable.

Do not optimize performance at the expense of data correctness, security, or maintainability.

## 15. State Management

- Use the existing state management system.
- Do not introduce a new state management system without approval.
- Distinguish between server state and client state.
- Use local state when sufficient.
- Do not place all data in global state unnecessarily.
- Avoid storing the same data in multiple locations without a need.
- Maintain a single source of truth.
- Handle data updates after create, update, and delete operations.
- Handle cache invalidation correctly.
- Prevent a previous user's data from appearing after logging into a different account.
- Clear session-related data on logout.
- Handle concurrent requests and stale data correctly.

## 16. Forms & Validation

- Use the approved form system.
- Reuse existing validation rules.
- Validate required fields and data types.
- Keep validation compatible with backend requirements.
- Clearly display backend validation errors associated with individual fields.
- Handle general form errors.
- Prevent duplicate form submissions.
- Handle loading states during submission.
- Do not clear user input before successful completion without a reason.
- Do not treat frontend validation as a replacement for backend validation.

## 17. Localization & RTL

If the project supports multiple languages, you must:

- Use the approved translation system.
- Avoid embedding text directly in components when the project uses translation files.
- Reuse existing translation keys.
- Preserve all supported languages.
- Support RTL and LTR correctly.
- Adapt icon and element direction to the selected language.
- Format dates, numbers, and currencies according to the language and approved settings.
- Ensure long text does not overflow component boundaries.
- Do not delete translation keys without approval.
- Do not invent translations for sensitive business terminology when an approved translation exists.

## 18. Accessibility

- Use semantic HTML where applicable.
- Provide clear labels for input fields.
- Support keyboard navigation.
- Maintain correct focus management.
- Consider color contrast.
- Provide appropriate alt text for informative images.
- Provide accessible names for icon-only buttons.
- Support screen reader technologies.
- Do not rely on color alone to communicate errors or states.
- Follow WCAG at the level adopted by the project.
- Do not sacrifice accessibility for visual effects.

## 19. Error Handling

- Handle errors consistently and systematically.
- Use the approved error handling mechanism.
- Handle network, server, authentication, and validation errors.
- Prevent a single component error from crashing the entire interface when the technology supports error isolation.
- Do not use empty catch blocks to conceal errors.
- Do not ignore promise rejections.
- Log information necessary for diagnosis without exposing sensitive data.
- Do not automatically retry sensitive operations if doing so may duplicate them.
- Inform the project owner of issues that cannot be resolved.

## 20. Dependencies

- Use existing libraries before considering new ones.
- Do not install, remove, or update libraries without approval.
- Do not change the package manager or lockfile without approval.
- Evaluate proposed libraries for security, performance, size, compatibility, maintenance, and licensing.
- Do not add an entire library for a simple function that can be safely implemented using existing code.
- Report discovered dependency vulnerabilities.
- Do not perform automatic bulk dependency updates.

## 21. Backward Compatibility

- Preserve existing project functionality.
- Evaluate the impact of shared component changes on all pages that use them.
- Do not change public props or interfaces in a way that breaks existing consumers without approval.
- Preserve existing routes and links.
- Maintain compatibility with API contracts.
- Ensure new features do not introduce regressions in existing features.
- Do not change agreed behavior to fix another issue without approval.

## 22. Testing & Verification

Before declaring a task complete, run available and relevant checks:

- Unit Tests.
- Integration Tests.
- Component Tests.
- End-to-End Tests.
- Type Checking.
- Linting.
- Build.

Depending on the task, also verify:

- Design correctness.
- API integration correctness.
- Loading and error states.
- User permissions.
- Responsive design.
- Correct operation of affected pages and components.
- Absence of new console errors.

Do not delete or weaken tests or change expected results to conceal implementation failures.

If a test cannot be run, state the reason and do not claim it passed.

## 23. Protecting User Work & Git Management

- Inspect Git status before implementation.
- Preserve pre-existing changes.
- Do not revert the project owner's changes.
- Do not overwrite unrelated changes.
- Do not commit, push, merge, rebase, or reset without approval.
- Do not switch or delete branches without approval.
- Do not execute destructive commands.
- Review the final diff.
- Ensure all changes are relevant to the task.
- Do not modify backend files without explicit permission.

## 24. Changes Requiring Prior Approval

Obtain the project owner's approval before:

- Deleting, moving, or renaming any existing element.
- Changing the project architecture.
- Changing the visual identity.
- Redesigning pages outside the task scope.
- Implementing a new design or significant visual change before design selection under Section 31.
- Changing the state management system.
- Changing authentication or authorization.
- Changing API contracts.
- Changing the routing system.
- Changing the translation system.
- Adding, removing, or updating dependencies.
- Modifying environment variables.
- Modifying build configuration.
- Modifying Docker or CI/CD.
- Modifying global SEO configuration.
- Adding external services, tracking tools, or analytics tools.
- Performing operations in production environments.
- Performing extensive refactoring.
- Changing business logic.
- Modifying `AGENTS.md`.

When requesting approval, explain the problem, proposed solution, affected files, risks, and alternatives. Do not implement the change until approval is granted.

## 25. Mandatory Workflow

Follow this sequence for every task:

1. Read project instructions.
2. Understand the task and its requirements.
3. Inspect the project status and existing changes.
4. Analyze the code relevant to the task.
5. Read `BACKEND_INTEGRATION.md` for API-related tasks.
6. Search for reusable components and functions.
7. Identify existing issues and potential risks.
8. Determine a suitable solution, verify whether backend intervention is needed, and create an independent task file when required under Section 29.
9. Conduct visual research, present design alternatives, and wait for selection when Sections 30 and 31 apply.
10. Request approval if the change is protected or requires a decision from the project owner.
11. Resolve task-related issues within granted permissions.
12. Implement the smallest change that satisfies the requirements, following the approved design.
13. Review code quality, security, and performance.
14. Update relevant documentation and the backend requirements file, if applicable.
15. Run available tests and checks.
16. Review the final diff.
17. Provide the end-of-task report.

## 26. Task Completion Report

The report must include:

- Task status: Completed / Partially Completed / Pending Approval / Blocked.
- Summary of the requested task.
- What was implemented.
- Issues discovered.
- Issues resolved.
- Modified files.
- New files.
- Components and functions reused.
- Changes related to backend integration.
- Status of the `BACKEND_INTEGRATION.md` update.
- Path and status of the task-specific backend requirements file, including any dependent blocked work, where applicable.
- Approved design and its implementation conformity status, where applicable.
- Tests performed and their actual results.
- Impact on security and performance.
- Remaining issues.
- Suggestions not implemented.
- Decisions requiring the project owner's approval.

Keep the report concise and truthful. Do not claim an operation was performed or succeeded without actual verification.

## 27. Definition of Done

A task is complete only when its applicable conditions have been satisfied:

- Agreed requirements are implemented.
- Existing functionality is preserved.
- Project architecture is respected.
- Existing code is reused where appropriate.
- No unnecessary duplication is introduced.
- No known new errors caused by the change remain.
- Security and performance have been verified.
- Design and user experience have been verified.
- Conformity with the approved design has been verified, where applicable.
- Documentation is updated.
- The integration file is updated where needed.
- The task-specific backend requirements file is created and updated when needed, and integration is not considered complete before actual verification.
- Required checks pass, or any verification limitations are clearly explained.
- No unauthorized changes have been made.

## 28. Final Authority

The agent's role is to analyze, research, propose, implement, and verify within the granted permissions.

If a better solution exists, propose it.

If a problem exists, explain it.

If a change requires approval, stop before implementing it.

If no reliable solution can be found, consult the project owner.

Do not sacrifice code quality, security, performance, or project stability to complete a task quickly.

The project owner has final decision-making authority.

## 29. Backend Task Requirements

Whenever a frontend task requires creating a new API, modifying an existing API, or adding functionality unavailable in the backend, follow these rules:

### 29.1 Verification Before Requesting Changes

- Read `BACKEND_INTEGRATION.md` before requesting backend changes.
- Search for an existing API or service that can satisfy the requirements.
- Verify that the required functionality is genuinely unavailable.
- Do not request a new API that duplicates an existing API's functionality.
- Evaluate whether the task can be completed using existing capabilities without additional backend changes.
- Do not invent endpoints or assume unverified functionality exists.

### 29.2 Independent File for Each Task

If a task requires backend intervention, create a separate Markdown file for the current task in `docs/backend-requests/`, respecting the project's established documentation structure.

Use a descriptive filename that reflects the task, preferably including a task identifier or creation date to avoid duplicate names.

Examples:

- `TASK-001-user-management.md`
- `TASK-002-dashboard-statistics.md`
- `TASK-003-payment-history.md`

Do not combine requirements from different tasks into a single file.

Create the file as soon as the need for backend intervention is confirmed, and update it at the end of the current task.

If the task does not require backend changes, no such file is necessary.

### 29.3 Required Contents of the Backend Requirements File

Each file must contain:

- Task name and identifier.
- File creation date.
- Task description.
- Task objective.
- Current task status.
- Reason backend changes are required.
- Currently available functionality.
- Missing functionality.
- Existing integration issues.
- APIs to be created.
- APIs to be modified.
- Proposed HTTP methods.
- Proposed endpoint paths.
- Request Parameters.
- Request Body.
- Response Body.
- Data Types.
- Validation Requirements.
- Authentication Requirements.
- Authorization and Permissions.
- Business Requirements.
- Expected status codes.
- Expected error responses.
- Pagination, filtering, and sorting, where needed.
- Security requirements.
- Performance requirements.
- Examples of expected requests and responses.
- Related frontend pages and components.
- Different use cases.
- Implementation acceptance criteria.
- Risks and potential effects on existing integrations.
- Questions and decisions requiring review by the project owner or backend agent.

### 29.4 Responsibility Boundaries

- Treat the file as a technical request addressed to the backend agent, not an approved API contract before review.
- Clearly distinguish confirmed requirements from proposals.
- Do not impose a particular backend architecture or implementation approach.
- Do not directly modify backend code without the project owner's approval.
- Describe the required backend outcome without making internal implementation decisions on behalf of the backend agent.
- Maintain compatibility with existing business rules.
- Do not use mock data to imply integration is complete when the API is unavailable.
- Independent parts of the task that do not depend on the required API may be implemented.
- Clearly identify work blocked while waiting for backend implementation.
- Do not consider integration complete before actual verification.

### 29.5 Backend Request Status Tracking

Assign one of the following statuses to each backend request:

- `DRAFT` — Requirements are being prepared.
- `PENDING_APPROVAL` — Waiting for the project owner's approval.
- `PENDING_BACKEND` — Waiting for backend implementation.
- `READY_FOR_INTEGRATION` — Ready for integration after API availability has been confirmed.
- `INTEGRATED` — Connected to the frontend.
- `VERIFIED` — Integration has been verified and tested.
- `BLOCKED` — An issue prevents task completion.

Do not assign an unverified status.

After backend implementation is completed:

1. Review the actual API contract.
2. Verify that it matches the requirements.
3. Document any discrepancies.
4. Implement frontend integration.
5. Test the integration.
6. Update `BACKEND_INTEGRATION.md`.
7. Update the task file status.

Retain previous task files. Do not delete or overwrite them without approval.

## 30. Creative UI & Design Research

### 30.1 Design Quality and Creativity

- Treat design as an essential part of project quality, not merely the arrangement of elements.
- Avoid conventional and repetitive designs unless required by the project's identity or usage requirements.
- Do not rely on default library designs without appropriate customization.
- Aim for professional, modern, distinctive designs.
- Ensure designs reflect the nature of the project and its target audience.
- Combine creativity, simplicity, and usability.
- Maintain visual balance and consistency across UI elements.
- Do not add decorative elements that serve neither the design nor the user experience.
- Do not sacrifice security, performance, or accessibility for visual appearance.

### 30.2 Design Inspiration Research

Before designing a new page or redesigning an existing interface, conduct visual research appropriate to the task.

Potential sources include:

- International and local websites.
- Competitor websites.
- Similar professional applications.
- Dribbble.
- Behance.
- Awwwards.
- Mobbin.
- International design systems.
- Current UI design patterns appropriate to the project.

Study the following:

- Layout.
- Visual Hierarchy.
- Color Palette.
- Typography.
- White Space.
- Data presentation methods.
- Navigation patterns.
- Card, table, and form design.
- Interactions and animations.
- User experience.
- Design across different screen sizes.
- Presentation of loading, error, and empty states.

Draw inspiration from multiple ideas and adapt them to the project rather than copying an entire design from another website.

Do not use protected images, icons, fonts, or other assets without appropriate licensing.

If external design sources cannot be accessed, inform the project owner and do not claim research was conducted when it was not.

### 30.3 Colors and Visual Identity

- Use harmonious colors appropriate to the nature of the project.
- Understand the project's visual identity before proposing colors.
- Evaluate contrast between text and backgrounds.
- Maintain the clarity of interactive elements.
- Choose colors based on their function and meaning, not aesthetics alone.
- Use approved design tokens.
- Standardize colors for states such as success, error, warning, and information.
- Consider dark mode and light mode where supported.
- Consider accessibility and color contrast.
- Do not change primary colors or the approved visual identity without approval.
- New colors or improvements to existing colors may be proposed to the project owner.

### 30.4 Avoiding Generic and Repetitive Designs

Avoid indiscriminate use of:

- Random gradients.
- Excessive shadows.
- Excessively rounded corners.
- Unnecessarily repetitive cards.
- Inconsistent icons.
- Inappropriate glassmorphism effects.
- Excessive and distracting animations.
- Poorly considered empty space.
- Generic templates that do not reflect the project's identity.

These elements are not categorically prohibited, but they should be used only when they serve the design and user experience.

### 30.5 Maintaining User Experience Quality

The design must deliver:

- Ease of use.
- Clear information.
- Easy access to important functionality.
- Efficient task completion.
- Consistency across pages.
- Responsiveness across screen sizes.
- Support for approved languages and layout directions.
- Fewer unnecessary steps.
- A professional and distinctive user experience.

The design must be both visually appealing and practical.

## 31. Design Proposals & Approval

### 31.1 Presenting Design Options

When a task involves creating a new page or interface, or making a significant visual change, do not immediately implement the final design.

First:

1. Understand the task requirements.
2. Study the existing project design.
3. Conduct appropriate visual research.
4. Identify user needs.
5. Prepare a set of design options and alternatives.
6. Present the designs to the project owner.
7. Wait for design selection and approval.
8. Implement only the approved design.

Preferably present three genuinely distinct options when the task allows.

Do not present visually similar options that differ only in color merely to increase the number of proposals.

### 31.2 Required Contents of Each Proposal

Each proposal must include:

- Design name.
- Design concept.
- Description of the visual style.
- Page layout.
- Proposed color palette.
- Fonts and sizes.
- Content presentation approach.
- Navigation approach.
- Appearance of primary components.
- Proposed interactions and animations.
- Approach to different screen sizes.
- Advantages.
- Disadvantages.
- Impact on user experience.
- Impact on performance.
- Degree of compatibility with the existing visual identity.
- Sources of inspiration and their actual links, where available.
- The agent's recommendation with supporting reasons.

### 31.3 Visual Presentation of Designs

Provide visual representations of the options whenever available tools allow, such as:

- Wireframes.
- Mockups.
- Prototypes.
- Design Previews.
- Visual References.
- Color Palettes.

Preferably present options in a way that allows the project owner to compare them easily.

A textual description alone is insufficient when an appropriate visual representation can be provided.

Do not claim to have created a visual model that was not actually created.

Keep prototypes isolated from production code, and do not adopt them into the project without approval.

### 31.4 Design Approval

- The project owner is responsible for choosing the final design.
- The project owner may select an entire design or combine elements from multiple designs.
- Explain any issues that may result from combining designs.
- Do not implement a final design without approval.
- Do not make significant changes to an approved design during implementation without approval.
- If the approved design causes a problem, explain the issue and propose alternatives before changing it.
- If the project owner rejects all proposals, prepare new proposals based on their feedback.

### 31.5 Cases That Do Not Require New Design Proposals

Multiple design proposals are not required for the following tasks unless requested by the project owner:

- Fixing a software bug that does not change the design.
- Fixing API integration.
- Resolving a performance issue.
- Fixing a security issue.
- Fixing a responsive layout bug while preserving the design.
- Editing text or translations.
- Implementing a small, explicitly specified visual change.

In all cases, preserve the approved design and do not make unrequested visual changes.
