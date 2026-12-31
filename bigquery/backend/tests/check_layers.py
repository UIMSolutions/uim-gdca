#!/usr/bin/env python3
"""Report imports that break the layer rules of the hexagonal architecture.

Usage: python3 tests/check_layers.py (exit code 1 if there are violations)
"""
import re
import sys
from pathlib import Path

APP = "uim.gdc.bigquery."
# layer -> other packages of the application it may import
ALLOWED = {
    "domain": [],
    "ports": ["domain", "application.dtos"],
    "application": ["domain", "ports"],
    "infrastructure": ["domain", "ports"],
    "persistence": ["domain", "ports"],
    "presentation": ["domain", "ports", "application.dtos", "infrastructure.configuration"],
}
FRAMEWORK_FREE = ("domain", "ports", "application")
IMPORT = re.compile(r"\bimport\s+([^;()]+);")
COMMENT = re.compile(r"/\*.*?\*/|/\+.*?\+/|//[^\n]*", re.S)

source = Path(__file__).resolve().parent.parent / "source"
root = source.joinpath(*APP.split(".")[:-1])


def allowed(layer, module):
    if module.startswith(APP):
        inner = module[len(APP):] + "."
        return any(inner.startswith(package + ".") for package in [layer, *ALLOWED[layer]])
    if module + "." == APP:
        return False  # the package of everything
    return layer not in FRAMEWORK_FREE or module.split(".")[0] != "vibe"


files = imports = violations = 0
for file in sorted(root.glob("*/**/*.d")):
    layer = file.relative_to(root).parts[0]
    if layer not in ALLOWED:
        sys.exit(f"{file}: unknown layer {layer}")
    files += 1
    code = COMMENT.sub(lambda match: "\n" * match.group().count("\n"), file.read_text(encoding="utf-8"))
    for match in IMPORT.finditer(code):
        # "a, b" lists modules; in "a : x, y" only a is a module
        for part in match.group(1).split(":")[0].split(","):
            module = part.split("=")[-1].strip()
            imports += module.startswith(APP)
            if not allowed(layer, module):
                violations += 1
                line = code.count("\n", 0, match.start()) + 1
                print(f"{file.relative_to(source.parent)}:{line}: {layer} must not import {module}")

if imports == 0:
    sys.exit(f"no imports of {APP}* found below {root}")
print(f"{files} files, {imports} imports between modules of the application, {violations} violations")
sys.exit(1 if violations else 0)
