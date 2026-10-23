#!/usr/bin/env python3
"""Copy the existing admin SPA to non-public Laravel resources."""
from pathlib import Path
from shutil import copy2

root = Path(__file__).resolve().parents[2]
source = root / 'web'
target = root / 'laravel' / 'resources' / 'admin'
for path in source.rglob('*'):
    if not path.is_file():
        continue
    relative = path.relative_to(source)
    if path.suffix not in {'.html', '.css', '.js', '.woff', '.woff2'}:
        raise SystemExit(f'Unexpected asset type: {relative}')
    destination = target / relative
    destination.parent.mkdir(parents=True, exist_ok=True)
    copy2(path, destination)
print(f'Copied {len(list(target.rglob("*")))} paths into {target}')
