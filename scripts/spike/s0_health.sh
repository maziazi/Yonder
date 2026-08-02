#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
echo "S0 — konektivitas"
curl -sS "$BASE/health" | jq .
