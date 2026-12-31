# Changelog

Todas as mudanças relevantes do Cronos Edital são registradas neste arquivo.

O formato segue [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e o versionamento segue [Semantic Versioning](https://semver.org/lang/pt-BR/).

## [Unreleased]

Alterações ainda não publicadas.

## [1.12.4] - 2026-12-30

### Corrigido (app web / PWA)
- **Texto invisível:** no navegador, os ícones apareciam mas todo o texto ficava invisível, porque a fonte era baixada de um endereço que a política de segurança da página bloqueava. Agora a fonte Roboto vem embutida no app web e a política permite buscar fontes de reserva para símbolos e emoji (como "→" e "✓").
- **Importar arquivo no navegador:** escolher um arquivo (JSON de edital, PDF, questões) falhava com "Could not load Blob from its URL", porque a política de segurança não permitia ler o arquivo escolhido (`blob:`). Agora funciona.
- **Backup do Banco de Questões no navegador:** "Criar backup" falhava sem mostrar nada (tentava gravar numa pasta que não existe no navegador). Agora baixa o arquivo; "Restaurar backup" lê o arquivo escolhido direto.
- **Botão "Instalar app" cobria a aba "Mais"** no celular. Agora fica no canto inferior esquerdo, acima da barra, e some depois que você lê as instruções no iPhone.
- Android, Linux e Windows continuam com a fonte do sistema e sem mudança de comportamento.

## [1.12.3] - 2026-12-30

### Corrigido
- **Computador (Linux, Windows e macOS):** a tabela "Meus concursos" não mostrava o logo do órgão, só o nome. Agora cada linha mostra o logo, ou o ícone padrão quando o concurso não tem imagem. No celular nada mudou.

## [1.12.2] - 2026-12-30

### Melhorado
- **Cronômetro no celular mais compacto:** o relógio e os botões ficaram menores (os botões continuam com área de toque de pelo menos 48 px). Sobra mais espaço para os seletores: no modo Livre, concurso, matéria, tópico, subtópico e o "Modo foco assistido" aparecem inteiros sem rolar. No computador nada mudou.

## [1.12.1] - 2026-12-30

### Corrigido
- **Cronômetro no celular:** com o seletor de subtópico, o botão de iniciar ficava escondido atrás da barra de navegação até você rolar a tela. Agora o relógio e os botões ficam fixos embaixo, e só os seletores rolam.

## [1.12.0] - 2026-12-30

### Adicionado
- **Subtópico no cronômetro:** ao escolher um tópico que tem subtópicos, aparece o seletor "Subtópico (opcional)". Os pendentes vêm primeiro, os já estudados aparecem com ✓, e um resumo mostra "2 de 5 subtópicos estudados". Ao parar e salvar a sessão, o app pergunta se você terminou o subtópico e, se sim, marca como estudado (também nas matérias vinculadas). A resposta padrão é "Ainda não", porque estudar alguns minutos não significa ter terminado.

### Observações
- A sessão continua registrando o tópico; o tempo não é dividido por subtópico.
- O cronômetro flutuante não mudou.

## [1.11.1] - 2026-12-30

### Melhorado
- **Importar edital por JSON agora escolhe o modo sozinho pelas datas dos eventos:** se a prova (ou, sem prova, todos os eventos) já passou, o edital é cadastrado como **Pré-Edital**; se há prova de hoje em diante, a data da prova já vem preenchida. Um aviso no passo "Data da prova" explica o que foi feito, e você ainda pode trocar. Uma data que você já escolheu nunca é sobrescrita, e a edição de um edital existente não muda.

## [1.11.0] - 2026-12-29

### Adicionado
- **Pastas e subpastas na Biblioteca** (até 5 níveis): navegue por pastas com o caminho no topo, crie, renomeie, mova e exclua pastas, e mova itens entre elas. Excluir uma pasta não apaga nada: o conteúdo sobe para a pasta de cima. A busca continua valendo em toda a Biblioteca e mostra em que pasta cada resultado está. As pastas acompanham a sincronização.
- **Importar sem copiar (Android):** PDFs, EPUBs, notas e vídeos agora são importados apontando para o arquivo onde ele já está, sem criar cópia. O app guarda só o endereço e pede acesso apenas àquele arquivo, sem permissão de armazenamento.
- **Sem duplicados:** ao importar um arquivo que já está na Biblioteca, o app avisa e oferece abrir ou vincular o item existente, em vez de criar outro. Mesmo nome e tamanho também são avisados.
- **Reapontar arquivo:** se o original for movido ou apagado, o item mostra "Arquivo não encontrado" e permite escolher o arquivo de novo, mantendo vínculos e pasta.

### Observações
- Itens importados em versões anteriores continuam funcionando enquanto o arquivo existir; use "Reapontar arquivo" para trocá-los pelo original.
- Linux, Windows e web não mudam.

## [1.10.7] - 2026-12-29

### Alterado
- O cadastro de edital agora começa perguntando como cadastrar: "Importar de um arquivo JSON" ou "Digitar manualmente". Ao importar, a etapa de importação vem logo depois, e nome, banca, cargo e salário do JSON já chegam preenchidos para revisão. Ao digitar, a etapa de importação some. Na edição de um edital existente nada muda.

## [1.10.6] - 2026-12-29

### Adicionado
- Importar edital por JSON agora também preenche os dados gerais: `orgao` (ou `nome`) vira o nome, e `banca`, `cargo` e `salario` preenchem os campos correspondentes. Só entram nos campos ainda vazios, então nada que você digitou é sobrescrito. Matérias, tópicos, subtópicos e `eventos` (inscrição e prova) continuam sendo importados como antes.

## [1.10.5] - 2026-12-29

### Corrigido
- Matérias recuperadas voltavam como "Matéria recuperada N". Agora o app deduz o nome pelo conteúdo dos tópicos e subtópicos (Língua Portuguesa, Direito Administrativo, Economia, Bancos de Dados etc.) e também renomeia as que já tinham sido recuperadas com nome genérico. Só são renomeadas as que ainda têm o nome genérico; nomes que você alterou não são tocados. Sem pista clara, mantém o nome genérico para você renomear.

## [1.10.4] - 2026-12-29

### Corrigido
- Editais que ficaram sem matérias por causa do bug das versões 1.10.2 e anteriores agora são recuperados sozinhos ao abrir o app: os tópicos e subtópicos que sobraram são ligados de volta a matérias recriadas no edital de origem. O nome vem de outra matéria com os mesmos tópicos ou do banco de questões; sem nenhum dos dois, a matéria volta como "Matéria recuperada N" e pode ser renomeada. O tempo de estudo apagado não volta.

## [1.10.3] - 2026-12-29

### Corrigido
- Editar um edital e salvar fazia as matérias (e o tempo de estudo ligado a elas) sumirem do banco: ao regravar o edital, o app apagava e recriava os registros, e o banco apagava junto tudo o que dependia deles. Agora só é gravado o que mudou, e matérias e sessões ficam intactas. O mesmo vale ao salvar matérias (por exemplo, ao unir matérias) e sessões.
- A tela Editar Edital passa a listar as matérias que o edital já tem (antes parecia vazia) e deixa claro que importar só acrescenta matérias novas.

## [1.10.2] - 2026-12-29

### Corrigido
- Matérias unidas deixam de aparecer duplicadas em cada edital. As cópias que o vínculo da versão anterior criou dentro de editais que já tinham a mesma matéria são unidas automaticamente ao abrir o app: o tempo estudado, o progresso dos tópicos e os demais registros (revisões, questões, flashcards, recursos) passam para a matéria que ficou, e nada se perde.
- "Vincular matéria existente" na tela do edital não cria mais uma segunda cópia quando o edital já tem a mesma matéria: as duas são unidas. Só cria a matéria quando o edital realmente não a tinha.
- O ícone de vínculo no card da matéria agora aparece em todas as matérias unidas (antes não aparecia).

## [1.10.1] - 2026-12-29

### Corrigido
- Gerenciador de Matérias → Sugestões de Vínculo: vincular não cria mais uma cópia da matéria nos outros editais. As matérias equivalentes passam a ser unidas de verdade e o vínculo é salvo (antes se perdia ao gravar e a sugestão nunca "pegava").
- O tempo estudado e o progresso dos tópicos (e subtópicos) agora são compartilhados entre as matérias vinculadas de editais diferentes. O ranking de matérias conta uma matéria vinculada uma única vez.

### Adicionado
- Sugestões mais precisas: nomes canônicos ("Português" = "Língua Portuguesa", "Dir. Const." = "Direito Constitucional"), comparação dos tópicos, motivo e nível de confiança em cada sugestão, e botão "Não é a mesma" para não sugerir o par de novo.
- Botão "Limpar cópias duplicadas" remove as cópias inúteis criadas pelo vínculo antigo (só as que nunca foram usadas).

## [1.10.0] - 2026-12-28

### Adicionado
- Sincronização por servidor WebDAV (Nextcloud, ownCloud e similares) como alternativa ao Google Drive, com escolha do serviço em Mais → Sincronização. Trocar de serviço leva todos os dados para o novo destino.
- Os PDFs, EPUBs e notas da Biblioteca agora acompanham a sincronização (até 50 MB cada). Os arquivos são comprimidos quando isso compensa e só são baixados quando você os abre, ou pelo botão "Baixar arquivos da biblioteca".
- Nova aba **Links** na Biblioteca, para guardar qualquer endereço http/https (os links do YouTube já eram sincronizados).
- A tela de Sincronização mostra o que foi enviado e recebido por tipo de registro e a economia de espaço dos arquivos.

### Corrigido
- A tela inicial agora atualiza sozinha quando chegam dados de outro aparelho (antes só ao reabrir o app).
- O login do Google no Android repete a troca do token enquanto o app está em segundo plano.

## [1.9.1] - 2026-12-28

### Alterado
- Apenas o número de compilação do Android foi elevado (versionCode 2234) para que a atualização instale por cima das versões de teste da sincronização. Nenhuma mudança de funcionamento.

## [1.9.0] - 2026-12-28

### Adicionado
- Sincronização opcional entre celular e computador pelo seu Google Drive (Mais → Sincronização): editais, matérias, sessões de estudo, questões, simulados, flashcards, revisões, eventos, caderno de erros e metas. Os dados ficam numa pasta oculta do seu Drive que só o app enxerga; não há servidor do projeto. Desligada por padrão.
- Tema, notificações e o cronômetro em andamento não são sincronizados.

### Alterado
- Banco de dados atualizado (versão 11) para registrar quais registros mudaram. Nenhum dado é alterado na atualização.

## [1.8.1] - 2026-12-27

### Adicionado
- Importação do Anki/AnkiDroid: antes de importar, lista pesquisável dos cards (busca na frente/verso), filtro por baralho em dropdown e caixas para escolher só os cards desejados.
- Importação do AnkiDroid: a escolha do baralho agora tem campo de busca.

## [1.8.0] - 2026-12-27

### Adicionado
- Flashcards: botão e atalho Ctrl+Z para desfazer a última resposta (devolve o card ao agendamento anterior e remove a revisão do histórico).
- Flashcards: busca por texto e filtros (todos, pendentes, suspensos) ao gerenciar um baralho.

### Alterado
- Paleta "Índigo e Âmbar": cabeçalho e progresso em índigo, âmbar como destaque da ação principal, nos temas claro e escuro. Substitui a paleta Grafite da 1.7.1.
- Flashcards: a tela de estudo passa a seguir o tema claro/escuro e as cores do app, em vez de um fundo escuro fixo.

## [1.7.1] - 2026-12-27

### Alterado
- Nova paleta "Grafite": cabeçalho grafite, azul de marca nos progressos e lima como destaque da ação principal, nos temas claro e escuro. Simulado, revisão, flashcard e caderno de erros voltam a ter cores de categoria próprias.

## [1.7.0] - 2026-12-27

### Adicionado
- Celular: barra de navegação inferior (Início, Estudar, Agenda, Questões, Mais), com uma pilha de telas por aba e selo de sessão ativa em "Estudar". A aba "Mais" reúne matérias, biblioteca, metas, notificações, tema e sobre.
- Início reorganizado: cartão "Hoje" com a ação principal, concursos logo abaixo e a seção "Desempenho" recolhida (o estado é lembrado). Carregamento com esqueleto no lugar do indicador giratório.

### Alterado
- Tema "Realeza" com papéis de cor na regra 60/30/10 (neutro, marca e destaque dourado), com cores de estado separadas e contraste AA verificado nos temas claro e escuro.
- Cores decorativas fixas migradas para os papéis do tema; título da barra superior em branco e dourado.
- Organização interna das telas de flashcards, biblioteca e cronômetro (sem mudança de comportamento).

## [1.6.0] - 2026-12-26

### Adicionado
- Cadastro de edital: botão "Buscar na Internet" para o ícone do órgão (Wikidata, com reserva na Wikipédia) e busca do valor do cargo, sempre como sugestão editável. Adiciona a permissão INTERNET, usada só nesses botões.

### Alterado
- Pacote Dart renomeado para `cronos_edital`; removidas as referências ao nome antigo.

## [1.5.0] - 2026-12-26

### Adicionado

- Instalador para Windows 10 e 11 (64 bits), sem exigir administrador.

## [1.4.0] - 2026-12-25

### Adicionado

- Versão para Linux x86_64 em AppImage.
- Interface própria para computador, com atalhos de teclado.

## [1.3.0] - 2026-12-24

### Adicionado

- Revisão espaçada com FSRS-6 (com SM-2 opcional), log de revisões e otimizador local.
- Agenda integrada, eventos do concurso, exportação .ics e planejamento reverso.
- Lembretes locais no Android e na web/PWA.
- Caderno de erros com revisão FSRS e conversão em flashcard.
- Desempenho por banca, matéria e assunto; metas diárias e semanais.
- Integração com o AnkiDroid: estudar baralhos no AnkiDroid, com envio de imagens e áudio.
- Importação de baralhos do Anki (.apkg/.colpkg, formatos novo e antigo): cloze, cards invertidos, subbaralhos, tags, suspensos, imagens, áudio e histórico de revisões.
- Importação direta de baralhos do AnkiDroid instalado (texto e agendamento).
- Exportação de baralhos para o Anki (.apkg) com agendamento, histórico e mídia.
- Cards mostram formatação, imagens e áudio.

### Removido

- Anúncios, Google Mobile Ads e consentimento UMP.

## [1.0.3] - 2026-09-23

### Corrigido

- Build Android release com R8 passa a ignorar apenas referências opcionais do Play Core usadas pelo suporte de deferred components do Flutter, recurso não utilizado pelo Cronos Edital.
- Mantidos `minifyEnabled` e `shrinkResources` no build de produção.
- Adicionado teste de regressão para as regras R8 do Play Core opcional.

### Entrega

- Esta versão substitui a tentativa `v1.0.2`, cuja tag foi criada, mas cujo build falhou antes da criação de qualquer GitHub Release ou artefato distribuível.

## [1.0.2] - 2026-09-23

### Adicionado

- Integração base com Google Mobile Ads/AdMob.
- Banner global para usuários Free, respeitando o estado Premium.
- Consentimento UMP antes de solicitações de anúncios e opção de revisão de privacidade.
- `PremiumGate` centralizado para estado Free/Premium e limite gratuito de editais.

### Corrigido

- Compatibilidade da toolchain Android com Flutter 3.44.9 usando AGP 8.11.1, Gradle 8.13 e Kotlin 2.2.20.
- Validações de CI para tooling Android, formatação, análise, build e testes.

### Segurança e entrega

- Variáveis de produção do AdMob exigidas nos builds de release.
- Remoção automática de branches após merge em `main`.
- Publicação do APK Android assinado no GitHub Releases com checksum SHA-256 e metadados de proveniência.

## [1.0.1] - 2026-09-16

### Adicionado

- Integridade referencial e cobertura de migrações históricas do SQLite.
- Validação de integridade para catálogo de conteúdo premium.
- Proteção de licenciamento com assinatura Ed25519, vínculo ao dispositivo e política contra retrocesso relevante do relógio.

### Corrigido

- Resolução do keystore de release no build Android.
- Tratamento de dados JSON corrompidos e recuperação de deduplicação.
- Uso de `BuildContext` após operações assíncronas.

### Segurança e entrega

- Verificação do certificado de assinatura Android antes e depois do build.
- Checksums SHA-256 dos artefatos Android.
- Gates de análise, testes, formatação e limite de tamanho do APK no CI.

[Unreleased]: https://github.com/henriquecof/app_concursos/compare/v1.0.3...HEAD
[1.0.3]: https://github.com/henriquecof/app_concursos/releases/tag/v1.0.3
[1.0.2]: https://github.com/henriquecof/app_concursos/releases/tag/v1.0.2
[1.0.1]: https://github.com/henriquecof/app_concursos/releases/tag/v1.0.1
