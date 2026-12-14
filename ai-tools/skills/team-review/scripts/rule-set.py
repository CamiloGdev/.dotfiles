#!/usr/bin/env python3
"""Resolve and verify the OCR rule set for a team-review session.

Reads references/rule-sets.json (the layer registry). Knows no language or
domain by name: everything comes from the registry.

  rule-set.py detect  [--repo DIR] [FILE...]
  rule-set.py resolve [--repo DIR] [--domain ID]
  rule-set.py verify  [--repo DIR] [--domain ID] [--rule PATH] FILE...

Exit codes: 0 ok, 1 cannot resolve / usage / ocr error, 2 coverage gap
(domain rule set not applied or expected rule IDs missing).
"""
import argparse
import json
import os
import re
import subprocess
import sys

SKILL_DIR = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
REGISTRY = os.path.join(SKILL_DIR, "references", "rule-sets.json")


def load_registry():
    with open(REGISTRY, encoding="utf-8") as fh:
        return json.load(fh)


def glob_to_regex(glob):
    out, i = "", 0
    while i < len(glob):
        if glob.startswith("**/", i):
            out, i = out + "(?:.*/)?", i + 3
        elif glob.startswith("**", i):
            out, i = out + ".*", i + 2
        elif glob[i] == "*":
            out, i = out + "[^/]*", i + 1
        elif glob[i] == "?":
            out, i = out + "[^/]", i + 1
        elif glob[i] == "{":
            end = glob.index("}", i)
            alts = glob[i + 1:end].split(",")
            out, i = out + "(?:" + "|".join(re.escape(a) for a in alts) + ")", end + 1
        else:
            out, i = out + re.escape(glob[i]), i + 1
    return re.compile("^" + out + "$")


def matches(path, globs):
    return any(glob_to_regex(g).match(path) for g in globs)


def repo_root(repo):
    try:
        top = subprocess.run(["git", "-C", repo, "rev-parse", "--show-toplevel"],
                             capture_output=True, text=True, check=True).stdout.strip()
        return os.path.realpath(top)
    except (subprocess.CalledProcessError, FileNotFoundError):
        return os.path.realpath(repo)


def skill_roots(repo):
    """Search order: env override, .agents/skills in the repo or any ancestor,
    ~/.agents/skills, then the directory that physically holds this skill."""
    roots = [p for p in os.environ.get("TEAM_REVIEW_SKILL_ROOTS", "").split(os.pathsep) if p]
    cur = repo
    while True:
        roots.append(os.path.join(cur, ".agents", "skills"))
        parent = os.path.dirname(cur)
        if parent == cur:
            break
        cur = parent
    roots.append(os.path.expanduser("~/.agents/skills"))
    roots.append(os.path.dirname(SKILL_DIR))
    seen, out = set(), []
    for r in roots:
        if r not in seen:
            seen.add(r)
            out.append(r)
    return out


def find_skill_file(repo, skill, rel):
    tried = []
    for root in skill_roots(repo):
        cand = os.path.join(root, skill, rel)
        tried.append(cand)
        if os.path.isfile(cand):
            return os.path.realpath(cand), tried
    return None, tried


def get_domain(reg, domain_id):
    for d in reg["domains"]:
        if d["id"] == domain_id:
            return d
    ids = ", ".join(d["id"] for d in reg["domains"]) or "(none)"
    raise SystemExit("error: unknown domain '%s' (registered: %s)" % (domain_id, ids))


def resolve(reg, repo, domain_id):
    res = {"repo": repo, "domain": domain_id, "repo_rule": None, "domain_rule_set": None,
           "decision": None, "rule_arg": [], "warnings": [], "errors": []}
    repo_rule = os.path.join(repo, ".opencodereview", "rule.json")
    if os.path.isfile(repo_rule):
        res["repo_rule"] = repo_rule
    domain = get_domain(reg, domain_id) if domain_id else None
    if domain and domain.get("rule_set"):
        rs = domain["rule_set"]
        path, tried = find_skill_file(repo, rs["skill"], rs["path"])
        if path:
            try:
                with open(path, encoding="utf-8") as fh:
                    if not json.load(fh).get("rules"):
                        res["errors"].append("%s has no 'rules' array" % path)
                        path = None
            except (OSError, ValueError) as exc:
                res["errors"].append("%s is not valid JSON: %s" % (path, exc))
                path = None
        else:
            res["errors"].append("rule set %s/%s not found; tried: %s"
                                 % (rs["skill"], rs["path"], ", ".join(tried)))
        res["domain_rule_set"] = path
    if res["repo_rule"]:
        res["decision"] = "repo"
        if domain:
            res["warnings"].append(
                "repo rule.json wins over the %s rule set; run 'verify' to confirm it cites the "
                "domain IDs. Passing --rule %s would override it on matching paths."
                % (domain_id, res["domain_rule_set"] or "<domain rule set>"))
        res["errors"] = []
    elif domain:
        if res["domain_rule_set"]:
            res["decision"] = "domain"
            res["rule_arg"] = ["--rule", res["domain_rule_set"]]
        else:
            res["decision"] = "unresolved"
            res["errors"].append("refusing to fall back to generic rules for domain '%s'"
                                 % domain_id)
    else:
        res["decision"] = "ocr-default"
        res["warnings"].append("no domain layer: OCR global/system rules apply")
    return res


def cmd_resolve(reg, args):
    res = resolve(reg, args.repo, args.domain)
    print(json.dumps(res, indent=2))
    return 1 if res["errors"] else 0


def tracked_files(repo):
    try:
        out = subprocess.run(["git", "-C", repo, "ls-files"], capture_output=True,
                             text=True, check=True).stdout
        return [l for l in out.splitlines() if l]
    except (subprocess.CalledProcessError, FileNotFoundError):
        return []


def cmd_detect(reg, args):
    repo_files = tracked_files(args.repo)
    files = args.files or repo_files
    counts = {}
    for lang in reg["languages"]:
        n = sum(1 for f in files if os.path.splitext(f)[1] in lang["extensions"])
        if n:
            counts[lang["id"]] = n
    langs = sorted(counts, key=counts.get, reverse=True)
    domains = []
    name = os.path.basename(args.repo)
    for d in reg["domains"]:
        det, signals = d.get("detect", {}), []
        for pat in det.get("any_path", []):
            rx = glob_to_regex(pat + "/**")
            if any(rx.match(f) for f in repo_files or files):
                signals.append("path " + pat)
        for fname, needle in det.get("file_contains", {}).items():
            p = os.path.join(args.repo, fname)
            if os.path.isfile(p):
                with open(p, encoding="utf-8", errors="replace") as fh:
                    if needle in fh.read():
                        signals.append("%s contains %s" % (fname, needle))
        rx = det.get("repo_name_regex")
        if rx and re.search(rx, name):
            signals.append("repo name " + name)
        if signals:
            domains.append({"id": d["id"], "skill": d["skill"], "signals": signals,
                            "language_present": d.get("language") in counts})
    gates = sorted({g for f in files for g, spec in reg["base"]["gates"].items()
                    if matches(f, spec["paths"])})
    print(json.dumps({"repo": args.repo, "languages": [
        {"id": l, "files": counts[l],
         "skill": next(x["skill"] for x in reg["languages"] if x["id"] == l)} for l in langs],
        "domain_candidates": domains, "gates_triggered": gates,
        "note": "Suggestions only: the user confirms the layers in the intake."}, indent=2))
    return 0


def run_ocr_rule(repo, rule_arg, files):
    cmd = ["ocr", "delegate", "rule", "--format", "json", "--repo", repo] + rule_arg + ["--"] + files
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, cwd=repo)
    except FileNotFoundError:
        raise SystemExit("error: 'ocr' CLI not found on PATH")
    if proc.returncode != 0:
        raise SystemExit("error: %s failed: %s" % (" ".join(cmd), proc.stderr.strip()))
    return cmd, json.loads(proc.stdout)


def cmd_verify(reg, args):
    res = resolve(reg, args.repo, args.domain)
    if args.rule:
        res["rule_arg"] = ["--rule", os.path.realpath(args.rule)]
        res["decision"] = "explicit"
        res["errors"] = []
    if res["errors"]:
        print(json.dumps({"resolution": res, "covered": False}, indent=2))
        return 1
    domain = get_domain(reg, args.domain) if args.domain else None
    cmd, out = run_ocr_rule(args.repo, res["rule_arg"], args.files)
    marker = (domain or {}).get("rule_set", {}).get("marker")
    rs_paths = []
    if domain and res["domain_rule_set"]:
        with open(res["domain_rule_set"], encoding="utf-8") as fh:
            rs_paths = [r["path"] for r in json.load(fh)["rules"]]
    report, gap = [], False
    for group in out.get("groups", []):
        text = group.get("rule", "")
        for f in group.get("files", []):
            entry = {"file": f, "source": group.get("source"), "pattern": group.get("pattern"),
                     "gates": []}
            if marker and matches(f, rs_paths):
                entry["domain_rule_applied"] = marker in text
                gap = gap or not entry["domain_rule_applied"]
            for gname, base_spec in reg["base"]["gates"].items():
                dspec = ((domain or {}).get("gates") or {}).get(gname)
                if dspec and matches(f, dspec["paths"]):
                    ids = dspec.get("rule_ids", [])
                    found = [i for i in ids if re.search(r"\b%s\b" % re.escape(i), text)]
                    missing = [i for i in ids if i not in found]
                    gap = gap or bool(missing)
                    entry["gates"].append({
                        "gate": gname, "layer": domain["id"], "doc": base_spec["doc"],
                        "ids_found": found, "ids_missing": missing,
                        "cite_from_style_guide": dspec.get("style_guide_ids", {})})
                elif matches(f, base_spec["paths"]):
                    entry["gates"].append({"gate": gname, "layer": "generic",
                                           "doc": base_spec["doc"]})
            report.append(entry)
    print(json.dumps({"resolution": res, "command": " ".join(cmd), "files": report,
                      "covered": not gap}, indent=2))
    if gap:
        print("WARNING: domain rule IDs missing from the resolved rules; do not declare "
              "the layer covered.", file=sys.stderr)
        return 2
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("detect", "resolve", "verify"):
        p = sub.add_parser(name)
        p.add_argument("--repo", default=".")
        if name != "detect":
            p.add_argument("--domain")
        if name == "verify":
            p.add_argument("--rule", help="explicit rule.json, overrides resolution")
        if name != "resolve":
            p.add_argument("files", nargs="*" if name == "detect" else "+")
    args = ap.parse_args()
    args.repo = repo_root(args.repo)
    reg = load_registry()
    return {"detect": cmd_detect, "resolve": cmd_resolve, "verify": cmd_verify}[args.cmd](reg, args)


if __name__ == "__main__":
    sys.exit(main())
