# Agent URL Design Rules

Version 1.1 · Dec 25, 2026 · @ropean

Every URL meant for agents (forms, TODOs, access URLs, file shares and so on) is designed by these rules. Before a new URL goes live, or after it is revised, go through the checklist at the end item by item.

## 1. Common conventions

All agent URLs follow the same conventions: an agent that can use one can use them all.

| Item | Convention |
| --- | --- |
| Authentication | `Authorization: Bearer <token>`, in the request header only |
| Guide | `GET <URL>` returns JSON, `?format=md` returns Markdown |
| Errors | One JSON format and set of error codes, see section 7 |
| Limits | The overview's `limits` field, with uniform field names: `maxRequestBodyBytes` (limit for a single request body; chunks, multi-file uploads and JSON are all bound by it), `maxUploadBytes` (limit for a single file), `maxFilesPerRequest`, `maxTempUploadSeconds`, `maxRequestsPerMinute`, `maxRequestsPerDay`, `maxPageSize`; every limit starts with `max`, and sizes and durations carry their unit |
| Uploads | A file no larger than `maxRequestBodyBytes` is sent in one request, and several can go in one request (at most `maxFilesPerRequest` files, together no larger than `maxRequestBodyBytes`); larger files are uploaded in resumable chunks, each no larger than `maxRequestBodyBytes`; every request (each chunk included) counts towards rate limits. An uploaded file must be referenced within `maxTempUploadSeconds` or it is cleaned up (for storage, see [Application Development and Deployment Standard · Application security baseline](APP-DEVELOPMENT-AND-DEPLOYMENT.md#application-security-baseline)) |
| Concurrency control | Modifiable resources carry a `version`, which every write must include |
| Pagination | Requests use `cursor` + `limit`; responses return `nextCursor` |
| Field selection | `fields` works on every read endpoint |
| Formats | Times in ISO 8601 (UTC); sizes in bytes, durations in seconds (conversion rules: [Application Development and Deployment Standard · Units and configuration](APP-DEVELOPMENT-AND-DEPLOYMENT.md#units-and-configuration)) |

## 2. Documentation: the URL is the guide

- **One entry point:** `GET <URL>` and `?format=md` are both the complete guide; no separate `.md` file is maintained. A hand-written guide drifts away from the code sooner or later.
- **One definition, generated everywhere:** the overview, the Markdown, openapi.json and the error code table are all generated from the same action definitions.
- **The overview is self-contained; an agent can start work after reading it once. It contains:**
  - rules;
  - conventions: authentication, path format, version, response and error formats, value formats;
  - statuses: what each status means (`about`) and who sets it (`setBy`: agent or owner);
  - limits: the values actually in effect;
  - the query and body fields of every action; a body that can take several shapes lists each under `bodyOneOf`;
  - the structure of every response, including where attached data such as `include` sits in the response.
- **The Markdown version contains only what agents use:** common parameters are explained once, under conventions; a group of related endpoints (such as chunked upload) is folded into one line.

## 3. Each piece of text says one thing

| Part | Contains only |
| --- | --- |
| prompt | Who the agent works for, the URL, the token, what to do first |
| rules | How the owner handles things, not how to use the API |
| overview | The current state, and how to call it |

- **Each rule says both what may and what may not be done:** half a rule is easily misread. For example, write "Prefer existing tags; you may create one when really needed, but never just to pad the list", not just "Use existing tags".
- **Borrowing rules from elsewhere:** do not change the owner's original wording; attach a separate note explaining how to read it for this URL.

## 4. Permissions and capabilities

- **Consistent permission names:** permissions shown in the overview must be this URL's own permission names, never the names used for internal mapping.
- **Give enough capability for the goal:** grant every operation the agent's task needs. To build a TODO tree and rearrange it, for example, it must be able to create, move, delete and link.
- **Bound by scope:**
  - only data within this URL's scope can be changed;
  - deleting and moving are limited to what the agent itself created;
  - other people's existing data stays where it is when linked in;
  - going out of bounds returns `outside_scope`.
- **Irreversible actions, or ones that need acceptance, are left to the owner:** closing or publishing, for example. Deletion is a soft delete that can be restored.
- **Writes that do not take effect immediately:**
  - return `202` and the id of the pending record;
  - the pending content, and the result once merged, can be viewed;
  - the agent can withdraw a pending record it submitted that has not been handled yet;
  - after it is accepted or rejected, the status can be looked up.
- **When paths clash, use an explicit verb path:** for example, if `DELETE` already means unlink, deleting becomes `POST …/remove`.

## 5. Security

- **Where the token goes:** only in the request header, never in links or code; for logging requirements see [Application Development and Deployment Standard · Application security baseline](APP-DEVELOPMENT-AND-DEPLOYMENT.md#application-security-baseline).
- **Invalid token:** returns `404 not_found` exactly like a missing resource, with no explanation; repeated failures from the same source are temporarily locked out (`429 locked`).
- **Token lifetime:** set per URL in the admin console, never expiring by default; it can be revoked or replaced at any time. The lifetime never appears in the overview, the guide or the prompt; once expired or revoked, requests return `410 disabled`. This reveals that the token was once valid, a deliberate trade-off: the agent stops and tells the user, instead of checking the token over and over.
- **Owner read-only view:** an owner signed in to the admin console can view any URL from its perspective with `?as=<id>`; writes still need the token (otherwise `401 token_required`); viewing does not count as the URL being used.
- **The console's API viewer:** only paths under `/api/` may be viewed, judged on the path as normalised by the browser.

## 6. Gateways and limits

- **Do not block normal clients:** gateways, WAFs and CDNs must not block the default requests of common clients such as curl, Python and Node; if needed, allow agent URL paths separately.
- **Keep errors uniform:** where possible, have gateway-level errors return this standard's JSON format too; where that cannot be done, the guide describes the gateway errors that may appear and how to handle them.
- **Published limits are the values that actually work:** `limits` is read from the application's configuration, never kept as a separate copy; for the values and the layer each lives in, see [Application Development and Deployment Standard · Units and configuration](APP-DEVELOPMENT-AND-DEPLOYMENT.md#units-and-configuration) and [Working with default reverse proxies](APP-DEVELOPMENT-AND-DEPLOYMENT.md#working-with-default-reverse-proxies).
- **413:** this standard's `payload_too_large` carries `details.limit`; adjust to it. A 413 from the gateway (not this standard's JSON) is handled by the fallback in [Application Development and Deployment Standard · Working with default reverse proxies](APP-DEVELOPMENT-AND-DEPLOYMENT.md#working-with-default-reverse-proxies).

## 7. Error codes

Every error returns the same JSON:

```json
{"error":{"code":"version_conflict","message":"…","details":{},"requestId":"…"}}
```

- **`code` never changes:** agents act on `code`; `message` is for people and may change.
- **403 is for permissions only:** every parameter problem returns 400.
- **Errors that require waiting:** carry both the `Retry-After` response header and `details.retryAfter` (seconds).
- **Unsupported fields:** return `unknown_field`; never ignore them silently.
- **New codes:** update this table and the guide at the same time.
- **APIs already live are aligned with this table:** in a single switch. The server and the bundled clients (scripts, SDKs) change together in the same release, old codes are not kept as aliases, and the release notes list what changed. After the switch, `code` never changes.

On success: `200` read or modified; `201` created; `202` accepted but not finished (awaiting review or in progress), with the address to check its status in the response and `Retry-After` when polling is needed.

| HTTP | code | Meaning | What the agent does |
| --- | --- | --- | --- |
| 400 | `invalid_json` | The request body is not valid JSON | Fix it and retry |
| 400 | `invalid_field` | A field is missing or has the wrong type or value; `details.field` names it | Fix it and retry |
| 400 | `unknown_field` | A field or query parameter the endpoint does not support was sent | Remove it and retry |
| 400 | `invalid_reference` | The referenced category, tag, parent, etc. does not exist | Look it up before referencing; do not guess ids |
| 401 | `token_required` | A write was attempted in read-only view mode | Send the token |
| 403 | `permission_denied` | This URL's permissions do not include the operation | Stop and tell the user |
| 403 | `outside_scope` | The target is outside this URL's scope | Stop and tell the user |
| 403 | `owner_only` | Only the owner can do this (close, publish, etc.) | Stop and leave it to the owner |
| 404 | `not_found` | The resource does not exist, or the token is invalid (not distinguished) | Check the URL, token and id |
| 405 | `method_not_allowed` | The path does not support this method | Use the method the guide gives |
| 409 | `version_conflict` | `version` does not match the current one | Read again, merge and retry |
| 409 | `state_conflict` | The current state does not allow the operation; `details` explains why | Act on the message; do not force a way around |
| 409 | `already_exists` | A unique value (such as a slug or name) is taken | Pick another value, or use the existing one |
| 410 | `disabled` | This URL is disabled or expired | Stop and tell the user |
| 413 | `payload_too_large` | Over the limit; `details.limit` gives the bytes | Make the request smaller or chunk it, then retry |
| 415 | `unsupported_type` | The content or file type is not allowed | Change the type, or tell the user |
| 422 | `unsafe_content` | The file's content is unsafe or not what it claims to be (an SVG with scripts, an "image" that is not one) | Use a different file; do not rename it and resend |
| 429 | `rate_limited` | Over the rate limit | Wait `retryAfter`, then retry |
| 429 | `quota_exceeded` | The daily quota is used up; `details.resetAt` gives the reset time | Wait for the reset, or tell the user |
| 429 | `locked` | Repeated authentication failures; the source is temporarily locked out | Stop and check the token |
| 500 | `internal_error` | Internal server error | Retry at most once; if it still fails, tell the user with the `requestId` |
| 502 | `upstream_error` | An external service relied on (such as Cloudflare) failed; `details.upstream` names it | Retry at most once; if it still fails, tell the user with the `requestId` |
| 503 | `unavailable` | Under maintenance or overloaded | Wait `retryAfter`, then retry |

## 8. Separate views for people and agents

- When an API is opened directly in a browser, the JSON is indented automatically; agents and scripts still get the compact form.
- The console provides an API viewer: JSON that can be expanded, collapsed, searched and copied, plus a Markdown view with a copy button.

## 9. Console UI

- Lists use an **Open** link; tokens are never shown or offered for copying.
- The dialog after creation: buttons of the same kind have the same width; the main action (copy prompt) sits at the bottom; after a successful copy the dialog closes and a notice appears.

## 10. Engineering

- Requirement documents and code are updated in the same commit.
- Tests cover edge cases, including at least one case for every error code.
- An intermittent failure is tracked down to its cause and fixed, never left alone.

## 11. Checklist

**Conventions and documentation**

- [ ] Authentication uses only `Authorization: Bearer`; no token in links
- [ ] `GET <URL>` and `?format=md` both return the complete guide; there is no separate `.md` file
- [ ] The overview contains rules, conventions, statuses (`about`, `setBy`), limits, and the fields and response structure of every action
- [ ] The guide, openapi and error code table are generated from one definition
- [ ] Pagination, `fields`, `version`, `limits` field names, and time and size formats follow the common conventions
- [ ] Every rule says both what may and what may not be done

**Permissions and security**

- [ ] Permission names shown in the overview are this URL's own permission names
- [ ] Going out of bounds returns `outside_scope`; irreversible operations are left to the owner; deletions can be restored
- [ ] Writes awaiting review return `202`, can be viewed and withdrawn, and their result can be looked up
- [ ] An invalid token returns `404`; repeated failures are locked out
- [ ] The console never shows or copies tokens

**Errors and limits**

- [ ] Every error is the uniform JSON, and every `code` is in the error code table
- [ ] 403 is used only for permission problems; parameter errors are all 400
- [ ] Unsupported fields return `unknown_field` and are never silently ignored
- [ ] 429 and 503 both carry `Retry-After`
- [ ] Default requests from curl, Python and Node work when made through the real gateway

**Engineering**

- [ ] JSON is indented when opened in a browser; agents get the compact form
- [ ] Requirement documents and code are updated in the same commit
- [ ] Every error code has a test case
- [ ] When a live API changes codes, the server and bundled clients are updated in the same release

## Version history

| Version | Date | Changes |
| --- | --- | --- |
| 1.1 | Dec 25, 2026 | The document lives in `ropean/project-template`, under `docs/standards/`; links between the standards are relative. No rule changed |
| 1.0 | Dec 18, 2026 | First release |
