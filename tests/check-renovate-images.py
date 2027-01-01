#!/usr/bin/env python3
"""Verify zero drift between evaluated Nix container images (`lib.ciImages`) and `renovate.json5`.

Uses `nix eval --json .#lib.ciImages` as the single source of truth for all deployed stack
container images, then applies the exact regex `customManagers` from `renovate.json5` across
`quadlet-stacks/**/*.nix` to confirm:
  1. Every evaluated container image is tracked by Renovate (unless explicitly allowlisted).
  2. Every Docker image tracked by Renovate corresponds to an evaluated container image.
"""

from __future__ import annotations

import json
import pathlib
import re
import subprocess
import sys

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
RENOVATE_CONFIG = REPO_ROOT / "renovate.json5"
STACKS_DIR = REPO_ROOT / "quadlet-stacks"

# Intentionally untracked floating tags (must document reason)
UNTRACKED_ALLOWLIST: set[str] = {
    # Floating `latest` (`server` tag) until llama.cpp v1.3+ (see quadlet-stacks/llama-cpp/default.nix)
    "ghcr.io/ggml-org/llama.cpp:server",
}

# Coupled images whose tag is derived from another Renovate-tracked image in the same stack
COUPLED_IMAGE_PREFIXES: dict[str, str] = {
    # Shares `imageVersion` with `ghcr.io/immich-app/immich-server`
    "ghcr.io/immich-app/immich-machine-learning:": "ghcr.io/immich-app/immich-server:",
}

SKIP_DIRS = {"template", "test"}


def strip_json5(text: str) -> str:
    """Convert JSON5 (comments + trailing commas) into strict JSON without touching strings."""
    out: list[str] = []
    i = 0
    n = len(text)
    in_str = False
    quote = ""
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if ch == quote:
                in_str = False
            i += 1
            continue
        if ch in ('"', "'"):
            in_str = True
            quote = ch
            out.append(ch)
            i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "/":
            i += 2
            while i < n and text[i] != "\n":
                i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i += 2
        else:
            out.append(ch)
            i += 1
    no_comments = "".join(out)
    # Remove trailing commas before `}` or `]` outside strings
    result: list[str] = []
    in_str = False
    i = 0
    n = len(no_comments)
    while i < n:
        ch = no_comments[i]
        if in_str:
            result.append(ch)
            if ch == "\\" and i + 1 < n:
                result.append(no_comments[i + 1])
                i += 2
                continue
            if ch == quote:
                in_str = False
            i += 1
            continue
        if ch in ('"', "'"):
            in_str = True
            quote = ch
            result.append(ch)
            i += 1
        elif ch == ",":
            j = i + 1
            while j < n and no_comments[j] in " \t\r\n":
                j += 1
            if j < n and no_comments[j] in "}]":
                i += 1
                continue
            result.append(ch)
            i += 1
        else:
            result.append(ch)
            i += 1
    return "".join(result)


def js_regex_to_python(pattern: str) -> re.Pattern[str]:
    """Translate Renovate RE2/JS named capture groups `(?<name>...)` to Python `(?P<name>...)`."""
    py_pat = re.sub(r"\(\?<([a-zA-Z_][a-zA-Z0-9_]*)>", r"(?P<\1>", pattern)
    return re.compile(py_pat)


def compile_file_pattern(pattern: str) -> re.Pattern[str]:
    """Compile a Renovate `managerFilePatterns` `/regex/` string."""
    if pattern.startswith("/") and pattern.endswith("/") and len(pattern) >= 2:
        return re.compile(pattern[1:-1])
    return re.compile(pattern)


def collect_renovate_docker_images() -> set[str]:
    cfg = json.loads(strip_json5(RENOVATE_CONFIG.read_text(encoding="utf-8")))
    managers = cfg.get("customManagers", [])
    nix_files = sorted(STACKS_DIR.rglob("*.nix"))

    tracked: set[str] = set()
    for mgr in managers:
        if mgr.get("customType") != "regex":
            continue
        ds_template = mgr.get("datasourceTemplate")
        file_pats = [compile_file_pattern(p) for p in mgr.get("managerFilePatterns", [])]
        match_pats = [js_regex_to_python(p) for p in mgr.get("matchStrings", [])]

        for nix_file in nix_files:
            rel = nix_file.relative_to(STACKS_DIR)
            if rel.parts[0] in SKIP_DIRS:
                continue
            rel_posix = nix_file.relative_to(REPO_ROOT).as_posix()
            if file_pats and not any(fp.search(rel_posix) for fp in file_pats):
                continue
            text = nix_file.read_text(encoding="utf-8")
            for mp in match_pats:
                for m in mp.finditer(text):
                    gd = m.groupdict()
                    ds = ds_template or gd.get("datasource")
                    if ds != "docker":
                        continue
                    dep = gd.get("depName")
                    ver = gd.get("currentValue")
                    if dep and ver:
                        digest = gd.get("currentDigest")
                        ref = f"{dep}:{ver}@{digest}" if digest else f"{dep}:{ver}"
                        tracked.add(ref)
    return tracked


def eval_ci_images() -> set[str]:
    r = subprocess.run(
        ["nix", "eval", "--json", f"path:{REPO_ROOT}#lib.ciImages"],
        check=True,
        capture_output=True,
        text=True,
    )
    images = json.loads(r.stdout)
    return set(images)


def main() -> int:
    evaluated = eval_ci_images()
    tracked = collect_renovate_docker_images()

    untracked: list[str] = []
    for img in sorted(evaluated):
        if img in tracked or img in UNTRACKED_ALLOWLIST:
            continue
        coupled_ok = False
        for prefix, parent_prefix in COUPLED_IMAGE_PREFIXES.items():
            if img.startswith(prefix):
                tag = img[len(prefix) :]
                if f"{parent_prefix}{tag}" in tracked:
                    coupled_ok = True
                    break
        if not coupled_ok:
            untracked.append(img)

    orphaned = sorted(tracked - evaluated)

    print(
        f"Evaluated {len(evaluated)} container image(s) via nix eval; "
        f"Renovate tracks {len(tracked)} Docker image(s)."
    )

    failed = False
    if untracked:
        failed = True
        print("\nERROR: Container image(s) in Nix config NOT tracked by renovate.json5:", file=sys.stderr)
        for img in untracked:
            print(f"  - {img}", file=sys.stderr)

    if orphaned:
        failed = True
        print(
            "\nERROR: Docker image(s) matched by renovate.json5 NOT present in lib.ciImages:",
            file=sys.stderr,
        )
        for img in orphaned:
            print(f"  - {img}", file=sys.stderr)

    if failed:
        return 1

    print("OK: Renovate Docker tracking is 100% aligned with nix eval .#lib.ciImages.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
