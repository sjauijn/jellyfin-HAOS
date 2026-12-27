#!/bin/bash
set -euo pipefail

file="$1/network.xml"
options="${OPTIONS_FILE:-/data/options.json}"
[ "$(jq -r '.ssl // false' "$options")" = "true" ] || exit 0

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
if [ -s "$file" ]; then
    cp "$file" "$tmp"
else
    printf '<?xml version="1.0" encoding="utf-8"?>\n<NetworkConfiguration/>\n' > "$tmp"
fi

root=/NetworkConfiguration
count() { xmlstarlet sel -t -v "count($1)" "$tmp"; }

xmlstarlet val -q -w "$tmp"

if [ "$(count "$root/KnownProxies")" = 0 ]; then
    xmlstarlet ed -L -s "$root" -t elem -n KnownProxies "$tmp"
fi

for ip in 127.0.0.1 172.30.32.2 172.30.32.1; do
    if [ "$(count "$root/KnownProxies/string[.='$ip']")" = 0 ]; then
        xmlstarlet ed -L -s "$root/KnownProxies" -t elem -n string -v "$ip" "$tmp"
    fi
done

cat "$tmp" > "$file"
