# Issue #44 — processo de release, changelog e rollback

## Objetivo

Formalizar a entrega de versões Android do Cronos Edital sem transformar um push comum em publicação de produção. A distribuição deve ser reproduzível, rastreável e reversível.

## Fluxo implementado

1. Desenvolver e validar a mudança em uma branch de trabalho.
2. Atualizar `CHANGELOG.md` com uma seção `## [MAJOR.MINOR.PATCH]` antes de publicar.
3. Atualizar a versão base em `pubspec.yaml` sem alterar o sufixo de build por conta própria.
4. Mesclar a mudança em `main` após a revisão e os gates de CI.
5. Criar e publicar uma tag anotada no formato `vMAJOR.MINOR.PATCH` apontando para o commit aprovado:

   ```bash
   git switch main
   git pull --ff-only origin main
   git tag -a v1.0.1 -m "Release v1.0.1"
   git push origin v1.0.1
   ```

6. O workflow `Publish Android Release` valida a tag contra `pubspec.yaml` e contra o changelog.
7. O job usa o environment `production`, permitindo aprovação manual quando essa proteção estiver configurada no GitHub.
8. O workflow executa análise, testes, build assinado de APK/AAB e validação do certificado esperado.
9. O workflow gera `SHA256SUMS.txt` e `provenance.json`, contendo commit, tag, versão, execução e hashes/tamanhos dos artefatos.
10. A publicação ocorre somente ao final, em um GitHub Release vinculado à tag.

> O exemplo de tag acima representa a versão atualmente registrada no projeto. Para uma nova entrega, substitua a versão somente depois de atualizar `pubspec.yaml` e `CHANGELOG.md` no mesmo commit.

## Separação dos workflows

- `.github/workflows/ci.yml`: qualidade em pull requests e pushes para `main`.
- `.github/workflows/android-release.yml`: build Android manual, sem publicação automática.
- `.github/workflows/release.yml`: publicação de produção acionada por tag semver ou manualmente com uma tag informada.

Assim, CI não distribui automaticamente e um push normal em `main` não cria uma versão pública.

## Pré-requisitos do GitHub

Configure no repositório:

- environment `production`, com reviewers obrigatórios se a aprovação manual for desejada;
- secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD`;
- variável `ANDROID_RELEASE_CERT_SHA256` (ou secret compatível) com o fingerprint autorizado.

O keystore é reconstruído apenas durante o job e removido ao final. Nunca versionar keystore, senha, Base64 ou chave privada.

## Rollback operacional

Rollback de distribuição não reescreve histórico e não remove a tag publicada:

1. Identifique no GitHub Release a versão problemática, o commit e o `provenance.json`.
2. Se a versão ainda não foi liberada amplamente, use a opção de despublicar/remover o release conforme a política operacional; preserve os registros para auditoria.
3. Publique a correção em uma nova versão SemVer, com novo changelog e nova tag. Não reutilize a tag anterior.
4. Se a urgência exigir interromper a entrega, pause o environment `production` e suspenda a criação de tags até a correção.
5. Registre no issue/release a causa, o impacto, a versão afetada e a versão de correção.

A reversão do código deve ser feita por um novo commit (`git revert`) quando necessária; não force-push em `main` nem mova tags de release.

## Checks de aceite

- Uma tag fora de `vMAJOR.MINOR.PATCH` falha antes do build.
- Uma tag cuja versão diverge do `pubspec.yaml` falha antes do build.
- Um changelog sem a seção da versão falha antes do build.
- Ausência de configuração de assinatura falha sem usar a chave de debug.
- APK com certificado diferente do fingerprint autorizado não é publicado.
- Falha em análise, testes, build ou checksum impede a criação do GitHub Release.
- A saída publicada contém APK, AAB, `SHA256SUMS.txt` e `provenance.json`.

## Limitações conhecidas

A publicação via tag depende das proteções e permissões configuradas no GitHub. O workflow não configura reviewers, secrets ou regras de branch automaticamente. A validação de integridade comprova a origem do artefato publicado, mas não substitui atestação do dispositivo ou controles de distribuição da loja.
