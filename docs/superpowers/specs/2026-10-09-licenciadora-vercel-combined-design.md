# Licenciadora: painel administrativo e API em Vercel

## Status

Design aprovado pelo operador em 2026-10-09. Substitui a topologia planejada de painel administrativo local em Docker.

## Objetivo

Executar o painel administrativo, a API de assinantes, a emissão de licenças e os recursos públicos no único projeto Vercel `licenciadora`, com URL canônica `https://cronoseditais.vercel.app`. Nenhuma operação administrativa dependerá de um serviço ou banco local.

## Arquitetura

O projeto Vercel continua com Framework Preset `Container`. O processo Dart da licenciadora roda em `SERVICE_MODE=combined` e conecta somente ao PostgreSQL Neon por `DATABASE_URL` com TLS.

O processo único atende:

- catálogo, proxies de arquivos e rotas públicas usadas pelo aplicativo;
- login, sessão, registro de dispositivo e consulta de licença para assinantes;
- painel HTML/CSS/JS e rotas administrativas;
- emissão Ed25519 de licenças, persistida no PostgreSQL compartilhado.

O projeto não usará SQLite, um volume Docker, Docker Compose, host local, Tailscale Serve ou qualquer URL de painel local em produção.

## Configuração Vercel

Production e Preview devem definir explicitamente:

- `SERVICE_MODE=combined`;
- `DATABASE_URL`, apontando ao Neon com TLS;
- `LICENCA_CHAVE_PRIVADA`;
- `ADMIN_EMAIL`;
- `ADMIN_SENHA`.

Esses valores existem somente nos secrets/variáveis de ambiente da Vercel e no cofre autorizado do operador. Eles não podem entrar em Git, imagem, logs, artefatos ou arquivos `.env` enviados no build.

A proteção SSO da Vercel permanece desativada porque o mesmo host atende as APIs usadas pelo aplicativo Android. A proteção do painel é a autenticação da aplicação: cookie de sessão seguro e verificações de papel `ADMIN` em toda rota administrativa. Rotas de assinante permanecem fechadas a administradores quando a política atual assim exigir.

A chave de assinatura passa a viver no mesmo processo exposto pelas rotas públicas. Esse é o risco aceito pela topologia de host único; a mitigação operacional é controle de acesso à Vercel, segredo de alta entropia, autorização por rota e rotação imediata de chave e senha administrativa se houver suspeita de comprometimento.

## Aplicativo Android

O aplicativo usa exclusivamente `https://cronoseditais.vercel.app` para autenticação e licença. A implementação deve localizar e eliminar qualquer URL de serviço administrativo local, IP de Tailscale, `localhost` ou `127.0.0.1` que participe de fluxos de produção.

O APK de release só será gerado após o deploy Vercel da imagem que contém a configuração `combined` e após as verificações externas descritas abaixo. O endpoint e o contrato do aplicativo permanecem compatíveis: cookie `sessao`, Base64URL com padding, `/api/login` e `/api/minha-licenca`, e tokens Ed25519 vinculados ao dispositivo.

## Contêineres locais e dados

O Docker Compose de `/home/henrique/GIT/licenciadora-admin` não é uma superfície de produção e será removido/desativado somente após o corte Vercel verificado. Nenhum contêiner local deve usar SQLite ou atuar como fonte de verdade. Se algum contêiner local futuro precisar de dados da licenciadora, deverá usar a API canônica Vercel; não receberá credenciais de banco nem hospedar cópia do banco.

O PostgreSQL Neon continua como fonte de verdade única. As tabelas existentes (`usuarios`, `dispositivos`, `licencas`, `sessoes`, `configuracoes_site`, `editais` e `notificacoes_editais`) são preservadas. Não haverá recriação, exclusão, exportação ou migração destrutiva de dados durante o corte.

## Sequência de implementação

1. Criar um branch de implementação a partir de `origin/main` atualizado; preservar as alterações locais não relacionadas.
2. Comparar o código da licenciadora do branch alvo com a versão combinada de `main` e restaurar/adaptar a configuração PostgreSQL e `SERVICE_MODE=combined` necessária para o Container Vercel.
3. Atualizar documentação, exemplos e testes para remover instruções de operação local e declarar Vercel + Neon como topologia de produção.
4. Atualizar o cliente Android e seus testes para resolver a URL canônica Vercel, rejeitando hosts locais/alternativos quando houver allowlist de origem.
5. Executar testes Dart da licenciadora, testes Flutter afetados, análise e build Android de release em ambiente compatível com o CI.
6. Configurar os nomes e valores necessários de variáveis da Vercel sem imprimir segredos; fazer deploy de produção e apontar explicitamente os aliases canônicos para o novo deployment.
7. Fazer probes sem credenciais e com credenciais inválidas: catálogo público, `/api/me`, login inválido, painel, rotas administrativas não autenticadas e rotas de assinante. Conferir códigos e corpos contra a política de autorização.
8. Validar uma operação administrativa não destrutiva e a leitura correspondente pelo fluxo de assinante contra o Neon compartilhado.
9. Construir o APK release, inspecionar pacote, versão e assinatura, e entregar o artefato. Não instalar em dispositivo sem confirmação do operador.
10. Parar e remover o container administrativo local sem remover dados; como ele não deve possuir volume de banco, a operação não pode afetar o Neon. Remover Tailscale Serve correspondente depois que o alias Vercel tiver sido comprovado.

## Verificação de aceitação

- `cronoseditais.vercel.app` responde ao catálogo e às APIs do aplicativo sem proteção SSO da plataforma.
- O painel administrativo é servido pela Vercel e exige autenticação administrativa; uma chamada administrativa anônima é recusada sem detalhes operacionais.
- As rotas de assinante continuam funcionando no mesmo host e contrato.
- O deployment Vercel roda em `combined`, com Neon TLS e segredos somente no ambiente Vercel.
- A imagem e o repositório não contêm segredo, banco SQLite, `.env` ou dado persistente local.
- O Android resolve a URL canônica Vercel; testes protegem o endpoint contra regressão para endereço local.
- O APK release é compilado após o deploy verificado.
- O container local do painel e o proxy Tailscale correspondente estão ausentes/desativados somente ao fim da validação.

## Reversão

Manter o deployment de produção anterior até o novo deployment passar todos os probes. Se o novo Container falhar, promover o deployment Vercel anterior e revalidar a URL canônica. Não alterar nem rotacionar a chave Ed25519 durante a reversão, pois isso invalidaria compatibilidade com aplicativos já distribuídos.
