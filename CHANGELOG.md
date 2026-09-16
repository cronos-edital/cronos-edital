# Changelog

Todas as mudanças relevantes do Cronos Edital são registradas neste arquivo.

O formato segue [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e o versionamento segue [Semantic Versioning](https://semver.org/lang/pt-BR/).

## [Unreleased]

Alterações ainda não publicadas.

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

[Unreleased]: https://github.com/henriquecof/app_concursos/compare/v1.0.1...HEAD
[1.0.1]: https://github.com/henriquecof/app_concursos/releases/tag/v1.0.1
