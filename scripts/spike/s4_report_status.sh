#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
: "${PRAVA_SESSION_ID:?jalankan s1 dulu}"
: "${PRAVA_TXN_REF_ID:?jalankan s3 dulu}"
echo "S4 — report-status APPROVED (ini langkah settle ke card network)"

api POST "/v1/sessions/$PRAVA_SESSION_ID/report-status" \
  "{\"txn_ref_id\":\"$PRAVA_TXN_REF_ID\",\"txn_status\":\"APPROVED\",\"authorization_code\":\"OK123\",\"response_code\":\"00\"}" | jq .

echo ""
echo "Cek status akhir:"
api GET "/v1/sessions/$PRAVA_SESSION_ID/payment-result" | jq '.status'
echo "✅ S4 lolos kalau status = completed. INI YANG DIREKAM UNTUK JURI."
