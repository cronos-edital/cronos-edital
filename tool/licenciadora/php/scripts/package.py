#!/usr/bin/env python3
"""Build a deployable PHP tree; never package credentials or test fixtures."""

import argparse
import shutil
from pathlib import Path


def package(destination: Path) -> None:
    root = Path(__file__).resolve().parents[2]
    php = root / "php"
    if destination.exists() and any(destination.iterdir()):
        raise SystemExit("Destino de build não está vazio.")
    api = destination / "cronos_api"
    admin = destination / "cronos_admin" / "public"
    shutil.copytree(php / "src", api / "src")
    shutil.copytree(php / "public", api / "public")
    shutil.copytree(root / "web", admin, ignore=shutil.ignore_patterns("*.map"))
    shutil.copy2(php / "admin_public" / "index.php", admin / "index.php")
    shutil.copy2(php / "admin_public" / ".htaccess", admin / ".htaccess")
    (admin / "index.html").rename(admin / "panel.html")
    print(f"Pacote preparado: {destination}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    package(args.destination)
