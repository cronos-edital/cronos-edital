#!/usr/bin/env python3
"""Generate a CycloneDX SBOM and fail CI on OSV findings at the configured level."""

from __future__ import annotations

import argparse
import json
import math
import subprocess
import sys
import urllib.request
from datetime import date
from pathlib import Path
from typing import Any

SEVERITIES = {"none": 0, "low": 1, "moderate": 2, "high": 3, "critical": 4}


def arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--deps-json", help="Output from `dart pub deps --json`.")
    parser.add_argument("--osv-response", help="Saved OSV querybatch response for deterministic tests.")
    parser.add_argument("--offline", action="store_true", help="Require --osv-response; do not access the OSV API.")
    parser.add_argument("--exceptions", default="security/osv-exceptions.json")
    parser.add_argument("--output-dir", default="security-reports")
    parser.add_argument("--fail-on-severity", choices=SEVERITIES, default="high")
    return parser.parse_args()


def dependency_graph(path: str | None) -> dict[str, Any]:
    if path:
        return json.loads(Path(path).read_text())
    result = subprocess.run(
        ["dart", "pub", "deps", "--json"], check=True, capture_output=True, text=True
    )
    return json.loads(result.stdout)


def hosted_packages(graph: dict[str, Any]) -> list[dict[str, str]]:
    return [
        {"name": package["name"], "version": package["version"]}
        for package in graph.get("packages", [])
        if package.get("source") == "hosted" and package.get("version")
    ]


def query_osv(packages: list[dict[str, str]], saved_response: str | None, offline: bool) -> dict[str, Any]:
    if saved_response:
        return json.loads(Path(saved_response).read_text())
    if offline:
        raise RuntimeError("--offline exige --osv-response")

    payload = json.dumps(
        {"queries": [{"package": {"ecosystem": "Pub", "name": item["name"]}, "version": item["version"]} for item in packages]}
    ).encode()
    request = urllib.request.Request(
        "https://api.osv.dev/v1/querybatch",
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def cvss_score(vector: str) -> float | None:
    if not vector.startswith("CVSS:3."):
        return None
    values = dict(item.split(":", 1) for item in vector.split("/")[1:] if ":" in item)
    try:
        av = {"N": 0.85, "A": 0.62, "L": 0.55, "P": 0.2}[values["AV"]]
        ac = {"L": 0.77, "H": 0.44}[values["AC"]]
        ui = {"N": 0.85, "R": 0.62}[values["UI"]]
        cia = {"H": 0.56, "L": 0.22, "N": 0.0}
        scope_changed = values["S"] == "C"
        pr = {"N": 0.85, "L": 0.68 if scope_changed else 0.62, "H": 0.5 if scope_changed else 0.27}[values["PR"]]
        impact_subscore = 1 - math.prod(1 - cia[values[key]] for key in ("C", "I", "A"))
    except KeyError:
        return None
    if impact_subscore <= 0:
        return 0.0
    impact = 7.52 * (impact_subscore - 0.029) - 3.25 * (impact_subscore - 0.02) ** 15 if scope_changed else 6.42 * impact_subscore
    exploitability = 8.22 * av * ac * pr * ui
    raw = min(1.08 * (impact + exploitability), 10) if scope_changed else min(impact + exploitability, 10)
    return math.ceil(raw * 10 - 1e-9) / 10


def severity(vulnerability: dict[str, Any]) -> tuple[str, float | None]:
    scores = [
        score
        for entry in vulnerability.get("severity", [])
        if (score := cvss_score(entry.get("score", ""))) is not None
    ]
    score = max(scores) if scores else None
    if score is None:
        return "moderate", None
    if score >= 9:
        return "critical", score
    if score >= 7:
        return "high", score
    if score >= 4:
        return "moderate", score
    if score > 0:
        return "low", score
    return "none", score


def exceptions(path: str) -> dict[tuple[str, str, str], dict[str, str]]:
    document = json.loads(Path(path).read_text())
    if document.get("version") != 1:
        raise RuntimeError("Arquivo de exceções OSV deve usar version 1")
    result = {}
    for entry in document.get("exceptions", []):
        for field in ("id", "package", "version", "expires", "justification"):
            if not entry.get(field):
                raise RuntimeError(f"Exceção OSV sem campo obrigatório: {field}")
        result[(entry["id"], entry["package"], entry["version"])] = entry
    return result


def write_bom(packages: list[dict[str, str]], output: Path) -> None:
    components = [
        {
            "type": "library",
            "name": package["name"],
            "version": package["version"],
            "purl": f"pkg:pub/{package['name']}@{package['version']}",
        }
        for package in packages
    ]
    output.write_text(json.dumps({"bomFormat": "CycloneDX", "specVersion": "1.5", "version": 1, "components": components}, indent=2) + "\n")


def main() -> int:
    args = arguments()
    graph = dependency_graph(args.deps_json)
    packages = hosted_packages(graph)
    output_dir = Path(args.output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    write_bom(packages, output_dir / "bom.cyclonedx.json")

    response = query_osv(packages, args.osv_response, args.offline)
    results = response.get("results")
    if not isinstance(results, list) or len(results) != len(packages):
        raise RuntimeError(
            "Resposta OSV incompleta: cada dependência consultada deve ter um resultado"
        )
    approved = exceptions(args.exceptions)
    findings: list[dict[str, Any]] = []
    threshold = SEVERITIES[args.fail_on_severity]
    blocked = False

    for package, result in zip(packages, results):
        for vulnerability in result.get("vulns", []):
            level, score = severity(vulnerability)
            entry = {
                "id": vulnerability["id"],
                "package": package["name"],
                "version": package["version"],
                "severity": level.upper(),
                "cvss": score,
                "summary": vulnerability.get("summary", ""),
            }
            exception = approved.get((entry["id"], entry["package"], entry["version"]))
            if exception and date.fromisoformat(exception["expires"]) >= date.today():
                entry["exception"] = {"expires": exception["expires"], "justification": exception["justification"]}
            elif SEVERITIES[level] >= threshold:
                blocked = True
            findings.append(entry)

    report = {"fail_on_severity": args.fail_on_severity.upper(), "findings": findings}
    (output_dir / "osv-vulnerabilities.json").write_text(json.dumps(report, indent=2) + "\n")
    for finding in findings:
        print(f"{finding['severity']}: {finding['id']} in {finding['package']}@{finding['version']}")
    print(f"SBOM: {output_dir / 'bom.cyclonedx.json'}")
    return 1 if blocked else 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError, json.JSONDecodeError) as error:
        print(f"dependency audit failed: {error}", file=sys.stderr)
        raise SystemExit(2)
