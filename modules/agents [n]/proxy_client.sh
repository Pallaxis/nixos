# Run inside the client's private network namespace.
set -eu
if [[ -S /run/agent-sandbox/proxy.sock ]]; then
    socat TCP-LISTEN:18080,bind=127.0.0.1,fork UNIX-CONNECT:/run/agent-sandbox/proxy.sock &
    relay=$!
    for attempt in {1..50}; do
        if (exec 3<>/dev/tcp/127.0.0.1/18080) 2>/dev/null; then break; fi
        sleep 0.02
    done
    if ! kill -0 "$relay" 2>/dev/null; then
        echo 'GitHub proxy unavailable. Continuing locally.' >&2
    fi
fi
exec "$@"
