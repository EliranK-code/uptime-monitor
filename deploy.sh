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

echo "$(timestamp) New version found, deploying" >> $LOG
docker compose up -d

sleep 5
if curl --fail --silent http://127.0.0.1:8080/health > /dev/null; then
    echo "$(timestamp) Deploy OK" >> $LOG
else
    echo "$(timestamp) Deploy FAILED: health check" >> $LOG
fi