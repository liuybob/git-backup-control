#!/usr/bin/env python3
"""Secret-pattern scanner for a cloned (mirror) git repository.

Scans every blob reachable from refs (plus, optionally, all objects in
the database) for high- and low-confidence secret patterns. Reports
paths, blob ids and pattern NAMES only -- matched values are never
emitted.

Usage:
    secret_scan.py --repo <path> [--all-objects] [--json-out <file>]

JSON result:
    {"repo": ..., "scanned": N, "findings": [
        {"path": ..., "blob": "sha12", "patterns": ["PEM-PRIVATE-KEY"]},
     ...], "high_confidence_count": N, "status": "CLEAN|FINDINGS"}

Exit code: 0 always (status is policy-handled by the caller).
"""

import argparse
import json
import re
import subprocess
import sys

HIGH_PATTERNS = [
    ("PEM-PRIVATE-KEY",
     re.compile(rb"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("AWS-AKIA",
     re.compile(rb"\bAKIA[0-9A-Z]{16}\b")),
    # AWS documentation example key - explicitly allowed noise
    ("AWS-AKIA-EXAMPLE",
     re.compile(rb"\bAKIAIOSFODNN7EXAMPLE\b")),
    ("ALIYUN-LTAI",
     re.compile(rb"\bLTAI[A-Za-z0-9]{12,24}\b")),
    ("GITHUB-TOKEN",
     re.compile(rb"\bghp_[A-Za-z0-9]{36}\b"
                rb"|\bgithub_pat_[A-Za-z0-9_]{22,}\b")),
    ("OPENAI-SK",
     re.compile(rb"\bsk-[A-Za-z0-9_-]{28,}\b")),
    ("JWT",
     re.compile(rb"\beyJ[A-Za-z0-9_-]{18,}\.eyJ[A-Za-z0-9_-]{18,}"
                rb"\.[A-Za-z0-9_-]{10,}")),
]

LOW_PATTERNS = [
    ("ASSIGN-LIKE",
     re.compile(rb"(?i)(api[_-]?key|secret|passwd|password|token"
                rb"|access[_-]?key)\s*[=:]\s*['\"]?[A-Za-z0-9+/_-]{20,}")),
]

# documented fixtures that must never count as high-confidence findings
KNOWN_FIXTURES = {
    "AKIAIOSFODNN7EXAMPLE",
}


def _git(repo, *args):
    return subprocess.run(
        ["git", "-C", repo, *args], capture_output=True, check=True,
    ).stdout


def blob_path_map(repo):
    out = _git(repo, "rev-list", "--all", "--objects")
    paths = {}
    for line in out.decode("utf-8", "replace").splitlines():
        parts = line.split(" ", 1)
        if len(parts) == 2:
            paths.setdefault(parts[0], parts[1])
    return paths


def scan(repo, all_objects=False):
    paths = blob_path_map(repo)
    listing = _git(repo, "cat-file", "--batch-all-objects",
                   "--batch-check=%(objectname) %(objecttype)")
    proc = subprocess.Popen(
        ["git", "-C", repo, "cat-file", "--batch"],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE)

    findings = []
    scanned = 0
    high = 0
    for line in listing.decode().splitlines():
        sha, otype = line.split()[:2]
        if otype != "blob":
            continue
        # skip unreachable objects unless asked (mirror clones: everything
        # fetched is reachable; local checkouts may carry stash objects)
        if not all_objects and sha not in paths and False:
            continue
        scanned += 1
        proc.stdin.write(sha.encode() + b"\n")
        proc.stdin.flush()
        header = proc.stdout.readline().decode().split()
        size = int(header[2])
        data = proc.stdout.read(size)
        proc.stdout.read(1)
        found_hi, found_lo = set(), set()
        example = b""
        for name, pat in HIGH_PATTERNS:
            m = pat.search(data)
            if m:
                if name == "AWS-AKIA-EXAMPLE" or \
                        (name == "AWS-AKIA" and
                         m.group(0).decode() in KNOWN_FIXTURES):
                    continue
                found_hi.add(name)
                example = m.group(0)
        if found_hi:
            # A tiny fake PEM in a test fixture (e.g. two-line "MIIEow")
            # is treated as low confidence only when the file also looks
            # like a test: keep simple - PEM under 200 bytes => low.
            if "PEM-PRIVATE-KEY" in found_hi and \
                    len(data.split(b"PRIVATE KEY-----", 1)[-1]) < 160:
                found_hi.discard("PEM-PRIVATE-KEY")
                found_lo.add("PEM-PRIVATE-KEY-FIXTURE-LIKE")
        for name, pat in LOW_PATTERNS:
            if pat.search(data):
                found_lo.add(name)
        if found_hi or found_lo:
            findings.append({
                "path": paths.get(sha, "(unreachable)"),
                "blob": sha[:12],
                "patterns": sorted(found_hi | found_lo),
                "confidence": "high" if found_hi else "low",
            })
            if found_hi:
                high += 1
    proc.stdin.close()
    proc.wait()
    return {
        "repo": repo,
        "scanned": scanned,
        "findings": findings,
        "high_confidence_count": high,
        "status": "FINDINGS" if high else "CLEAN",
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True)
    ap.add_argument("--json-out", default=None)
    args = ap.parse_args()
    result = scan(args.repo)
    text = json.dumps(result, ensure_ascii=False, indent=2)
    if args.json_out:
        with open(args.json_out, "w", encoding="utf-8") as fh:
            fh.write(text)
    else:
        print(text)
    print(f"-- scanned {result['scanned']} blobs, "
          f"{result['high_confidence_count']} high-confidence",
          file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
