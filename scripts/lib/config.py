#!/usr/bin/env python3
"""git-backup-control configuration engine.

Loads config/projects.yml + config/policy.yml, validates them against
JSON schemas (jsonschema if importable, otherwise a built-in minimal
validator covering the subset used by our schemas), enforces the URL
whitelists and placeholder rules, and resolves effective source/target
URLs.

No credential ever passes through this module. The target owner name is
read from the environment variable named by policy (target_owner_env).

CLI:
    config.py validate [cfgdir]
    config.py list [cfgdir]
    config.py list-enabled [cfgdir]
    config.py show <id> <field> [cfgdir]   field: name|source|target|
                                            target_repo|enabled
    config.py policy <key> [cfgdir]

Exit codes: 0 ok, 1 validation error, 2 usage, 3 missing environment
"""

import json
import os
import re
import sys

PLACEHOLDER = "PLACEHOLDER-UNVERIFIED"
REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))))


def _load_yaml(path):
    try:
        import yaml
    except ImportError:
        print("FATAL: PyYAML not available", file=sys.stderr)
        raise SystemExit(1)
    with open(path, "r", encoding="utf-8") as fh:
        return yaml.safe_load(fh)


def _load_json(path):
    with open(path, "r", encoding="utf-8") as fh:
        return json.load(fh)


# ------------------------------------------- minimal fallback validator

_TYPES = {
    "object": dict, "array": list, "string": str,
    "boolean": bool, "integer": int, "number": (int, float),
}


def _mini_check(inst, schema, path, errors):
    t = schema.get("type")
    if t is not None:
        py = _TYPES[t]
        if isinstance(inst, bool) and t in ("integer", "number"):
            errors.append(f"{path}: boolean is not {t}")
            return
        if not isinstance(inst, py):
            errors.append(f"{path}: expected {t}, got {type(inst).__name__}")
            return
    if "const" in schema and inst != schema["const"]:
        errors.append(f"{path}: must be {schema['const']!r}")
    if "enum" in schema and inst not in schema["enum"]:
        errors.append(f"{path}: {inst!r} not in {schema['enum']}")
    if isinstance(inst, str):
        if "pattern" in schema and not re.search(schema["pattern"], inst):
            errors.append(f"{path}: does not match {schema['pattern']}")
        if "minLength" in schema and len(inst) < schema["minLength"]:
            errors.append(f"{path}: shorter than minLength")
        if "maxLength" in schema and len(inst) > schema["maxLength"]:
            errors.append(f"{path}: longer than maxLength")
    if isinstance(inst, int) and not isinstance(inst, bool):
        if "minimum" in schema and inst < schema["minimum"]:
            errors.append(f"{path}: below minimum")
        if "maximum" in schema and inst > schema["maximum"]:
            errors.append(f"{path}: above maximum")
    if isinstance(inst, dict):
        for req in schema.get("required", []):
            if req not in inst:
                errors.append(f"{path}: missing required key {req!r}")
        props = schema.get("properties", {})
        if schema.get("additionalProperties") is False:
            for key in inst:
                if key not in props:
                    errors.append(f"{path}: unexpected key {key!r}")
        for key, sub in inst.items():
            if key in props:
                _mini_check(sub, props[key], f"{path}.{key}", errors)
    if isinstance(inst, list):
        if "minItems" in schema and len(inst) < schema["minItems"]:
            errors.append(f"{path}: fewer than minItems")
        item_schema = schema.get("items")
        if item_schema:
            for i, item in enumerate(inst):
                _mini_check(item, item_schema, f"{path}[{i}]", errors)
    if "anyOf" in schema:
        passed = False
        for sub in schema["anyOf"]:
            trial = []
            _mini_check(inst, sub, path, trial)
            if not trial:
                passed = True
                break
        if not passed:
            errors.append(f"{path}: matches none of anyOf branches")


def validate_schema(inst, schema, root="config"):
    errors = []
    try:
        from jsonschema import Draft7Validator
        for err in sorted(Draft7Validator(schema).iter_errors(inst),
                          key=str):
            errors.append(f"{root}: {err.message} at {list(err.path)}")
    except ImportError:
        _mini_check(inst, schema, root, errors)
    return errors


# ------------------------------------------------------------ semantic

def schemas_dir(cfgdir):
    cand = [
        os.environ.get("GIT_BACKUP_SCHEMAS_DIR", ""),
        os.path.join(os.path.dirname(cfgdir.rstrip("/")), "schemas"),
        os.path.join(REPO_ROOT, "schemas"),
    ]
    for c in cand:
        if c and os.path.isfile(os.path.join(c, "projects.schema.json")):
            return c
    raise SystemExit("FATAL: schemas directory not found")


def load(cfgdir):
    projects = _load_yaml(os.path.join(cfgdir, "projects.yml"))
    policy = _load_yaml(os.path.join(cfgdir, "policy.yml"))
    return projects, policy


def _is_file_url(u):
    return u.startswith(("file://", "/"))


def semantic_errors(projects, policy):
    errors = []
    ids = [p["id"] for p in projects["projects"]]
    if len(ids) != len(set(ids)):
        errors.append("duplicate project ids")

    for p in projects["projects"]:
        pid = p["id"]
        src = p["source"]

        if src == PLACEHOLDER:
            if p["enabled"]:
                errors.append(
                    f"project {pid}: placeholder source must not be enabled")
            continue

        if _is_file_url(src):
            if not policy["allow_file_sources"]:
                errors.append(
                    f"project {pid}: file source not allowed by policy")
            local = src.replace("file://", "", 1)
            if not os.path.isfile(os.path.join(local, "HEAD")):
                errors.append(
                    f"project {pid}: file source {src} is not a bare "
                    f"repository")
        else:
            host = policy["allowed_source_host"]
            org = policy["allowed_source_org"]
            pat = re.compile(
                r"^git@" + re.escape(host) + r":" + re.escape(org) +
                r"/[a-zA-Z0-9_.-]+\.git$")
            if not pat.match(src):
                errors.append(
                    f"project {pid}: source not whitelisted "
                    f"(expected git@{host}:{org}/<name>.git)")

        tgt = p["target_repo"]
        if _is_file_url(tgt):
            if not policy["allow_file_targets"]:
                errors.append(
                    f"project {pid}: file target not allowed by policy")
            if not tgt.rstrip("/").endswith(".git"):
                errors.append(
                    f"project {pid}: file target must be a bare .git path")
        else:
            allowed_map = policy.get("allowed_target_repos")
            if isinstance(allowed_map, dict) and allowed_map:
                expected = allowed_map.get(pid)
                if expected is None:
                    errors.append(
                        f"project {pid}: no allowed_target_repos entry")
                elif tgt != expected:
                    errors.append(
                        f"project {pid}: target_repo must be {expected!r} "
                        f"(whitelist)")
            else:
                expected = policy["target_repo_pattern"].format(id=pid)
                if tgt != expected:
                    errors.append(
                        f"project {pid}: target_repo must be {expected!r}")
    return errors


def validate(cfgdir):
    projects, policy = load(cfgdir)
    sdir = schemas_dir(cfgdir)
    errors = validate_schema(
        projects, _load_json(os.path.join(sdir, "projects.schema.json")),
        "projects.yml")
    errors += validate_schema(
        policy, _load_json(os.path.join(sdir, "policy.schema.json")),
        "policy.yml")
    if not errors:
        errors += semantic_errors(projects, policy)
    return errors


def resolve_target(p, policy):
    """Return the effective target URL for a project dict."""
    tgt = p["target_repo"]
    if _is_file_url(tgt):
        return tgt
    owner_env = policy["target_owner_env"]
    owner = os.environ.get(owner_env, "")
    if not owner:
        print(f"ERROR: environment {owner_env} is required to resolve "
              f"github target for {p['id']}", file=sys.stderr)
        raise SystemExit(3)
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]*", owner):
        print(f"ERROR: {owner_env} contains illegal characters",
              file=sys.stderr)
        raise SystemExit(3)
    host = policy["allowed_target_host"]
    return f"https://{host}/{owner}/{tgt}.git"


def get_project(cfgdir, pid):
    projects, policy = load(cfgdir)
    for p in projects["projects"]:
        if p["id"] == pid:
            return p, policy
    print(f"ERROR: unknown project id {pid!r}", file=sys.stderr)
    raise SystemExit(2)


# ----------------------------------------------------------------- cli

def main(argv):
    if not argv:
        print(__doc__)
        return 2
    cmd = argv[0]
    if cmd in ("validate", "list", "list-enabled"):
        cfgdir = argv[1] if len(argv) > 1 else os.path.join(
            REPO_ROOT, "config")
    elif cmd == "show":
        if len(argv) < 3:
            print("usage: show <id> <field> [cfgdir]", file=sys.stderr)
            return 2
        cfgdir = argv[3] if len(argv) > 3 else os.path.join(
            REPO_ROOT, "config")
    elif cmd == "policy":
        if len(argv) < 2:
            print("usage: policy <key> [cfgdir]", file=sys.stderr)
            return 2
        cfgdir = argv[2] if len(argv) > 2 else os.path.join(
            REPO_ROOT, "config")
    else:
        print(f"unknown command {cmd!r}", file=sys.stderr)
        return 2

    if cmd == "validate":
        errs = validate(cfgdir)
        for e in errs:
            print(f"VALIDATION ERROR: {e}", file=sys.stderr)
        if errs:
            return 1
        print("config OK")
        return 0

    projects, policy = load(cfgdir)

    if cmd == "list":
        for p in projects["projects"]:
            print(p["id"])
        return 0
    if cmd == "list-enabled":
        for p in projects["projects"]:
            if p["enabled"]:
                print(p["id"])
        return 0
    if cmd == "policy":
        key = argv[1]
        if key not in policy:
            print(f"unknown policy key {key!r}", file=sys.stderr)
            return 2
        val = policy[key]
        print(val if not isinstance(val, bool) else str(val).lower())
        return 0
    if cmd == "show":
        pid, field = argv[1], argv[2]
        p, pol = get_project(cfgdir, pid)
        if field == "target":
            print(resolve_target(p, pol))
        elif field in ("name", "source", "target_repo"):
            print(p[field])
        elif field == "enabled":
            print("true" if p["enabled"] else "false")
        else:
            print(f"unknown field {field!r}", file=sys.stderr)
            return 2
        return 0
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
