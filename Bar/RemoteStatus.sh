#!/bin/sh
# Status of the linux-remote user service for the notch's Remote toggle.
# Prints one line: "ready <url>", "starting" or "inactive".
# Ready means the unit is active, its own processes (not a stray manual
# `pnpm dev`) listen on the backend and Vite ports, and both answer HTTP.
unit=linux-remote-dev.service
backend=3000
frontend=5173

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

if [ "$state" = active ] && owned $backend && owned $frontend \
    && curl -sf -o /dev/null --max-time 1 "http://127.0.0.1:$backend/api/health" \
    && curl -sf -o /dev/null --max-time 1 "http://127.0.0.1:$frontend/"; then
    ip=$(ip -4 -o route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')
    echo "ready http://${ip:-localhost}:$frontend"
else
    echo starting
fi
