#!/usr/bin/env bash
# خوادم البناء للمستودع الخاص مساحتها صغيرة وتمتلئ أثناء بناء أندرويد.
# نحذف من خادم البناء المؤقت أدوات جاهزة لا يستخدمها المشروع.
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "يعمل داخل GitHub Actions فقط"; exit 0; }
df -h /
sudo rm -rf /usr/share/dotnet /usr/share/swift /usr/share/miniconda /usr/local/.ghcup /opt/ghc \
  /opt/hostedtoolcache/CodeQL /opt/hostedtoolcache/PyPy /opt/hostedtoolcache/go /opt/hostedtoolcache/Ruby \
  /usr/local/share/boost /usr/local/share/powershell /usr/local/share/chromium /usr/local/julia* \
  /opt/microsoft /opt/google || true
df -h /
