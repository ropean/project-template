# project-template

Starting point for new projects: Node / TypeScript by default, usable with any stack. Create a repo from this
template, then let your AI assistant work through the **New project checklist**
in [CLAUDE.md](CLAUDE.md).

## What's included

| Path | Purpose |
|------|---------|
| `.template-version` | Version of the template; projects keep it to know what they follow |
| `CHANGELOG.md` | What changed per version, and how to update an existing project |
| `.gitignore` | OS (macOS/Windows/Linux), editors/IDEs, AI tools, secrets, common toolchains |
| `.gitattributes` | LF line endings everywhere, binary file types, generated lockfiles |
| `.editorconfig` | Charset, indentation, final newline, trailing whitespace |
| `.nvmrc` | Node version (24) for the default stack; other stacks delete it |
| `scripts/check.sh` | All checks (lint, types, format, test, build), one line each; all of them in CI, those that fit into 10 seconds in the git hook |
| `scripts/test-checks.sh` | Regression tests for the check scripts and ignore rules (run in CI) |
| `.githooks/pre-commit` | Quick check of the commit: `scripts/check.sh --staged` (`git config core.hooksPath .githooks`) |
| `.githooks/commit-msg` | Rejects non-English (CJK) commit messages via `scripts/check-commit-msg.sh` |
| `.github/workflows/ci.yml` | On pull requests and by hand: `scripts/check.sh`, the commit-message check, and a gitleaks secret scan |
| `.github/workflows/build.yml`, `deploy.yml`, `scan.yml` | Project Hub's workflows for Docker, unchanged: `release` branch -> scanned image -> server |
| `deploy/docker/` | Dockerfile (placeholder), locked-down compose file, example env files |
| `.github/dependabot.yml` | Monthly updates for Actions and the base image |
| `CLAUDE.md` / `AGENTS.md` | Rules for AI assistants: English-only repo content, checks, secrets, deploy, license |
| `docs/deployment.md` | Deploying through Project Hub: where the current rules are, and Docker as the example |
| `docs/standards/` | The shared standards themselves; new projects delete this copy |
| `docs/integrations/sso-oidc.md` | Rules for SSO / OIDC sign-in and links to its docs |

The shared [standards](docs/standards/STANDARDS-INDEX.md) for deployment, API design and
SSO are maintained here, in `docs/standards/`. Every other file links to them by
absolute URL, so a project created from the template deletes its copy of that folder
and still follows the current version.

## Using the template

1. On GitHub: **Use this template -> Create a new repository**.
2. Clone it and run `git config core.hooksPath .githooks`.
3. Ask the AI assistant to complete the checklist in `CLAUDE.md`.

## Updating an existing project

Tell the AI assistant in that project:

> Update this project to the current template: follow "How to update a project" in
> https://raw.githubusercontent.com/ropean/project-template/main/CHANGELOG.md

## Releasing a template version

A change that projects should take over goes into `CHANGELOG.md` in the same commit, one
row per change, with the new number in `.template-version` and a tag `vX.Y.Z`:

- **patch** (`0.0.5` to `0.0.6`): the usual step, also when existing projects have to change
  something: the rows say what, and for whom;
- **minor and major** (`0.1.0`, `1.0.0`): only when the owner decides so.

Collect changes: everything since the last tag belongs to one version, so a number that is
not released yet is not raised again.

The three Project Hub workflows are copies. When the hub reports one as outdated, download
it from the hub, replace the copy here unchanged and release a new version.

## License

The template itself is available under the
[MIT License](https://opensource.org/license/mit), Copyright (c) 2026 ropean.
There is no `LICENSE` file on purpose: it would be copied into every new
project, including private ones. Each project picks its own license
(see [CLAUDE.md](CLAUDE.md#license)).
