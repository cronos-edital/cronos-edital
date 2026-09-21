# Relatório de Auditoria Técnica — Cronos Edital

**Projeto:** Cronos Edital (`tracker_editais`)  
**Branch analisada:** `main`  
**Commit analisado:** `b1e2bd4`  
**Stack:** Flutter/Dart multiplataforma  
**Persistência:** SQLite com `sqflite` e camada de compatibilidade `AppStorage`  
**Plataformas:** Android, iOS, web, Linux, macOS e Windows  
**Tipo de auditoria:** análise estática, revisão de histórico, segurança, arquitetura, qualidade mobile e testes  

> Esta auditoria foi realizada sem alteração intencional no código da aplicação. O objetivo é registrar o estado técnico atual, os riscos encontrados e um plano de evolução priorizado.

---

## 1. Resumo executivo

O projeto está funcional e possui diversas correções importantes recentes, principalmente:

- Migração gradual de dados de SharedPreferences para SQLite;
- Operações transacionais e uso de `batch`;
- Deduplicação de registros;
- Otimização parcial da escrita em `domain_records`;
- Tratamento mais consistente de exceções;
- Testes de regressão;
- Pipeline inicial de CI;
- Correção do Gradle Wrapper para usar a distribuição oficial;
- Atualização do branding para Cronos Edital.

Apesar disso, existem dois riscos prioritários antes de uma distribuição comercial ampla:

1. **Sincronização LAN sem TLS nem autenticação**;
2. **Build release Android assinado com chave de debug**.

O primeiro risco permite interceptação e possível injeção de dados na rede local. O segundo impede considerar o APK gerado como artefato apropriado para publicação ou distribuição segura.

Também existem riscos relevantes na arquitetura de sincronização, na importação de arquivos, na confiança do catálogo premium, na consistência do cache local, na ausência de validação de schema e na cobertura limitada de testes.

### Classificação geral

| Área | Classificação |
|---|---|
| Sincronização de rede | Crítica |
| Processo de release Android | Crítica |
| Integridade dos dados | Alta |
| Licenciamento client-side | Alta, dependendo do modelo comercial |
| Importação de arquivos | Média/Alta |
| Manutenibilidade | Alta necessidade de melhoria |
| Qualidade atual | Aceitável para desenvolvimento; insuficiente para produção madura |
| Testes | Verdes, porém limitados em cenários críticos |

---

## 2. Escopo e validações realizadas

Foram analisados:

- Código de produção em `lib/`;
- Testes em `test/` e arquivos de teste encontrados em `lib/`;
- Android, iOS, web e configurações multiplataforma;
- SQLite, migrações e cache local;
- Sincronização LAN;
- Licenciamento;
- Importação Anki e conteúdo premium;
- Workflows de CI/CD;
- Dependências Flutter/Dart;
- Histórico dos commits recentes;
- Higiene do repositório.

### Indicadores observados

- Aproximadamente **17.705 linhas Dart**;
- **56 arquivos Dart de produção**;
- **8 arquivos de teste em `test/`**;
- **2 arquivos de teste indevidamente localizados dentro de `lib/`**;
- **22 testes aprovados** em `flutter test`;
- **24 issues** reportados por `flutter analyze`;
- APK Android release compilado com aproximadamente **58,3 MB**;
- `git diff --check` sem problemas;
- Repositório sem alterações pendentes ao final da auditoria.

---

## 3. Entendimento da arquitetura atual

A aplicação segue uma arquitetura flat/MVC simplificada:

- Widgets e telas em `lib/telas/`;
- Algumas telas antigas diretamente na raiz de `lib/`;
- Serviços estáticos em `lib/servicos/`;
- Persistência em `lib/db/`;
- Estado principalmente controlado com `setState`;
- Navegação concentrada nas próprias telas;
- Dados lidos como listas JSON;
- SQLite usado para tabelas principais e coleções de domínio;
- SharedPreferences ainda usado para preferências simples e cache.

### Componentes principais

#### `lib/main.dart`

- Inicializa o armazenamento;
- Carrega o tema;
- Executa o portão de licença;
- Abre a tela inicial.

#### `lib/db/database_helper.dart`

- Singleton SQLite;
- Banco atualmente na versão 6;
- Migrações versionadas;
- Tabelas de concursos, matérias, sessões, configurações e registros de domínio.

#### `lib/db/app_storage.dart`

- Camada de compatibilidade entre SharedPreferences e SQLite;
- Mantém cache JSON em memória;
- Serializa algumas escritas por uma fila interna.

#### `lib/servicos/sincronizacao_service.dart`

- Sincronização entre celular e computador pela rede local;
- Envia dados do domínio do usuário;
- Faz merge por ID;
- Persiste os dados recebidos localmente.

#### `lib/servicos/licenca_service.dart`

- Fingerprint do dispositivo;
- Assinatura Ed25519;
- Código de licença persistido no SQLite.

#### `lib/telas/tela_editais_premium.dart`

- Baixa catálogo remoto;
- Baixa arquivos JSON de editais;
- Importa concursos, matérias, tópicos e subtópicos.

---

## 4. Ajustes realizados nos últimos commits

### `b1e2bd4` — `fix: usa distribuição oficial do Gradle no CI`

Substituiu um caminho local:

```text
file:///home/henrique/Downloads/gradle-9.1.0-all.zip
```

por uma distribuição oficial:

```text
https://services.gradle.org/distributions/gradle-9.1.0-all.zip
```

#### Avaliação

- Correção importante de portabilidade;
- O CI deixou de depender de um arquivo existente apenas na máquina de desenvolvimento;
- Recomenda-se validar o checksum da distribuição do Gradle em ambientes de build sensíveis.

### `05b4861` — `ci: adiciona pipeline de qualidade Flutter`

Adicionou:

- Workflow para pull requests e push na branch principal;
- `flutter analyze`;
- Testes com cobertura;
- Verificação de formatação;
- Build do APK Android;
- Upload de artefato.

#### Pontos positivos

- O CI passou a validar automaticamente o projeto;
- Há controle de concorrência;
- As permissões do GitHub Actions estão limitadas a `contents: read`;
- O build possui timeout;
- O APK gerado é preservado por tempo limitado.

#### Pontos de melhoria

- `flutter analyze` utiliza `--no-fatal-warnings --no-fatal-infos`, permitindo que problemas continuem passando;
- Não há build iOS, web ou desktop no CI;
- Não há análise automatizada de vulnerabilidades de dependências;
- Actions são referenciadas por tags, como `@v5` e `@v2`, em vez de SHA imutável;
- Não há validação da assinatura do APK;
- Não há verificação automatizada do tamanho do APK;
- Não há testes de integração;
- Não há publicação controlada em releases ou lojas.

### `1012da8` — `chore: atualiza nome exibido no iOS`

Atualizou o nome visual no `Info.plist` para `Cronos Edital`.

Naquele momento, o Bundle Identifier ainda permanecia no identificador legado. A migração posterior consolidou `com.cronosedital.app` como identificador oficial; o impacto em identidade de instalação e dados está documentado em `DOCS/APP_ID_MIGRATION.md`.

### `cd77bb8` — `chore: atualiza manifesto web`

Atualizou o nome e a descrição do PWA.

### `4966563` — `chore: atualiza branding web para Cronos Edital`

Atualizou:

- Título da página;
- Meta description;
- Nome usado como aplicativo web;
- Nome exibido no iOS web app.

### `628d57a` — `chore: atualiza nome do app Android para Cronos Edital`

Atualizou o label Android para `Cronos Edital`.

### `02a8345` — `test: atualiza widget raiz para Cronos Edital`

Atualizou o teste do widget inicial para refletir o novo nome/classe do aplicativo.

### `5d12465` — `docs: reescreve README do Cronos Edital`

Atualizou a documentação para o novo branding.

Recomenda-se documentar explicitamente no README:

- O estado de segurança da sincronização;
- O processo de assinatura de release;
- As limitações do licenciamento client-side;
- O estado atual das plataformas suportadas.

### `d9c1ff0` — `chore: atualiza identidade visual para Cronos Edital`

Atualizou tema e identidade visual.

### `663ec96` — `refactor: simplifica bootstrap do Cronos Edital`

Alterações principais:

- `main()` passou a retornar `Future<void>`;
- A inicialização foi separada em `_inicializarAplicacao`;
- O portão de licença passou a usar `FutureBuilder`;
- O fluxo de inicialização ficou mais linear.

A estrutura ficou mais legível. Entretanto, a liberação da aplicação continua sendo inteiramente client-side.

### `fe1aae9` — `FIX-012`

Foi uma das alterações estruturais mais significativas recentes, incluindo:

- Modularização parcial da tela inicial;
- Extração de widgets;
- Ajustes em controllers;
- Extração de cards e componentes de UI;
- Ajustes de testes;
- Melhorias na formatação de tempo;
- Redução do tamanho de algumas telas.

Apesar da redução, ainda existem telas grandes, como:

- `tela_inicial.dart`;
- `tela_editais_premium.dart`;
- `tela_flashcards.dart`;
- `cronometro_screen.dart`;
- `tela_biblioteca.dart`.

### `4d9c5eb` — `Pontos de melhoria feitos`

Incluiu ou documentou:

- Otimização incremental de `domain_records`;
- Teste para impedir artefatos de build versionados;
- Ajustes de dependências;
- Documentação técnica;
- Remoção de arquivos ou plugins desnecessários.

### `9979485` — `Ajustes de blocos catch`

Incluiu:

- Criação de `logErroTratado`;
- Aplicação de logs em blocos `catch`;
- Mensagens de erro mais amigáveis;
- Redução de falhas silenciosas.

A melhoria é válida, mas ainda é necessário diferenciar erros recuperáveis de erros que devem interromper a operação. Em alguns pontos, qualquer exceção é convertida em lista vazia ou mensagem genérica, escondendo possível corrupção de dados.

### `ee79831` — `Ajuste da dupla verdade entre SQLite e SharedPreferences`

Iniciou a migração para reduzir a existência simultânea dos mesmos dados em:

- SharedPreferences;
- SQLite;
- Cache em memória.

A direção é correta, mas ainda existem três camadas coexistindo, criando risco de inconsistência.

### `e2dfda0` — `Correção base de dados duplicados`

Incluiu:

- Deduplicação;
- Ajustes na persistência;
- Alterações em serviços que leem listas JSON;
- Compatibilidade com nomes antigos.

A deduplicação deve ser acompanhada por backup, log do que foi removido e possibilidade de restauração, pois nomes iguais podem representar entidades legítimas diferentes.

---

## 5. Vulnerabilidades críticas

## 5.1. Sincronização LAN sem TLS e sem autenticação

**Severidade: Crítica**  
**Arquivo:** `lib/servicos/sincronizacao_service.dart:109`

A aplicação utiliza uma URL no formato:

```text
http://$ip:27703/api/sync
```

A requisição envia apenas `Content-Type: application/json`. Não existe:

- Token de autenticação;
- Pareamento entre dispositivos;
- Assinatura da mensagem;
- Certificado;
- TLS;
- Challenge-response;
- Identificação confiável do computador;
- Proteção contra replay;
- Validação de origem.

### Impactos possíveis

- Interceptação de dados na rede local;
- Roubo de informações de estudo;
- Injeção de concursos e matérias;
- Alteração de flashcards;
- Alteração de sessões de estudo;
- Corrupção do histórico;
- Resposta falsa de sincronização;
- Exclusão indireta de dados;
- Marcação indevida de sessões como sincronizadas.

Qualquer dispositivo na mesma rede pode tentar responder na porta utilizada pelo serviço.

### Recomendação

1. Remover HTTP puro;
2. Utilizar HTTPS com certificado criado no primeiro pareamento;
3. Criar token aleatório por instalação;
4. Exigir confirmação explícita no computador e no celular;
5. Associar o dispositivo móvel ao computador através de código de pareamento;
6. Assinar o payload ou cada operação;
7. Incluir nonce, timestamp e identificador de sessão;
8. Rejeitar respostas sem validação criptográfica;
9. Limitar o endpoint à interface de rede local;
10. Não confiar apenas no fato de o IP ser privado.

### Modelo de pareamento sugerido

1. O PC inicia o servidor local;
2. O PC exibe um código de pareamento ou QR Code;
3. O celular escaneia o código;
4. Ambos trocam chaves públicas;
5. É criado certificado ou chave simétrica específica para os dois dispositivos;
6. Toda sincronização utiliza transporte cifrado e payload autenticado;
7. O usuário pode revogar dispositivos pareados.

---

## 5.2. `usesCleartextTraffic="true"`

**Severidade: Alta/Crítica**  
**Arquivo:** `android/app/src/main/AndroidManifest.xml`

A aplicação possui configuração para permitir tráfego HTTP sem criptografia.

### Riscos

- Comunicação sem TLS;
- Interceptação por dispositivos na rede;
- Impacto potencial em futuras integrações;
- Configuração ampla demais para uma funcionalidade específica.

### Recomendação

- Remover a configuração quando a sincronização utilizar HTTPS;
- Se houver uma exceção temporária, utilizar Network Security Config restritiva;
- Não habilitar cleartext globalmente;
- Criar teste que falhe caso cleartext seja reintroduzido.

---

## 5.3. Build release assinado com chave de debug

**Severidade: Crítica**  
**Arquivo:** `android/app/build.gradle.kts`

O build release utiliza:

```kotlin
signingConfig = signingConfigs.getByName("debug")
```

O APK é chamado de release, mas é assinado com credencial de debug.

### Consequências

- Não é adequado para publicação na Play Store;
- Não existe cadeia segura de release;
- Qualquer ambiente de desenvolvimento pode gerar artefatos com identidade de debug;
- Não existe separação entre build de teste e build de distribuição;
- A chave privada de publicação não está integrada ao processo de release.

### Recomendação

- Criar assinatura release real;
- Manter o keystore fora do repositório;
- Injetar credenciais através de GitHub Secrets, OIDC ou serviço de assinatura;
- Validar no CI que o build de produção nunca usa `signingConfigs.debug`;
- Gerar AAB para a Play Store;
- Publicar checksum dos artefatos;
- Separar variantes `debug`, `profile`, `staging` e `release`.

---

## 5.4. Licença totalmente validada no cliente

**Severidade: Alta, dependendo do modelo comercial**  
**Arquivos:** `lib/main.dart` e `lib/servicos/licenca_service.dart`

A validação Ed25519 está correta do ponto de vista criptográfico:

- A chave privada não está no app;
- O código de licença é assinado;
- A assinatura é revalidada;
- A flag booleana salva não é usada como única fonte de confiança.

A limitação é estrutural: o enforcement ocorre completamente no dispositivo. O binário pode ser modificado, o método de validação pode ser alterado e o fluxo de liberação pode ser interceptado.

### Recomendação

- Para licenças de baixo risco, manter o modelo atual com ofuscação e detecção básica de adulteração;
- Para cobrança recorrente ou conteúdo de alto valor, usar validação periódica em servidor;
- Avaliar Play Integrity no Android;
- Avaliar App Attest/DeviceCheck no iOS;
- Não considerar a licença client-side como proteção antifraude absoluta.

---

## 5.5. Catálogo premium remoto sem assinatura de conteúdo

**Severidade: Alta**  
**Arquivo:** `lib/telas/tela_editais_premium.dart`

O catálogo é baixado de um JSON hospedado em `raw.githubusercontent.com`. O conteúdo remoto define:

- IDs;
- Informações de editais;
- Imagens;
- URLs dos arquivos de importação.

### Problemas

- O catálogo não é assinado;
- O app confia na integridade do repositório e da conta que o publica;
- URLs de arquivos podem apontar para hosts externos;
- O código aceita URLs HTTPS arbitrárias;
- Não há validação de hash do arquivo baixado;
- Não há garantia de que o arquivo corresponde ao catálogo.

### Recomendação

- Assinar o catálogo com chave pública embutida;
- Validar hash SHA-256 dos arquivos;
- Permitir downloads apenas de hosts aprovados;
- Recusar HTTP em produção;
- Validar tamanho máximo da resposta;
- Validar schema do JSON;
- Registrar versão e hash do conteúdo instalado.

---

## 5.6. Importação `.apkg` sem limite de tamanho ou proteção contra Zip Bomb

**Severidade: Média/Alta**  
**Arquivo:** `lib/anki_import.dart`

O código utiliza `ZipDecoder().decodeBytes(bytes)` e decodifica o arquivo integralmente em memória.

Não existem limites explícitos para:

- Tamanho do arquivo comprimido;
- Tamanho total descompactado;
- Quantidade de arquivos;
- Quantidade de notas;
- Tamanho de campos;
- Complexidade do conteúdo.

### Riscos

- Consumo excessivo de memória;
- Travamento do app;
- ANR no Android;
- Falha por falta de memória;
- Abuso por arquivo malformado.

### Recomendação

- Limitar o tamanho da entrada;
- Limitar o tamanho descompactado;
- Limitar número máximo de cards;
- Validar entries antes de extrair;
- Validar nomes e tamanhos dos arquivos internos;
- Mostrar progresso ao usuário;
- Processar a importação fora do fluxo principal quando possível.

---

## 6. Riscos de integridade e perda de dados

### 6.1. Sincronização aceita dados remotos sem schema rígido

A sincronização verifica principalmente sucesso HTTP e a presença de `ok` e `data`.

Não valida rigorosamente:

- Tipo de `data`;
- Tipo de cada coleção;
- Campos obrigatórios;
- Tipos dos campos;
- Tamanho das listas;
- Limites de texto;
- IDs duplicados;
- Relações entre entidades.

### Recomendação

- Criar validação formal do schema;
- Definir limites por coleção;
- Rejeitar o payload inteiro se houver inconsistência estrutural;
- Validar relações antes de persistir;
- Versionar o protocolo de sincronização.

### 6.2. Merge por ID sem política de conflito

Quando local e remoto possuem o mesmo ID, o registro remoto substitui o local.

Não há:

- Timestamp de última alteração;
- Versionamento;
- Campo de origem;
- Detecção de conflito;
- Resolução baseada em versão;
- Lixeira ou recuperação;
- Histórico de alterações.

### Recomendação

- Adicionar `updatedAt`;
- Adicionar versão por registro ou coleção;
- Documentar política `last-write-wins`, caso seja adotada;
- Mostrar conflitos importantes ao usuário;
- Manter backup local antes da sincronização.

### 6.3. Operações destrutivas em tabelas principais

A sincronização possui operações que apagam e reinserem dados, incluindo concursos, matérias e sessões.

### Riscos

- Payload vazio pode apagar dados locais;
- Falhas parciais podem deixar o banco inconsistente;
- Dados ausentes no remoto podem desaparecer;
- Um servidor comprometido pode causar perda de dados.

### Recomendação

- Usar sincronização incremental;
- Aplicar upsert por ID;
- Deletar somente registros explicitamente marcados como removidos;
- Criar backup antes da sincronização;
- Rejeitar payloads inesperadamente vazios;
- Usar transação única para entidades relacionadas.

### 6.4. Sessões marcadas como sincronizadas após resposta genérica

O app pode marcar IDs pendentes como sincronizados após resposta HTTP válida, sem confirmação individual de quais registros foram processados.

### Recomendação

- O servidor deve retornar IDs aceitos e rejeitados;
- Marcar apenas IDs confirmados;
- Manter a fila local até confirmação individual;
- Implementar retry idempotente.

### 6.5. Cache em memória potencialmente inconsistente com SQLite

Alguns fluxos gravam diretamente nas tabelas principais através de `DatabaseHelper`, mas podem não atualizar imediatamente o cache da instância de `AppStorage`.

### Recomendação

- Atualizar o cache após qualquer alteração nas tabelas principais;
- Concentrar persistência em uma API única;
- Evitar que serviços escrevam diretamente em SQLite e cache de forma independente.

### 6.6. Ausência de foreign keys

As tabelas possuem IDs relacionais, mas não há evidência de uso consistente de `PRAGMA foreign_keys = ON` ou constraints de chave estrangeira.

### Riscos

- Registros órfãos;
- Sessões apontando para concursos inexistentes;
- Tópicos sem matérias;
- Subtópicos sem tópicos;
- Inconsistências após falhas ou importações parciais.

### Recomendação

- Avaliar introdução gradual de foreign keys;
- Caso a compatibilidade impeça, criar validação de integridade automatizada;
- Criar rotina de diagnóstico e reparo de registros órfãos.

---

## 7. Banco de dados e persistência

### Pontos positivos

- Singleton `DatabaseHelper.instance`;
- Migrações versionadas;
- Banco na versão 6;
- Índices para sessões;
- Transações em operações de lote;
- Uso de `batch.commit`;
- Queries parametrizadas;
- Tabela `app_settings`;
- Tabela `domain_records`;
- Otimização incremental de escrita.

### 7.1. Migrações sem testes completos de versões anteriores

As migrações existem, mas os testes não demonstram criação de bancos reais em todas as versões antigas e atualização sequencial até a versão atual.

### Recomendação

- Criar fixtures SQLite para versões 1, 2, 3, 4 e 5;
- Testar upgrade até a versão 6;
- Validar dados antes e depois da migração;
- Testar migração interrompida.

### 7.2. Leitura de `domain_records` ainda é custosa

A escrita foi otimizada, mas:

- Coleções inteiras são carregadas no startup;
- O cache mantém JSON serializado;
- Vários consumidores fazem `jsonDecode` novamente;
- Não há paginação;
- Coleções grandes podem consumir memória significativa.

### Recomendação

- Criar leitura tipada por coleção;
- Paginar flashcards, logs e questões;
- Evitar serialização e desserialização repetidas;
- Consultar registros filtrados diretamente no SQLite;
- Criar índices para campos pesquisados.

### 7.3. Deduplicação pode remover dados legítimos

A deduplicação utiliza combinações de IDs e nomes normalizados. Dois tópicos com o mesmo nome na mesma matéria podem ser entidades legítimas diferentes.

### Recomendação

- Priorizar IDs estáveis;
- Usar chave composta de origem e ID;
- Usar nome apenas como fallback explícito;
- Registrar itens removidos;
- Oferecer restauração ou backup antes da limpeza.

### 7.4. JSON corrompido tratado como coleção vazia

Em alguns pontos, JSON inválido é tratado como lista vazia.

### Riscos

- Dados podem ser descartados silenciosamente;
- Corrupção local pode ser interpretada como ausência de dados;
- Uma operação posterior pode sobrescrever o conteúdo corrompido.

### Recomendação

- Fazer backup do valor original;
- Registrar a chave afetada;
- Evitar sobrescrever automaticamente conteúdo inválido;
- Criar fluxo de recuperação/exportação.

---

## 8. Importação e conteúdo externo

A importação premium possui bons pontos:

- Validação de tipos básicos;
- Uso de transação para concurso e matérias;
- Normalização de datas;
- Remoção de HTML de campos Anki;
- Fechamento do banco temporário em `finally`;
- Remoção do arquivo temporário.

### Pontos de melhoria

- Limite de tamanho inexistente;
- Validação incompleta de campos obrigatórios;
- Ausência de limite de comprimento de textos;
- Possibilidade de colisão de IDs;
- Ausência de assinatura e hash;
- Catálogo remoto como fonte única de confiança;
- Ausência de versão formal do formato;
- Persistência parcialmente distribuída entre coleções e tabelas;
- Possibilidade de estado parcial caso uma etapa falhe.

### Recomendação

1. Validar todo o pacote antes da persistência;
2. Montar um objeto de importação validado;
3. Persistir as entidades em uma transação lógica única;
4. Restaurar o estado anterior em caso de falha;
5. Usar IDs namespaceados por catálogo e edição;
6. Validar limites de tamanho e quantidade;
7. Validar hash e origem do arquivo.

---

## 9. Android, iOS e distribuição

## 9.1. Android

### Pontos positivos

- Permissão `INTERNET` explícita;
- `android:exported="true"` configurado;
- Java/Kotlin 17;
- Gradle Wrapper com distribuição oficial;
- Arquivos de chave ignorados pelo Git;
- APK Android compilável.

### Problemas

1. Release usa assinatura debug;
2. Cleartext traffic habilitado;
3. Não há política explícita de backup de dados;
4. Não há evidência de configuração de proteção contra backup de banco/licença;
5. Não há validação automatizada das propriedades de segurança do APK final;
6. Não há configuração de shrinking/obfuscation para release;
7. Não há auditoria de dependências transitivas vulneráveis;
8. O pipeline produz APK, não AAB para a Play Store.

### Recomendações

- Configurar assinatura release;
- Avaliar `android:allowBackup` e regras de backup;
- Configurar R8/minification após validar plugins;
- Usar Play Integrity para licença online;
- Gerar SBOM ou relatório de dependências;
- Adicionar inspeção automatizada do manifesto e APK.

## 9.2. iOS

A análise de build iOS não foi executada no ambiente Linux.

### Pontos de melhoria

- Criar pipeline iOS;
- Validar signing e provisioning;
- Criar archive de produção;
- Revisar declarações de privacidade;
- Validar o comportamento de `identifierForVendor` usado no fingerprint;
- Revisar backup do iCloud para dados locais sensíveis;
- Adicionar testes em dispositivo real.

## 9.3. Web

### Pontos positivos

- Manifesto atualizado;
- Título e descrição atualizados;
- PWA configurado como standalone.

### Pontos de melhoria

- Persistência web possui comportamento diferente do SQLite nativo;
- Licença client-side é especialmente frágil no navegador;
- Catálogo remoto depende de disponibilidade, CORS e integridade do GitHub;
- Não há Content Security Policy explícita;
- Não há política de security headers no servidor;
- Não há teste automatizado de build e carregamento web.

---

## 10. Qualidade do código

O `flutter analyze` encontrou 24 issues, principalmente:

- Uso de `BuildContext` após gaps assíncronos;
- Importação de `flutter_test` em arquivos dentro de `lib`;
- Campos não utilizados;
- Código morto;
- APIs deprecated de `Radio`;
- Tipos privados expostos em APIs públicas;
- Uso intenso de `setState` em telas grandes.

### 10.1. `BuildContext` após operações assíncronas

Arquivos citados pelo analyzer incluem:

- `lib/cronometro_screen.dart:341`;
- `lib/telas/tela_biblioteca.dart`;
- `lib/telas/tela_cronograma.dart`;
- `lib/telas/tela_inicial.dart`.

### Riscos

- A tela pode ter sido desmontada durante o `await`;
- Pode ocorrer exceção ou tentativa de atualizar uma árvore inválida;
- Guards existentes podem não proteger todos os usos do contexto.

### Recomendação

- Usar `if (!mounted) return` imediatamente após cada `await`;
- Evitar guardar `BuildContext` em callbacks assíncronos;
- Utilizar `ScaffoldMessenger` ou navegação somente após validar o State.

### 10.2. Testes dentro de `lib`

Arquivos identificados:

- `lib/servicos/recursos_service_test.dart`;
- `lib/telas/tela_biblioteca_test.dart`.

### Problemas

- Testes podem ser analisados como código de produção;
- `flutter_test` não deve ser dependência de runtime;
- A estrutura do projeto fica confusa;
- O CI pode não bloquear o problema porque o analyzer não é fatal.

### Recomendação

Mover os arquivos para `test/`.

### 10.3. Campos não utilizados

Exemplos:

- `_log` em `tela_flashcards.dart`;
- `_carregandoRecursos` em `tela_materia.dart`.

Isso indica estado incompleto ou lógica removida parcialmente.

### 10.4. Código morto

Foi identificado código morto em `lib/telas/tela_materias_agrupadas.dart`.

### 10.5. APIs deprecated

O uso de `groupValue` e `onChanged` em `Radio` precisa migrar para a API atual, como `RadioGroup`, antes que a API antiga seja removida.

---

## 11. Arquitetura e manutenibilidade

As telas concentram responsabilidades de:

- Layout;
- Estado;
- Persistência;
- Navegação;
- Regras de negócio;
- Importação;
- Tratamento de erro;
- Formatação;
- Ciclo de vida;
- Estatísticas.

Isso aumenta:

- Custo de manutenção;
- Probabilidade de regressão;
- Dificuldade de testes;
- Risco de chamadas após `dispose`;
- Acoplamento entre UI e banco;
- Tempo necessário para compreender cada fluxo.

### Evolução recomendada

Não é necessário migrar imediatamente para uma arquitetura complexa.

1. Manter `setState` no curto prazo;
2. Extrair widgets puros;
3. Extrair operações assíncronas para controllers existentes;
4. Criar modelos tipados para dados importantes;
5. Centralizar comandos de persistência;
6. Separar estados de carregamento, sucesso e erro;
7. Usar `ValueNotifier` ou controllers simples em fluxos isolados;
8. Avaliar outro gerenciador de estado apenas se a complexidade justificar.

### Ordem sugerida de modularização

1. `tela_inicial.dart`;
2. `tela_editais_premium.dart`;
3. `tela_flashcards.dart`;
4. `cronometro_screen.dart`;
5. `tela_biblioteca.dart`;
6. `tela_materia.dart`.

---

## 12. Performance

### Riscos identificados

- Coleções inteiras carregadas no startup;
- JSON reprocessado diversas vezes;
- Listas inteiras filtradas em memória;
- Cards grandes construídos em uma única árvore;
- Importação de arquivos integralmente em memória;
- Download sem limite explícito;
- Operações potencialmente pesadas próximas ao ciclo de UI;
- Tela inicial com grande quantidade de dados e widgets.

### Melhorias recomendadas

- Paginar flashcards, questões, sessões e logs;
- Usar consultas SQLite filtradas;
- Evitar `jsonEncode`/`jsonDecode` repetidos;
- Usar `ListView.builder` e `SliverList` em coleções grandes;
- Reduzir trabalho dentro de `build`;
- Cachear estatísticas;
- Aplicar debounce na busca de editais premium;
- Exibir progresso em importações;
- Medir tempo de startup;
- Medir rendering no profile mode;
- Testar dispositivos com pouca memória.

O APK possui aproximadamente 58,3 MB. O tamanho não é necessariamente impeditivo, mas deve ser monitorado em cada release.

---

## 13. UX e acessibilidade

### Pontos positivos

- Mensagens amigáveis para erros de rede;
- Feedback por SnackBar;
- Tela de carregamento;
- Tema claro e escuro;
- Fluxo de licença separado;
- Confirmação ao sair do cronômetro com tempo não salvo;
- Uso de `SafeArea` em telas importantes.

### 13.1. Uso de `GestureDetector` em controles

Existem controles baseados em `GestureDetector`, especialmente em fluxos de cronômetro.

### Riscos

- Menor suporte semântico para leitores de tela;
- Menor suporte a foco de teclado;
- Ausência de estados padrão de botão;
- Áreas de toque dependentes de implementação manual.

### Recomendação

- Preferir `IconButton`, `FilledButton`, `OutlinedButton` ou `Semantics`;
- Adicionar `Tooltip`;
- Garantir área de toque mínima de aproximadamente 48x48 dp;
- Testar teclado e leitores de tela.

### 13.2. Falta de testes de acessibilidade

Não foram encontrados testes sistemáticos para:

- Semantics tree;
- Leitor de tela;
- Contraste;
- Fonte ampliada;
- Estados vazios;
- Navegação por teclado;
- Orientação landscape.

### 13.3. Layout responsivo

É necessário testar:

- Celulares Android pequenos;
- Fontes ampliadas;
- Tablets;
- Landscape;
- Web estreita;
- Desktop;
- Split screen.

### 13.4. Internacionalização

Os textos estão diretamente codificados em português. Recomenda-se preparar uma camada de localização antes do crescimento do produto.

---

## 14. Testes

### Resultado atual

- `flutter test`: **22 testes aprovados**.

### Coberturas positivas

- Inicialização do app;
- Formatação de duração;
- Compatibilidade de rebrand;
- Migração/persistência básica;
- Deduplicação;
- Escrita incremental de `domain_records`;
- Importação transacional básica;
- Permissão INTERNET;
- Atalho de simulados.

### Limitações

- Não há testes de integração reais;
- Não há testes da sincronização LAN;
- Não há testes de payload malformado;
- Não há testes de conflitos local/remoto;
- Não há testes de perda de conexão durante sincronização;
- Não há testes de migração de todas as versões;
- Não há testes de Zip Bomb;
- Não há testes de limite de tamanho;
- Não há testes completos de licença válida, expirada e adulterada;
- Não há testes de alteração de payload;
- Não há testes completos de lifecycle;
- Não há testes de acessibilidade;
- Não há testes de build Android, iOS e web;
- Não há testes de restauração após falha parcial;
- Existem testes dentro de `lib`.

### Testes prioritários

- Sincronização sem resposta;
- Sincronização com resposta inválida;
- Sincronização com coleção vazia inesperada;
- Conflito de IDs;
- Falha após apagar tabelas;
- Sessão rejeitada pelo servidor;
- Importação de JSON gigante;
- Importação de `.apkg` inválido;
- Licença expirada;
- Licença adulterada;
- Alteração do relógio do dispositivo;
- Cache corrompido;
- Migração da versão 1 até 6;
- Tela desmontada durante `await`;
- Acessibilidade dos botões do cronômetro.

---

## 15. Dependências

O comando `flutter pub outdated --no-transitive` identificou:

| Dependência | Atual | Resolvível/última observada | Avaliação |
|---|---:|---:|---|
| `sqflite` | 2.4.3 | 2.4.4 | Atualização patch recomendada após testes |
| `sqflite_common_ffi` | 2.4.2+1 | 2.4.3 | Atualização patch recomendada após testes |
| `device_info_plus` | 11.5.0 | 13.2.0 | Atualização major; exige validação do fingerprint |
| `open_file` | 3.5.11 | 4.0.0 | Atualização major; validar APIs nativas |
| `package_info_plus` | 8.3.1 | 10.2.1 | Atualização major; validar Android/iOS |

### Recomendação

- Atualizar dependências em branch separada;
- Executar testes completos;
- Fazer build Android release;
- Validar Android antigo;
- Validar iOS;
- Conferir alterações no fingerprint da licença;
- Revisar o `pubspec.lock`;
- Adicionar auditoria periódica de dependências.

O build também indicou que plugins ainda utilizam o Kotlin Gradle Plugin em uma forma que poderá exigir migração futura para Built-in Kotlin.

---

## 16. Documentação e higiene do repositório

No estado analisado, foram identificados como lixo versionado:

- `login.asp`;
- `romfile`;
- `teste.txt`.

Esses arquivos foram removidos nesta correção por não terem relação com o aplicativo. A busca no repositório não encontrou equivalentes adicionais, e o CI passou a bloquear a reintrodução desses nomes na raiz.

### Medidas aplicadas

- Regras específicas adicionadas ao `.gitignore`;
- Check estrutural adicionado ao CI;
- `ANALISE_PROJETO.md` atualizado para registrar a resolução.

A documentação deve refletir:

- Novo nome Cronos Edital;
- Estado atual das telas após modularização;
- Estado real da sincronização insegura;
- Uso atual de SQLite;
- Assinatura debug no release;
- Dependências atuais;
- Testes existentes;
- Itens ainda não resolvidos.

---

## 17. Priorização das correções

## P0 — Antes de distribuição comercial

1. Corrigir assinatura do build release;
2. Remover sincronização HTTP sem autenticação;
3. Implementar pareamento entre celular e PC;
4. Implementar TLS ou protocolo criptograficamente autenticado;
5. Validar schema e limites do payload de sincronização;
6. Impedir que payload vazio cause exclusão de dados;
7. Corrigir confirmação de sessões sincronizadas;
8. Criar backup antes de operações destrutivas;
9. Remover arquivos de lixo do repositório;
10. Mover testes localizados dentro de `lib`.

## P1 — Próxima etapa de estabilidade

1. Implementar sincronização incremental;
2. Criar política de conflitos;
3. Corrigir inconsistências de cache SQLite/AppStorage;
4. Criar testes de migração de banco;
5. Criar testes de sincronização;
6. Adicionar limites à importação Anki;
7. Assinar catálogo premium;
8. Validar hash de arquivos premium;
9. Corrigir usos de `BuildContext` após `await`;
10. Tornar warnings críticos fatais no CI.

## P2 — Evolução técnica

1. Modularizar telas grandes;
2. Reduzir dependência de JSON em memória;
3. Implementar paginação;
4. Adicionar modelos tipados;
5. Atualizar dependências;
6. Migrar APIs deprecated;
7. Melhorar acessibilidade;
8. Adicionar builds multiplataforma ao CI;
9. Criar métricas de startup e performance;
10. Preparar internacionalização.

---

## 18. Plano de ação recomendado

### Fase 1 — Segurança de release

- Criar configuração de assinatura release;
- Remover `signingConfigs.debug` do release;
- Configurar secrets no CI;
- Adicionar teste que rejeite build release usando debug keystore;
- Gerar AAB para distribuição;
- Publicar checksum dos artefatos;
- Avaliar R8/minification.

### Fase 2 — Sincronização segura

- Definir protocolo versionado;
- Criar pareamento;
- Criar autenticação mútua;
- Implementar TLS ou criptografia autenticada;
- Criar nonce e proteção contra replay;
- Validar resposta e confirmação individual;
- Implementar revogação de dispositivos.

### Fase 3 — Integridade de dados

- Substituir delete/reinsert por upsert;
- Criar versionamento de registros;
- Criar backup antes de sincronizar;
- Implementar rollback;
- Validar relações entre entidades;
- Criar testes de falhas parciais;
- Implementar fila idempotente de sincronização.

### Fase 4 — Importação premium

- Assinar catálogo;
- Validar hash de arquivos;
- Limitar download e descompressão;
- Validar schema completo;
- Persistir os dados de forma transacional;
- Restringir hosts permitidos;
- Criar limite de registros e tamanho de campos.

### Fase 5 — Qualidade e arquitetura

- Corrigir os 24 issues do analyzer;
- Mover testes para `test/`;
- Tornar warnings selecionados fatais;
- Modularizar telas;
- Criar modelos tipados;
- Centralizar comandos de persistência;
- Reduzir dependência de estado implícito.

### Fase 6 — Performance e UX

- Paginar coleções grandes;
- Reduzir JSON em memória;
- Usar controles acessíveis;
- Testar fonte ampliada;
- Testar telas pequenas, tablets e landscape;
- Adicionar métricas de startup e performance;
- Criar smoke tests multiplataforma.

---

## 19. Critérios para considerar o aplicativo pronto para produção

O aplicativo deve atender, no mínimo, aos seguintes critérios:

### Segurança

- [ ] Release assinado com chave de produção;
- [ ] Nenhum uso de chave debug no build release;
- [ ] Sincronização com TLS ou protocolo autenticado;
- [ ] Pareamento explícito entre dispositivos;
- [ ] Proteção contra replay;
- [ ] Payload de sincronização validado;
- [ ] Catálogo premium assinado ou protegido por hash;
- [ ] Limites de tamanho para downloads e importações;
- [ ] Cleartext traffic removido;
- [ ] Dependências auditadas.

### Integridade de dados

- [ ] Backup antes de sincronização destrutiva;
- [ ] Política de conflitos documentada;
- [ ] Sincronização incremental ou upsert;
- [ ] Confirmação individual de sessões processadas;
- [ ] Testes de falhas parciais;
- [ ] Migrações das versões antigas cobertas por testes;
- [ ] Registros órfãos detectáveis e reparáveis.

### Qualidade

- [ ] `flutter analyze` sem issues relevantes;
- [ ] Testes fora de `lib`;
- [ ] Testes de sincronização;
- [ ] Testes de licença;
- [ ] Testes de importação;
- [ ] Testes de acessibilidade;
- [ ] Testes de build Android, iOS e web;
- [ ] CI com falha em problemas críticos.

### Distribuição

- [ ] APK/AAB com assinatura correta;
- [ ] Pipeline de release separado do pipeline de desenvolvimento;
- [ ] Secrets fora do repositório;
- [ ] Changelog de versão;
- [ ] Checksum de artefatos;
- [ ] Rollback documentado;
- [ ] Processo de publicação reproduzível.

---

## 20. Conclusão

O projeto evoluiu significativamente nos últimos commits e já possui uma base funcional razoável, com bons sinais de preocupação com:

- Compatibilidade;
- Migração de dados;
- Transações;
- Deduplicação;
- Tratamento de erros;
- Testes de regressão;
- CI.

Entretanto, o estado atual ainda não deve ser considerado pronto para distribuição comercial segura.

Os dois bloqueadores principais são:

1. **Sincronização LAN sem criptografia e autenticação**;
2. **APK release assinado com chave debug**.

Depois desses pontos, os maiores riscos são:

- Perda de dados durante sincronização;
- Ausência de política de conflitos;
- Catálogo premium sem assinatura;
- Importação sem limites;
- Cache inconsistente;
- Cobertura insuficiente de cenários críticos;
- Telas e responsabilidades excessivamente concentradas.

A recomendação técnica é corrigir primeiro o processo de release e a sincronização. Em seguida, fortalecer a integridade dos dados e o sistema de importação. Só depois deve ser realizada uma modularização gradual das telas, preservando os contratos atuais de SQLite e `setState`.
