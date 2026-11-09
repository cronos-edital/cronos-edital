#!/usr/bin/env python3
"""Reprova APKs/AABs que empacotem credenciais ou arquivos de chave.

Examina os bytes descompactados de cada entrada do pacote, incluindo binários
como libapp.so. Nunca imprime o valor encontrado, para que o log do CI não
vire ele próprio um vazamento: só o arquivo, a regra e o deslocamento.

Limite conhecido: não abre pacotes aninhados e não detecta segredos ofuscados
ou sem formato reconhecível.

Saída: 0 sem achados; 1 com achados; 2 quando não foi possível examinar.
"""

import re
import sys
import zipfile
from pathlib import PurePosixPath

REGRAS = {
    "chave-privada-pem": rb"-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY(?: BLOCK)?-----",
    "token-gitlab": rb"glpat-[A-Za-z0-9_.\-]{20,}",
    "token-github": rb"(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{40,})",
    "chave-aws": rb"\bAKIA[0-9A-Z]{16}\b",
    "chave-anthropic": rb"sk-ant-[A-Za-z0-9_\-]{20,}",
    "chave-stripe": rb"\b[sr]k_live_[A-Za-z0-9]{20,}",
    "uri-banco-com-senha": rb"\b(?:postgres(?:ql)?|mysql)://[^\s:/@\"']+:[^\s:/@\"']+@",
}
PADROES = {nome: re.compile(regex) for nome, regex in REGRAS.items()}

EXTENSOES_PROIBIDAS = {".jks", ".keystore", ".p12", ".pfx", ".pem"}
NOMES_PROIBIDOS = {"key.properties", "local.properties", "secrets.json"}


def arquivo_proibido(nome):
    caminho = PurePosixPath(nome)
    if caminho.name == ".env" or caminho.name.startswith(".env."):
        return True
    return caminho.name in NOMES_PROIBIDOS or caminho.suffix.lower() in EXTENSOES_PROIBIDAS


def examinar(pacote):
    achados = []
    with zipfile.ZipFile(pacote) as arquivo:
        for info in arquivo.infolist():
            if info.is_dir():
                continue
            if arquivo_proibido(info.filename):
                achados.append((info.filename, "arquivo-proibido", 0))
            dados = arquivo.read(info)
            for regra, padrao in PADROES.items():
                encontrado = padrao.search(dados)
                if encontrado:
                    achados.append((info.filename, regra, encontrado.start()))
    return achados


def main(argv):
    if len(argv) < 2:
        print("Uso: scan_apk_secrets.py <apk|aab> [...]", file=sys.stderr)
        return 2

    total = 0
    for pacote in argv[1:]:
        try:
            achados = examinar(pacote)
        except (OSError, zipfile.BadZipFile) as erro:
            print(f"ERRO: não foi possível examinar {pacote}: {erro}", file=sys.stderr)
            return 2
        for nome, regra, posicao in achados:
            print(f"ACHADO {pacote}: {nome} regra={regra} offset={posicao}")
        total += len(achados)

    if total:
        print(f"ERRO: {total} possível(is) segredo(s) no artefato.")
        return 1
    print("Nenhum segredo encontrado no artefato.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
