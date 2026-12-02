#!/usr/bin/env bash
set -euo pipefail
umask 077
stage=$PWD
cd ..
exec 9>.deploy.lock
flock 9

if [[ ! -e .env ]]; then
    if [[ -e data/sterm-sync.db ]]; then
        echo 'Restore the original .env for the existing sync database.' >&2
        exit 1
    fi
    jwt=$(openssl rand -hex 32)
    pepper=$(openssl rand -hex 32)
    printf 'STERM_JWT_SECRET=%s\nSTERM_SALT_PEPPER=%s\nSTERM_SYNC_UID=%s\nSTERM_SYNC_GID=%s\n' \
        "$jwt" "$pepper" "$(id -u)" "$(id -g)" > "$stage/.env.new"
    chmod 600 "$stage/.env.new"
    mv "$stage/.env.new" .env
fi
mkdir -p -m 700 data
chmod go-rwx data
compose=(docker compose --project-directory "$PWD" --env-file .env)
"${compose[@]}" -f "$stage/compose.orange-pi.yaml" config --quiet
docker load --input "$stage/image.tar"
[[ $(docker image inspect -f '{{.Os}}/{{.Architecture}}' sterm-sync-server:incoming) == linux/arm64 ]]

previous=''
if [[ -f compose.yaml ]]; then
    previous=$(docker image inspect -f '{{.Id}}' sterm-sync-server:current)
    cp compose.yaml "$stage/previous.yaml"
fi
docker tag sterm-sync-server:incoming sterm-sync-server:current
cp "$stage/compose.orange-pi.yaml" "$stage/next.yaml"
mv "$stage/next.yaml" compose.yaml
if ! "${compose[@]}" up -d --no-build --wait --wait-timeout 120; then
    if [[ -n "$previous" ]]; then
        echo 'Health check failed. Restoring the previous release.' >&2
        docker tag "$previous" sterm-sync-server:current
        mv "$stage/previous.yaml" compose.yaml
        "${compose[@]}" up -d --no-build --wait --wait-timeout 120
    fi
    exit 1
fi
"${compose[@]}" ps
