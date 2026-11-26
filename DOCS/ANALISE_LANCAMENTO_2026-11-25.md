# Cronos Edital: análise de lançamento (25/11/2026)

Base: `origin/main` em `7884cfd` (mesmo SHA do `main` no GitLab local), release `v1.0.44`.

## Veredito

**Não está pronto para vender Premium.** O código compila e os testes passam, mas o catálogo de
produção não entrega nenhum edital, não há política de privacidade e a compra pelo Google Play não
funciona no APK distribuído fora da loja. As correções do painel estão só neste worktree: nada foi
commitado, enviado ou publicado.

## Bloqueadores de lançamento

| # | Problema | Evidência | O que falta |
|---|---|---|---|
| 1 | Nenhum edital Premium baixável | `api.tapiocageek.com.br/catalog.json`: 116 editais, todos `pendente`. `/api/editais-premium-gratis`: 538 itens (116 `pendente`, 422 `legado`, sem arquivo) | Produzir os arquivos dos editais, assinar e publicar o catálogo (#40) |
| 2 | Metadados ruins | 13 editais sem título e órgão (a tela mostra o identificador interno); 103 descrições citam uma marca de terceiro (#48); na lista pública, 435 sem cargo, 442 sem banca, todos sem imagem | Limpar a origem do catálogo |
| 3 | Sem política de privacidade, termos ou exclusão de conta | Não encontrei em `lib/`, `web/index.html`, `DOCS/`, `README.md`. O sistema coleta nome, e-mail e WhatsApp | Redigir, publicar e ligar no app e na captação (LGPD; exigência da Play) |
| 4 | Receita fora da Play | Sem a loja, o paywall só oferece licença manual (#44) | Decidir: publicar na Play, ou vender licença manual com fluxo de cobrança |
| 5 | Produção desatualizada | `/api/admin/leads.csv` e `/api/licenca/status` respondem 404 | Publicar a licenciadora na HostGator |
| 6 | Sem revogação de licença em `main` | MR !75 aberto | Publicar a rota no servidor **antes** de distribuir o APK com !75 |

## Painel administrativo

Antes da correção, **não estava completo**. Defeitos encontrados:

| Defeito | Situação |
|---|---|
| "Exportar CSV" de leads dava 404 | Corrigido, com proteção contra fórmula de planilha |
| Licença liberada não podia ser renovada, nem após expirar | Corrigido: "Renovar licença" e data de validade no cartão |
| Cliente que trocava de aparelho ficava preso | Corrigido: "Trocar dispositivo" |
| Login sem limite de tentativas | Corrigido: 5 falhas/min por conta e IP, 20 a cada 15 min por conta |
| Sem forma de criar o primeiro administrador | Corrigido: `php artisan cronos:criar-admin email` |
| Campo do código do dispositivo com `pattern` inválido | Corrigido |
| Laravel 11 e Symfony com avisos de segurança | Corrigido: Laravel 12.74.0, `composer audit` limpo |
| `CACHE_STORE` padrão `database` sem tabela de cache | Corrigido: padrão `file` |
| Opções "manutenção", "autocadastro", "liberação automática", "planos ativos" e "plano padrão" são salvas mas não têm efeito | **Pendente** (decisão de produto: implementar ou remover) |
| Painel antigo continua no ar em `cronoseditais.vercel.app` | **Pendente**: desligar. Os botões novos só funcionam no Laravel |
| Admin mobile sem renovar e trocar dispositivo | **Pendente** |
| Rodapé diz "PostgreSQL gerenciado", produção Laravel usa MySQL | **Pendente** |

Teste de ponta a ponta (Chrome headless, MySQL 8 descartável, chave de licença de teste): login,
cadastro e edição de usuário, registro de dispositivo, liberar, renovar, trocar, configurações,
criar/editar/excluir edital, aprovar/rejeitar candidato, catálogo Premium, leads, CSV,
notificação e logout. Sem erro de JavaScript; os únicos HTTP 4xx foram os provocados pelo teste.
A emissão com a chave de produção não foi testada.

Limites conhecidos das correções:

- O limite por conta permite que um terceiro bloqueie o login de uma conta por 15 minutos.
- Atrás do Cloudflare o IP visto pode ser o do proxy (`trustProxies` não configurado).
- A licença é offline: o aparelho antigo mantém o Premium até expirar. Com !75, renovar marca o
  código antigo como revogado (o cliente precisa receber o novo), e o aparelho trocado responde
  `desconhecida`, portanto não é revogado.

## Testes

| Suíte | `main` | `main` + 10 MRs + correções |
|---|---|---|
| App: `flutter analyze` | sem problemas | sem problemas |
| App: `flutter test` | 285 de 286 (a falha exige `.git`, ausente na cópia de teste) | 336 de 337 (falha causada por !64) |
| Licenciadora Dart | 92 passam, 2 pulados | 92 passam, 2 pulados |
| Admin mobile | 41 passam | não repetido |
| Laravel | 47 passam | 59 passam |
| Build web | pipeline verde | compilou |

O pipeline do `main` no GitLab está verde em todos os jobs, incluindo `release-android`.
O APK não foi testado em aparelho ou emulador.

## Merge requests

Os 10 fazem merge sem conflito de texto, inclusive junto com as correções.

1. !74, !77, !80, !76
2. !75, depois de publicar a rota no servidor
3. !63 junto com !78 (o pipeline isolado de !63 falhou), depois !79
4. **!64: não integrar como está.** Está 37 commits atrás; desfaz o nome `cronoseditais.apk`,
   quebra `test/gitlab_release_config_test.dart` e apaga versões antigas do pacote.
5. !52: só adiciona script de deploy (58 commits atrás); revisar antes.

## Issues abertas

| Issue | Situação |
|---|---|
| #16 P0 Premium, segurança, toolchain | Revogação em !75 |
| #45 P1 gate de segurança do APK | Parte em !74 e !77 |
| #34 P1 banco de questões | !63 e !78 |
| #29 P1 paridade de mercado | Guarda-chuva, em andamento |
| #44 P2 APK fora da Play | Testes em !76; decisão comercial pendente |
| #36 P2 simulado cronometrado | !79 |
| #40 P2 dados do buscador | Sem MR; ligada ao bloqueador 1 |
| #35 P2, #37 P3, #38 P3 | Sem MR; podem ficar para depois |

## Publicação do painel (HostGator)

1. Fazer backup do banco e do código atual.
2. Confirmar PHP 8.2 ou superior com `sodium` (não verificado no servidor).
3. Publicar o código e rodar `composer install --no-dev`.
4. Conferir `CACHE_STORE=file` e permissão de escrita em `storage/`.
5. Rodar `php artisan config:clear` e `php artisan route:clear`, e recriar os caches se usados.
6. Testar login, CSV e renovação. Não há migração de banco nova. Não rodar `migrate` em produção.

## Ambiente local

- GitLab iniciado em `http://gitlab.local:8080`. O container `gitlab-runner` continua parado.
- `git fetch` por SSH falha: a chave não está carregada (`ssh-add ~/.ssh/id_ed25519`). Por HTTP, a
  credencial foi recusada.
- `~/GIT/app_concursos` (branch `feat/16-importar-licenciadora`) tem alterações não commitadas em
  11 arquivos e pastas não rastreadas, como `android/.../focus/`. Não foram tocadas.
