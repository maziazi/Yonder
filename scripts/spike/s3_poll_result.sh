#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
: "${PRAVA_SESSION_ID:?jalankan s1 dulu}"
echo "S3 — poll payment-result (Ctrl-C untuk berhenti)"

for i in $(seq 1 30); do
  RES=$(api GET "/v1/sessions/$PRAVA_SESSION_ID/payment-result")
  ST=$(echo "$RES" | jq -r '.status // "?"')
  echo "[$i] status=$ST"
  if [ "$ST" = "awaiting_result" ]; then
    echo "$RES" | jq .
    REF=$(echo "$RES" | jq -r '.transactions[0].line_items[0].txn_ref_id // empty')
    [ -n "$REF" ] && save_env PRAVA_TXN_REF_ID "$REF"
    MID=$(echo "$RES" | jq -r '.. | .mandate_id? // .mandateId? // empty' | head -1)
    [ -n "$MID" ] && save_env PRAVA_MANDATE_ID "$MID"
    echo "✅ token + dynamic_cvv terbit. S3 lolos."
    exit 0
  fi
  sleep 3
done
echo "⚠️  belum awaiting_result setelah 90 detik"
