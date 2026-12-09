"""Read assembler label files using only the Python standard library."""
from pathlib import Path
import re


def read_labels(path: Path) -> dict[str, int]:
    """Accept 64tass native, --simple-labels, or --vice-labels output."""
    labels: dict[str, int] = {}
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        match = re.match(r"\s*([A-Za-z_][\w.]*)\s*=\s*\$([0-9a-fA-F]+)", line)
        if match:
            labels[match[1]] = int(match[2], 16)
            continue
        match = re.match(r"\s*([A-Za-z_][\w.]*)\s*=\s*([0-9]+)\s*(?:;.*)?$", line)
        if match:
            labels[match[1]] = int(match[2])
            continue
        match = re.match(r"\s*al\s+(?:C:)?([0-9a-fA-F]+)\s+\.?([A-Za-z_][\w.]*)", line)
        if match:
            labels[match[2]] = int(match[1], 16)
            continue
        match = re.match(r"\s*([0-9a-fA-F]{4,6})\s+([A-Za-z_][\w.]*)", line)
        if match:
            labels[match[2]] = int(match[1], 16)
    return labels
