#!/bin/sh
set -eu

marker=/target/.enterprisesi-migration-complete
if [ -f "$marker" ] && [ "$(cat "$marker")" = "$1" ]; then
    echo 'This source was already migrated; keeping the destination.'
    exit 0
fi
if [ -n "$(ls -A /target)" ]; then
    echo 'Migration destination is not empty; refusing to overwrite. Inspect and back up the volume before retrying.' >&2
    exit 1
fi
cp -a /source/. /target/
printf '%s' "$1" > "$marker"
