# Deployment

Every project is deployed through **Project Hub**, the owner's deployment center, whatever it
is and wherever it runs. The hub keeps the settings, runs the queue, shows every deploy and
has the rules for each kind of target.

## Read the current rules first

The hub's guides are always current. Read the one for the project's target before touching
anything about deployment. Reading takes the project's deploy key, which the owner assigns,
with the `deploy` permission: `read` (every key has it) covers only the overview and the
changelog, not the guide, the workflow files or the overview's `setup`. `deploy` also lets
the key publish, so ask for `read` and `deploy` only, never `env` or `queue` (the server's
key):

```sh
# PROJECT_HUB_DEPLOY_KEY: from the owner, in the environment only
hub() { curl -fsS -H "Authorization: Bearer $PROJECT_HUB_DEPLOY_KEY" -H "Project-Hub-Version: 0.1.2" "https://pm.ropean.org/api/deploy$1"; }
hub '?format=md'                     # the project: target, next steps, what is live
hub '/guide?format=md'               # the guide for its target
hub '/changelog?format=md'           # what changed in the rules
```

Another kind of target: `/guide?kind=<kind>&format=md`.

| Kind | Target |
|------|--------|
| `github` | Server (SSH): an application in Docker |
| `cloudflare` | Cloudflare Pages: a static site |
| `workers` | Cloudflare Workers: a static site |
| `receiver` | Site receiver: a static site on a client's web server |
| `workflow` | The repository's own GitHub workflow deploys it |

- **No key yet:** ask the owner for the project's key. Do not work from memory or from the
  files here alone.
- **The key is a secret:** never in a file, a commit, a log or a URL. A refused key: ask the
  owner. Never guess or try another, wrong keys lock the network out.
- **The owner chooses the target** and creates the project in the hub. Ask when it is not
  settled; do not choose for them.
- **How to deploy: the guide wins** over the files in this repository, which are an example of
  it (Server (SSH)). **The application itself** (ports, names, settings, image, compose): the
  [Application Development and Deployment Standard][std] wins. Tell the owner about any
  difference you find.
- `0.1.2` above is the version of the hub's rules this page was written for.

[std]: https://github.com/ropean/project-template/blob/main/docs/standards/APP-DEVELOPMENT-AND-DEPLOYMENT.md

## Example: an application on a server

The files are in this repository: `deploy/docker/`, and the hub's workflows `build.yml`,
`deploy.yml` and `scan.yml`, which stay unchanged. A project with another target deletes them
and takes the workflow file its guide names. What follows adds to the guide.

### Deploying

A push to `release` builds and deploys. `release` only gets commits from `main` that CI
has checked, because `build.yml` scans the image but does not run the checks. CI runs on pull
requests, not on `main`, so look at what is new since the last release:

```sh
git fetch origin
git log --first-parent --oneline origin/release..origin/main   # first release: leave out origin/release..
```

- **Only merged pull requests with a green CI:** nothing more to check.
- **A direct push or a merged Dependabot pull request among them:** CI has not seen it. Run it
  by hand on `main` and wait for success:

  ```sh
  gh workflow run ci.yml --ref main
  gh run list --workflow ci.yml --commit "$(git rev-parse origin/main)"   # success?
  ```

Then release:

```sh
git push origin origin/main:release
```

Do not require status checks in a ruleset for `release`: a merge commit on `main` has none.

The example env files hold the local values. In the hub, `PUBLIC_ORIGIN` and `OAUTH_ISSUER`
get the production ones.

The reverse proxy points at `127.0.0.1:$APP_PORT`, e.g. Caddy:

```caddyfile
example-product.cmss.io {
    reverse_proxy 127.0.0.1:5030
}
```

### Moving a live project

Volumes keep their data only under their old names:

- the deploy path in the hub is the folder the project already runs from;
- project, container, volume and network names, ports and the image's uid stay the same;
- the owner imports the current `.env` and `app.env` into the hub, without `IMAGE`;
- back up the data volume before the first deploy.

### Run the image locally

```sh
cd deploy/docker
cp .env.example .env && cp app.env.example app.env   # once; both are git-ignored
docker compose up -d --build
docker compose run --rm --no-deps app check-config    # accepts app.env
docker compose ps                                     # healthy
```

On Linux, also give `app.env` to the container user:
`sudo chown 10001:0 app.env && sudo chmod 400 app.env`.

### Operations

In the project's folder on the server:

```sh
docker compose ps
docker compose logs -f --tail 200
```

**Rollback:** in the hub, on the project's GitHub card, build the older commit by its SHA; it
is queued and deployed like any other. This does not undo a database migration or a renamed
setting. When a release has one, write down here what going back takes.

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
