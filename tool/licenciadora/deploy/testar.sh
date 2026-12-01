#!/usr/bin/env bash
# Ensaia instalar.sh numa hospedagem de mentira (sem rede e sem banco real).
# Uso: testar.sh <pacote.tar.gz>
set -euo pipefail
pacote=$(realpath "$1"); aqui=$(cd "$(dirname "$0")" && pwd)
docker run --rm --network none -v "$pacote:/pacote.tar.gz:ro,z" -v "$aqui/instalar.sh:/instalar.sh:ro,z" php:8.3-cli bash -euc '
  docker-php-ext-install pdo_mysql >/dev/null 2>&1 || true
  export HOME=/home/teste PATH=/fake:$PATH; mkdir -p /fake $HOME
  printf "#!/bin/sh\necho CREATE TABLE usuarios\n" > /fake/mysqldump
  printf "#!/bin/sh\n[ \"\$1\" = -l ] && cat /fake/cron || cat > /fake/cron\n" > /fake/crontab
  # pdo_mysql não existe nesta imagem: o ensaio aceita a checagem de versão e sodium.
  printf "#!/bin/sh\n[ \"\$1\" = -r ] && exit 0\nexec /usr/local/bin/php \"\$@\"\n" > /fake/php
  chmod +x /fake/*
  echo "0 */6 * * * php $HOME/cronos_api/public/artisan editais:buscar" > /fake/cron
  for s in cronos_api cronos_admin; do
    mkdir -p $HOME/$s/public/storage/logs $HOME/$s/public/.well-known
    touch $HOME/$s/public/artisan $HOME/$s/public/.well-known/prova
    echo antigo > $HOME/$s/public/storage/logs/laravel.log
    printf "APP_KEY=base64:%s\nDB_HOST=h\nDB_DATABASE=d\nDB_USERNAME=u\nDB_PASSWORD=\"s3 nha\"\nCRONOS_CONTACT_EMAIL=\n" \
      "$(head -c32 /dev/zero | base64)" > $HOME/$s/public/.env
  done
  saida=$(CRONOS_CONTACT_EMAIL=contato@example.com bash /instalar.sh /pacote.tar.gz); echo "$saida"
  c=$HOME/cronos_api
  test -f $c/artisan -a -f $c/public/index.php -a ! -e $c/public/.env -a ! -e $c/public/artisan
  test -f $c/public/.well-known/prova -a -f $c/storage/logs/laravel.log
  grep -q "^CRONOS_CONTACT_EMAIL=contato@example.com$" $c/.env
  grep -q "^CRONOS_TRUSTED_PROXIES=173" $c/.env
  grep -q "$c/artisan editais" /fake/cron
  test ! -e $HOME/backups/*/.my.cnf
  echo "APP_ENV=production" >> $c/.env
  (cd $c/public && php -S 127.0.0.1:8000 index.php >/tmp/web.log 2>&1 &) ; sleep 2
  for rota in api/health privacidade; do
    php -r "\$c=stream_context_create([\"http\"=>[\"header\"=>\"Host: api.tapiocageek.com.br\r\n\"]]); \$r=file_get_contents(\"http://127.0.0.1:8000/$rota\",false,\$c); exit(\$r===false?1:0);"
    echo "rota $rota ok"
  done
  bash /instalar.sh --reverter "$(echo "$saida" | sed -n "s/.*--reverter //p")"
  test -f $c/public/artisan && grep -q "$c/public/artisan editais" /fake/cron
  echo "ENSAIO OK"
'
