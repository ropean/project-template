# SSO / OIDC integration

Projects that need sign-in use the shared identity provider (IdP). The specs live
with the IdP and the client library; this repo only links to them so they
never drift. Read the relevant document in full before writing any auth code.

| Document | Read it when |
|----------|--------------|
| [Client SSO flow](https://sc.ropean.org/docs/sso-flow.md) | Implementing the app side: `/auth/*` routes, sessions, token refresh, logout, role checks, every setting and its allowed values. |
| [IdP integration guide](https://sso.ropean.org/docs/integration-guide.md) | Registering the app as an OAuth client, choosing scopes, reading token claims, machine-to-machine access, IdP errors. |

## Rules

- **Node and Workers projects use `@ropean/sso-client`**, newer than 0.1.3, pinned to
  an exact version. Do not hand-roll the protocol.

  | App | Import `createSso` from |
  |-----|-------------------------|
  | Hono | `@ropean/sso-client/hono` |
  | Express, Fastify, `node:http` | `@ropean/sso-client`, with the adapters in `@ropean/sso-client/node` |
  | Anything with standard `Request` / `Response` | `@ropean/sso-client` |

- **Other stacks** implement the same flow and route layout as the client document,
  so that every project behaves the same.
- **Register one client per IdP environment** (production, remote dev, local). Client
  ids, secrets and users exist in one environment only.
- **Settings:** the app loads its configuration as usual (`app.env`, or the Worker's
  `env`) and passes it on: `createSso({ env, store })`. The library reads nothing by
  itself. Add the variables the project sets to `app.env.example`.
- **Unknown names:** the app must still reject them, so accept the library's names
  through its `SSO_SETTINGS` list, and call `loadConfigFromEnv()` in `check-config`.
- **Sessions in SQLite** go on the data volume: `SESSION_DB_PATH=/data/sso.db`, and
  pass `config.dbPath` to `SqliteSessionStore`, which does not read the setting
  itself. On Workers use `KvStore`.
- **Client IP:** pass `clientIp` with the address the app resolved by its
  trusted-proxy rules; without it, no IP is stored with the session.
- **Before release**, against the real IdP: sign in, sign out, and sign out from
  another app and see this one's session end too.
