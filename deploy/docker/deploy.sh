#!/bin/sh
# Deploy one image on the server. Run by the deploy workflow, and by hand to roll back:
#   sh deploy.sh ghcr.io/<owner>/<repo>:<commit-sha>
#
# The running container is replaced only after the new image has been pulled and
# has accepted app.env.
set -eu
cd "$(dirname "$0")"

IMAGE=${1:?usage: deploy.sh <image>:<tag>}
export IMAGE # takes precedence over the one in .env

for file in .env app.env; do
  [ -f "$file" ] || { echo "Missing $PWD/$file: create it from $file.example"; exit 1; }
done

# Readable by the container user (the USER of the image) only. chown needs root,
# which the deploy user has through Docker.
docker run --rm --network none -v "$PWD/app.env:/app.env" alpine:3.24.4 \
  sh -c 'chown 10001:0 /app.env && chmod 400 /app.env'

docker compose pull
docker compose run --rm --no-deps -T app check-config </dev/null

if ! docker compose up -d --remove-orphans --wait --wait-timeout 120; then
  docker compose ps -a
  docker compose logs --tail 100
  echo "Deployment failed. To go back to the image before: docker compose up -d"
  exit 1
fi
docker compose ps

# .env names the last image that came up healthy; plain `docker compose` commands use it.
umask 077
{ grep -v '^IMAGE=' .env || true; echo "IMAGE=$IMAGE"; } > .env.new
mv .env.new .env
