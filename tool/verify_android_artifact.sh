#!/usr/bin/env bash
set -euo pipefail

apk="${1:?Uso: verify_android_artifact.sh <apk> [aab]}"
aab="${2:-}"

if [[ ! -s "$apk" ]]; then
  echo "::error::APK nao encontrado ou vazio: $apk"
  exit 1
fi

android_sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [[ -z "$android_sdk" ]]; then
  echo "::error::Android SDK nao encontrado."
  exit 1
fi

search_roots=()
[[ -d "$android_sdk/cmdline-tools" ]] && search_roots+=("$android_sdk/cmdline-tools")
[[ -d "$android_sdk/tools" ]] && search_roots+=("$android_sdk/tools")

if (( ${#search_roots[@]} == 0 )); then
  echo "::error::Nenhum diretorio de ferramentas do Android SDK encontrado."
  exit 1
fi

apkanalyzer=$(find "${search_roots[@]}" -type f -name apkanalyzer 2>/dev/null | sort -V | tail -n 1 || true)
if [[ -z "$apkanalyzer" ]]; then
  echo "::error::apkanalyzer nao encontrado no Android SDK."
  exit 1
fi

manifest=$($apkanalyzer manifest print "$apk")

for required in \
  'android:allowBackup="false"' \
  'android:dataExtractionRules="@xml/data_extraction_rules"' \
  'android:fullBackupContent="@xml/backup_rules"'; do
  if ! grep -Fq "$required" <<<"$manifest"; then
    echo "::error::Manifesto do APK nao contem: $required"
    exit 1
  fi
done

if grep -Fq 'android:debuggable="true"' <<<"$manifest"; then
  echo "::error::APK release esta debuggable."
  exit 1
fi

if grep -Fq 'android:usesCleartextTraffic="true"' <<<"$manifest"; then
  echo "::error::APK release permite trafego cleartext."
  exit 1
fi

application_id=$($apkanalyzer manifest application-id "$apk")
if [[ "$application_id" != "com.cronosedital.app" ]]; then
  echo "::error::Application ID inesperado: $application_id"
  exit 1
fi

if [[ -n "$aab" && ! -s "$aab" ]]; then
  echo "::error::AAB nao encontrado ou vazio: $aab"
  exit 1
fi

echo "Artefato Android validado: $apk"
[[ -n "$aab" ]] && echo "AAB validado quanto a existencia: $aab"
