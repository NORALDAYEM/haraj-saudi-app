#!/usr/bin/env bash
# يشغّل أمر بناء، ويعيده إن رفضت مواقع مكتبات أندرويد التنزيل مؤقتاً (429 أو انقطاع الشبكة).
# أي خطأ آخر (كود أو إعداد) يفشل من أول مرة، فلا تُخفى أعطال التطبيق.
# الاستخدام: bash .github/scripts/build_retry.sh flutter build apk --release ...
set -uo pipefail

read -r -a waits <<< "${BUILD_RETRY_WAITS:-60 180}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
temporary='status code (429|500|502|503|504)|Could not (GET|HEAD) .*(timed out|reset)|Read timed out|[Cc]onnect(ion)? timed out|Connection reset|Remote host terminated the handshake|UnknownHostException|Temporary failure in name resolution'

for ((try = 0; ; try++)); do
  "$@" 2>&1 | tee "$log"
  code=${PIPESTATUS[0]}
  if ((code == 0)); then exit 0; fi
  if ((try >= ${#waits[@]})) || ! grep -Eq "$temporary" "$log"; then exit "$code"; fi
  echo "::warning::رفض موقع المكتبات التنزيل مؤقتاً. المحاولة $((try + 2)) من $((${#waits[@]} + 1)) بعد ${waits[try]} ثانية."
  sleep "${waits[try]}"
done
