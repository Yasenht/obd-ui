# Full Project Audit and Improvement Plan

Audit the project in the current workspace as a commercial product preparing for launch and growth. Find the problems that most affect users, measure performance, compare the product with relevant competitors, identify missing services, and give me a prioritized plan for fixing and improving it.

**Start the audit now.** Inspect the project, run the available tests, exercise the product, and produce the reports. A plan alone is insufficient.

## Working instructions

- **Scope** — Audit only. Preserve the original source code, configuration, dependencies, user data, and uncommitted changes. Do not implement fixes. You may create audit reports, sanitized evidence, and temporary tests in an isolated workspace.
- **Report language** — Write the reports and final summary in Arabic by default. Keep technical terms, file paths, identifiers, commands, and code in English. Use English throughout if I request English reports.
- **Expertise** — Apply the perspectives of a senior software engineer, software architect, UI/UX designer, performance engineer, QA engineer, defensive security engineer, database engineer, product manager, and market analyst.
- **Depth** — Use the available analysis, profiling, testing, browsing, and research tools thoroughly. If supported, assign independent review areas to specialist agents in parallel. Reconcile their findings and remove duplicates.
- **Evidence** — Distinguish confirmed defects, suspected problems, and improvement opportunities. Never invent test results, timings, screenshots, user behavior, competitor capabilities, or business outcomes.
- **Coverage** — For a large project, divide the work into stages and track which modules, screens, roles, and user journeys you reviewed. Continue with independent checks if one stage is blocked.
- **Safety** — Use isolated test accounts, synthetic data, and local or authorized test environments. Avoid real payments, outbound messages, production load, and changes to live records. Redact personal information and secrets from all evidence.
- **Independence** — Infer what you can from the project. Ask only for missing information that materially affects the audit and cannot be established from available evidence.

## Phase 1 — Understand the product and its architecture

1. Read the relevant documentation, project instructions, manifests, build settings, source files, tests, and database definitions. Record the revision under review where available.
2. Explain the product's purpose, target users, market, business model, and primary user goals. Clearly mark assumptions.
3. Map the frontend, backend, database, external integrations, background processes, and deployment model. Trace the main data flows.
4. Inventory the screens, routes, features, services, and user roles. Distinguish working, incomplete, broken, unavailable, and unverified functionality.
5. Identify the journeys that matter most to users and the business. Trace each journey from entry to successful completion, including failure and recovery paths.
6. Identify structural issues and areas that may need refactoring. Explain the user or engineering impact before recommending a rewrite.

Use this inventory to guide the tests and account for any gaps in coverage.

## Phase 2 — Review design and user experience

Run the product where possible. Walk through every accessible screen and critical journey on representative devices or viewport sizes. Review the experience for both new and returning users.

| Area | What to examine |
| --- | --- |
| Visual design | Brand consistency, color, contrast, typography, alignment, spacing, icons, buttons, and visual hierarchy |
| Navigation | Discoverability, labels, back behavior, navigation depth, unnecessary steps, and clarity of the primary action |
| Onboarding | First impressions, time to first useful result, permission requests, confusing choices, and likely reasons for abandonment |
| Interaction states | Loading, empty, error, success, disabled, offline, retry, and partial-data states |
| Accessibility | Keyboard and screen-reader support, focus order, text resizing, touch targets, and reduced motion |
| Localization | Arabic copy, right-to-left layout, mixed-language text, long labels, dates, numbers, and currencies |
| Responsiveness | Small and large screens, orientation changes, text overflow, dark and light modes where applicable |
| Motion | Scrolling, transitions, animation smoothness, responsiveness, and distracting effects |

For each affected screen, explain what the user is trying to do, what gets in the way, and how to improve it. Include annotated or clearly labeled screenshots where possible. Distinguish observed friction from hypotheses that require user research.

## Phase 3 — Measure performance and scalability

Establish a reproducible baseline using tools suited to the stack. Prefer a production-equivalent or release build in an isolated environment. If only a debug build is available, explain how this limits the results.

Record the build, tools, hardware or emulator, operating system, browser, network conditions, dataset size, cache state, sample count, and commands or steps used. Repeat key measurements and separate cold starts from warm runs. Report the median and, where the sample size supports it, the 95th percentile.

Measure the relevant areas below.

- **Startup and responsiveness** — Launch time, page and screen load time, time until users can interact, input latency, scrolling, frame rate, dropped frames, unnecessary renders, and long tasks.
- **Resource use** — CPU, memory, suspected leaks, battery use where measurable, application size, bundle size, and asset weight.
- **Network and backend** — Request counts, redundant requests, payload sizes, API latency, throughput, errors, caching, compression, and retry behavior.
- **Data access** — Slow or repeated queries, query plans, indexing, pagination, large datasets, and connection use.
- **Delivery** — Image optimization, lazy loading, code splitting, and caching behavior.
- **Resilience** — Low-end devices, slow or interrupted networks, large datasets, sustained use, and concurrent activity.

For web applications, examine Core Web Vitals including LCP, INP, and CLS where measurable. Separate lab observations from real-user field data. For mobile applications, use the appropriate platform or framework profilers and identify whether each result came from a physical device or an emulator.

Run load and stability tests only in a local or authorized isolated environment. Start with a small workload, define safe limits, and stop if the environment becomes unstable. Report the highest workload actually tested, its latency, and its error rate. Explain what remains unknown about production capacity.

| Metric and scenario | Measured baseline | Target and rationale | Evidence | Likely cause | Proposed improvement | Retest method |
| --- | --- | --- | --- | --- | --- | --- |

Mark unavailable measurements as **Not measured**. Keep projected gains separate from measured results.

## Phase 4 — Review code quality and architecture

Examine the codebase for maintainability, reliability, and readiness for growth.

- Review module boundaries, separation of concerns, state management, data flow, and the use of SOLID principles where relevant.
- Identify duplicate logic, unused code, excessive complexity, large files or functions, and unnecessary abstractions.
- Check error handling, asynchronous operations, cleanup, concurrency, data consistency, and recovery from failures.
- Review database design, migrations, dependency health, build reproducibility, documentation, and automated test coverage.
- Assess deployment readiness, observability, rollback procedures, and technical debt that could slow future development.

Cite the relevant file paths, symbols, and line numbers where available. Explain the practical impact of each finding and recommend the smallest effective change.

## Phase 5 — Test functionality and reproduce defects

Run the existing test suites and relevant build, lint, and type checks. Add temporary isolated tests where they materially improve coverage. Use unit, integration, end-to-end, regression, usability, compatibility, edge-case, and error-handling tests as appropriate.

Exercise the product's core workflows first. Cover these scenarios wherever they apply.

- Registration, sign-in, sign-out, account recovery, profile updates, session expiry, and role-specific behavior.
- Valid, invalid, missing, duplicate, and unusually long inputs.
- Rapid repeated taps, repeated submissions, cancellation, retry, and back navigation.
- Network loss during an operation, timeouts, application restart, backgrounding, and recovery.
- Empty, partial, and large datasets, search, sorting, filtering, and pagination.
- Notifications, permissions, and the creation, editing, and deletion of disposable test records.
- Product-specific transactions in sandbox mode, including failure and recovery.

Record each test's environment, steps or command, expected result, actual result, and evidence. Mark it **Passed**, **Failed**, **Blocked**, or **Not run**. Distinguish application failures from test environment problems. Reproduce failures before calling them confirmed defects.

## Phase 6 — Review defensive security and privacy

Review the project's documented safeguards, implementation, configuration, and existing tests.

- Secret management and separation of development and production settings.
- Authentication, session management, authorization, and intended data access policies.
- Personal data collection, retention, secure storage, and deletion.
- Input handling, sensitive logging, error messages, and redaction.
- Dependency maintenance, backup procedures, and recovery readiness.

Recommend defensive improvements and safe ways to verify them. Do not expose secret values or personal records. Keep the review within the authorized project and avoid offensive testing against live systems.

## Phase 7 — Compare the product with competitors

Identify **5–10 relevant competitors** where enough credible options exist. Include local, regional, Arabic-language, and global products according to the target audience. Explain why each competitor is comparable. Use a smaller set if the remaining candidates serve different needs.

Research current official product pages, documentation, pricing, app listings, and recent user reviews. Include source links and access dates. Distinguish advertised functionality from hands-on observations and user opinions. If browsing is unavailable, identify the comparisons that remain unverified.

Compare design, onboarding, ease of use, task completion, core services, search, personalization, notifications, support, payments, localization, automation and AI, privacy, trust, retention, pricing, monetization, and differentiation. Compare performance only when the measurements are reasonably comparable.

| User need or feature | Our product | Competitor and evidence | Gap or advantage | Recommendation | Priority |
| --- | --- | --- | --- | --- | --- |

Identify where the project leads, where it falls behind, why users might choose an alternative, and which underserved user needs could give this product an advantage. Mark unknown capabilities as **Unverified**.

## Phase 8 — Identify missing services and features

Prioritize unmet user needs over feature counts. Organize recommendations into these groups.

1. Essential services required before launch.
2. Usability and convenience improvements.
3. Trust, reliability, and customer support.
4. Acquisition and growth.
5. Retention and repeat use.
6. Revenue opportunities.
7. Useful automation and AI capabilities.
8. Administrative tools, analytics, and operational reporting.
9. Distinctive features that could create a competitive advantage.

For every proposal, explain the user problem, supporting evidence, expected user and business benefits, competitor availability, implementation approach, dependencies, difficulty, effort range, and priority. Define a success metric and a way to validate demand. Recommend deferring features with weak evidence or disproportionate cost.

## Phase 9 — Score the project and assess launch readiness

Score each supported area out of 100.

- Visual design, user experience, and ease of use.
- Performance, stability, and scalability.
- Code quality, architecture, and database quality.
- Defensive security and privacy.
- Test quality and coverage.
- Service completeness and competitive position.
- Commercial launch readiness.

Give each area a separate score, explain the criteria and evidence, and avoid double-counting overlapping dimensions. Set weights appropriate to the product and show the calculation. Mark unsupported areas **Not assessed**, disclose the percentage of total weight assessed, and label any partial score as provisional.

Give a clear launch recommendation. Identify release blockers, the evidence needed to clear each one, and the remaining uncertainty. A high average score cannot override a confirmed release blocker.

## Phase 10 — Build the repair plan and roadmap

Assign a stable ID to each finding and reuse it across all reports.

| Priority | Definition |
| --- | --- |
| P0 — Critical | Blocks launch, prevents a core workflow, or risks serious data loss or harm |
| P1 — High | Substantially affects reliability, performance, or completion of an important task |
| P2 — Medium | Creates meaningful friction, inefficiency, or maintenance cost |
| P3 — Low | Covers minor defects, polish, and optional improvements |

### Finding template

- **ID, title, category, priority, and confidence**
- **Affected users, screen, workflow, component, file, and line number**
- **Observed behavior and supporting evidence**
- **Reproduction steps, expected result, and actual result**
- **Root cause** or a clearly labeled hypothesis and the next check needed to confirm it
- **User impact and business impact**
- **Recommended fix** with implementation steps and a short code example where useful
- **Effort range, assumptions, dependencies, and implementation risks**
- **Acceptance criteria, regression tests, and verification steps**
- **Expected outcome** with a measurable target where feasible

Group related symptoms under a common cause when evidence supports it. Rank fixes by severity, frequency, user impact, confidence, effort, and dependencies. Highlight quick wins and identify what must happen before other work can begin.

Build a realistic schedule for the first 24 hours, week one, week two, and days 30, 60, and 90. State staffing assumptions, distinguish engineering effort from calendar time, and adjust the milestones to the actual scope.

## Required deliverables

Create a directory named `PROJECT_AUDIT/` and produce the following Markdown files. Preserve prior reports by using a dated subdirectory if necessary.

| File | Contents |
| --- | --- |
| `01_EXECUTIVE_SUMMARY.md` | Product overview, key findings, immediate actions, and launch recommendation |
| `02_UI_UX_AUDIT.md` | Screen-by-screen review, journey analysis, and visual evidence |
| `03_PERFORMANCE_REPORT.md` | Benchmarks, environment, bottlenecks, targets, and retest procedures |
| `04_CODE_QUALITY_REPORT.md` | Architecture, maintainability, database, and technical debt |
| `05_BUG_REPORT.md` | Reproducible defects and suspected issues, clearly separated |
| `06_SECURITY_REVIEW.md` | Defensive security and privacy observations and recommendations |
| `07_COMPETITOR_ANALYSIS.md` | Competitor selection, comparison matrix, sources, and opportunities |
| `08_MISSING_FEATURES.md` | Prioritized missing services, benefits, costs, and validation criteria |
| `09_FIX_PLAN.md` | Detailed fixes, dependencies, effort estimates, and acceptance criteria |
| `10_DEVELOPMENT_ROADMAP.md` | Sequenced milestones through day 90 |
| `11_TEST_RESULTS.md` | Test commands, coverage, outcomes, evidence, and limitations |
| `12_FINAL_SCORE.md` | Scoring criteria, weights, evidence, and release decision |
| `13_TASKS_CHECKLIST.md` | Actionable Markdown checkboxes linked to finding IDs |
| `14_FULL_AUDIT_REPORT.md` | A self-contained report combining findings, evidence, and recommendations |

If the tools support PDF export, also create a readable PDF of the full report. Verify that the text direction, tables, and screenshots render correctly.

## Final verification and summary

Perform a second review before delivery. Recheck critical findings, reconcile test counts, verify references and calculations, and confirm that the original project files remain unchanged. State what you could not test, why it matters, and how to complete that verification.

Conclude with direct answers to these questions.

1. How good is the project today, and how confident are you in that assessment?
2. What are the ten most serious issues you found?
3. Which ten improvements should I prioritize?
4. What might cause users to abandon or uninstall the product?
5. Which essential services are missing?
6. Why might users prefer competitors?
7. How can the product outperform those alternatives?
8. Which fixes offer the greatest benefit for the least effort?
9. What scale has the product demonstrated, and what remains untested?
10. Is the project ready for commercial launch?
11. How much work and elapsed time would it take to reach a professional standard?
12. What single task should I start today, and how will I know it is complete?

If fewer than ten findings or improvements are supported by evidence, list only those you can justify. Finish by linking the reports and highlighting the first action to take.
