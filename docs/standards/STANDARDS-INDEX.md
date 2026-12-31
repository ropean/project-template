# Standards Index

Version 1.1 · Dec 25, 2026 · @ropean

The entry point to the standards every project follows: what exists, and when to read it. This page only links; the rules live in the documents themselves, each with its own version and history at the top and the end. Projects link here instead of copying rules.

The standards are maintained in `ropean/project-template`, under `docs/standards/`, and changed only there. The copies at `files.ropean.org/STANDARD-DOCS/` only point here.

## Standards

| Document | Read it before |
| --- | --- |
| [Application Development and Deployment Standard](APP-DEVELOPMENT-AND-DEPLOYMENT.md) | Adding a setting, writing a Dockerfile or compose file, handling uploads, client IPs, security headers or search engines, releasing |
| [Agent URL Design Rules](AGENT-URL-DESIGN-RULES.md) | Designing an HTTP API or URL that people and agents call: requests, limits, the error format and its codes |

## Sign-in (SSO)

| Document | Read it before |
| --- | --- |
| [Client SSO flow](https://sc.ropean.org/docs/sso-flow.md) | Adding sign-in to an app: routes, sessions, logout, role checks, all settings of `@ropean/sso-client` |
| [IdP integration guide](https://sso.ropean.org/docs/integration-guide.md) | Registering a client, reading token claims, service-to-service access, implementing the flow without the library |

## Starting a project

| Resource | Use |
| --- | --- |
| [ropean/project-template](https://github.com/ropean/project-template) | Template repository with these standards already applied: checks, CI, Docker deployment |

## For agents

1. Read the documents whose "Read it before" matches the task, in full, before writing code.
2. When a project's own docs disagree with a standard, follow the standard and tell the owner about the difference.
3. Do not copy rules from a standard into a project; link to the section.

## Version history

| Version | Date | Changes |
| --- | --- | --- |
| 1.1 | Dec 25, 2026 | The standards moved from `files.ropean.org` to `ropean/project-template` |
| 1.0 | Dec 23, 2026 | First release |
