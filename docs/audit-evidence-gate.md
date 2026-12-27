# Audit evidence gate (offline)

Use the existing QA runner to produce a JSON report, then run `python3 scripts/audit-verdict.py report.json`. This is a read-only metadata check, not a penetration test, deployment check, or proof of commercial readiness. Do not copy real customer data or secrets into reports.

Each report must declare project, scope, target (QA or PROD), version, required_gates (pre-established IDs), and gates. A gate contains id, priority (P0/P1/P2), status (PASS/FAIL/BLOCKED/NOT_TESTED/NA), required_level (STATIC/QA/PROD), and evidence entries (level, version, timezone-aware timestamp, source and observed result). NA requires a reason and is not accepted for mandatory gates. Required production gates must include PROD evidence. No evidence from a different version or environment counts.

Exit 0: evidence metadata checks passed for the declared scope, 1: NO-GO, 2: invalid report. Check evidence itself independently and keep actual user acceptance separate. Do not start a parallel worker; invoke from the existing approved QA workflow once a report exists. Rollback: stop invoking the optional script; no system configuration is modified.
