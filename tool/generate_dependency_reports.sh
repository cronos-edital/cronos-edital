#!/usr/bin/env bash
set -euo pipefail

output_dir="${1:-release-metadata}"
mkdir -p "$output_dir"

flutter_report="$output_dir/flutter-dependencies.json"
android_report="$output_dir/android-release-runtime-dependencies.txt"

flutter pub deps --json > "$flutter_report"

(
  cd android
  ./gradlew app:dependencies \
    --configuration releaseRuntimeClasspath \
    --no-daemon
) > "$android_report"

for report in "$flutter_report" "$android_report"; do
  if [[ ! -s "$report" ]]; then
    echo "::error::Relatorio de dependencias ausente ou vazio: $report"
    exit 1
  fi
done

# Evita publicar um arquivo que apenas contenha a inicializacao do Gradle sem a
# arvore resolvida. O cabeçalho abaixo e emitido pelo task `dependencies`.
if ! grep -q 'releaseRuntimeClasspath' "$android_report"; then
  echo "::error::Relatorio Android nao contem releaseRuntimeClasspath."
  exit 1
fi

echo "Relatorios de dependencias gerados:"
printf ' - %s\n' "$flutter_report" "$android_report"
