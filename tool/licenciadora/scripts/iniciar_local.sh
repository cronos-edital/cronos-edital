#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

if [[ -z "${LICENCA_CHAVE_PRIVADA:-}" ]]; then
  printf '%s\n' 'ERRO: defina LICENCA_CHAVE_PRIVADA antes de iniciar o painel.' >&2
  printf '%s\n' "Exemplo: export LICENCA_CHAVE_PRIVADA='SUA_CHAVE_BASE64_URL_SAFE'" >&2
  exit 2
fi

if [[ -z "${ADMIN_SENHA:-}" ]]; then
  printf '%s\n' 'ERRO: defina ADMIN_SENHA (mínimo de 8 caracteres) antes de iniciar o painel.' >&2
  printf '%s\n' "Exemplo: export ADMIN_SENHA='uma-senha-segura'" >&2
  exit 2
fi

exec dart run bin/ferramenta_gerar_licenca.dart
