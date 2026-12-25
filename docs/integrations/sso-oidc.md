# SSO / OIDC integration

Projects that need sign-in use the shared identity provider (IdP). The specs live
with the IdP and the client library; this repo only links to them so they
never drift. Read the relevant document in full before writing any auth code.

| Document | Read it when |
|----------|--------------|
| [Client SSO flow](https://sc.ropean.org/docs/sso-flow.md) | Implementing the app side: `/auth/*` routes, sessions, token refresh, logout, role checks, every setting and its allowed values. |
| [IdP integration guide](https://sso.ropean.org/docs/integration-guide.md) | Registering the app as an OAuth client, choosing scopes, reading token claims, machine-to-machine access, IdP errors. |

## Which SSO server to use

Every domain has its own SSO server, next to the products on it. `cmss.io` and
`example-product` below are placeholders: the owner sets the real values per environment in `app.env`.

| Where the app runs | `PUBLIC_ORIGIN` | `OAUTH_ISSUER` |
|--------------------|-----------------|----------------|
| Local development | `http://localhost:5030` | `https://auth-dev.cmss.io/oauth` |
| Test instance on a server | `https://example-product-staging.cmss.io` | `https://auth-dev.cmss.io/oauth` |
| Production | `https://example-product.cmss.io` | `https://auth.cmss.io/oauth` |

- **Same pattern on every domain:** `auth-dev.<domain>` locally and for tests,
  `auth.<domain>` in production. The addresses stand in `app.env` only, never in the code, so that moving a
  product to another domain changes settings and nothing else.
- **These addresses win** over the environments named as examples in the documents above.
- **Domain not known, or the server does not answer:** ask the owner; do not switch to
  another SSO server.
- **Local development signs in through the real SSO server, `auth-dev`.** Do not build a
  mock IdP, a demo login, a user picker or a sign-in bypass for it, not even as a
  default or a fallback.
- **A mock IdP is for automated tests only.** Keep it in the test code; the dev
  command and the production build must not start or import it.
- **Missing credentials:** when `OAUTH_CLIENT_ID` or `OAUTH_CLIENT_SECRET` is not set,
  the app stops at startup and names the setting. An AI assistant that does not have
  them asks the owner to register the client, says which redirect URI to register, and
  reports sign-in as not verified until then. It never replaces them with a mock.
- **Register the local client** on `auth-dev.<domain>` with the redirect URI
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
- **Register one client per IdP environment** (`auth-dev.<domain>`, `auth.<domain>`). Client
  ids, secrets and users exist in one environment only.
- **Settings:** the app loads its configuration as usual (`app.env`, or the Worker's
  `env`) and passes it on: `createSso({ env, store })`. The library reads nothing by
  itself. Add the variables the project sets to `app.env.example`.
- **Unknown names:** the app must still reject them, so accept the library's names
  through its `SSO_SETTINGS` list, and call `loadConfigFromEnv()` in `check-config`.
- **Sessions in SQLite** go on the data volume: `SESSION_DB_PATH=/data/sso.db`, and
  pass `config.dbPath` to `SqliteSessionStore`, which does not read the setting
  itself. Locally use `./data/sso.db` (git-ignored). On Workers use `KvStore`.
- **Cookie name:** the app passes `COOKIE_NAME` to `createSso` itself, as
  `<INSTANCE_NAME>_sid` (`myapp_sid`, `myapp-staging_sid`); it is not in `app.env`.
  Browsers share cookies between all ports of a host, so with the library's default name,
  signing in to one project or instance on `localhost` signs you out of another.
- **Client IP:** pass `clientIp` with the address the app resolved by its
  trusted-proxy rules; without it, no IP is stored with the session.
- **As soon as sign-in is built**, sign in and out locally against `auth-dev.<domain>`.
- **Before release**, against `auth.<domain>`: sign in, sign out, and sign out from
  another app and see this one's session end too.
