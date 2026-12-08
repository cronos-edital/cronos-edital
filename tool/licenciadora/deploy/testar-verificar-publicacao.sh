#!/usr/bin/env bash
# Testa verificar-publicacao.sh sem rede: um curl de mentira devolve os status.
set -euo pipefail
aqui=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/curl" <<'FIM'
#!/usr/bin/env bash
echo "$*" >> "$CHAMADAS"
url=${!#}
# REGRAS: linhas "<trecho da URL> <status>"; a primeira que casar vale.
while read -r trecho codigo; do
  if [ -n "$trecho" ] && [[ "$url" == *"$trecho"* ]]; then
    printf %s "$codigo"; [ "$codigo" != 000 ]; exit
  fi
done <<< "$REGRAS"
if [[ "$url" == */privacidade ]]; then printf 200; else printf 404; fi
FIM
chmod +x "$tmp/curl"
export PATH="$tmp:$PATH" CHAMADAS="$tmp/chamadas"

falhas=0
caso() { # nome, saída esperada, regras, argumentos...
  local nome=$1 esperado=$2 obtido=0; export REGRAS=$3; shift 3
  : > "$CHAMADAS"
  bash "$aqui/verificar-publicacao.sh" "$@" > "$tmp/saida" 2>&1 || obtido=$?
  if [ "$obtido" = "$esperado" ]; then echo "ok    $nome"
  else echo "FALHA $nome: saída $obtido, esperada $esperado"; cat "$tmp/saida"; falhas=1; fi
}
contem() { grep -qxF -- "$1" "$2" || { echo "FALHA: faltou '$1'"; falhas=1; }; }

A=https://api.exemplo.test B=https://admin.exemplo.test

caso "tudo bloqueado" 0 "" "$A" "$B/"
grep -q -- " $B/.env$" "$CHAMADAS" || { echo "FALHA: segundo domínio não conferido"; falhas=1; }
[ "$(wc -l < "$CHAMADAS")" = 14 ] || { echo "FALHA: esperadas 14 requisições"; falhas=1; }
# Só GET anônimo: nenhuma opção que mude o método ou envie credencial.
if grep -Evq '^--disable .*--get ' "$CHAMADAS" ||
   grep -Eq -- ' (-X|--request|--data[a-z-]*|-d|--form|-F|--upload-file|-T|--head|-I|--user|-u|--header|-H|--cookie|-b|--netrc[a-z-]*|-n)( |$)' "$CHAMADAS"; then
  echo "FALHA: requisição não é um GET anônimo"; falhas=1
fi

caso "403 e 406 contam como bloqueio" 0 $'/.env 403\n/composer.json 406\n/vendor/ 403' "$A"

for caminho in .env storage/logs/laravel.log composer.json vendor/ vendor/autoload.php vendor/composer/installed.json; do
  caso "$caminho exposto" 1 "$A/$caminho 200" "$A"
  contem "EXPOSTO      200 $A/$caminho" "$tmp/saida"
done
caso "exposto só no segundo domínio" 1 "$B/.env 200" "$A" "$B"
caso "exposição vale mais que dúvida" 1 $'/.env 200\n/composer.json 500' "$A"

caso "erro 500 é inconclusivo" 2 "/composer.json 500" "$A"
caso "sem resposta é inconclusivo" 2 "exemplo.test 000" "$A"
caso "firewall recusando tudo é inconclusivo" 2 "exemplo.test 403" "$A"

caso "sem URL" 2 ""
caso "URL sem esquema" 2 "" api.exemplo.test
caso "URL com usuário" 2 "" https://usuario:senha@api.exemplo.test
[ ! -s "$CHAMADAS" ] || { echo "FALHA: URL recusada não pode gerar requisição"; falhas=1; }

[ "$falhas" = 0 ] && echo "TODOS OS TESTES PASSARAM"
exit "$falhas"
