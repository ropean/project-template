# SSO / OIDC integration

Projects that need sign-in use the shared identity provider (IdP). The specs live
with the IdP and the client library; this repo only links to them so they
never drift. Read the relevant document in full before writing any auth code.

| Document | Read it when |
|----------|--------------|
| [Client SSO flow](https://sc.ropean.org/docs/sso-flow.md) | Implementing the app side: `/auth/*` routes, sessions, token refresh, logout, role checks, every setting and its allowed values. |
| [IdP integration guide](https://sso.ropean.org/docs/integration-guide.md) | Registering the app as an OAuth client, choosing scopes, reading token claims, machine-to-machine access, IdP errors. |

## Which SSO server to use

| Where the app runs | `OAUTH_ISSUER` |
|--------------------|----------------|
| Local development (`pnpm dev` or the stack's equivalent) | `https://sso.aceapp.dev/oauth` |
| Production | `https://sso.ropean.org/oauth` |

- **Local development signs in through the real SSO server above.** Do not build a
  mock IdP, a demo login, a user picker or a sign-in bypass for it, not even as a
  default or a fallback.
- **A mock IdP is for automated tests only.** Keep it in the test code; the dev
  command and the production build must not start or import it.
- **Missing credentials:** when `OAUTH_CLIENT_ID` or `OAUTH_CLIENT_SECRET` is not set,
  the app stops at startup and names the setting. An AI assistant that does not have
  them asks the owner to register the client, says which redirect URI to register, and
  reports sign-in as not verified until then. It never replaces them with a mock.
- **Register the local client** on `sso.aceapp.dev` with the redirect URI
  `{PUBLIC_ORIGIN}/auth/callback`, where `PUBLIC_ORIGIN` is the address opened in the
  browser, e.g. `http://localhost:5030`. Keep its id and secret in `app.env` in the repo root.
- **Sign-out from another app** cannot reach `localhost` (the SSO server calls the app),
  so test that part on a deployed instance.

## Rules

- **Node and Workers projects use `@ropean/sso-client`**, 0.1.4 or newer, pinned to
  an exact version. Do not hand-roll the protocol.

  | App | Import `createSso` from |
  |-----|-------------------------|
  | Hono | `@ropean/sso-client/hono` |
  | Express, Fastify, `node:http` | `@ropean/sso-client`, with the adapters in `@ropean/sso-client/node` |
  | Anything with standard `Request` / `Response` | `@ropean/sso-client` |

- **Other stacks** implement the same flow and route layout as the client document,
  so that every project behaves the same.
- **Register one client per IdP environment** (`sso.aceapp.dev`, `sso.ropean.org`). Client
  ids, secrets and users exist in one environment only.
- **Settings:** the app loads its configuration as usual (`app.env`, or the Worker's
  `env`) and passes it on: `createSso({ env, store })`. The library reads nothing by
  itself. Add the variables the project sets to `app.env.example`.
- **Unknown names:** the app must still reject them, so accept the library's names
  through its `SSO_SETTINGS` list, and call `loadConfigFromEnv()` in `check-config`.
- **Sessions in SQLite** go on the data volume: `SESSION_DB_PATH=/data/sso.db`, and
  pass `config.dbPath` to `SqliteSessionStore`, which does not read the setting
  itself. On Workers use `KvStore`.
- **Cookie name:** the app passes `COOKIE_NAME` to `createSso` itself, as
  `<INSTANCE_NAME>_sid` (`myapp_sid`, `myapp-staging_sid`); it is not in `app.env`.
  Browsers share cookies between all ports of a host, so with the library's default name,
  signing in to one project or instance on `localhost` signs you out of another.
- **Client IP:** pass `clientIp` with the address the app resolved by its
  trusted-proxy rules; without it, no IP is stored with the session.
- **As soon as sign-in is built**, sign in and out locally against `sso.aceapp.dev`.
- **Before release**, against `sso.ropean.org`: sign in, sign out, and sign out from
  another app and see this one's session end too.
