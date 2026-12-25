#!/usr/bin/env bash
# Runs hack/fetch-spec.sh against a local server that fails the first request.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
server=
trap '[ -z "$server" ] || kill "$server" 2>/dev/null || true; rm -rf "$tmp"' EXIT

cat >"$tmp/server.py" <<'PY'
import http.server, sys

mode, portfile = sys.argv[1], sys.argv[2]
hits = 0


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        global hits
        hits += 1
        if hits == 1 and mode == "drop":
            return
        self.send_response(503 if hits == 1 else 200)
        self.end_headers()
        self.wfile.write(b"unavailable\n" if hits == 1 else b"spec\n")

    def log_message(self, *args):
        pass


server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
with open(portfile, "w") as f:
    f.write(str(server.server_port))
server.serve_forever()
PY

# The real curl, with the spec host swapped for the local server.
mkdir "$tmp/bin"
cat >"$tmp/bin/curl" <<'FAKE'
#!/usr/bin/env bash
exec "$REAL_CURL" "${@//https:\/\/raw.githubusercontent.com/$SPEC_HOST}"
FAKE
chmod +x "$tmp/bin/curl"
REAL_CURL=$(command -v curl)
export REAL_CURL

failures=0
# check <name> <how the first request fails>
check() {
  local dir="$tmp/$2" port
  mkdir -p "$dir/hack" "$dir/openapi"
  cp "$root/hack/fetch-spec.sh" "$dir/hack/"
  echo 0000000 >"$dir/openapi/SPEC_COMMIT"
  python3 "$tmp/server.py" "$2" "$dir/port" &
  server=$!
  until [ -s "$dir/port" ]; do
    kill -0 "$server"
    sleep 0.1
  done
  port=$(cat "$dir/port")
  if PATH="$tmp/bin:$PATH" SPEC_HOST="http://127.0.0.1:$port" no_proxy=127.0.0.1 \
    "$dir/hack/fetch-spec.sh" && [ "$(cat "$dir/openapi/openapi.yaml")" = spec ]; then
    echo "ok - $1"
  else
    echo "not ok - $1"
    failures=$((failures + 1))
  fi
  kill "$server"
  server=
}

check "retries after a 503" 503
check "retries after a dropped connection" drop

[ "$failures" -eq 0 ]
