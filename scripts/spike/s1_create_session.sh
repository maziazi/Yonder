#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
echo "S1 — buat session + mandate_setup"

# ⚠️ VERIFIKASI: nilai recurring_frequency yang valid belum dipastikan.
# Kalau "monthly" menolak 3 charge beruntun, coba nilai lain (lihat docs Mandates).
BODY=$(cat <<'JSON'
{
  "user_id": "yonder_demo_user",
  "user_email": "dev@maziazi.com",
  "total_amount": "120.00",
  "currency": "USD",
  "purchase_context": [{
    "merchant_details": {
      "name": "Yonder Trips",
      "url": "https://yonder.example.com",
      "country_code_iso2": "ID"
    },
    "product_details": [
      { "description": "Homestay Kaliurang 1 malam", "unit_price": "40.00", "quantity": 1 },
      { "description": "Jeep Merapi sunrise",        "unit_price": "50.00", "quantity": 1 },
      { "description": "Sewa skuter 24 jam",         "unit_price": "30.00", "quantity": 1 }
    ]
  }],
  "integration_type": "full_checkout",
  "mandate_setup": {
    "intent": "mandate_setup",
    "recurring_frequency": "monthly",
    "merchant_scope": "listed",
    "max_charges": 5
  }
}
JSON
)

RES=$(api POST /v1/sessions "$BODY")
echo "$RES" | jq .

SID=$(echo "$RES" | jq -r '.session_id // empty')
URL=$(echo "$RES" | jq -r '.iframe_url // empty')
[ -z "$SID" ] && { echo "❌ session_id tidak ada — cek error di atas"; exit 1; }

save_env PRAVA_SESSION_ID "$SID"
echo ""
echo "▶ Buka URL ini DI IPHONE ASLI (bukan simulator):"
echo "  $URL"
echo ""
echo "  Test card: pakai kartu unik dari email Prava kamu (Card ID di email) · expiry 12/30 (dikoreksi dari 12/27) · OTP 456789"
echo "  ⏱  Session kedaluwarsa 15 menit."
echo "  👁  PERHATIKAN: apakah Face ID benar-benar muncul? Itu S2."
