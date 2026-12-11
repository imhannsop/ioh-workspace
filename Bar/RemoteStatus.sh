#!/bin/sh
# Status of the linux-remote user service for the notch's Remote toggle.
# Prints one line: "ready <url>", "starting" or "inactive".
# Ready means the unit is active, its own process (not a stray manual
# `pnpm start`) listens on the port, and it answers. The URL comes from the
# backend, so it follows Wi-Fi and hotspot changes.
unit=linux-remote.service
port=47300

state=$(systemctl --user is-active "$unit")
case $state in
    active|activating|reloading) ;;
    *) echo inactive; exit 0 ;;
esac

owned() {
    for pid in $(ss -Hltnp "sport = :$1" | grep -o 'pid=[0-9]*' | cut -d= -f2); do
        grep -q "/$unit\$" "/proc/$pid/cgroup" 2>/dev/null && return 0
    done
    return 1
}

if [ "$state" = active ] && owned $port \
    && health=$(curl -sf --max-time 1 "http://127.0.0.1:$port/api/health" || curl -sfk --max-time 1 "https://127.0.0.1:$port/api/health"); then
    url=$(printf '%s' "$health" | sed -n 's/.*"url":"\([^"]*\)".*/\1/p')
    echo "ready ${url:-http://localhost:$port}"
else
    echo starting
fi
