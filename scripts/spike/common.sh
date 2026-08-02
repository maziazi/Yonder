#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
[ -f "$ROOT/.env" ] || { echo "❌ .env tidak ada. Salin dari .env.example"; exit 1; }
set -a; source "$ROOT/.env"; set +a

: "${PRAVA_SECRET_KEY:?PRAVA_SECRET_KEY kosong}"
BASE="${PRAVA_BASE_URL:-https://sandbox.api.prava.space}"

api() {  # api <METHOD> <PATH> [BODY]
  local method="$1" path="$2" body="${3:-}"
  if [ -n "$body" ]; then
    curl -sS -X "$method" "$BASE$path" \
      -H "Authorization: Bearer $PRAVA_SECRET_KEY" \
      -H "Content-Type: application/json" \
      -d "$body"
  else
    curl -sS -X "$method" "$BASE$path" \
      -H "Authorization: Bearer $PRAVA_SECRET_KEY"
  fi
}

save_env() {  # save_env KEY VALUE
  local key="$1" val="$2"
  if grep -q "^${key}=" "$ROOT/.env"; then
    sed -i '' "s|^${key}=.*|${key}=${val}|" "$ROOT/.env"
  else
    echo "${key}=${val}" >> "$ROOT/.env"
  fi
  echo "  → $key disimpan ke .env"
}
