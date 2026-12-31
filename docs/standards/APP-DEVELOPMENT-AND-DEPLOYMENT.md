# Application Development and Deployment Standard (Code Level)

Version 1.7 · Dec 31, 2026 · @ropean

An application must run behind any reverse proxy or CDN left at its default settings: parameters come only from the application's configuration, and containers get the least privilege by default.

## Units and configuration

Every parameter is defined once, in the application's configuration. Sizes are stored in bytes and durations in seconds; nginx, clients and documentation all take their values from there.

- **Application configuration:** two layers; each parameter has exactly one source.
  - **Server layer (the application's env file, `app.env`):** values decided together with the deployment environment and the reverse proxy in front, such as the request body limit, the request timeout and the keep-alive time. Changing one takes effect when the container restarts (`docker restart <container>`); no rebuild and no `docker compose up` (see "Configuration takes effect on restart").
  - **Runtime layer (the application's own runtime settings, e.g. stored in a database and adjustable in the admin console):** business tuning, such as the per-file limit or how long temporary files are kept. Server-layer values do not go here.
- **Compose settings are not application configuration:** the host port, the name suffix, memory and CPU limits and the image tag describe the container, not the application. They live in compose's own `.env` next to the compose file, the application never reads them, and changing one means recreating the container (`docker compose up -d`).
- **Units:** always binary: 1 KiB = 1024 B, 1 MiB = 1024 KiB, 1 GiB = 1024 MiB; UIs and documentation show MiB / GiB.
- **No sizes as strings:** never write `8MB`, `1G` and the like, so tools cannot disagree on the conversion.
- **Validate at startup:** an invalid value is an error and the process exits; never fall back to a default silently.
- **Publish the values:** the API description returns the values actually in effect; clients follow them instead of hard-coding their own.
- **Ship with the project:** an example of every env file: `app.env.example` (one per application when there are several), `.env.example` (compose settings) and, with a database service, `db.env.example`, in which every entry has a comment and its default.

| Setting | Default | Description |
| --- | --- | --- |
| `PUBLIC_ORIGIN` | none, required | Public address, scheme, host and port only (`http(s)://host[:port]`); a path, query or `#` is a startup error. Used to build links and set cookies |
| `APP_PORT` | none, required | Port on the host, assigned by the owner (see "Port numbers"), that is mapped to the container's fixed port; compose layer (`.env`). The port inside the container is not a setting (see "Fixed port inside the container") |
| `NAME_SUFFIX` | empty | Suffix of the instance name, for several instances on one machine (see "Names and instances"); compose layer |
| `MEM_LIMIT`, `CPUS` | per application | Container memory and CPU limits; compose layer |
| `REQUEST_MAX_BODY_BYTES` | 8388608 (8 MiB) | Limit for a single request body; chunks, multi-file uploads, JSON and manifests are all bound by it. Server layer (`app.env`), set at deployment together with the reverse proxy's limit |
| `UPLOAD_MAX_BYTES` | per application | Limit for a single file; runtime layer |
| `UPLOAD_TEMP_SECONDS` | 86400 | How long an uploaded file that nothing references stays in the temporary area before it is cleaned up; runtime layer |
| `REQUEST_TIMEOUT_SECONDS` | 60 | Processing limit for a single request, including receiving its body; does not limit download response streams; server layer |
| `KEEP_ALIVE_TIMEOUT_SECONDS` | 75 | How long an idle connection is kept open; greater than the reverse proxy's idle timeout towards the application; server layer |
| `RATE_LIMIT_PER_MINUTE` | per application | Counted per real IP |
| `TRUSTED_PROXIES` | empty | Proxies trusted besides the private network: CDN names (such as `cloudflare`) or CIDR ranges, comma-separated |
| `LOG_LEVEL` | `info` | Log level |

Every row except those marked compose layer or runtime layer belongs to the server layer (`app.env`).

## Fixed port inside the container

The port the application listens on inside the container is fixed by the image, the same in every deployment. Only the host side of the mapping changes.

- **One constant:** the application has a single listening port, chosen per application (e.g. `5030`, see "Port numbers"), written in the code and the image; it is not read from an environment variable, `app.env` or runtime settings, so nothing in the container can move it. Only the development entry point, which is not in the image, listens on the backend port instead (see "Port numbers").
- **Listen on all interfaces:** inside the container, bind `0.0.0.0` (and `::` where needed); access is restricted by the host-side mapping, not by the bind address.
- **Same number everywhere:** `EXPOSE` in the Dockerfile, the `HEALTHCHECK` script, the right side of the compose `ports` mapping, the upstream of nginx in option A, and the address other containers of the project use (`http://<service name>:<port>`) all name the same constant.
- **Changing the port:** change `APP_PORT`, the host side, only; for several instances on one machine each gets its own `APP_PORT` and `NAME_SUFFIX`, while the port inside stays the same. The public address is `PUBLIC_ORIGIN` and is unrelated to either.
- **Option A:** nginx listens on the fixed public port of the container and the application on its own fixed internal port (e.g. nginx `5030`, application `8030` on `127.0.0.1`); both are constants in the image, and only nginx's port is mapped.

## Port numbers

Every project has a number, assigned by the owner, which gives all its ports: `30` means `5030` and `8030`. Projects already live keep the ports they have.

| Port | Number `30` | Number `31`, `32`, … | Reachable from outside |
| --- | --- | --- | --- |
| Public: the frontend | `5030` | `5031`, `5032`, … | Yes, the only one |
| Backend | `8030` | `8031`, `8032`, … | No |
| Second, third backend | `9030`, `10030` | `9031`, `10031`, … | No |

- **One public port, everywhere:** locally, in Docker and on the server, people and other programs reach only the public port. It serves the frontend and passes `/api`, `/auth` and the like on to the backend, so there is one origin and no CORS.
- **Local development:** the frontend's dev server listens on `5030` and proxies to the backend on `127.0.0.1:8030`. A port that is taken is an error, never a reason to move to the next one.
- **In the container:** with option B one process serves the frontend and the API on `5030`, and `8030` is not used. With option A, or with several backends in one container, the backends listen on `127.0.0.1`. A backend in a container of its own listens on `0.0.0.0`, is reached over the compose network and has no `ports:`.
- **On the host:** every web application sets `APP_PORT` explicitly in `.env`. It has no default: the compose file uses `${APP_PORT:?...}`, so a missing or empty value stops `docker compose` before it touches a container. Another instance changes only `APP_PORT`.
- **The owner assigns the number** when a project starts. When it was not given, ask for it before writing any port; never choose one, and never keep the `30` of the examples unasked. Write the assigned ports in the README.
- **Skip `60` and `61`:** browsers refuse to open ports `5060` and `5061`.

## Names and instances

One value names everything that belongs to an instance: **the instance name, `<project><suffix>`**. `<project>` is the repository's name in lowercase; the suffix is `NAME_SUFFIX` in `.env`, empty by default. Nothing is left for Docker to name.

| What | Name | Default | With `NAME_SUFFIX=-staging` |
| --- | --- | --- | --- |
| Directory on the server | `/opt/1panel/apps/<instance>` | `/opt/1panel/apps/myapp` | `/opt/1panel/apps/myapp-staging` |
| Compose project | `<instance>` | `myapp` | `myapp-staging` |
| Main container, the one with the public port | `<instance>` | `myapp` | `myapp-staging` |
| Every other container | `<instance>-<role>` | `myapp-worker`, `myapp-db` | `myapp-staging-worker`, `myapp-staging-db` |
| Data volume of the main container | `<instance>-data` | `myapp-data` | `myapp-staging-data` |
| Volume of another container | `<instance>-<role>`, `<instance>-<role>-<use>` when it has several | `myapp-db` | `myapp-staging-db` |
| Network | `<instance>-net`; internal one for the database `<instance>-db-net` | `myapp-net` | `myapp-staging-net` |
| Cookies | `<instance>_sid` for the session, `<instance>_<use>` for others | `myapp_sid` | `myapp-staging_sid` |
| Image | `ghcr.io/<owner>/<repo>:<tag>`, **no suffix**: all instances run the same one | `ghcr.io/owner/myapp:<sha>` | the same |

Paths inside a container are the same in every project and never carry a suffix: `/app` the program, `/config/app.env` the settings, `/data` everything that must survive (with subdirectories such as `/data/uploads`), `/tmp` scratch space.

- **One source for the suffix:** compose passes the instance name to every application container as `INSTANCE_NAME: myapp${NAME_SUFFIX:-}` under `environment:`. The application builds cookie names and the like from it and has no setting of its own for them, so nobody has to keep two values equal. Without it (local development) it is the project's name, a constant in the code. It is not an application setting: `app.env` must not contain it.
- **The suffix** is a hyphen, then lowercase letters and digits: `-staging`, `-2`. Set it before the first deploy of a second instance: without it, that deploy replaces the containers of the first one and uses its data.
- **The suffix is chosen once,** before the first start. Changing it later starts with new, empty volumes; the old ones stay under the old name.
- **What each instance needs besides the suffix,** because it cannot be derived: its own directory with the compose file, `.env` and `app.env`; `APP_PORT`; `PUBLIC_ORIGIN` and the SSO client registered for it; its own secrets (`SESSION_SECRET` and the like).
- **Shared services outside the compose project** are kept apart by the instance name too: a database and its role on a shared server (`myapp_staging`, with underscores), the key prefix in Redis, the folder in an R2 or S3 bucket (`myapp-staging/`), the names of backup files.
- **Side effects:** a second instance also runs the scheduled jobs, e-mails and webhooks. Its `app.env` points them at test targets or turns them off.

With several containers in one project:

- **One image per repository:** containers of the same code run the same image with another `command:`.
- **One public port:** only the main container has `ports:`.
- **Containers find each other by service name** (`http://worker:8030`, `db:5432`), which is the same in every instance, never by container name, which carries the suffix. The exception is a network shared between projects, such as `1panel-network`: service names like `app` or `db` are ambiguous there, so use the container name and join it only with the container that needs it.
- **One writer per volume:** two containers do not share a volume. Data the other one needs goes through its API or a database.
- **Each has its own** health check, limits and settings file (`<role>.env`, see "compose"); one that needs another waits for it with `depends_on` and `condition: service_healthy`.

## Configuration takes effect on restart

After an application setting is changed, `docker restart <container>` (or `docker compose restart`) is enough for the new value to take effect: no image rebuild and no container recreation. Docker fixes `environment:` and `env_file:` values when the container is created, and a restart does not read them again, so the application settings must not be passed that way.

- **Mount the file:** the application's env file (`app.env`) is bind-mounted read-only at `/config/app.env`, and the application reads it **every time it starts**. Edit the file on the host, restart the container, done. Never mount it as `.env` in the working directory: Bun, Next.js and others load that file into the process environment by themselves.
- **Where the application looks:** `CONFIG_FILE` names the file, and besides `INSTANCE_NAME` (see "Names and instances") it is the only value read from the environment; the image sets it to `/config/app.env`. For local development, point it at another file, or leave it out and read the settings from the environment.
- **Readable by the container user only:** the file on the host belongs to the uid the image runs as, with mode `0400`; a file only root can read stops a non-root application at startup. The deploy sets this; by hand: `chown 10001:0 app.env && chmod 400 app.env`.
- **One syntax:** one `NAME=value` per line. In double quotes, `\` escapes the next character (`\n`, `\r`, `\t` as usual); in single quotes everything is literal; without quotes the value is trimmed and ` #` starts a comment. `$` is always an ordinary character: nothing is substituted, unlike in the files compose reads. Whatever writes the file quotes by the same rules, so a value containing `$`, `"`, `#` or `\` arrives unchanged; a test covers the round trip.
- **Nothing passes silently:** a name the application does not know, a name set twice and a line that is not `NAME=value` are startup errors. The message names the setting or the line, never a value.
- **Check before restarting:** the application has a `check-config` command that validates the file and exits, changing nothing: `docker compose run --rm --no-deps app <command> check-config`. Not `docker exec`: an editor that replaces the file leaves the running container with the old one. The label `project-hub.check-config: <command>` on the service names it for the deploy, which runs it with the new image before it replaces the container.
- **One source:** compose does not pass application settings through `environment:` or `env_file:`, and the Dockerfile does not set them with `ENV`; both are kept for values fixed by the image or the compose layout (the data directory, `NODE_ENV`, `INSTANCE_NAME`), which nobody edits per deployment. A setting found both in the file and in the process environment is a startup error, so a stale value fixed at creation can never shadow an edit.
- **Missing file:** the mount sets `create_host_path: false`, so `docker compose up` fails before it touches the running container. Without it (as in the short form `./app.env:/config/app.env:ro`) Docker creates an empty directory in the file's place, and adding the file later is not enough: the container must be made again. The application also reports a missing or unreadable file, saying which one to create (copy it from `app.env.example`).
- **Derived configuration is rendered at start:** anything generated from the settings (the nginx conf in option A, client config files, the published limits) is rendered by the entrypoint or the application at every start, into `/tmp` or `/data`, never at build time.
- **Invalid values:** startup validation still applies. A restart with an invalid value makes the container exit with the reason in its log; with `restart: unless-stopped` it keeps retrying until the file is fixed, and nothing runs on a half-applied configuration.
- **Compose layer:** `.env` next to the compose file (`APP_PORT`, `NAME_SUFFIX`, `MEM_LIMIT`, `CPUS`, image tag) shapes the container itself, so a change there needs `docker compose up -d`. The README says which file holds which settings and which command applies each.
- **Third-party images:** images that only read environment variables (e.g. `postgres` reading `POSTGRES_*` on first initialisation) may keep `env_file:`; the README says that changing those values needs `docker compose up -d` and, for initialisation values, has no effect on existing data.

## Working with default reverse proxies

Assume the reverse proxy and CDN in front of the application use their default settings. The code adapts to them; deployers are not asked to change the proxy.

| Limitation of a default environment | How the code handles it |
| --- | --- |
| Request body limit is unknown (nginx defaults to 1 MiB, 1Panel to 50 MiB, Cloudflare Free to 100 MB) | All request bodies (chunks, multi-file uploads, JSON, manifests) share one limit, `REQUEST_MAX_BODY_BYTES`, default 8 MiB, set in `app.env` and decided by the deployer together with the proxy's limit. Anything file-related (files, manifests, etc.) is sent in one request when it fits under this limit; otherwise it is staged in chunks and then referenced by id. Chunks are sent as the raw request body (`PUT`, `application/octet-stream`), with no extra overhead. When a client gets a 413 from the gateway (not this application's JSON error), it halves the chunk size or the number of files per batch and retries, down to 256 KiB; this is only a fallback for temporary changes along the path. For a 413 returned by the application itself, see [Agent URL Design Rules §7](AGENT-URL-DESIGN-RULES.md#7-error-codes) |
| A single request times out after about 60–100 seconds | The client sizes chunks from measured throughput so that each takes 10–20 seconds, between 256 KiB and `REQUEST_MAX_BODY_BYTES`, never above; the server supports resumable uploads |
| The proxy buffers the request body first | Do not rely on streaming; the server writes to disk as it receives and never reads a whole chunk into memory |
| HTTPS may terminate at the edge (the application sees http) | Links and cookies always use `PUBLIC_ORIGIN`, never the request's own scheme |
| The proxy adds no security headers by default | The application adds them itself (see "Application security baseline") |
| The CDN compresses on its own | The application does not gzip |

## Real IP and trusted proxies

Read an IP header only when the connecting peer is itself a trusted proxy. Otherwise anyone can connect directly and forge an IP header to bypass rate limiting.

- **Trusted by default:** only private ranges: 127.0.0.0/8, 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, ::1, fc00::/7.
- **Declaring a CDN:** when the application sits behind a CDN, put the CDN's name in `TRUSTED_PROXIES` (`cloudflare`, `fastly`, `cloudfront`, `bunny`, `gcore`) and the application uses its built-in IP ranges for that CDN; CIDR ranges can also be given directly. Comma-separated.
  - CDNs are not trusted by default: anyone can reach the origin from a CDN's IPs (for example through a Cloudflare Worker that bypasses your domain) and forge IP headers. Trust a CDN only when you actually use it.
  - Using a CDN without declaring it makes every request count as the CDN node's IP, and rate limiting hits all users.
- **Resolving the IP:** append the connecting peer's address to the end of `X-Forwarded-For` to form an address chain, and walk it from the right:
  1. skip private addresses;
  2. if the address belongs to a declared CDN and that CDN has a dedicated header (`CF-Connecting-IP`, `Fastly-Client-IP`, `True-Client-IP`), the dedicated header wins;
  3. otherwise keep moving left, skipping declared trusted addresses; the first untrusted address is the real client.
- **Precondition for dedicated headers:** use one only when the previous step confirmed that the hop just before is that CDN. The usual path is CDN → host reverse proxy → application, so the application's peer is the proxy, not the CDN; walk back along the chain to decide, never judge by the peer alone. The proxy must pass `X-Forwarded-For` (most panels do by default); if it does not, the previous hop cannot be confirmed and dedicated headers are not read.
- **Do not use `X-Real-IP`:** many proxies set it to the previous hop by default, which behind a CDN is the CDN node, not the user.
- **Updates:** CDN IP ranges change; the built-in list is updated with each release.
- **Origin hardening (recommended):** have the origin firewall allow only the CDN's IP ranges, or enable the CDN's origin authentication (such as Cloudflare Authenticated Origin Pulls), to close the path that bypasses the CDN.
- **Usage:** rate limiting, logs and audits all use this real IP.

## Deployment option A / B

Each application picks A or B. The project lead decides and states the choice and the reason at the top of the README. B is the default; applications mainly serving file downloads pick A.

|  | A: nginx + application in the container | B: application only |
| --- | --- | --- |
| Processes | 2 | 1 |
| Large downloads | nginx sends straight from disk (`X-Accel-Redirect`): fast, little memory | The application streams the file and handles Range itself |
| Rate limiting, security headers | nginx blocks first | Done in the application |
| Configuration | Two sets; nginx's is generated from the application's | One set |
| Suited to | File sharing, media services | APIs, admin consoles, ordinary websites |

With A, the nginx configuration is not hard-coded:

1. The image contains a template, e.g. `client_max_body_size ${BODY_LIMIT};`.
2. At every start, the entrypoint script reads the mounted `app.env`: `BODY_LIMIT = REQUEST_MAX_BODY_BYTES`, the timeouts and so on.
3. It renders the real conf from those values into `/tmp` (the root filesystem is read-only), then starts nginx and the application; a restart renders it again from the current file.

README example:

```markdown
Deployment: A (nginx + application in the container)
Reason: the main feature is large file downloads; nginx sending files directly is faster and uses less memory.
```

## Image (Dockerfile)

The image carries only what it needs to run, and runs normally on a read-only root filesystem.

- **Build:** multi-stage build; pin the base image to an exact version (e.g. `node:24.24.0-trixie-slim`), or to a digest where the tags carry no version; commit the lockfile.
- **User:** run as non-root, with a fixed numeric `USER 10001:10001`. The number is what the host sees: `1000` is usually the first account of the host, which could then read the application's files. An application that already has data keeps the non-root uid that owns it, and its README says so.
- **Leave out:** build tools, `curl`, `wget`, package manager caches, secrets. `.dockerignore` and `.gitignore` list `.env`, `.env.*` and `*.env` (the examples stay in git).
- **Writable directories:** only `/data` (data volume) and `/tmp` (tmpfs); caches go in one of these two as well. The upload temporary area lives under `/data` (e.g. `/data/tmp-uploads`), not `/tmp`: tmpfs is small, and files cannot be moved atomically across volumes. The image creates `/data` for its user (`COPY --chown=10001:10001`, or `mkdir` and `chown` in the final stage); a new volume takes its owner from there, and otherwise belongs to root and cannot be written.
- **Port:** `EXPOSE` the fixed listening port; no `PORT`-style variable is read in the image (see "Fixed port inside the container").
- **No `VOLUME`:** whenever such an image runs without a mount at that path, Docker creates a volume with a random name, and the data looks lost. The named volume in the compose file is the only declaration.
- **Settings:** no `ENV` for application settings; the entrypoint loads the mounted `app.env` at every start (see "Configuration takes effect on restart").
- **Health check:** write a `HEALTHCHECK` that calls the application's `/healthz` on the fixed port. Do not depend on curl; use a script shipped with the application.
- **Memory (optional):** since Node 20 the heap size follows the container's memory limit by default, so usually nothing needs setting. If it must be set, the entrypoint reads the container's memory limit (with cgroup v2, `/sys/fs/cgroup/memory.max`; `max` means unlimited, in which case set nothing) and sets Node's `--max-old-space-size` to 75% of it.
- **Exit:** on SIGTERM, finish the requests in hand, then exit, after at most `REQUEST_TIMEOUT_SECONDS` plus a few seconds. compose's `stop_grace_period` is longer still (e.g. 60 s, 65 s, 70 s): Docker kills the container after 10 s by default.
- **Name and tag:** the name is fixed, `ghcr.io/<owner>/<repo>` (`<project>:local` when built locally); only the tag changes, a version number or git sha. Do not publish `latest`.

## compose

The compose file shipped with the project is locked down by default and opens only what the application really needs.

| Locked down | Opened up |
| --- | --- |
| Ports bound to `127.0.0.1` only, since published ports bypass the host's firewall (ufw); the container side is the fixed port | Directories that need writing get their own named volume |
| Non-root, `no-new-privileges`, `cap_drop: [ALL]` | Capabilities that are really needed are added back one by one with `cap_add` |
| Read-only root filesystem, `/tmp` as a non-executable tmpfs | Memory and CPU limits adjustable through environment variables |
| Memory, CPU and process limits; no swap for memory | Applications that need the internet get an ordinary network |
| Database only on an internal network (`internal: true`) |  |
| No docker.sock mount, no privileged mode |  |

- **Names:** project, containers, volumes and networks have the names in "Names and instances", written out in the compose file (`name:`, `container_name:`).
- **No volumes with random names:** many third-party images declare a `VOLUME`; mount a named volume at exactly that path (`docker image inspect --format '{{.Config.Volumes}}' <image>`). It can move between versions: `postgres` has `/var/lib/postgresql/data` up to 17 and `/var/lib/postgresql` from 18. After the first start, no container may have a volume whose name is 64 hexadecimal digits.
- **One-off containers clean up after themselves:** `docker run --rm` (or `docker rm -v`) also for a quick `psql` or `pg_dump`. Otherwise the `VOLUME` of the image leaves an empty volume with a random name behind each time. Prefer `docker exec` in the running database container.
- **The image:** `image: ${APP_IMAGE:-<project>:local}` on every service that runs the project's image, and on no other. The deploy writes `APP_IMAGE` into `.env`.
- **Two env files:** `.env` beside the compose file is read by compose itself for `${…}` substitution (compose layer); `app.env` is mounted into the container for the application (server layer). Application settings never appear in `environment:` or `env_file:` of the application service.
- **Several applications in one project:** each application service has its own env file, mounted only into that service (e.g. `hub.env`, `agent.env`), as `/config/app.env`; what this document says about `app.env` holds for each of them, and `.env` stays the only compose-layer file. With several compose files, `docker-compose.yml` is the entry point (`include:`), and `COMPOSE_FILE` in `.env` selects a part of them (e.g. `COMPOSE_FILE=docker-compose.hub.yml`).
- **Third-party services get their own file:** a database reads `db.env`, holding only its own values (`POSTGRES_*`), never the application's `app.env` with all its secrets.
- **Databases are locked down too:** non-root, read-only root filesystem, no capabilities, as in the example. `POSTGRES_USER` is a superuser, which can run commands in the container through SQL, so the application never connects as it: a script in `/docker-entrypoint-initdb.d` creates its own role. These scripts run only when the data volume is empty; on an existing database, create the role by hand.
- **Files on the host:** the deploy folder, or the one holding all of them, is `0700` and belongs to the user that deploys; `.env` and `db.env` are `0600`. Docker mounts files without going through the folder's permissions.
- **Unit exception:** `mem_limit` in compose uses Docker's own notation (e.g. `256m`); Docker itself counts in binary units.

```yaml
name: myapp${NAME_SUFFIX:-}

services:
  app:
    image: ${APP_IMAGE:-myapp:local} # the deploy writes APP_IMAGE into .env
    container_name: myapp${NAME_SUFFIX:-}
    restart: unless-stopped
    # Not a setting: cookie names and the like are built from it.
    environment:
      INSTANCE_NAME: myapp${NAME_SUFFIX:-}
    # Longer than the application takes to finish open requests.
    stop_grace_period: 70s
    # Fixed port inside the container (5030); only the host side changes.
    ports:
      - "127.0.0.1:${APP_PORT:?set APP_PORT in .env}:5030"
    read_only: true
    tmpfs:
      - /tmp:rw,noexec,nosuid,size=64m
    volumes:
      - data:/data
      # Read at every start: edit app.env, then `docker restart`.
      - type: bind
        source: ./app.env
        target: /config/app.env
        read_only: true
        # Missing on the host: an error, not an empty directory.
        bind: { create_host_path: false }
    security_opt: ["no-new-privileges:true"]
    cap_drop: [ALL]
    mem_limit: ${MEM_LIMIT:-256m}
    memswap_limit: ${MEM_LIMIT:-256m}
    cpus: ${CPUS:-0.5}
    pids_limit: 200
    logging:
      options: { max-size: "10m", max-file: "3" }
    networks: [app, db]
    depends_on:
      db: { condition: service_healthy }

  db:
    image: postgres:16.14-alpine
    container_name: myapp${NAME_SUFFIX:-}-db
    restart: unless-stopped
    # Third-party image: reads POSTGRES_* only from the environment, on first initialisation.
    env_file: db.env
    # The image's own postgres user (alpine: 70, debian: 999).
    user: "70:70"
    read_only: true
    tmpfs:
      - /tmp
      - /run/postgresql:uid=70,gid=70,mode=0775
    volumes:
      - db:/var/lib/postgresql/data
      # Creates the application's role, on first initialisation only.
      - ./db-init:/docker-entrypoint-initdb.d:ro
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U $${POSTGRES_USER}"]
      interval: 10s
      timeout: 5s
      retries: 5
    security_opt: ["no-new-privileges:true"]
    cap_drop: [ALL]
    mem_limit: ${DB_MEM_LIMIT:-256m}
    memswap_limit: ${DB_MEM_LIMIT:-256m}
    cpus: ${DB_CPUS:-0.5}
    pids_limit: 100
    networks: [db]

volumes:
  data: { name: "myapp${NAME_SUFFIX:-}-data" }
  db:   { name: "myapp${NAME_SUFFIX:-}-db" }

networks:
  app: { name: "myapp${NAME_SUFFIX:-}-net" }
  db:  { name: "myapp${NAME_SUFFIX:-}-db-net", internal: true }
```

`db-init/10-app-role.sh`, readable by the database's user; `APP_DB_PASSWORD` is in `db.env`, and the same password in `app.env`:

```sh
#!/bin/sh
set -eu
psql -v ON_ERROR_STOP=1 -v pw="$APP_DB_PASSWORD" -U "$POSTGRES_USER" -d "$POSTGRES_DB" <<'SQL'
CREATE ROLE myapp LOGIN PASSWORD :'pw';
ALTER DATABASE myapp OWNER TO myapp;
SQL
```

## Data and rollback

The steps belong in each application's README or operations document; these three hold everywhere.

- **Back up before a migration:** a deploy that changes the database schema starts from a backup made just before it.
- **Try restoring:** a backup counts only once it has been restored somewhere; repeat this regularly.
- **Keep the previous version:** its image tag stays available, and the README says how to go back, including what a migration or a moved setting makes impossible.

## Application security baseline

| Area | Requirement |
| --- | --- |
| Security headers | Added by the application: `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Content-Security-Policy` |
| Uploads | Check size and type; guard file names and paths against traversal; store under `/data`, never directly executable; save to the temporary area first and move to the permanent location only once referenced; clean up anything not referenced within `UPLOAD_TEMP_SECONDS`. API behaviour (several files per request, chunks, counting towards rate limits): see [Agent URL Design Rules §1](AGENT-URL-DESIGN-RULES.md#1-common-conventions) |
| Downloads | Support Range for resumable downloads; never read a large file whole into memory |
| Logs | Write to stdout; for every request record the time, real IP, method, path, status code and duration; never log secrets or tokens |
| Dependencies | Commit the lockfile; Dependabot does security only: vulnerability alerts and security updates are on in the repository's settings, and there are no version updates, so no `.github/dependabot.yml`; other upgrades, the base image included, are done by hand; CI scans the image and does not publish when there is a high-severity vulnerability |
| Secrets | Read only from the server-layer configuration (`app.env`, mounted read-only); never in the image, the repository or logs; each application has its own database account, never a superuser |
| Health check | Provide `/healthz`, returning only the status, with no version or internal information |
| Internet access | Not needed by default; when it is, list the addresses accessed in the README. The list is a statement: an ordinary Docker network does not enforce it |

### Search engines

Management applications stay out of search engines: admin consoles, internal tools, dashboards, everything meant for the owner or signed-in staff rather than the public.

- **The header:** the application sends `X-Robots-Tag: noindex, nofollow` on every response: pages, the sign-in page, redirects, errors, API answers and files. It is a constant in the code, not a setting. A static site without a server of its own sets it in the host's headers file (e.g. `_headers`), or puts `<meta name="robots" content="noindex, nofollow">` in every page where the host cannot send headers.
- **No blanket `Disallow: /` in `robots.txt`:** a crawler that may not fetch a page never sees `noindex`, and can still list the address when another site links to it. Use `Disallow: /` only under the `User-agent` of an engine known to ignore `noindex`.
- **Nothing that invites crawlers:** no `sitemap.xml`, no submission to search engines.
- **Not access control:** the header only asks. Sign-in protects the data.
- **Public site with an admin area:** the rule covers the admin area and its API (e.g. `/admin`), not the public pages.
- **Not clear which kind it is:** ask the owner.
- **Test it:** an automated test checks the header on a page, an error and an API answer.

## Pre-release checklist

Tick every item before each application is redeployed.

- [ ] The README states the deployment option (A / B) and the reason
- [ ] The example env files (`app.env.example`, `.env.example`, `db.env.example` where there is a database) list every setting; sizes in bytes, durations in seconds
- [ ] The port inside the container is a fixed constant (`EXPOSE`, health check, compose mapping); only `APP_PORT` changes it on the host. `APP_PORT` is set explicitly in `.env`, to the port the owner assigned, and has no default in the compose file
- [ ] Names follow "Names and instances", each with `${NAME_SUFFIX:-}` after the project's name; cookies are named after `INSTANCE_NAME`; the Dockerfile has no `VOLUME`, and no container has a volume with a random name
- [ ] Only the public port is published; backends are not reachable from outside
- [ ] `app.env` (one per application) is mounted read-only at `/config/app.env` with `create_host_path: false`, readable by the container user only, and read at every start; after editing it, `docker restart` applies the change; no application setting is in `environment:`, `env_file:` or `ENV`
- [ ] An unknown name in `app.env` stops the start, and `check-config` checks the file without starting the application
- [ ] The real env files are in `.gitignore` and `.dockerignore`
- [ ] Server-layer values such as the request body limit and timeouts are in `app.env`, not in runtime settings
- [ ] The API description returns the single request body limit and all other limits actually in effect
- [ ] Files, manifests and the like that exceed the request body limit are staged in chunks and then referenced by id
- [ ] On a gateway 413 the client halves the chunk size or files per batch and retries; resumable uploads are supported
- [ ] Uploads go to the temporary area first, become permanent only once referenced, and expired ones are cleaned up
- [ ] Uploads are written to disk as they arrive; downloads support Range
- [ ] The real IP is resolved by the trusted-proxy rules and used for rate limiting and logs; where a CDN is used, it is declared in `TRUSTED_PROXIES`
- [ ] Links and cookies use `PUBLIC_ORIGIN`
- [ ] The image runs as `10001:10001` (or the uid that already owns the data, stated in the README) and works on a read-only root filesystem, with a new, empty `/data` volume too
- [ ] `stop_grace_period` is longer than the application's own shutdown limit
- [ ] The database is locked down as in the template, and the application's account is not a superuser
- [ ] compose follows the template: ports bound to localhost, resource limits, locked-down privileges, names with the suffix
- [ ] Dependencies have no high-severity vulnerabilities, Dependabot vulnerability alerts and security updates are on, and there is no `.github/dependabot.yml`
- [ ] A management application sends `X-Robots-Tag: noindex, nofollow` on every response (`curl -sI <address>`)
- [ ] Logs contain no secrets or tokens

## Version history

| Version | Date | Changes |
| --- | --- | --- |
| 1.7 | Dec 31, 2026 | The owner assigns the project's port number, and `APP_PORT` is required, without a default. New section "Search engines": management applications send `noindex`. Dependabot opens pull requests for security updates only |
| 1.6 | Dec 26, 2026 | The project's image is `${APP_IMAGE:-<project>:local}` in the compose file, written into `.env` by the deploy. The label `project-hub.check-config` names the command that checks the settings |
| 1.5 | Dec 25, 2026 | New section "Port numbers": public port from `5030`, backends from `8030`. New section "Names and instances": one suffix names the directory, containers, volumes, networks and cookies (`INSTANCE_NAME`); rules for several containers. Containers address each other by service name. No `VOLUME` in the Dockerfile and no volumes with random names. The base image is pinned to an exact version; a minor version is no longer enough |
| 1.4 | Dec 25, 2026 | The document lives in `ropean/project-template`, under `docs/standards/`; links between the standards are relative. No rule changed |
| 1.3 | Dec 22, 2026 | `app.env` is mounted at `/config/app.env` instead of `/app/.env`, with `create_host_path: false`; its syntax is defined here instead of following compose; unknown names are errors; `CONFIG_FILE` and `check-config`. Fixed uid `10001`, and the owner of `/data`. `stop_grace_period`. Databases locked down, with an account of its own for the application. Permissions of the files on the host. New section "Data and rollback" |
| 1.2 | Dec 21, 2026 | Several applications in one project: one env file per application, and `COMPOSE_FILE` to select among several compose files. `app.env` is readable by the container user only and read with compose's quoting rules. The database service reads its own `db.env` instead of `app.env`. Corrected places that still named `.env` for server-layer settings; links point to `files.ropean.org` |
| 1.1 | Dec 21, 2026 | The port inside the container is fixed by the image, and only `APP_PORT` changes the host side ("Fixed port inside the container"). Application settings move to a read-only mounted `app.env` that is read at every start, so `docker restart` applies a change ("Configuration takes effect on restart"). Compose settings (`APP_PORT`, `NAME_SUFFIX`, `MEM_LIMIT`, `CPUS`) stay in compose's `.env` and need `docker compose up -d`. Option A, the Dockerfile and compose rules, the compose example, the secrets row and the checklist are updated to match |
| 1.0 | Dec 18, 2026 | First release |
