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
#   - No ENV for application settings: the app reads the file named by CONFIG_FILE
#     at every start.
#   - `<entrypoint> check-config` validates that file and exits; deploy.sh runs it.
#   - On SIGTERM, finish open requests, then exit.
#
# The final stage ends like this, whatever the stack:
#
#   RUN mkdir /data && chown 10001:10001 /data
#   ENV CONFIG_FILE=/config/app.env
#   USER 10001:10001
#   EXPOSE 3000
#   HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
#     CMD ["node", "dist/healthcheck.js"]     # a script of the app, not curl or wget
#   ENTRYPOINT ["node", "dist/main.js"]       # exec form, so that SIGTERM arrives

FROM alpine:3.24.4
RUN echo "deploy/docker/Dockerfile is still the template placeholder." >&2 && exit 1
