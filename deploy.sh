#!/bin/bash
cd "$(dirname "$0")"

IMAGE=ghcr.io/elirank-code/uptime-monitor:latest
LOG=deploy.log

timestamp() {
    date "+%Y-%m-%d %H:%M:%S"
}

before=$(docker image inspect --format '{{.Id}}' $IMAGE 2>/dev/null)
docker compose pull --quiet
after=$(docker image inspect --format '{{.Id}}' $IMAGE)

if [ "$before" == "$after" ]; then
    exit 0
fi

if [ -f failed.id ] && [ "$(cat failed.id)" == "$after" ]; then
    docker tag "$before" $IMAGE
    exit 0
fi

echo "$(timestamp) New version found, deploying" >> $LOG
docker compose up -d

sleep 5
if curl --fail --silent http://127.0.0.1:8080/health > /dev/null; then
    echo "$(timestamp) Deploy OK" >> $LOG
    rm -f failed.id
elif [ -n "$before" ]; then
    echo "$(timestamp) Deploy FAILED: health check, rolling back" >> $LOG
    echo "$after" > failed.id
    docker tag "$before" $IMAGE
    docker compose up -d
    echo "$(timestamp) Rolled back to previous version" >> $LOG
else
    echo "$(timestamp) Deploy FAILED: no previous version to roll back to" >> $LOG
fi