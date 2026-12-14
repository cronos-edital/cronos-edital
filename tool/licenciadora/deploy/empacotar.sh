#!/usr/bin/env bash
# Monta o pacote de produção a partir da cópia de trabalho: código e vendor sem
# dependências de desenvolvimento. Não leva .env, storage/ nem testes.
# Uso: empacotar.sh [pasta de saída]   (exige vendor/ instalado e Docker)
set -euo pipefail

laravel=$(cd "$(dirname "$0")/../laravel" && pwd)
saida=$(realpath -m "${1:-$laravel/../deploy/saida}")
commit=$(git -C "$laravel" rev-parse --short HEAD)
[ -z "$(git -C "$laravel" status --porcelain -- .)" ] || { echo "Há mudanças sem commit em laravel/." >&2; exit 1; }
[ -f "$laravel/vendor/autoload.php" ] || { echo "Rode composer install antes." >&2; exit 1; }

# Cópia dentro da saída: o Docker nem sempre enxerga o /tmp de quem chama.
mkdir -p "$saida"
copia=$(mktemp -d -p "$saida")
trap 'rm -rf "$copia"' EXIT
git -C "$laravel" archive HEAD . | tar -x -C "$copia"
rm -rf "$copia/tests" "$copia/storage" "$copia/Dockerfile.dev" "$copia/phpunit.xml"
cp -a "$laravel/vendor" "$copia/vendor"
mkdir -p "$copia/bootstrap/cache"
# Sem rede: o Composer só remove os pacotes de desenvolvimento do vendor copiado.
docker run --rm --network none -e COMPOSER_HOME=/tmp \
  -v "$copia:/app:Z" -w /app composer:2 \
  install --no-dev --optimize-autoloader --no-interaction --no-progress --ignore-platform-reqs
chown -R "$(id -u):$(id -g)" "$copia"

echo "$commit" > "$copia/REVISION"
chmod 755 "$copia"
tar -C "$copia" --owner=0 --group=0 -czf "$saida/licenciadora-$commit.tar.gz" .
cp "$(dirname "$0")/instalar.sh" "$saida/"
(cd "$saida" && sha256sum "licenciadora-$commit.tar.gz" instalar.sh > SHA256SUMS)
echo "Pacote em $saida"
