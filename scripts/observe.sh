#!/bin/sh
# Starts Grafana with its databases on this machine, for development. `hemo observe` runs it.
set -eu
# Pinned, so that the dashboards keep working.
image=grafana/otel-lgtm:0.44.0@sha256:9fe7517699e00adb1573b52f5c6217813b1360090629e1f115e2d9f5721a53a2
folder="$(cd "$(dirname "$0")/.." && pwd)/deploy/grafana"
provisioning=/otel-lgtm/grafana/conf/provisioning
docker info >/dev/null 2>&1 || { echo "hemo: Docker isn't running" >&2; exit 1; }
docker rm -f hemo-observe >/dev/null 2>&1 || true
docker run -d --name hemo-observe -p 127.0.0.1:3001:3000 -p 127.0.0.1:4318:4318 -v "$folder:/hemo-grafana:ro" \
    -v "$folder/dashboards.yaml:$provisioning/dashboards/hemo.yaml:ro" -v "$folder/alerts.yaml:$provisioning/alerting/hemo.yaml:ro" "$image" >/dev/null
for _ in $(seq 90); do
    if curl -fs -o /dev/null http://127.0.0.1:3001/api/health && docker exec hemo-observe test -e /tmp/ready; then
        cat <<'TEXT'
Grafana is at http://127.0.0.1:3001/d/hemo

To send this app's data there, add this to .env and restart it:
  OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:4318

Stop it, and lose its data, with: docker rm -f hemo-observe
TEXT
        exit 0
    fi
    sleep 1
done
echo "hemo: Grafana didn't start; see: docker logs hemo-observe" >&2
exit 1
