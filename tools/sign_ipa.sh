#!/bin/bash
# Signs an unsigned AyuGram IPA with your own certificate and provisioning profile (needs zsign: brew install zsign).
#   tools/sign_ipa.sh build-output/AyuGram.ipa cert.p12 'p12-password' profile.mobileprovision [output.ipa]
set -euo pipefail

if [ $# -lt 4 ]; then
  echo "usage: $0 <unsigned.ipa> <certificate.p12> <p12-password> <profile.mobileprovision> [output.ipa]" >&2
  exit 2
fi
input="$1"; certificate="$2"; password="$3"; profile="$4"
output="${5:-${input%.ipa}-signed.ipa}"

command -v zsign >/dev/null || { echo "zsign is not installed: brew install zsign" >&2; exit 1; }
zsign -k "$certificate" -p "$password" -m "$profile" -o "$output" "$input"
echo "Signed IPA: $output"
