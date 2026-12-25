# CLAUDE.md

Guidance for AI coding assistants (Claude Code and others via `AGENTS.md`)
working in this repository.

> This repo started from `ropean/project-template`. If the
> [New project checklist](#new-project-checklist) below still has open items,
> finish them before feature work, then delete the checklist section.

## Template version

`.template-version` holds the version of `ropean/project-template` this project follows.
To bring the project up to date, follow "How to update a project" in the
[template changelog](https://raw.githubusercontent.com/ropean/project-template/main/CHANGELOG.md).

## Standards

Shared standards apply to every project. The [standards index](https://raw.githubusercontent.com/ropean/project-template/main/docs/standards/STANDARDS-INDEX.md)
lists them and says when to read which. Read the ones that apply before writing
code; where this file and a standard disagree, the standard wins.

| Working on | Read |
|------------|------|
| Configuration, Docker, proxies, uploads, security headers | [Application Development and Deployment](https://raw.githubusercontent.com/ropean/project-template/main/docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md) |
| HTTP APIs, URLs, error format | [Agent URL Design Rules](https://raw.githubusercontent.com/ropean/project-template/main/docs/standards/AGENT-URL-DESIGN-RULES.md) |
| Sign-in, sessions, service-to-service auth | `docs/integrations/sso-oidc.md` |

## Language

- **Everything committed to the repo is in English**: code, identifiers,
  comments, commit messages, PR titles/descriptions, docs, log and error messages.
- User-facing UI text may be localized; keep it in resource/i18n files, not
  inline in logic.
- Chat replies to the user can be in the user's language. This rule is
  about repository content only.

## Formatting and checks

- `.editorconfig` defines indentation, charset, LF line endings, final newline,
  and trailing-whitespace rules. Follow it in every file you write.
- `.gitattributes` forces LF in the repo (CRLF only for `*.bat`, `*.cmd`, `*.ps1`).
- `scripts/check.sh` is the single entry point for all checks (`pnpm check` in Node
  projects). The pre-commit hook and CI run it, so every commit has to pass all of them.
- **Standard checks:** `lint`, `type:check`, `format:check`, `test`, `build`, in this order.
  Leave one out only when the project has nothing of the kind, and say so in the README.
- **Output:** one line per check, PASS or FAIL, and a total; never the output of a tool,
  also when it fails. Keep it that way when adding a check: one `run_step` for each in
  section 2 of the script.
- To find out why a check failed, run `scripts/check.sh --verbose` or the check itself. When
  reporting to the owner, give the result per check, not the log.
- If you change those scripts or `.gitignore`, run `scripts/test-checks.sh` too.
- Enable the hook once per clone: `git config core.hooksPath .githooks`.
- Run `scripts/check.sh` before every commit. Never bypass the hook with
  `--no-verify`. Fix the cause instead.

### Dependency versions

- **Every third-party dependency must be pinned to an exact version**, in every
  language and tool: `1.2.3`, never `^1.2.3`, `~1.2.3`, `>=1.2`, `1.x`, `*`,
  or `latest`. Examples: `pnpm add --save-exact` (or `save-exact=true` in
  `.npmrc`), `package==1.2.3` in Python, `=1.2.3` in `Cargo.toml`.
- Look up the current version when adding a dependency (e.g. `pnpm view <name> version`);
  do not write one from memory. Runtimes are the exception: use the version named below.
- Commit the lockfile (`pnpm-lock.yaml`, `uv.lock`, `poetry.lock`, `go.sum`,
  `Cargo.lock`, ...) alongside the manifest.
- This also covers Docker base images (`node:24.24.0-trixie-slim`, never `node:latest`
  or `node:24`), GitHub Actions (full commit SHA plus a `# vX.Y.Z` comment,
  never a moving tag like `@v4`), and tools installed in scripts or CI.
- Upgrade deliberately (e.g. via Dependabot PRs), never through loose ranges. The
  README says whether upgrades are automatic or done by hand.
- CI fails on a known vulnerability of high severity or above (e.g.
  `pnpm audit --audit-level high`).

### Stack conventions

The default stack is Node / TypeScript; use another only when the owner names it. Ask
the owner about what this file does not settle (database, whether sign-in is needed)
before writing code.

**Node / TypeScript**
- **Node 24.** Not a newer major, even if it is the current LTS: only the owner changes
  the major version, in the template first.

  | Where | Value |
  |-------|-------|
  | `.nvmrc` (CI reads it) | `24.24.0` |
  | Docker build stage | `node:24.24.0-trixie-slim`, the same version as `.nvmrc` |
  | Docker final stage | `gcr.io/distroless/nodejs24-debian13`, pinned by digest, with the same Node version |
  | `engines.node` in `package.json` | `>=24 <25`, so that any Node 24 works locally |
  | `@types/node` | an exact `24.x.y` version |

- **No Alpine for Node images:** its base image was slow to take fixed packages, which the
  image scan in the deploy workflow refuses, and native modules need separate musl builds.
  When the app needs system packages at run time (e.g. ffmpeg), the final stage is
  `node:24.24.0-trixie-slim` too, with npm, npx, corepack and yarn removed. The digests are in
  `deploy/docker/Dockerfile`.
- Package manager: **pnpm 10**, `"packageManager": "pnpm@10.33.0"` in `package.json`. CI and
  the Dockerfile take the version from there.
- Lint with **oxlint** and format with **oxfmt** (oxc). Do not add ESLint, Prettier or Biome.
- Test with **Vitest**.
- Web UI: **Preact** built with **Vite**. Any other framework, React included, needs the
  owner's approval first; so do `preact/compat` and libraries written for React.
  Preact is set in three places; without the last one the dev server looks for React:

  ```ts
  // vite.config.ts; tsconfig: "jsx": "react-jsx", "jsxImportSource": "preact"
  const jsx = { runtime: 'automatic', importSource: 'preact' } as const;
  export default defineConfig({
    oxc: { jsx },
    optimizeDeps: { rolldownOptions: { transform: { jsx } } },
  });
  ```
- Required `package.json` scripts:

  ```json
  "lint": "oxlint .",
  "format": "oxfmt --write .",
  "format:check": "oxfmt --check .",
  "type:check": "tsc --noEmit",
  "test": "vitest run",
  "build": "vite build",
  "check": "sh scripts/check.sh",
  "prepare": "git config core.hooksPath .githooks || true"
  ```

  With several `tsconfig` files or packages, `type:check` covers all of them; `build`
  builds everything the image needs. `scripts/check.sh` runs these scripts by itself once
  there is a `package.json`. Enable the Node steps in `.github/workflows/ci.yml`.
- Pin exact dependency versions (see [Dependency versions](#dependency-versions)).

Other stacks: use the ecosystem's standard formatter and linter (e.g. ruff for
Python, gofmt + go vet for Go, rustfmt + clippy for Rust) and wire them in the same way.

## Secrets and configuration

- Never commit secrets. Real env files (`.env`, `.env.*`, `*.env`) are git-ignored;
  the committed `*.example` next to each lists every setting with a comment and its
  default. Update it whenever you add or rename a setting.
- Application settings live in `app.env`, which the app reads from the file named by
  `CONFIG_FILE` at every start (without it, from the process environment).
  `.env` holds compose settings only; the app never reads it.
- **Local development** uses `app.env` in the repo root (git-ignored), copied from
  `deploy/docker/app.env.example`; the dev command sets `CONFIG_FILE` to it. When it is
  missing, the dev command stops and says so; it does not make up values.
- **Ports:** the frontend on `5030`, the backend on `8030`, further backends on `9030` and
  `10030`; the next project takes `5031`, `8031` and so on. Only the frontend's port is
  reachable from outside, locally and in Docker. How to choose: "Port numbers" in the
  deployment standard. Vite: `port: 5030`, `strictPort: true`, `/api` and `/auth` proxied
  to `127.0.0.1:8030`. The SSO redirect URI must match the port exactly.
- Validate everything at startup: an invalid value, an unknown name or a duplicate
  stops the app with a message that names the setting, never its value. Never fall
  back to a default silently. `check-config` does the same check and exits.
- Sizes in bytes (`*_BYTES`), durations in seconds (`*_SECONDS`), as plain numbers.
- No hard-coded hosts or credentials. The one constant is the port inside the
  container.
- Never print secrets in logs, CI output, or the deploy summary.

## Authentication (SSO / OIDC)

If the project needs user sign-in or service-to-service auth, read
`docs/integrations/sso-oidc.md` and the documents it links before writing code.
Do not invent a different auth scheme.

Use the real SSO server everywhere, including local development. Each domain has its own:
`OAUTH_ISSUER` is `https://auth-dev.<domain>/oauth` locally and `https://auth.<domain>/oauth`
in production, set in `app.env`, never in the code. The examples use the placeholder domain
`cmss.io`; ask the owner for the real one. No mock IdP or demo login outside automated
tests. If the client id or secret is missing, ask the owner for it instead of working
around it.

## Deployment

VPS + Docker via GitHub Actions; push to `release` to deploy. Details:
`docs/deployment.md`. Files: `deploy/docker/` and
`.github/workflows/deploy-ssh-docker.yml`. New deployment targets go in their
own `deploy/<target>/` directory.

Names: everything is called `<project>${NAME_SUFFIX:-}`, by default without a suffix, so
that one image can run as several instances: containers, volumes, networks, the server
directory and cookies (`INSTANCE_NAME`). The table and the rules for several containers are
in "Names and instances" in the deployment standard; follow it, do not make up names. No
`VOLUME` in the Dockerfile, and no volume without a `name:`.

Runtime conventions: serve `GET /healthz` returning 200 and only the status, log to
stdout/stderr, keep persistent state under `/data`, run as uid 10001 on a read-only
root filesystem, and send the security headers from the app.

## Git

- `main` is the default branch; `release` triggers production deploys.
- Commit messages **must be English**, follow Conventional Commits (`feat:`,
  `fix:`, `docs:`, `chore:`, `refactor:`, `test:`, `ci:`), and use the
  imperative mood. Only the language is checked automatically: `.githooks/commit-msg`
  and the `commit-messages` CI job reject CJK text (`scripts/check-commit-msg.sh`).
  The rest is up to you.

## License

No `LICENSE` file is committed by default. Decide when the project's visibility is known:
- **Public repo**: add an MIT `LICENSE` with the owner's name and year.
- **Private repo**: add a proprietary notice (`Copyright (c) <year> <owner>. All rights reserved.`)
  and set `"license": "UNLICENSED"` / `"private": true` in package manifests.

## New project checklist

Work through this after creating a repo from the template, then delete this section.

- [ ] Rewrite `README.md` for this project: purpose, local setup, commands, deployment
      option (A or B in the deployment standard) with the reason, how dependencies are
      upgraded, and which internet addresses the app calls.
- [ ] Replace this file's intro with a short project overview: stack, layout, commands.
- [ ] Delete `CHANGELOG.md` (it is the template's) and keep `.template-version`.
- [ ] Delete `docs/standards/`: the standards are maintained in `ropean/project-template` only,
      and the links in this file and in `docs/deployment.md` already point there.
- [ ] Confirm the stack with the owner (default: Node / TypeScript; delete `.nvmrc` for any
      other); add its tooling, the standard checks and the steps in `ci.yml`.
- [ ] Add the stack's ecosystem to `.github/dependabot.yml` and its vulnerability check to `ci.yml`.
- [ ] Turn on vulnerability alerts, which a new repo does not inherit:
      `gh api -X PUT repos/<owner>/<repo>/vulnerability-alerts`.
- [ ] Write `deploy/docker/Dockerfile` (placeholder fails on purpose).
- [ ] In `deploy/docker/docker-compose.yml`: replace `app` in the project, container,
      volume, network and image names and `INSTANCE_NAME` (keep the service name and
      `${NAME_SUFFIX:-}`).
- [ ] Choose the project's ports (from `5030` and `8030`, see "Port numbers" in the deployment
      standard), tell the owner, and set them in the compose file, `Dockerfile`,
      `.env.example`, `app.env.example`, `docs/deployment.md`, the dev server and the README.
- [ ] Make `deploy/docker/app.env.example` equal to the settings the app reads.
- [ ] If the project does not run in Docker, delete `deploy/docker/`, `docs/deployment.md`
      and the deploy workflow, and remove the `docker` entry from `dependabot.yml`.
- [ ] Add a `LICENSE` per the rules above.
- [ ] If auth is needed, follow `docs/integrations/sso-oidc.md` and sign in locally through
      `auth-dev.<domain>` before calling it done; otherwise delete that file.
- [ ] Before the first release, go through the pre-release checklist at the end of the
      deployment standard.
