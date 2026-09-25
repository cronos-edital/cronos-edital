#!/usr/bin/env bash
set -euo pipefail

output_dir="${1:-release-metadata}"
mkdir -p "$output_dir"

flutter_report="$output_dir/flutter-dependencies.json"
android_report="$output_dir/android-release-runtime-dependencies.txt"
wrapper_properties="android/gradle/wrapper/gradle-wrapper.properties"

flutter pub deps --json > "$flutter_report"

if [[ ! -f "$wrapper_properties" ]]; then
  echo "::error::Arquivo do Gradle Wrapper ausente: $wrapper_properties"
  exit 1
fi

gradle_version=$(sed -nE \
  's#.*gradle-([0-9]+(\.[0-9]+)*)-(all|bin)\.zip#\1#p' \
  "$wrapper_properties" | head -n 1)

if [[ -z "$gradle_version" ]]; then
  echo "::error::Nao foi possivel identificar a versao do Gradle em $wrapper_properties"
  exit 1
fi

gradle_executable=""
if [[ -x android/gradlew ]]; then
  gradle_executable="./gradlew"
else
  gradle_user_home="${GRADLE_USER_HOME:-$HOME/.gradle}"
  gradle_executable=$(find "$gradle_user_home/wrapper/dists" \
    -type f \
    -path "*/gradle-$gradle_version/bin/gradle" \
    -print \
    -quit 2>/dev/null || true)

  if [[ -z "$gradle_executable" ]]; then
    echo "::error::Gradle $gradle_version nao foi provisionado pelo build Flutter."
    exit 1
  fi
fi

(
  cd android
  "$gradle_executable" app:dependencies \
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
