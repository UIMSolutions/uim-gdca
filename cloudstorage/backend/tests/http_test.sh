#!/usr/bin/env bash
# End-to-end test of the built service: ./tests/http_test.sh (needs curl and jq).
# Starts the service with temporary data and stops it again.
set -euo pipefail
cd "$(dirname "$0")/.."

port=${TEST_PORT:-18080}
url=http://localhost:$port
work=$(mktemp -d)
first='first password 1'
second='second password 2'

start() {
    PORT=$port BIND=127.0.0.1 DATA_DIR=$work/data ADMIN_PASSWORD=$first \
        ./gdc-cloudstorage-service >"$work/log" 2>&1 &
    pid=$!
    for _ in $(seq 50); do curl -sf "$url/healthz" >/dev/null && return; sleep 0.2; done
    echo "service did not start"; cat "$work/log"; exit 1
}
stop() { kill "$pid" 2>/dev/null && wait "$pid" 2>/dev/null || true; }
trap 'stop; rm -rf "$work"' EXIT

failed=0
# expect <name> <expected status> <curl arguments...>; the body ends up in $body
expect() {
    local name=$1 expected=$2 status; shift 2
    status=$(curl -s -o "$work/body" -w '%{http_code}' "$@")
    body=$(cat "$work/body")
    if [ "$status" = "$expected" ]; then echo "ok   $name"; else echo "FAIL $name: $status, expected $expected: $body"; failed=1; fi
}
json=(-H 'Content-Type: application/json')
ajax=(-H 'X-Requested-With: XMLHttpRequest')
login() { jq -n --arg t "$1" --arg u "$2" --arg p "$3" '{tenant:$t,username:$u,password:$p}'; }
token() { curl -s "${json[@]}" -d "$(login "$1" "$2" "$3")" "$url/v1/auth/token" | jq -r .token; }

start
expect 'API requires a login' 401 "$url/v1/buckets"
expect 'unknown path' 404 "$url/nope"
expect 'wrong password' 401 "${json[@]}" -d "$(login system admin wrong)" "$url/v1/auth/token"
expect 'invalid JSON' 400 "${json[@]}" -d '{' "$url/v1/auth/token"
expect 'missing fields' 400 "${json[@]}" -d '{}' "$url/v1/auth/token"
expect 'wrong content type' 400 -d 'x=1' "$url/v1/auth/token"

root=(-H "Authorization: Bearer $(token system admin "$first")")
expect 'initial password must be changed' 403 "${root[@]}" "$url/v1/buckets"
[ "$(jq -r .code <<<"$body")" = password_change_required ] || { echo "FAIL error code"; failed=1; }
expect 'change password' 200 "${root[@]}" "${json[@]}" \
    -d "{\"currentPassword\":\"$first\",\"newPassword\":\"$second\"}" "$url/v1/me/password"
expect 'create tenant' 200 "${root[@]}" "${json[@]}" \
    -d "{\"name\":\"acme\",\"displayName\":\"Acme\",\"adminPassword\":\"$first\"}" "$url/v1/tenants"

acme=(-H "Authorization: Bearer $(token acme admin "$first")")
expect 'change password of tenant administrator' 200 "${acme[@]}" "${json[@]}" \
    -d "{\"currentPassword\":\"$first\",\"newPassword\":\"$second\"}" "$url/v1/me/password"
expect 'create bucket with defaults' 200 "${acme[@]}" "${json[@]}" -d '{"name":"logs"}' "$url/v1/buckets"
bucket=$(jq -r .id <<<"$body")
[ "$(jq -r .location <<<"$body")" = EU ] || { echo "FAIL default location"; failed=1; }
expect 'duplicate bucket' 409 "${acme[@]}" "${json[@]}" -d '{"name":"LOGS"}' "$url/v1/buckets"
expect 'upload object' 200 "${acme[@]}" "${json[@]}" \
    -d '{"objectName":"grüße.txt","contentType":"text/plain","payload":"Hallo Welt"}' "$url/v1/buckets/$bucket/objects"
object=$(jq -r .id <<<"$body")
expect 'list objects' 200 "${acme[@]}" "$url/v1/buckets/$bucket/objects"
[ "$(jq -r '.[0] | has("payload")' <<<"$body")" = false ] || { echo "FAIL payload in listing"; failed=1; }
expect 'other tenant cannot read the object' 404 "${root[@]}" "$url/v1/buckets/$bucket/objects/$object"
expect 'tenant administrator cannot list tenants' 403 "${acme[@]}" "$url/v1/tenants"
expect 'list users' 200 "${acme[@]}" "$url/v1/users"
grep -q pbkdf2 <<<"$body" && { echo "FAIL password hash leaked"; failed=1; }
expect 'search' 200 "${acme[@]}" -G --data-urlencode 'q=GRÜSSE' "$url/v1/search"
expect 'search with umlaut' 200 "${acme[@]}" -G --data-urlencode 'q=GRÜ' "$url/v1/search"
[ "$(jq length <<<"$body")" = 1 ] || { echo "FAIL search result: $body"; failed=1; }

expect 'cookie login without CSRF header' 403 "${json[@]}" -d "$(login acme admin "$second")" "$url/v1/auth/login"
expect 'cookie login' 200 -D "$work/headers" "${ajax[@]}" "${json[@]}" -d "$(login acme admin "$second")" "$url/v1/auth/login"
grep -i '^set-cookie:' "$work/headers" | grep -i httponly | grep -i secure | grep -qi samesite=strict \
    || { echo "FAIL cookie attributes: $(grep -i set-cookie "$work/headers")"; failed=1; }
cookie=(-b "$(sed -n 's/^set-cookie: \([^;]*\).*/\1/Ip' "$work/headers" | tr -d '\r')")
expect 'cookie session' 200 "${cookie[@]}" "$url/v1/me"
expect 'cookie write without CSRF header' 403 "${cookie[@]}" "${json[@]}" -d '{"name":"x"}' "$url/v1/buckets"
expect 'logout' 200 "${cookie[@]}" "${ajax[@]}" -X POST "$url/v1/auth/logout"
expect 'session is gone' 401 "${cookie[@]}" "$url/v1/me"

stop; start
expect 'sessions end with the process' 401 "${acme[@]}" "$url/v1/buckets"
acme=(-H "Authorization: Bearer $(token acme admin "$second")")
expect 'data survives a restart' 200 "${acme[@]}" "$url/v1/buckets/$bucket/objects/$object"
[ "$(jq -r .payload <<<"$body")" = 'Hallo Welt' ] || { echo "FAIL payload after restart"; failed=1; }
expect 'delete object' 200 "${acme[@]}" -X DELETE "$url/v1/buckets/$bucket/objects/$object"
expect 'object is gone' 404 "${acme[@]}" "$url/v1/buckets/$bucket/objects/$object"

[ "$failed" = 0 ] && echo 'all passed'
exit "$failed"
