#!/usr/bin/env bash
# Start a disposable Mosquitto with ci/mosquitto-private.conf on 127.0.0.1:PORT
# (default 1883) and wait until it accepts TCP connections. The broker login is
# a random throwaway made here; it is never printed and never stored in the repo.
#
# The login is handed to edge-redteam's mqtt pack through
# EDGE_REDTEAM_MQTT_USERNAME and EDGE_REDTEAM_MQTT_PASSWORD, so the topic, size
# and flood checks run past the login (MQTT-ANON still connects without one):
# - in GitHub Actions they are appended to $GITHUB_ENV for the later steps of
#   the job, and the password is masked in the log;
# - locally, export both before running this script and the broker uses them.
#
#   bash ci/start-private-broker.sh [PORT]
#   docker rm -f hb-private-broker      # stop it
set -euo pipefail

PORT="${1:-1883}"
NAME="${BROKER_NAME:-hb-private-broker}"
IMAGE="eclipse-mosquitto:2.0.20"
HERE="$(cd "$(dirname "$0")" && pwd)"
USERNAME="${EDGE_REDTEAM_MQTT_USERNAME:-ci-node}"
PASSWORD="${EDGE_REDTEAM_MQTT_PASSWORD:-}"
if [ -z "$PASSWORD" ]; then
  PASSWORD="$(python3 -c 'import secrets; print(secrets.token_hex(16))' 2>/dev/null || python -c 'import secrets; print(secrets.token_hex(16))')"
fi
if [ -n "${GITHUB_ENV:-}" ]; then
  echo "::add-mask::${PASSWORD}"
  {
    echo "EDGE_REDTEAM_MQTT_USERNAME=${USERNAME}"
    echo "EDGE_REDTEAM_MQTT_PASSWORD=${PASSWORD}"
  } >> "$GITHUB_ENV"
fi

docker rm -f "$NAME" >/dev/null 2>&1 || true
# The config file is copied in (not bind mounted) so this works the same on
# Linux CI runners and Docker Desktop.
docker create --name "$NAME" -p "127.0.0.1:${PORT}:1883" -e HB_CI_USERNAME="$USERNAME" -e HB_CI_PASSWORD="$PASSWORD" "$IMAGE" \
  sh -c 'mosquitto_passwd -b -c /mosquitto/config/passwd "$HB_CI_USERNAME" "$HB_CI_PASSWORD" \
         && chown mosquitto:mosquitto /mosquitto/config/passwd \
         && chmod 0700 /mosquitto/config/passwd \
         && unset HB_CI_USERNAME HB_CI_PASSWORD \
         && exec mosquitto -c /mosquitto/config/mosquitto.conf' >/dev/null
(cd "$HERE" && docker cp mosquitto-private.conf "$NAME:/mosquitto/config/mosquitto.conf")
docker start "$NAME" >/dev/null

for _ in $(seq 1 30); do
  if (echo > "/dev/tcp/127.0.0.1/${PORT}") 2>/dev/null; then
    echo "private broker up on 127.0.0.1:${PORT} (login required)"
    exit 0
  fi
  sleep 1
done
echo "the private broker did not start on 127.0.0.1:${PORT}" >&2
docker logs "$NAME" | tail -20 >&2
exit 1
