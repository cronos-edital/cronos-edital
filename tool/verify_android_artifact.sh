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

# Le o XML binario efetivamente empacotado. Algumas versoes do apkanalyzer
# representam referencias de recursos compilados de forma diferente do XML-fonte.
manifest=$($apkanalyzer resources xml --file /AndroidManifest.xml "$apk" 2>/dev/null || true)
if [[ -z "$manifest" ]]; then
  manifest=$($apkanalyzer manifest print "$apk")
fi

# Mantem no log apenas os atributos relevantes para diagnostico de release.
printf '%s\n' "$manifest" | grep -E 'allowBackup|dataExtractionRules|fullBackupContent|debuggable|usesCleartextTraffic' || true

if ! grep -Eq 'allowBackup[^>\n]*(false|0x0)' <<<"$manifest"; then
  echo "::error::Manifesto compilado nao confirma android:allowBackup=false."
  exit 1
fi

for attribute in dataExtractionRules fullBackupContent; do
  if ! grep -Fq "$attribute" <<<"$manifest"; then
    echo "::error::Manifesto compilado nao contem o atributo $attribute."
    exit 1
  fi
done

files=$($apkanalyzer files list "$apk")
for required_file in res/xml/data_extraction_rules.xml res/xml/backup_rules.xml; do
  if ! grep -Eq "(^|/)${required_file//./\\.}$" <<<"$files"; then
    echo "::error::APK nao contem o recurso de backup esperado: $required_file"
    exit 1
  fi
done

debuggable=$($apkanalyzer manifest debuggable "$apk" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')
if [[ "$debuggable" != "false" ]]; then
  echo "::error::APK release esta debuggable: $debuggable"
  exit 1
fi

if grep -Eq 'usesCleartextTraffic[^>\n]*(true|0xffffffff)' <<<"$manifest"; then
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
