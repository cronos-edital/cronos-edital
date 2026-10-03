# Plano — controle de acesso operacional da licenciadora (issue #19)

Data: 2026-10-03
Status: concluído. Registra o que foi implementado, já com a decisão final de
host único.

## Objetivo

Manter catálogo, assinante e painel administrativo em um único projeto Vercel
(`licenciadora`, alias `https://cronoseditais.vercel.app`), com a fronteira
administrativa dada pelo papel `ADMIN` da aplicação, e trocar a interface do
painel por AdminLTE servido localmente.

## Decisões que substituíram o plano original

O plano inicial previa dois projetos Vercel, `licenciadora` público e
`licenciadora-admin` protegido por Vercel SSO. Isso foi descartado:

- Vercel SSO Protection é aplicada por projeto; no host único bloquearia
  `POST /api/login`, `GET /api/minha-licenca`, `/catalog.json` e os arquivos
  consumidos pelo aplicativo.
- O responsável optou por um único domínio e pela exclusão dos projetos
  excedentes.

Consequência aceita: a chave Ed25519 de emissão existe no mesmo processo que
serve o catálogo público. A proteção passa a ser aplicação (sessão `HttpOnly`,
`SameSite=Strict`, papel verificado no login e em cada rota).

## Tarefas

1. `lib/configuracao_servico.dart`: `SERVICE_MODE=public|admin|combined` com
   validação de `DATABASE_URL`, `ADMIN_EMAIL`, `ADMIN_SENHA` e
   `LICENCA_CHAVE_PRIVADA`; o modo público recusa chave de assinatura.
   Coberto por `test/configuracao_servico_test.dart`.
2. `lib/politica_rotas.dart`: matriz de rota por modo, com `publicResource`,
   `anonymous`, `authenticated(papéis)` e `denied`; `acceptsLoginRole` aceita o
   papel correspondente ao modo. Coberto por `test/politica_rotas_test.dart`.
3. `bin/ferramenta_gerar_licenca.dart`: aplica a política, responde 403 em rota
   negada, recusa login de papel incompatível, garante o administrador inicial
   e instancia o gerador apenas fora do modo público.
4. Frontend: AdminLTE 4.10.0 e Bootstrap 5.3.8 vendorizados em `web/vendor/`
   (`dist/` minificados, sem mapas de origem). O painel foi reescrito na
   estrutura do AdminLTE 4 (`app-wrapper`, `app-header`, `app-sidebar`,
   `app-main`, `app-content-header`, `app-content`, `app-footer`) com menu
   lateral em árvore por papel e navegação por hash, com guarda de papel no
   cliente. CSP com `img-src 'self' data:` e remoção do `@import` de Google
   Fonts. `bin/ferramenta_gerar_licenca.dart` passou a servir `/vendor/**` a
   partir de `web/`, em vez de encaminhar esses caminhos ao repositório de
   editais. Coberto por `test/adminlte_assets_test.dart`.
5. Documentação: `.env.example` e `README.md` com o modo `combined` como
   produção e a regra de não usar SSO Protection no host único.
6. Publicação: projeto único `licenciadora` com `SERVICE_MODE=combined` e
   secrets administrativos; alias público reapontado; `licenciadora-admin`
   removido.

## Verificação executada

- `dart test`: 47 aprovados.
- `dart analyze --fatal-warnings --fatal-infos`: sem problemas.
- `docker build`: imagem construída.
- Execução local com PostgreSQL em TLS e Chrome headless sobre CDP: sidebar de
  250 px com a estrutura do AdminLTE (`app-sidebar`, `sidebar-menu`, `main` com
  `app-content-header` e `app-content`), árvore do menu abrindo com um clique,
  rota correta e item ativo sincronizado em cada navegação, guarda de papel
  impedindo `#/admin/*` para `USUARIO`, cadastro de usuário, registro de
  dispositivo, liberação pelo administrador e leitura da licença emitida.
  113 editais com imagem carregando em ambas as áreas e nenhum erro de rede.
- Produção: alias único, quatro assets em 200, catálogo com 113 editais, CSP sem
  origem externa.

## Riscos residuais

- Sem MFA no painel administrativo; a proteção depende de `ADMIN_SENHA` e da
  sessão.
- Um comprometimento do processo expõe catálogo e chave de emissão juntos; a
  mitigação é rotacionar a chave e a senha.