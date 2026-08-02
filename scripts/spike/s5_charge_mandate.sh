#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
: "${PRAVA_MANDATE_ID:?mandate_id belum ada — cek output s3}"
echo "S5 — charge mandate 2× TANPA passkey baru  ⟵ TARUHAN SELURUH PRODUK"

charge() {
  echo ""
  echo "── charge: $1 ($2 USD) ref=$3"
  api POST "/v1/mandates/$PRAVA_MANDATE_ID/charge" \
    "{\"amount\":\"$2\",\"reference\":\"$3\"}" | jq '{status, deduplicated, transactionId, cred: (.credentials.token // "none")}'
}

charge "item-1 homestay" "40.00" "yonder_demo_item_1"
charge "item-2 jeep"     "50.00" "yonder_demo_item_2"

echo ""
echo "── uji idempotensi: ulangi reference item-1"
charge "item-1 ULANG" "40.00" "yonder_demo_item_1"

echo ""
echo "✅ S5 LOLOS  jika kedua charge pertama mengembalikan credentials tanpa passkey baru,"
echo "             dan charge ketiga mengembalikan deduplicated: true"
echo "❌ S5 GAGAL  jika charge kedua minta approval ulang → arsitektur 'ONE Face ID' mati,"
echo "             mundur ke satu approval per item dan jadikan VALIDATOR sebagai pitch utama"
