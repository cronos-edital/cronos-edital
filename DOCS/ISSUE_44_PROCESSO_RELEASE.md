# Issue #44 — processo de release, changelog e rollback

## Objetivo

Formalizar a entrega Android do Cronos Edital com geração automática de tags e GitHub Releases após um CI verde na `main`, mantendo assinatura, rastreabilidade e possibilidade de rollback.

## Fluxo implementado

1. Desenvolver a mudança em uma branch e abrir pull request.
2. O `Flutter CI` valida análise, testes e build antes do merge.
3. Após o merge, quando o `Flutter CI` da `main` termina com sucesso, `.github/workflows/auto-release.yml` verifica se houve mudança distribuível no aplicativo.
4. São consideradas distribuíveis alterações em `lib/`, `android/`, `assets/`, `pubspec.yaml` ou `pubspec.lock`.
5. Se não houver mudança distribuível, nenhuma nova versão é criada.
6. Se o commit validado já possuir uma tag SemVer, nenhuma tag duplicada é criada.
7. Caso exista uma tag/release recente sem `app-release.apk`, o fluxo dispara novamente a publicação dessa tag para reparar os assets.
8. Para uma nova entrega, o workflow calcula automaticamente o próximo patch SemVer, cria uma tag anotada e dispara `Publish Android Release`.
9. `Publish Android Release` usa a tag como versão efetiva do binário por meio de `--build-name`.
10. O workflow executa análise, testes, build assinado de APK/AAB, inspeção do artefato e validação do certificado.
11. São gerados `SHA256SUMS.txt` e `provenance.json`.
12. A GitHub Release é criada ou atualizada de forma idempotente e recebe APK, AAB, checksums e proveniência.

## Versionamento

A tag `vMAJOR.MINOR.PATCH` é a fonte da versão distribuída.

O fluxo automático incrementa apenas o patch. Mudanças que precisem de incremento de `MAJOR` ou `MINOR` devem ser tratadas explicitamente antes da publicação automática.

`pubspec.yaml` continua registrando uma versão base do projeto, mas uma divergência entre essa versão e a tag gera aviso, não bloqueio. O APK/AAB usa a versão da tag.

O `CHANGELOG.md` é preferencial para notas de release, mas sua ausência para uma versão não bloqueia a publicação. A prioridade das notas é:

1. seção correspondente no `CHANGELOG.md`;
2. texto já existente na GitHub Release;
3. notas geradas automaticamente pelo GitHub.

## Separação dos workflows

- `.github/workflows/ci.yml`: valida pull requests e pushes para `main`.
- `.github/workflows/auto-release.yml`: decide se deve reparar ou criar uma nova versão após CI verde da `main`.
- `.github/workflows/release.yml`: gera e publica APK/AAB de produção para uma tag.
- `.github/workflows/android-release.yml`: build Android manual de diagnóstico, sem GitHub Release.

Os antigos workflows específicos da `v1.0.3` foram removidos. Release automation não deve depender de arquivos temporários vinculados a uma versão específica.

## Pré-requisitos do GitHub

O repositório deve manter:

- environment `production`, com reviewers se aprovação manual for desejada;
- secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD`;
- variável `ANDROID_RELEASE_CERT_SHA256` ou secret equivalente;
- `ADMOB_APP_ID` e `ADMOB_BANNER_AD_UNIT_ID` configurados.

O keystore é reconstruído apenas durante o job e removido ao final.

## Reparo de release incompleta

Se uma tag já existir mas a release estiver sem APK, `Auto Android Release` detecta a ausência do asset e dispara novamente `release.yml` para a mesma tag. `Publish Android Release` é idempotente: uma release existente é atualizada e os assets são enviados com `--clobber`.

Não mover nem recriar tags já publicadas.

## Rollback operacional

1. Identifique a versão, commit e `provenance.json` da release problemática.
2. Não force-push em `main` e não mova a tag.
3. Corrija o código por novo commit ou `git revert`.
4. Após CI verde da correção na `main`, o fluxo automático cria a próxima versão patch.
5. Se necessário, suspenda temporariamente o environment `production`.

## Checks de aceite

- tag fora do padrão `vMAJOR.MINOR.PATCH` falha antes do build;
- CI da `main` precisa concluir com sucesso antes da criação automática de nova tag;
- mudanças apenas de workflow, documentação ou testes não criam versão Android;
- ausência de assinatura ou AdMob de produção impede publicação;
- APK com certificado inesperado não é publicado;
- falha em análise, testes, build, inspeção ou checksum impede atualização da Release;
- release existente sem APK pode ser reparada sem mover a tag;
- saída publicada contém `app-release.apk`, `app-release.aab`, `SHA256SUMS.txt` e `provenance.json`.

## Limitações conhecidas

O incremento automático é de patch. Versões minor/major exigem decisão explícita de versionamento. As permissões do `GITHUB_TOKEN`, o environment `production` e os secrets continuam sob administração do repositório.
