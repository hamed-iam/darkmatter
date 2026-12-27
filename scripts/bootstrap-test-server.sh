#!/usr/bin/env bash
# Bootstraps a fresh Mattermost test server (e.g. mattermost/mattermost-preview container)
# with an admin user, one team and one public channel. Used by local dev and CI integration tests.
#
# Environment:
#   SERVER_URL   default http://127.0.0.1:8065
#   ADMIN_EMAIL  default admin@example.com
#   ADMIN_USER   default admin
#   ADMIN_PASS   default Password123!
#   TEAM_NAME    default acme
#   CHANNEL_NAME default engineering
set -euo pipefail

SERVER_URL="${SERVER_URL:-http://127.0.0.1:8065}"
ADMIN_EMAIL="${ADMIN_EMAIL:-admin@example.com}"
ADMIN_USER="${ADMIN_USER:-admin}"
ADMIN_PASS="${ADMIN_PASS:-Password123!}"
TEAM_NAME="${TEAM_NAME:-acme}"
CHANNEL_NAME="${CHANNEL_NAME:-engineering}"

api="$SERVER_URL/api/v4"

echo "Waiting for Mattermost at $SERVER_URL ..."
for i in $(seq 1 90); do
  if curl -fsS "$api/system/ping" >/dev/null 2>&1; then break; fi
  if [[ "$i" == "90" ]]; then echo "error: Mattermost did not become ready" >&2; exit 1; fi
  sleep 2
done

json_field() {
  python3 -c 'import json,sys; print(json.load(sys.stdin).get(sys.argv[1],""))' "$1"
}

# Create admin user (ignore failure if it already exists), then log in.
curl -fsS -X POST "$api/users" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$ADMIN_EMAIL\",\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" >/dev/null 2>&1 || true

TOKEN="$(curl -fsS -D - -o /tmp/dm-login.json -X POST "$api/users/login" -H 'Content-Type: application/json' \
  -d "{\"login_id\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" | tr -d '\r' | awk -F': ' 'tolower($1)=="token"{print $2}')"
[[ -n "$TOKEN" ]] || { echo "error: login failed" >&2; exit 1; }
ADMIN_ID="$(json_field id < /tmp/dm-login.json)"
auth=(-H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json')

# Team
TEAM_ID="$(curl -fsS -X POST "$api/teams" "${auth[@]}" \
  -d "{\"name\":\"$TEAM_NAME\",\"display_name\":\"Acme\",\"type\":\"O\"}" 2>/dev/null | json_field id || true)"
if [[ -z "$TEAM_ID" ]]; then
  TEAM_ID="$(curl -fsS "$api/teams/name/$TEAM_NAME" "${auth[@]}" | json_field id)"
fi
curl -fsS -X POST "$api/teams/$TEAM_ID/members" "${auth[@]}" \
  -d "{\"team_id\":\"$TEAM_ID\",\"user_id\":\"$ADMIN_ID\"}" >/dev/null 2>&1 || true

# Channel (create if missing; tolerate a re-run against an existing server)
CHANNEL_ID="$(curl -fsS -X POST "$api/channels" "${auth[@]}" \
  -d "{\"team_id\":\"$TEAM_ID\",\"name\":\"$CHANNEL_NAME\",\"display_name\":\"Engineering\",\"type\":\"O\"}" 2>/dev/null | json_field id || true)"
if [[ -z "$CHANNEL_ID" ]]; then
  CHANNEL_ID="$(curl -fsS "$api/teams/$TEAM_ID/channels/name/$CHANNEL_NAME" "${auth[@]}" | json_field id)"
fi
curl -fsS -X POST "$api/channels/$CHANNEL_ID/members" "${auth[@]}" \
  -d "{\"user_id\":\"$ADMIN_ID\"}" >/dev/null 2>&1 || true

echo "Bootstrapped Mattermost: team=$TEAM_NAME ($TEAM_ID) channel=$CHANNEL_NAME ($CHANNEL_ID) admin=$ADMIN_USER"
