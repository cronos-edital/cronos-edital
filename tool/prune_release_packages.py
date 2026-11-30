#!/usr/bin/env python3
"""Remove versões antigas do pacote genérico android-release (#54).

Mantém as KEEP versões mais novas e sempre a versão recém-publicada. Só apaga
versões no formato X.Y.Z; qualquer outra fica intocada.

Uso: prune_release_packages.py API_PROJETO VERSAO_ATUAL
     (token do job em CI_JOB_TOKEN)
"""

import json
import os
import re
import sys
import urllib.request

KEEP = 5
PACKAGE = "android-release"
VERSION = re.compile(r"(\d+)\.(\d+)\.(\d+)")


def obsolete(packages, current, keep=KEEP):
    """Ids a remover, do conjunto devolvido pela API de pacotes."""
    versioned = []
    for package in packages:
        match = VERSION.fullmatch(package.get("version") or "")
        if match and package.get("name") == PACKAGE:
            versioned.append((tuple(map(int, match.groups())), package))
    versioned.sort(key=lambda item: item[0], reverse=True)
    return [p["id"] for _, p in versioned[keep:] if p["version"] != current]


def main(api, current):
    headers = {"JOB-TOKEN": os.environ["CI_JOB_TOKEN"]}

    def call(url, method="GET"):
        request = urllib.request.Request(url, headers=headers, method=method)
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.read(), response.headers.get("X-Next-Page")

    packages, page = [], "1"
    while page:
        body, page = call(
            f"{api}/packages?package_name={PACKAGE}&package_type=generic"
            f"&per_page=100&page={page}"
        )
        packages += json.loads(body)

    for package_id in obsolete(packages, current):
        print(f"Removendo pacote antigo id={package_id}")
        call(f"{api}/packages/{package_id}", "DELETE")


if __name__ == "__main__":
    main(*sys.argv[1:3])
