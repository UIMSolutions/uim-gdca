#!/usr/bin/env bash
# End-to-end test of the built service: ./tests/http_test.sh (needs curl and jq).
# Starts the service with temporary data and stops it again. STORAGE, MONGODB_URL and POSTGRES_URL
# select the storage (default: file; memory skips the restart). A database must be empty, because the test creates its first user.
set -euo pipefail
cd "$(dirname "$0")/.."

port=${TEST_PORT:-18181}
url=http://localhost:$port
work=$(mktemp -d)
first='first password 1'
second='second password 2'

start() {
    PORT=$port BIND=127.0.0.1 DATA_DIR=$work/data ADMIN_PASSWORD=$first \
        ./gdc-bigquery-service >"$work/log" 2>&1 &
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
# check <name> <actual> <expected>
check() {
    if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: $2, expected $3"; failed=1; fi
}
json=(-H 'Content-Type: application/json')
ajax=(-H 'X-Requested-With: XMLHttpRequest')
login() { jq -n --arg t "$1" --arg u "$2" --arg p "$3" '{tenant:$t,username:$u,password:$p}'; }
token() { curl -s "${json[@]}" -d "$(login "$1" "$2" "$3")" "$url/v1/auth/token" | jq -r .token; }

start
expect 'API requires a login' 401 "$url/v1/datasets"
expect 'unknown path' 404 "$url/nope"
expect 'wrong password' 401 "${json[@]}" -d "$(login system admin wrong)" "$url/v1/auth/token"
expect 'invalid JSON' 400 "${json[@]}" -d '{' "$url/v1/auth/token"
expect 'missing fields' 400 "${json[@]}" -d '{}' "$url/v1/auth/token"
expect 'wrong content type' 400 -d 'x=1' "$url/v1/auth/token"

root=(-H "Authorization: Bearer $(token system admin "$first")")
expect 'initial password must be changed' 403 "${root[@]}" "$url/v1/datasets"
check 'error code' "$(jq -r .code <<<"$body")" password_change_required
expect 'change password' 200 "${root[@]}" "${json[@]}" \
    -d "{\"currentPassword\":\"$first\",\"newPassword\":\"$second\"}" "$url/v1/me/password"
expect 'create tenant' 200 "${root[@]}" "${json[@]}" \
    -d "{\"name\":\"acme\",\"displayName\":\"Acme\",\"adminPassword\":\"$first\"}" "$url/v1/tenants"

acme=(-H "Authorization: Bearer $(token acme admin "$first")")
expect 'change password of tenant administrator' 200 "${acme[@]}" "${json[@]}" \
    -d "{\"currentPassword\":\"$first\",\"newPassword\":\"$second\"}" "$url/v1/me/password"
expect 'create dataset with defaults' 200 "${acme[@]}" "${json[@]}" -d '{"name":"sales"}' "$url/v1/datasets"
dataset=$(jq -r .id <<<"$body")
check 'default location' "$(jq -r .location <<<"$body")" EU
expect 'duplicate dataset' 409 "${acme[@]}" "${json[@]}" -d '{"name":"SALES"}' "$url/v1/datasets"
expect 'create table' 200 "${acme[@]}" "${json[@]}" \
    -d "{\"datasetId\":\"$dataset\",\"name\":\"orders\",\"schema\":\"id STRING, größe INT64\"}" "$url/v1/tables"
table=$(jq -r .id <<<"$body")
expect 'list tables of dataset' 200 "${acme[@]}" "$url/v1/tables?datasetId=$dataset"
check 'one table' "$(jq length <<<"$body")" 1
expect 'dataset with tables cannot be deleted' 409 "${acme[@]}" -X DELETE "$url/v1/datasets/$dataset"
expect 'run query' 200 "${acme[@]}" "${json[@]}" -d '{"sql":"SELECT * FROM sales.orders","maxResults":1}' "$url/v1/jobs/query"
job=$(jq -r .id <<<"$body")
check 'result limit' "$(jq '.rows | length' <<<"$body")" 1
expect 'query of unknown table' 400 "${acme[@]}" "${json[@]}" -d '{"sql":"SELECT * FROM sales.nope"}' "$url/v1/jobs/query"
check 'error code' "$(jq -r .code <<<"$body")" query_table_not_found
expect 'list jobs' 200 "${acme[@]}" "$url/v1/jobs"
check 'no results in listing' "$(jq '.[0] | has("rows")' <<<"$body")" false
expect 'other tenant cannot read the job' 404 "${root[@]}" "$url/v1/jobs/$job"
expect 'other tenant cannot delete the table' 404 "${root[@]}" -X DELETE "$url/v1/tables/$table"
expect 'tenant administrator cannot list tenants' 403 "${acme[@]}" "$url/v1/tenants"
expect 'list users' 200 "${acme[@]}" "$url/v1/users"
grep -q pbkdf2 <<<"$body" && { echo "FAIL password hash leaked"; failed=1; }
expect 'search with umlaut' 200 "${acme[@]}" -G --data-urlencode 'q=GRÖ' "$url/v1/search"
check 'search result' "$(jq -r '.[0].title' <<<"$body")" orders

expect 'cookie login without CSRF header' 403 "${json[@]}" -d "$(login acme admin "$second")" "$url/v1/auth/login"
expect 'cookie login' 200 -D "$work/headers" "${ajax[@]}" "${json[@]}" -d "$(login acme admin "$second")" "$url/v1/auth/login"
grep -i '^set-cookie:' "$work/headers" | grep -i httponly | grep -i secure | grep -qi samesite=strict \
    || { echo "FAIL cookie attributes: $(grep -i set-cookie "$work/headers")"; failed=1; }
cookie=(-b "$(sed -n 's/^set-cookie: \([^;]*\).*/\1/Ip' "$work/headers" | tr -d '\r')")
expect 'cookie session' 200 "${cookie[@]}" "$url/v1/me"
expect 'cookie write without CSRF header' 403 "${cookie[@]}" "${json[@]}" -d '{"name":"x"}' "$url/v1/datasets"
expect 'logout' 200 "${cookie[@]}" "${ajax[@]}" -X POST "$url/v1/auth/logout"
expect 'session is gone' 401 "${cookie[@]}" "$url/v1/me"

if [ "${STORAGE:-file}" != memory ]; then
    stop; start
    expect 'sessions end with the process' 401 "${acme[@]}" "$url/v1/datasets"
    acme=(-H "Authorization: Bearer $(token acme admin "$second")")
fi
expect 'read a job' 200 "${acme[@]}" "$url/v1/jobs/$job"
check 'stored query' "$(jq -r .sql <<<"$body")" 'SELECT * FROM sales.orders'
expect 'delete table' 200 "${acme[@]}" -X DELETE "$url/v1/tables/$table"
expect 'table is gone' 404 "${acme[@]}" -X DELETE "$url/v1/tables/$table"
expect 'delete empty dataset' 200 "${acme[@]}" -X DELETE "$url/v1/datasets/$dataset"

# --- web pages ---
htmx=(-H 'HX-Request: true')
# contains <name> <text>: the last body contains the text
contains() {
    if grep -qF -- "$2" <<<"$body"; then echo "ok   $1"; else echo "FAIL $1: no '$2' in: ${body:0:500}"; failed=1; fi
}
# header <name> <header> <expected value>, of the last request with "${headers[@]}"
headers=(-D "$work/headers")
header() { check "$1" "$(sed -n "s|^$2: ||Ip" "$work/headers" | tr -d '\r')" "$3"; }

expect 'supported languages without login' 200 "$url/v1/languages"
check 'number of languages' "$(jq length <<<"$body")" 30
expect 'page without login' 302 "${headers[@]}" "$url/users?x=1"
header 'login remembers the page' Location '/login?next=%2Fusers%3Fx%3D1'
expect 'login page in the language of the browser' 200 -H 'Accept-Language: ja-JP,ja;q=0.9' "$url/login"
contains 'Japanese login page' 'サインイン'
contains 'language of the document' 'lang="ja"'
expect 'chosen language' 200 "$url/login?lang=el"
contains 'Greek login page' 'Σύνδεση'
expect 'web login without htmx header' 403 --data-urlencode tenant=acme "$url/login"
expect 'web login with wrong password' 401 "${headers[@]}" "${htmx[@]}" -d 'tenant=acme&username=admin&password=wrong' "$url/login"
header 'message goes to the alert area' HX-Retarget '#alert'
weblogin() {
    expect "web login of $1/$2" 200 "${headers[@]}" "${htmx[@]}" --data-urlencode "tenant=$1" --data-urlencode "username=$2" \
        --data-urlencode "password=$3" --data-urlencode "next=${4:-/}" "$url/login"
    web=(-b "$(sed -n 's/^set-cookie: \(gdc_bigquery_session=[^;]*\).*/\1/Ip' "$work/headers" | tr -d '\r')")
}
weblogin acme admin "$second" //example.org
header 'no redirect to other sites' HX-Redirect /
weblogin acme admin "$second" /users
header 'continue where the user wanted to go' HX-Redirect /users

for page in / /help '/search?q=adm' '/search/suggestions?q=adm' /datasets /query /jobs /users /users/new /roles /roles/new \
    /profile /settings /password /notifications; do
    expect "page $page" 200 "${web[@]}" "$url$page"
done
expect 'unknown page of an entity' 404 "${web[@]}" "$url/datasets/nope"
expect 'tenants need a permission' 403 "${web[@]}" "$url/tenants"
expect 'page with stored state of the sidebars' 200 "${web[@]}" -b 'gdc_bigquery_nav=closed; gdc_bigquery_aside=open' "$url/help"
expect 'change without htmx header' 403 "${web[@]}" -d 'name=x' "$url/datasets"

expect 'web: create dataset' 200 "${web[@]}" "${htmx[@]}" --data-urlencode 'name=web_data' "$url/datasets"
contains 'new dataset is listed' web_data
expect 'web: invalid dataset name' 400 "${web[@]}" "${htmx[@]}" --data-urlencode 'name=<b>' "$url/datasets"
dataset=$(curl -s "${acme[@]}" "$url/v1/datasets" | jq -r '.[] | select(.name == "web_data").id')
expect 'web: dataset' 200 "${web[@]}" "$url/datasets/$dataset"
expect 'web: create table' 200 "${web[@]}" "${htmx[@]}" --data-urlencode 'name=visits' --data-urlencode 'schema=<script>alert(1)</script>' \
    "$url/datasets/$dataset/tables"
contains 'user input is escaped' '&lt;script&gt;alert(1)'
table=$(curl -s "${acme[@]}" "$url/v1/tables?datasetId=$dataset" | jq -r '.[0].id')
expect 'web: run query' 200 "${headers[@]}" "${web[@]}" "${htmx[@]}" --data-urlencode 'sql=SELECT * FROM web_data.visits' -d maxResults=5 "$url/query"
job=$(sed -n 's|^HX-Push-Url: ||Ip' "$work/headers" | tr -d '\r')
expect 'web: job' 200 "${web[@]}" "$url$job"
contains 'job shows the query' 'SELECT * FROM web_data.visits'
expect 'web: row limit is not a number' 400 "${web[@]}" "${htmx[@]}" --data-urlencode 'sql=SELECT 1' -d maxResults=x "$url/query"
expect 'web: dataset with tables' 409 "${web[@]}" "${htmx[@]}" -X DELETE "$url/datasets/$dataset"
expect 'web: delete table' 200 "${web[@]}" "${htmx[@]}" -X DELETE "$url/datasets/$dataset/tables/$table"
expect 'web: delete dataset' 200 "${web[@]}" "${htmx[@]}" -X DELETE "$url/datasets/$dataset"

expect 'web: create role' 200 "${web[@]}" "${htmx[@]}" -d 'name=Reader&permissions=dataset.read&permissions=table.read' "$url/roles"
role=$(curl -s "${acme[@]}" "$url/v1/roles" | jq -r '.[] | select(.name == "Reader") | .id')
check 'role has both permissions' "$(curl -s "${acme[@]}" "$url/v1/roles" | jq '.[] | select(.name == "Reader") | .permissions | length')" 2
expect 'web: role form' 200 "${web[@]}" "$url/roles/$role/edit"
expect 'web: update role' 200 "${web[@]}" "${htmx[@]}" -d 'name=Reader&permissions=dataset.read' "$url/roles/$role"
expect 'web: create user' 200 "${web[@]}" "${htmx[@]}" --data-urlencode "password=$first" \
    -d "username=rosa&displayName=Rosa&roleIds=$role" "$url/users"
user=$(curl -s "${acme[@]}" "$url/v1/users" | jq -r '.[] | select(.username == "rosa").id')
expect 'web: duplicate user' 409 "${web[@]}" "${htmx[@]}" --data-urlencode "password=$first" -d 'username=rosa&displayName=R' "$url/users"
expect 'web: user form' 200 "${web[@]}" "$url/users/$user/edit"
contains 'role is checked' 'checked'
expect 'web: password form' 200 "${web[@]}" "$url/users/$user/password"
expect 'web: role in use' 409 "${web[@]}" "${htmx[@]}" -X DELETE "$url/roles/$role"
expect 'web: change settings' 200 "${headers[@]}" "${web[@]}" "${htmx[@]}" -d 'language=pl&theme=sap_horizon_dark&notificationsEnabled=1' "$url/settings"
header 'settings are shown again' HX-Redirect '/settings?saved=1'
expect 'web: unsupported language' 400 "${web[@]}" "${htmx[@]}" -d 'language=xx&theme=sap_horizon' "$url/settings"
expect 'web: settings apply' 200 "${web[@]}" "$url/"
contains 'Polish page' 'lang="pl"'
contains 'dark page' 'data-bs-theme="dark"'
expect 'web: change profile' 200 "${web[@]}" "${htmx[@]}" -d 'displayName=Ada&email=' "$url/profile"
expect 'web: profile without a name' 400 "${web[@]}" "${htmx[@]}" -d 'displayName=' "$url/profile"

admin=("${web[@]}")
weblogin acme rosa "$first"
expect 'web: temporary password' 302 "${headers[@]}" "${web[@]}" "$url/"
header 'must be changed' Location /password
expect 'web: password page' 200 "${web[@]}" "$url/password"
expect 'web: passwords differ' 400 "${web[@]}" "${htmx[@]}" --data-urlencode "currentPassword=$first" \
    --data-urlencode "newPassword=$second" -d repeatPassword=x "$url/password"
expect 'web: change password' 200 "${web[@]}" "${htmx[@]}" --data-urlencode "currentPassword=$first" \
    --data-urlencode "newPassword=$second" --data-urlencode "repeatPassword=$second" "$url/password"
expect 'web: reader sees datasets' 200 "${web[@]}" "$url/datasets"
expect 'web: reader sees no users' 403 "${web[@]}" "$url/users"
expect 'web: reader cannot create datasets' 403 "${web[@]}" "${htmx[@]}" -d name=x "$url/datasets"
expect 'web: delete user' 200 "${admin[@]}" "${htmx[@]}" -X DELETE "$url/users/$user"
expect 'web: deleted user is signed out' 302 "${web[@]}" "$url/"
expect 'web: delete role' 200 "${admin[@]}" "${htmx[@]}" -X DELETE "$url/roles/$role"
expect 'web: read all notifications' 200 "${admin[@]}" "${htmx[@]}" -X POST "$url/notifications/read-all"
expect 'web: logout' 200 "${headers[@]}" "${admin[@]}" "${htmx[@]}" -X POST "$url/logout"
header 'back to the login' HX-Redirect /login

weblogin system admin "$second"
expect 'web: tenants' 200 "${web[@]}" "$url/tenants"
expect 'web: create tenant' 200 "${web[@]}" "${htmx[@]}" --data-urlencode "adminPassword=$first" \
    -d 'name=globex&displayName=Globex&adminUsername=admin' "$url/tenants"
expect 'web: invalid tenant name' 400 "${web[@]}" "${htmx[@]}" --data-urlencode "adminPassword=$first" -d 'name=../x&displayName=X' "$url/tenants"
tenant=$(curl -s "${web[@]}" "$url/v1/tenants" | jq -r '.[] | select(.name == "globex").id')
expect 'web: tenant form' 200 "${web[@]}" "$url/tenants/$tenant/edit"
expect 'web: suspend tenant' 200 "${web[@]}" "${htmx[@]}" -d 'displayName=Globex' "$url/tenants/$tenant"
expect 'suspended tenant cannot sign in' 403 "${htmx[@]}" --data-urlencode "password=$first" -d 'tenant=globex&username=admin' "$url/login"

for file in /app.css /app.js /favicon.svg /vendor/htmx/htmx.min.js /vendor/tabler/tabler.min.css /vendor/tabler/tabler.min.js; do
    expect "file $file" 200 "$url$file"
done
expect 'files outside of the directory' 404 --path-as-is "$url/../dub.sdl"
expect 'OpenUI5 without slash' 302 "$url/ui5"
expect 'OpenUI5 application' 200 "$url/ui5/"
expect 'OpenUI5 manifest' 200 "$url/ui5/manifest.json"
expect 'OpenUI5 texts' 200 "$url/ui5/i18n/i18n_ja.properties"
expect 'OpenUI5 texts, Norwegian' 200 "$url/ui5/i18n/i18n_no.properties"
expect 'OpenUI5 texts of unknown language' 404 "$url/ui5/i18n/i18n_xx.properties"
expect 'OpenUI5 tests are not served' 404 "$url/ui5/test/i18n.test.mjs"

[ "$failed" = 0 ] && echo 'all passed'
exit "$failed"
