# Migração da licenciadora para Laravel na HostGator

## Resultado esperado

O aplicativo Flutter continua consumindo API HTTPS sem acesso direto ao banco. Uma única aplicação Laravel serve `api.tapiocageek.com.br` e `admin.tapiocageek.com.br`, com rotas e autenticações segregadas por host. O painel administrativo, catálogo e emissão/validação de licenças mantêm os contratos da implementação publicada em `origin/main`. Migrar todas as linhas do PostgreSQL Neon para o MySQL da HostGator; preservar o Neon para rollback. A instalação Laravel 11.57.0/PHP 8.3.35 observada em `tapiocageek.com.br/public/` é apenas o esqueleto, não prova compatibilidade funcional.

## Base e alternativas

Usar o código Dart publicado em `origin/main` como referência de comportamento e testes, não a versão SQLite da branch `feat/16-importar-licenciadora`. Há também uma implementação PHP sem framework no worktree `feat/hostgator-mysql-api` (commit `7256991`), com migração SQL e testes; aproveitá-la como referência para casos e contratos, mas portar para serviços/controllers Laravel, sem copiar endpoints ou SQL sem revisão. Alternativas rejeitadas: dois projetos Laravel independentes (duplicação de configuração e corte); trocar as raízes imediatamente para o Laravel vazio (indisponibilidade); instalar o PHP legado como produto final (contraria a escolha de Laravel).

## Aplicação e contratos

Manter um único `artisan`, `composer.json`, configuração e pool MySQL. Registrar rotas por domínio, preservando métodos, caminhos, corpo, códigos HTTP, cabeçalhos, cookies/tokens e formatos JSON atuais. Inventariar chamadas reais do Flutter e do painel antes de implementar. A API pública não oferece rotas `/api/admin/*`; no host administrativo, `USUARIO` pode entrar e acessar somente as rotas de conta (licença e editais premium), sem permissão às rotas `/api/admin/*`. Reproduzir as políticas de `politica_rotas.dart`, incluindo login/logout/me, licença, editais premium, cota gratuita, notificações de dispositivos, leads e operações administrativas. Servir o painel e seus assets apenas no host admin; recursos públicos de catálogo apenas onde o contrato exigir. Erros retornam respostas seguras, sem stack trace ou segredos.

Sessões legadas, hashes de senha e device hashes exigem teste de interoperabilidade. Se não puderem ser preservados, expirar sessões no corte e exigir novo login, sem redefinir senhas ou permissões silenciosamente. Não introduzir um esquema de autenticação incompatível com o cliente existente.

## Dados

Inventariar o esquema e contagens reais no Neon antes de gerar a versão definitiva do DDL MySQL. O código publicado define `usuarios`, `dispositivos`, `licencas`, `sessoes`, `configuracoes_site`, `editais`, `notificacoes_editais`, `leads_marketing`, `editais_candidatos` e `uso_premium_gratuito`. Migrar PKs/FKs, índices, unicidade, IDs, valores, timestamps UTC, booleanos e collation `utf8mb4`; ajustar auto-increment depois da carga. Validar contagem por tabela, órfãos, unicidade, exemplos não sensíveis e consultas de licença. Não executar migração destrutiva sobre o MySQL de produção sem backup restaurável e validação em staging. Configurar apenas o usuário MySQL de menor privilégio necessário; não abrir acesso externo ao banco.

## Segurança e implantação

Manter o projeto Laravel, `.env`, storage e chave privada Ed25519 fora de qualquer document root; somente `public/` é servido pelo Apache. Não versionar `.env`, credenciais, seed privada, dump ou dados de usuários. A chave pública embutida no Flutter tem de corresponder à chave de assinatura; não rotacionar uma chave potencialmente exposta sem estratégia explícita para licenças já emitidas. Configurar `APP_ENV=production`, `APP_DEBUG=false`, HTTPS e cookies seguros com domínio/escopo adequados; autorizar CORS somente se o cliente web precisar. Verificar no host PHP 8.3, extensões do Laravel, Composer/SSH, permissões de `storage`/`bootstrap/cache`, cron e capacidade de apontar ambos os subdomínios para o mesmo `public/`. A raiz atual de `api.` é `/cronos_api/public`; a de `admin.` é `/cronos_admin/public`. Não alterar nenhuma antes do teste de staging.

`https://tapiocageek.com.br/` atualmente redireciona para `/public/` e mostra a página padrão Laravel; remover essa exposição/redirect improvisado somente com plano seguro para o domínio principal, que pode hospedar conteúdo não relacionado. O Laravel de produção não deve depender de `/public` na URL.

## Verificação e corte

Criar testes automatizados Laravel para política por host/papel, compatibilidade dos endpoints consumidos pelo Flutter, emissão e verificação Ed25519 no dispositivo, notificações, catálogo, painel e erros. Executar em ambiente isolado com banco de teste e fixtures, mais smoke test HTTPS nos dois hosts antes/depois do corte. Backups lógicos Neon/MySQL devem ter restauração testada. Congelar escritas, copiar delta, reconferir contagens/integridade, apontar os dois hosts para o mesmo `public/`, validar fluxos de login, licença e catálogo, e monitorar logs. Reverter roots e tráfego para serviço anterior e restaurar estado coerente se falhar; manter Neon intacto até aprovação explícita pós-corte.

## Limites e dependências

Não presumir acesso ao Neon a partir da existência de tabelas no cPanel, nem publicar código incompleto. Não modificar os worktrees com alterações locais do usuário. O plano de implementação precisa separar inventário/contratos, aplicação Laravel, staging/migração de dados, implantação e corte. Antes do corte são necessários acesso seguro somente leitura ao Neon, backup restaurável e testes reais de compatibilidade; sem esses itens, a implementação pode avançar localmente, mas a troca de produção fica bloqueada.
