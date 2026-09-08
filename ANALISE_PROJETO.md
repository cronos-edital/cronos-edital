# Análise do projeto — tracker_editais

Data: 2026-09-08. Escopo: `lib/` (exclui builds/gerados).

## Críticos

1. **Sync LAN sem TLS/auth** — `lib/servicos/sincronizacao_service.dart:108`. URL `http://$ip:27703/api/sync`, sem token. Dispositivo na mesma rede pode injetar dados. `usesCleartextTraffic="true"` global no manifest por causa disso.
2. **Licença client-side contornável** — `lib/servicos/licenca_service.dart`. Verificação Ed25519 correta, mas gate roda 100% no device (`main.dart:59-79`). Risco aceito, não bug.
3. **Lixo versionado na raiz** — `login.asp`, `romfile` (respostas HTTP 403 de outro serviço), `teste.txt`. Remover.
4. ~~Artefato de build versionado~~ — **RESOLVIDO** em 2026-09-08: `android/build/reports/problems/problems-report.html` estava no git porque `android/.gitignore` não cobria `build/` (só a raiz cobria). Adicionado `/build/` em `android/.gitignore`, `git rm -r --cached android/build`, pasta apagada do disco. Teste de regressão: `test/build_artifacts_not_tracked_test.dart`.

Positivo: `key.properties`, `.jks`, `local.properties` corretamente fora do git. Queries SQL parametrizadas, sem SQL injection.

## Melhorias

1. Telas gigantes: `tela_inicial.dart` 2038 linhas, `tela_edital.dart` 1000, `tela_editais_premium.dart` 856, `tela_flashcards.dart` 850, `cronometro_screen.dart` 831, `cronometro_flutuante.dart` 808. Sem separar UI/lógica/dados.
2. Sem state management (Provider/Riverpod/Bloc). Só `setState` + services estáticos. `tela_cadastro_edital.dart` 13 `setState`, `tela_editais_premium.dart` 11.
3. ~~`domain_records` não escala~~ — **PARCIALMENTE RESOLVIDO** em 2026-09-08: `substituirColecaoDominios` (`database_helper.dart`) trocado de "apaga tudo, reinsere tudo" por diff (só grava recordId que mudou de posição/conteúdo, só remove o que sumiu). Escrita de 1 registro deixa de custar O(tamanho da coleção). Contrato externo (`AppStorage.getString`/`setString`) intacto, nenhum outro arquivo tocado. Teste: `test/domain_records_diff_test.dart` (prova via `rowid` estável que registro não alterado não é regravado). **Ainda pendente**: leitura — `AppStorage` carrega as 10 coleções inteiras em memória no startup e cada um dos 36 call sites de leitura faz seu próprio `jsonDecode` por cima do cache já serializado. Resolver isso exigiria API tipada nova (`AppStorage.getList`) + migrar ~20 arquivos — avaliado e adiado por ser troca de contrato de alto risco (decisão do usuário).
4. ~~`flutter_secure_storage` não usado~~ — **RESOLVIDO** em 2026-09-08: removido de `pubspec.yaml` (não estava em uso em `lib/`, nem sequer resolvido em `pubspec.lock`). Código da licença já é protegido por assinatura Ed25519, não depende de sigilo do valor salvo. Sem teste de regressão (remoção de dependência não usada).
5. ~~`lib/telas/tela_simulados.dar` órfão~~ — **RESOLVIDO** em 2026-09-08: `git rm`, sem referências no código.
6. ~~63 blocos `catch` genéricos sem log~~ — **RESOLVIDO** em 2026-09-08: criado `lib/log_utils.dart` (`logErroTratado`), aplicado em todos, cada um com comentário justificando o swallow. 2 exceções documentadas em `licenca_service.dart:110,123` (detecção de plataforma, não erro).

## Positivos

- Migrações SQLite versionadas e idempotentes (`database_helper.dart`, v6).
- Transações + batch em operações em lote.
- Testes de regressão não triviais (`compatibilidade_rebrand_test.dart`, `android_manifest_internet_permission_test.dart`).
- Sem `print()` em produção, sem segredo hardcoded.

## Pendente (não feito, fora de escopo até agora)

- Deduplicar helper `ler(String chave)` repetido em `tela_cronograma.dart`, `edital_controller.dart`, `concurso_cascade_service.dart`, `limpeza_duplicados_service.dart`.
- Quebrar telas grandes.
- Decidir sobre `flutter_secure_storage`.
- Limpar `login.asp`, `romfile`, `teste.txt`, `tela_simulados.dar`, destrackear `android/build/...`.
