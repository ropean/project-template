# Template changelog

What changed in `ropean/project-template`, written for agents that bring an existing
project up to date. A project's own version is in its `.template-version`.

## How to update a project

1. **Find the project's version** in `.template-version`. No such file:

   | The project has | It is on |
   |-----------------|----------|
   | `docs/standards/`, or links to it on `raw.githubusercontent.com` in `CLAUDE.md` | 0.0.3 |
   | `deploy/docker/app.env.example`, but no such links | 0.0.2 |
   | Neither | 0.0.1 |

2. **Work through every newer version below, oldest first.** Do the rows whose "For"
   matches the project. "Read" names the file and section with the full rule; read it
   before changing anything. Links open the current version of the file.
3. **Take over files by their kind:**
   - copy as they are: `scripts/`, `.githooks/`, `deploy/docker/deploy.sh`. Keep steps the
     project added to them, and in `deploy.sh` the project's own uid and service name when
     they are not `10001` and `app`;
   - merge by hand: everything else. Keep the project's names, ports, settings and docs.
4. **Protect what is live.** Never rename existing volumes, containers or networks, and
   never change ports in use: a renamed volume starts empty. Tell the owner what you left.
5. **Ask the owner first** when a row says so, or when it contradicts a decision the
   project documents.
6. Run `scripts/check.sh` and `scripts/test-checks.sh`, write the new version into
   `.template-version`, and report per row: done, not applicable, or left and why.

"For": **All** · **Node** · **SSO** (has sign-in) · **Docker** (deployed with it) ·
**New** (new projects only; existing ones keep what they have).

## 0.0.4 (2026-12-25)

No guessing: runtime, ports, names, sign-in and checks are now fixed by the template.

| # | For | Do | Read |
|---|-----|----|------|
| 1 | SSO | Local development signs in through `https://auth-dev.<domain>/oauth`, production through `https://auth.<domain>/oauth`; ask the owner for the domain and keep the address in `app.env` only. Remove any mock IdP, demo login or user picker from the dev command; a mock stays in automated tests only. No client id or secret: ask the owner | [sso-oidc.md: Which SSO server to use](docs/integrations/sso-oidc.md#which-sso-server-to-use) |
| 2 | SSO | Name the session cookie `<INSTANCE_NAME>_sid` in the code. Users of a live project have to sign in again once | [sso-oidc.md: Rules](docs/integrations/sso-oidc.md#rules) |
| 3 | Node | Node 24 everywhere: `.nvmrc` `24.24.0`, `engines.node` `>=24 <25`, `@types/node` 24. pnpm `10.33.0` in `packageManager` | [CLAUDE.md: Stack conventions](CLAUDE.md#stack-conventions) |
| 4 | Node, Docker | No Alpine: build on `node:24.24.0-trixie-slim`, run on distroless, or on trixie-slim when system packages are needed. With distroless, set `WORKDIR` | [Dockerfile](deploy/docker/Dockerfile), [CLAUDE.md: Stack conventions](CLAUDE.md#stack-conventions) |
| 5 | All | `scripts/check.sh` prints one PASS or FAIL line per check, without logs; `--verbose` shows why. Standard checks: `lint`, `type:check`, `format:check`, `test`, `build`. In Node projects `"check": "sh scripts/check.sh"`; CI passes `--verbose` | [CLAUDE.md: Formatting and checks](CLAUDE.md#formatting-and-checks), [check.sh](scripts/check.sh) |
| 6 | Node | oxlint and oxfmt only: no ESLint, Prettier or Biome. Tests with Vitest. Existing project on other tools: ask first | [CLAUDE.md: Stack conventions](CLAUDE.md#stack-conventions) |
| 7 | Docker | Pass `INSTANCE_NAME: <project>${NAME_SUFFIX:-}` to the application containers; one suffix names containers, volumes, networks and cookies. Live volumes keep their names | [Standard: Names and instances](docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md#names-and-instances), [docker-compose.yml](deploy/docker/docker-compose.yml) |
| 8 | Docker | Remove `VOLUME` from the Dockerfile; mount a named volume at every path a third-party image declares | [Standard: compose](docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md#compose) |
| 9 | Docker | Take over `deploy.sh`: it stops when another directory runs an instance of the same name, and warns about volumes with random names | [deploy.sh](deploy/docker/deploy.sh), [deployment.md: Another instance](docs/deployment.md#another-instance-on-the-same-server) |
| 10 | Docker | Containers of one project address each other by service name, not container name | [Standard: Names and instances](docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md#names-and-instances) |
| 11 | New | Ports: public `5030`, backends `8030`, `9030`, `10030`; the next project takes `5031`, `8031` | [Standard: Port numbers](docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md#port-numbers) |
| 12 | New | Web UI in Preact with Vite; anything else needs the owner's approval | [CLAUDE.md: Stack conventions](CLAUDE.md#stack-conventions) |
| 13 | All | Local settings in `app.env` in the repo root; the dev command sets `CONFIG_FILE` and stops when the file is missing. The dev port is fixed (`strictPort`) | [CLAUDE.md: Secrets and configuration](CLAUDE.md#secrets-and-configuration) |
| 14 | Docker | Pin base images to an exact version, not only a minor one. Dependabot ignores new Node major versions | [Standard: Image](docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md#image-dockerfile), [dependabot.yml](.github/dependabot.yml) |
| 15 | All | `.dockerignore`: `dist`, `coverage` and logs in subdirectories too | [.dockerignore](.dockerignore) |

## 0.0.3 (2026-12-25)

| # | For | Do | Read |
|---|-----|----|------|
| 1 | All | The shared standards moved from `files.ropean.org` to this repository. Point the links in `CLAUDE.md` and `docs/deployment.md` here and keep no copy of `docs/standards/` | [Standards index](docs/standards/STANDARDS-INDEX.md) |

## 0.0.2 (2026-12-23)

Settings that take effect on restart, and a locked-down deployment.

| # | For | Do | Read |
|---|-----|----|------|
| 1 | All | Application settings move from `.env` to `app.env`, mounted read-only at `/config/app.env` and read at every start through `CONFIG_FILE`. `.env` keeps the compose settings only. Validate at startup and add `check-config` | [Standard: Configuration takes effect on restart](docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md#configuration-takes-effect-on-restart) |
| 2 | Docker | Locked-down compose file: uid 10001, read-only root filesystem, no capabilities, limits, port on `127.0.0.1`. A live project keeps the uid that owns its data | [Standard: compose](docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md#compose), [docker-compose.yml](deploy/docker/docker-compose.yml) |
| 3 | Docker | Deploy with `deploy.sh` from the `release` branch. The image is scanned and tagged by commit, never `latest` | [deployment.md: How it works](docs/deployment.md#how-it-works), [deploy-ssh-docker.yml](.github/workflows/deploy-ssh-docker.yml) |
| 4 | SSO | Sign-in through `@ropean/sso-client`, not a protocol of your own | [sso-oidc.md: Rules](docs/integrations/sso-oidc.md#rules) |
| 5 | All | Pin GitHub Actions to commit SHAs | [CLAUDE.md: Dependency versions](CLAUDE.md#dependency-versions) |
| 6 | All | Add `scripts/test-checks.sh` and run it in CI; take over the ignore rules | [ci.yml](.github/workflows/ci.yml), [.gitignore](.gitignore) |
| 7 | All | Ignore `.claude/settings.json`: permissions are a personal choice | [.gitignore](.gitignore) |

## 0.0.1 (2026-11-16)

The first version: one check script for the hook and CI, secret scan, deployment to a VPS
with Docker, English-only repository content and commit messages, exact dependency versions.
