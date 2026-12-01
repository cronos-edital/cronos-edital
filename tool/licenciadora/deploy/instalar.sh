#!/usr/bin/env bash
# Roda NA HOSPEDAGEM (Terminal do cPanel ou cron). Não executa migrações.
#
#   CRONOS_CONTACT_EMAIL=contato@seu-dominio ./instalar.sh licenciadora-<commit>.tar.gz
#   ./instalar.sh --reverter <carimbo mostrado na instalação>
#
# Instala no layout padrão do Laravel: o código fica em ~/cronos_api e só
# ~/cronos_api/public é servido pela web (idem cronos_admin). O diretório
# anterior é mantido ao lado, para reverter.
set -euo pipefail
umask 022

SITES=${CRONOS_SITES:-"cronos_api cronos_admin"}
PHP=${PHP_BIN:-php}
# https://www.cloudflare.com/ips/
CLOUDFLARE="173.245.48.0/20,103.21.244.0/22,103.22.200.0/22,103.31.4.0/22,141.101.64.0/18,108.162.192.0/18,190.93.240.0/20,188.114.96.0/20,197.234.240.0/22,198.41.128.0/17,162.158.0.0/15,104.16.0.0/13,104.24.0.0/14,172.64.0.0/13,131.0.72.0/22,2400:cb00::/32,2606:4700::/32,2803:f800::/32,2405:b500::/32,2405:8100::/32,2a06:98c0::/29,2c0f:f248::/32"

falhar() { echo "ERRO: $*" >&2; exit 1; }
# Onde está a aplicação hoje: na raiz (padrão) ou dentro de public/ (layout antigo).
raiz_atual() { if [ -f "$1/artisan" ]; then echo "$1"; elif [ -f "$1/public/artisan" ]; then echo "$1/public"; else falhar "aplicação não encontrada em $1"; fi; }
valor_env() { sed -n "s/^$2=//p" "$1" | tail -1 | sed -e 's/^["'\'']//' -e 's/["'\'']$//'; }
definir_env() { grep -q "^$2=." "$1" || { sed -i "/^$2=$/d" "$1"; printf '\n%s=%s\n' "$2" "$3" >> "$1"; }; }
ajustar_cron() { # de para
  command -v crontab >/dev/null || return 0
  local atual; atual=$(crontab -l 2>/dev/null) || return 0
  printf '%s\n' "$atual" | sed "s#$1#$2#g" | crontab -
}

if [ "${1:-}" = "--reverter" ]; then
  carimbo=${2:?informe o carimbo}
  for site in $SITES; do
    [ -d "$HOME/$site.anterior-$carimbo" ] || falhar "não há $site.anterior-$carimbo"
  done
  for site in $SITES; do
    mv "$HOME/$site" "$HOME/$site.revertido-$carimbo"
    mv "$HOME/$site.anterior-$carimbo" "$HOME/$site"
    [ ! -f "$HOME/$site/public/artisan" ] || ajustar_cron "$HOME/$site/artisan" "$HOME/$site/public/artisan"
  done
  echo "Revertido para a versão anterior a $carimbo."
  exit 0
fi

pacote=${1:?informe o pacote .tar.gz}
[ -f "$pacote" ] || falhar "pacote não encontrado: $pacote"
contato=${CRONOS_CONTACT_EMAIL:?informe CRONOS_CONTACT_EMAIL, o contato publicado nos textos legais}
[[ "$contato" =~ ^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$ ]] || falhar "contato inválido"
"$PHP" -r 'exit(PHP_VERSION_ID >= 80200 && extension_loaded("sodium") && extension_loaded("pdo_mysql") ? 0 : 1);' \
  || falhar "é preciso PHP 8.2+ com sodium e pdo_mysql (ajuste PHP_BIN)"

carimbo=$(date -u +%Y%m%d-%H%M%S)
backup="$HOME/backups/$carimbo"
mkdir -p "$backup"; chmod 700 "$HOME/backups" "$backup"

# 1. Backup do código e do banco antes de qualquer mudança.
for site in $SITES; do
  tar -C "$HOME" -czf "$backup/$site.tar.gz" "$site"
done
primeiro=${SITES%% *}
env_atual="$(raiz_atual "$HOME/$primeiro")/.env"
cnf="$backup/.my.cnf"
( umask 077; printf '[client]\nhost=%s\nuser=%s\npassword="%s"\n' "$(valor_env "$env_atual" DB_HOST)" \
    "$(valor_env "$env_atual" DB_USERNAME)" "$(valor_env "$env_atual" DB_PASSWORD | sed 's/[\\"]/\\&/g')" > "$cnf" )
if ! mysqldump --defaults-extra-file="$cnf" --single-transaction --no-tablespaces \
    "$(valor_env "$env_atual" DB_DATABASE)" | gzip > "$backup/banco.sql.gz"; then
  rm -f "$cnf"; falhar "backup do banco falhou; nada foi alterado"
fi
rm -f "$cnf"
[ "$(gzip -dc "$backup/banco.sql.gz" | grep -c 'CREATE TABLE')" -gt 0 ] || falhar "backup do banco vazio"
echo "Backup em $backup"

# 2. Monta cada site ao lado e valida antes de trocar.
for site in $SITES; do
  atual=$(raiz_atual "$HOME/$site"); novo="$HOME/$site.novo-$carimbo"
  mkdir "$novo"
  tar -xzf "$pacote" -C "$novo"
  cp -p "$atual/.env" "$novo/.env"
  cp -a "$atual/storage" "$novo/storage"
  mkdir -p "$novo/storage/framework/cache/data" "$novo/storage/framework/views" \
    "$novo/storage/framework/sessions" "$novo/storage/logs" "$novo/bootstrap/cache"
  # Certificado do domínio.
  for conhecido in "$HOME/$site/public/.well-known" "$atual/.well-known"; do
    [ ! -d "$conhecido" ] || { cp -a "$conhecido" "$novo/public/"; break; }
  done
  definir_env "$novo/.env" CACHE_STORE file
  definir_env "$novo/.env" CRONOS_CONTACT_EMAIL "$contato"
  definir_env "$novo/.env" CRONOS_TRUSTED_PROXIES "$CLOUDFLARE"
  chmod 600 "$novo/.env"
  (cd "$novo" && "$PHP" artisan package:discover --ansi >/dev/null && "$PHP" artisan route:list >/dev/null) \
    || falhar "$site não inicia com o pacote novo; nada foi trocado"
done

# 3. Troca.
for site in $SITES; do
  mv "$HOME/$site" "$HOME/$site.anterior-$carimbo"
  mv "$HOME/$site.novo-$carimbo" "$HOME/$site"
  ajustar_cron "$HOME/$site/public/artisan" "$HOME/$site/artisan"
done

echo "Instalado: $(cat "$HOME/$primeiro/REVISION" 2>/dev/null || echo '?')"
echo "Para reverter: $0 --reverter $carimbo"
