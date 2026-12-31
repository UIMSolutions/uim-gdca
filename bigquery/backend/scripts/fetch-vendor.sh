#!/bin/sh
# Puts Tabler, its icons and htmx into public/vendor/ so the service serves them itself.
# Commit the result: afterwards builds and runs need no network.
set -eu
TABLER=${TABLER:-1.8.6}
ICONS=${ICONS:-3.65.0}
HTMX=${HTMX:-2.0.11}
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fetch() { # package dir
    mkdir -p "$tmp/$2" "public/vendor/$2"
    npm pack "$1" --silent --pack-destination "$tmp/$2" >/dev/null
    tar -xzf "$tmp/$2"/*.tgz -C "$tmp/$2"
    cp "$tmp/$2/package/LICENSE" "public/vendor/$2/" 2>/dev/null || true
}
fetch "@tabler/core@$TABLER" tabler
cp "$tmp/tabler/package/dist/css/tabler.min.css" "$tmp/tabler/package/dist/js/tabler.min.js" public/vendor/tabler/
fetch "htmx.org@$HTMX" htmx
cp "$tmp/htmx/package/dist/htmx.min.js" public/vendor/htmx/

# One file with the icons in use, addressed as icons.svg#name
mkdir "$tmp/icons"
npm pack "@tabler/icons@$ICONS" --silent --pack-destination "$tmp/icons" >/dev/null
tar -xzf "$tmp"/icons/*.tgz -C "$tmp/icons"
{
    echo '<svg xmlns="http://www.w3.org/2000/svg">'
    while read -r name icon; do
        echo "<symbol id=\"$name\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\">"
        grep -o '<\(path\|circle\|rect\|line\)[^>]*>' "$tmp/icons/package/icons/outline/$icon.svg"
        echo '</symbol>'
    done <<EOF
menu layout-sidebar
aside layout-sidebar-right
home home
datasets database
query terminal-2
jobs history
users users
roles shield-lock
tenants building
help help-circle
bell bell
profile user
settings settings
key key
logout logout
add plus
edit pencil
delete trash
check check
close x
EOF
    echo '</svg>'
} >public/vendor/icons.svg
ls -l public/vendor/*
