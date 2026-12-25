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

# One suffix names the containers, volumes and networks (see .env.example).
SUFFIX=$(sed -n 's/^NAME_SUFFIX=//p' .env | tail -n 1)
if [ -n "$SUFFIX" ] && ! printf '%s\n' "$SUFFIX" | grep -Eq '^-[a-z0-9]+$'; then
  echo "Invalid NAME_SUFFIX in .env: use a hyphen, then lowercase letters and digits"
  exit 1
fi

# Another directory already runs an instance with this name: a missing or repeated
# NAME_SUFFIX would replace its containers and use its data.
PROJECT=$(docker compose config | sed -n 's/^name: //p')
for id in $(docker ps -aq --filter "label=com.docker.compose.project=$PROJECT"); do
  dir=$(docker inspect --format '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$id")
  if [ "$dir" != "$PWD" ] && [ "$dir" != "$(pwd -P)" ]; then
    echo "$PROJECT already runs from $dir: set another NAME_SUFFIX in .env."
    echo "If you moved the directory here, run 'docker compose down' once; the volumes stay."
    exit 1
  fi
done

# Readable by the container user (the USER of the image) only. chown needs root,
# which the deploy user has through Docker.
docker run --rm --network none -v "$PWD/app.env:/app.env" alpine:3.24.4 \
  sh -c 'chown 10001:0 /app.env && chmod 400 /app.env'

docker compose pull
docker compose run --rm --name "$PROJECT-check" --no-deps -T app check-config </dev/null

if ! docker compose up -d --remove-orphans --wait --wait-timeout 120; then
  docker compose ps -a
  docker compose logs --tail 100
  echo "Deployment failed. To go back to the image before: docker compose up -d"
  exit 1
fi
docker compose ps

# Every volume has a fixed name in docker-compose.yml. A random one means that an image
# declares a VOLUME which the compose file does not mount.
for id in $(docker compose ps -q); do
  docker inspect --format '{{range .Mounts}}{{if eq .Type "volume"}}{{$.Name}} {{.Destination}} {{.Name}}{{println}}{{end}}{{end}}' "$id"
done | grep -E ' [0-9a-f]{64}$' | sed 's/^/WARNING: volume with a random name: /' || true

# .env names the last image that came up healthy; plain `docker compose` commands use it.
umask 077
{ grep -v '^IMAGE=' .env || true; echo "IMAGE=$IMAGE"; } > .env.new
mv .env.new .env
