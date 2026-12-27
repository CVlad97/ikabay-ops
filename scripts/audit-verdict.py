#!/usr/bin/env python3
"""Check evidence metadata; never certify actual security or payment."""
import argparse
import datetime as dt
import json
import sys

LEVELS = {"STATIC", "QA", "PROD"}
STATUS = {"PASS", "FAIL", "BLOCKED", "NOT_TESTED", "NA"}
PRIORITIES = {"P0", "P1", "P2"}


def nonempty(x):
    return isinstance(x, str) and bool(x.strip())


def timestamp_ok(x):
    try:
        return dt.datetime.fromisoformat(x.replace("Z", "+00:00")).utcoffset() is not None
    except (AttributeError, TypeError, ValueError):
        return False


def assess(report):
    if not isinstance(report, dict):
        raise ValueError("report must be an object")
    for field in ("project", "scope", "version"):
        if not nonempty(report.get(field)):
            raise ValueError(f"missing {field}")
    if report.get("target") not in {"QA", "PROD"}:
        raise ValueError("invalid target")
    required = report.get("required_gates")
    if not isinstance(required, list) or not required or not all(nonempty(x) for x in required) or len(set(required)) != len(required):
        raise ValueError("required_gates must be a nonempty list of unique IDs")
    gates = report.get("gates")
    if not isinstance(gates, list):
        raise ValueError("gates must be a list")
    by_id, blockers, warnings = {}, [], []
    for gate in gates:
        if not isinstance(gate, dict) or not nonempty(gate.get("id")):
            raise ValueError("invalid gate")
        gid = gate["id"]
        if gid in by_id:
            raise ValueError(f"duplicate gate: {gid}")
        by_id[gid] = gate
        p, s, level = gate.get("priority"), gate.get("status"), gate.get("required_level")
        if p not in PRIORITIES or s not in STATUS or level not in LEVELS:
            raise ValueError(f"{gid}: invalid priority/status/level")
        evidence = gate.get("evidence", [])
        if not isinstance(evidence, list):
            raise ValueError(f"{gid}: evidence must be a list")
        proved = any(
            isinstance(e, dict) and e.get("level") == level
            and e.get("version") == report["version"]
            and timestamp_ok(e.get("timestamp"))
            and nonempty(e.get("source")) and nonempty(e.get("observed"))
            for e in evidence
        )
        critical = p == "P0" or gid in required
        if s == "NA":
            if critical or not nonempty(gate.get("reason")):
                blockers.append(f"{gid}: unjustified or required NA")
        elif s != "PASS" or not proved:
            (blockers if critical else warnings).append(f"{gid}: {s if s != 'PASS' else 'missing matching evidence'}")
    for gid in required:
        if gid not in by_id:
            blockers.append(f"{gid}: missing required gate")
    if report["target"] == "PROD":
        if not any(g["id"] in required and g["required_level"] == "PROD" for g in gates):
            blockers.append("missing required production gate")
    return {"verdict": "NO-GO" if blockers else "GO " + report["target"] + " (evidence metadata only)",
            "blockers": blockers, "warnings": warnings}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report")
    args = parser.parse_args()
    try:
        with open(args.report, encoding="utf-8") as f:
            result = assess(json.load(f))
    except (OSError, ValueError, TypeError, KeyError) as e:
        print(json.dumps({"verdict": "INVALID", "error": str(e)}, ensure_ascii=False))
        return 2
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 1 if result["blockers"] else 0


if __name__ == "__main__":
    sys.exit(main())
