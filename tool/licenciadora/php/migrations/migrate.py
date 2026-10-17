#!/usr/bin/env python3
"""Copy the complete licensed-service database from PostgreSQL to MySQL.

Requires the target schema from migrations/001_schema.sql and a verified
PostgreSQL backup. Never prints connection strings or row contents.
"""

import argparse
import hashlib
import json
import os
from datetime import datetime, timezone
from urllib.parse import urlparse

import psycopg
import pymysql

TABLES = (
    "usuarios", "dispositivos", "licencas", "sessoes", "configuracoes_site",
    "editais", "notificacoes_editais", "leads_marketing",
    "editais_candidatos", "uso_premium_gratuito",
)


def normalize(value):
    if isinstance(value, bool):
        return int(value)
    if isinstance(value, datetime):
        return value.astimezone(timezone.utc).replace(tzinfo=None) if value.tzinfo else value
    return value


def digest(rows):
    hasher = hashlib.sha256()
    for row in rows:
        encoded = json.dumps(
            [converted.isoformat(timespec="microseconds") if isinstance(converted, datetime)
             else converted for converted in map(normalize, row)],
            ensure_ascii=False, separators=(",", ":"), default=str,
        ).encode("utf-8")
        hasher.update(len(encoded).to_bytes(8, "big"))
        hasher.update(encoded)
    return hasher.hexdigest()


def connect_mysql(url):
    parsed = urlparse(url)
    if parsed.scheme != "mysql" or not parsed.hostname or not parsed.path.strip("/"):
        raise ValueError("TARGET_DATABASE_URL deve ser mysql://usuario:senha@host/banco")
    from urllib.parse import unquote
    return pymysql.connect(
        host=parsed.hostname, port=parsed.port or 3306,
        user=unquote(parsed.username or ""), password=unquote(parsed.password or ""),
        database=unquote(parsed.path[1:]), charset="utf8mb4", autocommit=False,
        init_command="SET time_zone = '+00:00'",
        ssl={"check_hostname": True} if parsed.hostname not in ("localhost", "127.0.0.1") else None,
    )


def run(source, target, apply):
    source.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY")
    source.execute("SET TIME ZONE 'UTC'")
    target_cursor = target.cursor()
    target_cursor.execute("SET time_zone = '+00:00'")
    snapshots = []
    for table in TABLES:
        with source.cursor() as cursor:
            cursor.execute(f"SELECT * FROM {table} ORDER BY 1")
            columns = [column.name for column in cursor.description]
            rows = cursor.fetchall()
        target_cursor.execute(
            "SELECT COLUMN_NAME, CHARACTER_MAXIMUM_LENGTH FROM information_schema.columns "
            "WHERE table_schema = DATABASE() AND table_name = %s ORDER BY ORDINAL_POSITION",
            (table,),
        )
        target_columns = dict(target_cursor.fetchall())
        if set(columns) != set(target_columns):
            raise RuntimeError(f"Esquema diferente em {table}; migração abortada.")
        target_cursor.execute(f"SELECT COUNT(*) FROM `{table}`")
        if target_cursor.fetchone()[0]:
            raise RuntimeError(f"Destino não está vazio: {table}; migração abortada.")
        for row in rows:
            for column, value in zip(columns, row):
                maximum = target_columns[column]
                if maximum is not None and value is not None and isinstance(value, str) and len(value) > maximum:
                    raise RuntimeError(f"Valor excede largura MySQL em {table}.{column}; migração abortada.")
        snapshots.append((table, columns, rows, digest(rows)))
        print(f"{table}: {len(rows)} linhas inventariadas")
    if not apply:
        print("Pré-verificação concluída; banco MySQL não foi alterado.")
        return
    try:
        for table, columns, rows, expected in snapshots:
            names = ", ".join(f"`{column}`" for column in columns)
            placeholders = ", ".join(["%s"] * len(columns))
            statement = f"INSERT INTO `{table}` ({names}) VALUES ({placeholders})"
            for start in range(0, len(rows), 500):
                target_cursor.executemany(
                    statement, [tuple(normalize(value) for value in row) for row in rows[start:start + 500]],
                )
            target_cursor.execute(f"SELECT {names} FROM `{table}` ORDER BY 1")
            actual = target_cursor.fetchall()
            if len(actual) != len(rows) or digest(actual) != expected:
                raise RuntimeError(f"Verificação de conteúdo falhou em {table}; transação revertida.")
            print(f"{table}: {len(actual)} linhas verificadas")
        target.commit()
    except BaseException:
        target.rollback()
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="copy after validated backup; default is read-only")
    args = parser.parse_args()
    source_url = os.environ.get("SOURCE_DATABASE_URL")
    target_url = os.environ.get("TARGET_DATABASE_URL")
    if not source_url or not target_url:
        parser.error("configure SOURCE_DATABASE_URL e TARGET_DATABASE_URL em ambiente seguro")
    with psycopg.connect(source_url) as source, connect_mysql(target_url) as target:
        run(source, target, args.apply)


if __name__ == "__main__":
    main()
