#!/usr/bin/env bash
# Verificação pós-publicação (#45): nenhum arquivo interno do Laravel pode ser
# baixado pela web. Faz só GET anônimo e nunca imprime nem grava o que recebe.
#
# Uso: verificar-publicacao.sh <URL base> [outra URL base...]
# Saída: 0 tudo bloqueado; 1 há caminho exposto; 2 não deu para concluir ou uso errado.
set -euo pipefail

CAMINHOS=(
  .env
  storage/logs/laravel.log
  composer.json
  vendor/
  # Listagem de diretório costuma estar desligada: confere também arquivos dentro de vendor/.
  vendor/autoload.php
  vendor/composer/installed.json
)
# Página pública nos dois domínios. Sem ela, um 403/404 não prova nada
# (URL errada, site fora do ar ou firewall recusando tudo).
CONTROLE=privacidade

[ $# -gt 0 ] || { echo "Uso: $0 <URL base> [outra URL base...]" >&2; exit 2; }
for base in "$@"; do
  [[ "$base" =~ ^https?://[^/@?#[:space:]]+(/[^?#[:space:]]*)?$ ]] \
    || { echo "URL base inválida (use http(s)://host, sem usuário, query ou fragmento)." >&2; exit 2; }
done

# Imprime o status HTTP final; 000 quando não houve resposta.
status() {
  local codigo
  # --disable vem primeiro: ignora ~/.curlrc, que poderia acrescentar credenciais.
  codigo=$(curl --disable --silent --get --location --max-redirs 5 --proto '=http,https' \
    --connect-timeout 10 --max-time 30 --output /dev/null --write-out '%{http_code}' "$1") || true
  echo "${codigo:-000}"
}

expostos=0; duvidas=0
for base in "$@"; do
  base=${base%/}
  codigo=$(status "$base/$CONTROLE")
  if [ "$codigo" != 200 ]; then
    echo "INCONCLUSIVO $codigo $base/$CONTROLE (controle: esperado 200)"
    duvidas=$((duvidas + 1))
  fi
  for caminho in "${CAMINHOS[@]}"; do
    codigo=$(status "$base/$caminho")
    case "$codigo" in
      2??) echo "EXPOSTO      $codigo $base/$caminho"; expostos=$((expostos + 1)) ;;
      401|403|404|406|410) echo "ok           $codigo $base/$caminho" ;;
      *) echo "INCONCLUSIVO $codigo $base/$caminho"; duvidas=$((duvidas + 1)) ;;
    esac
  done
done

if [ "$expostos" -gt 0 ]; then
  echo "FALHOU: $expostos caminho(s) interno(s) acessível(is)." >&2
  exit 1
fi
if [ "$duvidas" -gt 0 ]; then
  echo "INCONCLUSIVO: $duvidas resposta(s) não permitem afirmar que está bloqueado." >&2
  exit 2
fi
echo "OK: caminhos internos bloqueados."
