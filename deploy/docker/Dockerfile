# syntax=docker/dockerfile:1
#
# TODO(new project): replace this placeholder with the real image.
# Build context is the repo root (see .dockerignore), so paths are relative to
# the repo root, not to this directory.
#
# Rules (deployment standard, linked in docs/deployment.md):
#   - Multi-stage: build tools, curl, wget and caches stay out of the final image.
#   - Everything works on a read-only root filesystem; only /data and /tmp are writable.
#   - The port is a constant in the code and here, never a setting.
#   - No VOLUME: without a mount it creates volumes with random names.
#   - No ENV for application settings: the app reads the file named by CONFIG_FILE
#     at every start.
#   - `<entrypoint> check-config` validates that file and exits: 0, or not 0 with
#     the reason, never a value. The label in docker-compose.yml names it.
#   - USER is a number: the deploy gives the mounted env files to it.
#   - No package manager in the final image: the scan of the build refuses its
#     vulnerable packages.
#   - On SIGTERM, finish open requests, then exit.
#
# Node projects use these images, not Alpine (why: CLAUDE.md). Both have the Node version
# in .nvmrc; change all three together.
#
#   FROM node:24.24.0-trixie-slim@sha256:fc3d17e5f2086c620cceb5410af6a7b1e44e6e3079865fbd991101784c896fe6 AS build
#   RUN npm install -g pnpm@10.34.10          # package.json names no version
#   RUN mkdir -p /out/data                    # distroless has no shell to do it
#
#   FROM gcr.io/distroless/nodejs24-debian13@sha256:5fdb66b60fd1637afb585b529db7d4a3c58df77d6deecae93e6fb918844497fe
#   WORKDIR /app                              # the default one is closed to uid 10001
#   COPY --from=build --chown=10001:10001 /out/data /data
#
# In distroless, node is /nodejs/bin/node: use that path in HEALTHCHECK and ENTRYPOINT.
#
# The final stage ends like this, whatever the stack:
#
#   RUN mkdir /data && chown 10001:10001 /data   # with a shell; distroless: as above
#   ENV CONFIG_FILE=/config/app.env
#   USER 10001:10001
#   EXPOSE 5030
#   HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
#     CMD ["node", "dist/healthcheck.js"]     # a script of the app, not curl or wget
#   ENTRYPOINT ["node", "dist/main.js"]       # exec form, so that SIGTERM arrives

FROM alpine:3.24.4
RUN echo "deploy/docker/Dockerfile is still the template placeholder." >&2 && exit 1
