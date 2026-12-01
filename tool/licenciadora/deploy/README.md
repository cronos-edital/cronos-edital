# Publicação da licenciadora na HostGator (#46)

O layout antigo colocava o Laravel inteiro dentro da pasta pública. Em 01/12/2026
`storage/logs/laravel.log`, `composer.json` e `vendor/` respondiam 200; um bloqueio
no `.htaccess` dos dois domínios fechou o acesso no mesmo dia. `instalar.sh` corrige
a causa: o código passa para `~/cronos_api` e só `~/cronos_api/public` é servido
(idem `cronos_admin`). Os document roots do cPanel não mudam.

## Passos

1. Local, com tudo commitado: `./empacotar.sh` (gera `saida/`).
2. Opcional: `./testar.sh saida/licenciadora-<commit>.tar.gz` ensaia a instalação.
3. Envie `saida/` pelo Gerenciador de Arquivos do cPanel para uma pasta fora da web.
4. No Terminal do cPanel (ou em um cron único):

       sha256sum -c SHA256SUMS
       CRONOS_CONTACT_EMAIL=<e-mail real> PHP_BIN=/opt/cpanel/ea-php83/root/usr/bin/php \
         bash instalar.sh licenciadora-<commit>.tar.gz

5. Confira: `/api/health`, `/privacidade`, `/api/licenca/status` (POST `{}` responde
   400, não 404), login no painel, CSV de leads, renovação e troca de aparelho.
6. Se algo falhar: `bash instalar.sh --reverter <carimbo>`.

O instalador faz backup do código e do banco em `~/backups/<carimbo>`, não roda
`migrate`, define `CACHE_STORE`, `CRONOS_CONTACT_EMAIL` e `CRONOS_TRUSTED_PROXIES`
quando ausentes e ajusta o caminho do `artisan` no cron.

Depois de conferir a produção, apague `~/cronos_api.anterior-*` e
`~/cronos_admin.anterior-*`.

## Recursos desligados

| Variável | Liga | Antes de ligar |
|---|---|---|
| `CRONOS_CORRECTION_ENABLED=1` e `ANTHROPIC_API_KEY` | correção por IA (#35) | aprovar custo e a política de privacidade |
| `CRONOS_RANKING_ENABLED=1` | ranking (#38) | aprovar a revisão de privacidade e criar a tabela: `php artisan migrate --path=database/migrations/2026_12_01_000001_create_ranking_semanal.php --force`, com backup |
