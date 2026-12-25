# Deployment

Follows the [Application Development and Deployment Standard][std]; read it
before writing the Dockerfile or changing anything in `deploy/`. This page covers
only what is specific to this repo.

Current target: a VPS running Docker, behind a reverse proxy on the same host.
Other targets (Cloudflare Workers/Pages, Vercel, ...) go in their own
`deploy/<target>/` directory next to `deploy/docker/` when a project needs them.

[std]: https://github.com/ropean/project-template/blob/main/docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md

## Settings

Two files next to `docker-compose.yml`, each with a committed example:

| File | Holds | Read by | Apply a change |
|------|-------|---------|----------------|
| `app.env` | Application settings and secrets | The application, at every start | `docker compose restart` |
| `.env` | Host port, name suffix, memory and CPU limits, image | Compose only | `docker compose up -d` |

`app.env` belongs to the container user (uid 10001), mode `0400`; `deploy.sh` sets
this, so edit it with `sudo`. Check it before a restart:

```sh
docker compose run --rm --no-deps app check-config
```

## How it works

`.github/workflows/deploy-ssh-docker.yml`, on push to `release`
(or manual dispatch):

1. Runs CI (`ci.yml`); deployment stops if any check fails.
2. Builds `deploy/docker/Dockerfile` (context: repo root) and scans the image. With
   a vulnerability of high severity or above it is not published.
3. Pushes `ghcr.io/<owner>/<repo>:<commit-sha>` to GHCR. There is no `latest`.
4. Copies the compose file, `deploy.sh` and the example env files to
   `SSH_DEPLOY_PATH` and runs `deploy.sh`: pull the image, let it check `app.env`,
   replace the container, wait up to 120 s until it is healthy. If the pull or the
   check fails, the running container is not touched.

Deploys of the same repo are queued, never run in parallel.

## One-time setup

### GitHub

Create an environment named **`VPS`** (Settings -> Environments) with these secrets:

| Secret | Value |
|--------|-------|
| `SSH_HOST` | Server hostname or IP |
| `SSH_USERNAME` | SSH user (must be able to run `docker`) |
| `SSH_PRIVATE_KEY` | Private key for that user (use a deploy-only key) |
| `SSH_PORT` | Optional, defaults to 22 |
| `SSH_DEPLOY_PATH` | Absolute directory on the server, `/opt/1panel/apps/<project>` |
| `GHCR_PAT` | Classic PAT with `read:packages`, used by the server to pull |

Optionally add a protection rule on `VPS` (required reviewer) to gate production.

### Server

1. Docker Engine with the Compose plugin.
2. Create `$SSH_DEPLOY_PATH`, owned by the SSH user, mode `0700`.
3. In it, create `.env` (mode `0600`) and `app.env` from the examples in
   `deploy/docker/`. The deploy fails while one of them is missing. The examples hold
   the local values: set `PUBLIC_ORIGIN` and `OAUTH_ISSUER` to the production ones.
4. Set `APP_PORT` in `.env`. The default is the project's own port; if it is taken on
   this host (`ss -ltn`), choose another one.
5. Point the reverse proxy at `127.0.0.1:$APP_PORT`, e.g. Caddy:

   ```caddyfile
   example-product.cmss.io {
       reverse_proxy 127.0.0.1:5030
   }
   ```

### Another instance on the same server

The same image can run several times. The workflow deploys only the instance in
`SSH_DEPLOY_PATH`; the others are set up and updated by hand:

1. Create a second directory next to the first, named after the instance
   (`/opt/1panel/apps/<project>-staging`, mode `0700`), and copy `docker-compose.yml`,
   `deploy.sh` and the example env files into it.
2. In `.env`, set `NAME_SUFFIX=-staging` and an `APP_PORT` of its own **before the first
   start**. `deploy.sh` stops when another directory already uses the same name.
3. In `app.env`, set its own `PUBLIC_ORIGIN`, SSO client and secrets, and point e-mails,
   webhooks and scheduled jobs at test targets.
4. Start or update it with the image the first instance runs (`IMAGE` in its `.env`):
   `sh deploy.sh ghcr.io/<owner>/<repo>:<commit-sha>`.

Containers, volumes, networks and cookies then all carry the suffix; the image does not.
All names: "Names and instances" in the [standard][std].

## Run the image locally
## Run the image locally

```sh
cd deploy/docker
cp .env.example .env && cp app.env.example app.env   # once; both are git-ignored
docker compose up --build
```

On Linux, also give `app.env` to the container user:
`sudo chown 10001:0 app.env && sudo chmod 400 app.env`.

## Operations

All commands run in `$SSH_DEPLOY_PATH`:

```sh
docker compose ps
docker compose logs -f --tail 200
```

**Rollback** to an earlier commit (every deployed commit has its own tag):

```sh
sh deploy.sh ghcr.io/<owner>/<repo>:<old-sha>
```

This does not undo a database migration or a renamed setting. When a release has
one, write down here what going back takes.

**Backup** the data volume (`app-data`; with a suffix `app-staging-data`).
Stop the app first, so that a database file is not copied in the middle of a write:

```sh
docker compose stop
docker run --rm -v app-data:/data:ro -v "$PWD":/backup alpine:3.24.4 \
  tar czf /backup/app-data-$(date +%F).tgz -C /data .
docker compose start
```

Make one right before every deploy that migrates the database. A backup counts only
once it has been restored somewhere: use the same command with `tar xzf` into an
empty volume (without `:ro`), and repeat that regularly.
