#!/usr/bin/env bash
# Gera o AppImage do Cronos Edital para Linux x86_64.
# Uso (a partir da raiz do repositorio): tool/linux/build_appimage.sh
# A versao vem do pubspec.yaml, a mesma usada pelo APK.
set -euo pipefail

# appimagetool so publica o canal "continuous". Fixamos o SHA256 verificado:
# se o upstream mudar o arquivo, o build para (fail-closed) em vez de rodar
# uma ferramenta nao revisada. Para atualizar, confira o novo binario e
# troque o hash aqui.
APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
APPIMAGETOOL_SHA256="e8c1169c4af66c3184d7ee110713d4be04befe671fa358e2c1591ee840553b03"

raiz="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$raiz"

raw_version=$(grep -E '^version:' pubspec.yaml | head -n 1 | sed -E 's/^version:[[:space:]]*//')
versao="${raw_version%%+*}"
if [[ ! "$versao" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::Versao semver invalida no pubspec.yaml (lida: '$raw_version')."
  exit 1
fi

defines=()
if [[ -n "${GOOGLE_CLIENT_ID:-}" ]]; then
  defines+=("--dart-define=GOOGLE_CLIENT_ID=${GOOGLE_CLIENT_ID}")
  defines+=("--dart-define=GOOGLE_CLIENT_SECRET=${GOOGLE_CLIENT_SECRET:-}")
fi
flutter build linux --release "${defines[@]}"

saida_dir="build/linux/x64/release"
bundle="build/linux/x64/release/bundle"
test -x "$bundle/cronos_edital"

appdir="$saida_dir/AppDir"
rm -rf "$appdir"
mkdir -p "$appdir/usr/bin"
cp -a "$bundle/." "$appdir/usr/bin/"

cp linux/packaging/cronos-edital.desktop "$appdir/cronos-edital.desktop"
cp assets/icon/icon.png "$appdir/cronos-edital.png"
ln -s cronos-edital.png "$appdir/.DirIcon"

cat > "$appdir/AppRun" <<'EOF'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
exec "$HERE/usr/bin/cronos_edital" "$@"
EOF
chmod +x "$appdir/AppRun"

tools_dir="build/linux/tools"
tool="$tools_dir/appimagetool-x86_64.AppImage"
mkdir -p "$tools_dir"
if [[ ! -f "$tool" ]]; then
  curl --fail --location --silent --show-error -o "$tool" "$APPIMAGETOOL_URL"
fi
echo "$APPIMAGETOOL_SHA256  $tool" | sha256sum --check --strict -
chmod +x "$tool"

saida="$saida_dir/cronos-edital-v${versao}-x86_64.AppImage"
rm -f "$saida"
# --appimage-extract-and-run dispensa FUSE, que runners de CI nao oferecem.
ARCH=x86_64 "$tool" --appimage-extract-and-run "$appdir" "$saida"
chmod +x "$saida"

test -s "$saida"
sha256sum "$saida"
echo "AppImage gerado: $saida"
