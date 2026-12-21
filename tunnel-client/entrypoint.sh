#!/bin/sh
set -eu

child_pid=
ready_url="http://127.0.0.1:${HEALTH_LISTEN_ADDR##*:}/readyz"

mcp_ready() {
    response=$(timeout 5 wget -q -O - \
        --header 'Content-Type: application/json' \
        --header 'Accept: application/json, text/event-stream' \
        --post-data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"tunnel-startup","version":"1"}}}' \
        "$MCP_SERVER_URL" 2>/dev/null) || return 1
    printf '%s\n' "$response" | grep -Eq '"protocolVersion"[[:space:]]*:[[:space:]]*"[^"]+"'
}

stop_tunnel() {
    if [ -n "$child_pid" ] && kill -0 "$child_pid" 2>/dev/null; then
        kill -TERM "$child_pid" 2>/dev/null || true
        for second in 1 2 3 4 5; do
            kill -0 "$child_pid" 2>/dev/null || break
            sleep 1
        done
        kill -KILL "$child_pid" 2>/dev/null || true
        wait "$child_pid" 2>/dev/null || true
    fi
}

trap 'stop_tunnel; exit 0' TERM INT

echo 'Waiting for MCP initialization'
until mcp_ready; do
    sleep 5 & wait $!
done

echo 'MCP initialization succeeded; starting tunnel'
/usr/local/bin/tunnel-client run "$@" &
child_pid=$!

failures=0
while kill -0 "$child_pid" 2>/dev/null; do
    sleep 15 & wait $!
    kill -0 "$child_pid" 2>/dev/null || break
    if timeout 5 wget -q -O /dev/null "$ready_url" 2>/dev/null; then
        failures=0
    else
        failures=$((failures + 1))
        if [ "$failures" -ge 4 ]; then
            echo 'Tunnel readiness failed four consecutive checks; restarting container' >&2
            stop_tunnel
            exit 1
        fi
    fi
done

wait "$child_pid"
