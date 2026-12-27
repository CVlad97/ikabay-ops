#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="${BASE_DIR:-/root/vladclaw}"
REPORT_DIR="${REPORT_DIR:-$BASE_DIR/ikabay-ops/reports}"
NETWORK_TIMEOUT="${NETWORK_TIMEOUT:-20}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)-$$"
REPORT_FILE="$REPORT_DIR/global-check-$STAMP.md"

mkdir -p "$REPORT_DIR"
# One run at a time; do not start a second worker or timer.
exec 9>"$REPORT_DIR/.global-check.lock"
if ! flock -n 9; then echo "SKIP: global check already running"; exit 75; fi

# This periodic monitor is read-only with respect to project worktrees.
# Build/E2E belong to the existing isolated QA runner, never the live checkout.
export GIT_OPTIONAL_LOCKS=0
export GIT_TERMINAL_PROMPT=0
repos=(DELIKREOL anbaybot Kaygo)
urls=(
  "DELIKREOL|https://delikreol.com/"
  "anbaybot|https://cvlad97.github.io/anbaybot/"
  "Kaygo|https://cvlad97.github.io/Kaygo/"
)

printf '# Global Checks - %s\n\n' "$STAMP" >"$REPORT_FILE"
overall_fail=0
for repo in "${repos[@]}"; do
  printf '## Repo: %s\n\n' "$repo" >>"$REPORT_FILE"
  if [[ ! -d "$BASE_DIR/$repo" ]] || ! inside="$(git -C "$BASE_DIR/$repo" rev-parse --is-inside-work-tree 2>/dev/null)" || [[ "$inside" != true ]]; then
    printf -- '- BLOCKED: repository missing or not a Git worktree\n\n' >>"$REPORT_FILE"; overall_fail=1; continue
  fi
  if ! local_sha="$(git -C "$BASE_DIR/$repo" rev-parse --verify HEAD 2>/dev/null)"; then local_sha=; fi
  # HEAD resolves the actual remote default rather than assuming main.
  # Do not put remote stderr (which may contain credentials) in evidence.
  if remote_sha="$(timeout --kill-after=5s "${NETWORK_TIMEOUT}s" git -C "$BASE_DIR/$repo" ls-remote origin HEAD 2>/dev/null | awk 'NR==1 {print $1}')"; then :; else remote_sha=; fi
  # Accept only complete object IDs before comparing or logging output.
  sha_pattern='^([0-9a-f]{40}|[0-9a-f]{64})"$(git -C "$BASE_DIR/$repo" status --porcelain 2>/dev/null)"; then
    dirty="$(printf '%s\n' "$dirty_status" | awk 'NF{n++} END{print n+0}')"
  else dirty=UNKNOWN; fi
  printf -- '- local sha: `%s`\n- remote HEAD: `%s`\n- dirty files: `%s`\n' "${local_sha:-UNKNOWN}" "${remote_sha:-UNKNOWN}" "$dirty" >>"$REPORT_FILE"
  if [[ -n "$local_sha" && -n "$remote_sha" && "$local_sha" == "$remote_sha" && "$dirty" == 0 ]]; then
    printf -- '- sync: YES\n' >>"$REPORT_FILE"
  else printf -- '- sync: NO / UNKNOWN\n' >>"$REPORT_FILE"; overall_fail=1; fi
  printf '\n- QA: UNVERIFIED (use existing isolated QA runner; no package scripts executed)\n\n' >>"$REPORT_FILE"
done

printf '## Public URLs\n\n' >>"$REPORT_FILE"
for entry in "${urls[@]}"; do
  name="${entry%%|*}"; url="${entry#*|}"
  if code="$(curl --connect-timeout 5 --max-time "$NETWORK_TIMEOUT" -s -L -o /dev/null -w '%{http_code}' "$url")"; then :; else code=transport_error; fi
  printf -- '- %s: [%s](%s) -> HTTP `%s`\n' "$name" "$url" "$url" "${code:-unknown}" >>"$REPORT_FILE"
  [[ "$code" == 200 ]] || overall_fail=1
done
# A healthy monitor is not proof of QA, deployment sync or commercial readiness.
if (( overall_fail == 0 )); then result=UNVERIFIED; overall_fail=2; else result=FAIL; fi
printf '\n## Result: %s\n' "$result" >>"$REPORT_FILE"
echo "$result: $REPORT_FILE"
exit "$overall_fail"

  [[ "$local_sha" =~ $sha_pattern ]] || local_sha=
  [[ "$remote_sha" =~ $sha_pattern ]] || remote_sha=
  if dirty_status="$(git -C "$BASE_DIR/$repo" status --porcelain 2>/dev/null)"; then
    dirty="$(printf '%s\n' "$dirty_status" | awk 'NF{n++} END{print n+0}')"
  else dirty=UNKNOWN; fi
  printf -- '- local sha: `%s`\n- remote HEAD: `%s`\n- dirty files: `%s`\n' "${local_sha:-UNKNOWN}" "${remote_sha:-UNKNOWN}" "$dirty" >>"$REPORT_FILE"
  if [[ -n "$local_sha" && -n "$remote_sha" && "$local_sha" == "$remote_sha" && "$dirty" == 0 ]]; then
    printf -- '- sync: YES\n' >>"$REPORT_FILE"
  else printf -- '- sync: NO / UNKNOWN\n' >>"$REPORT_FILE"; overall_fail=1; fi
  printf '\n- QA: UNVERIFIED (use existing isolated QA runner; no package scripts executed)\n\n' >>"$REPORT_FILE"
done

printf '## Public URLs\n\n' >>"$REPORT_FILE"
for entry in "${urls[@]}"; do
  name="${entry%%|*}"; url="${entry#*|}"
  if code="$(curl --connect-timeout 5 --max-time "$NETWORK_TIMEOUT" -s -L -o /dev/null -w '%{http_code}' "$url")"; then :; else code=transport_error; fi
  printf -- '- %s: [%s](%s) -> HTTP `%s`\n' "$name" "$url" "$url" "${code:-unknown}" >>"$REPORT_FILE"
  [[ "$code" == 200 ]] || overall_fail=1
done
# A healthy monitor is not proof of QA, deployment sync or commercial readiness.
if (( overall_fail == 0 )); then result=UNVERIFIED; overall_fail=2; else result=FAIL; fi
printf '\n## Result: %s\n' "$result" >>"$REPORT_FILE"
echo "$result: $REPORT_FILE"
exit "$overall_fail"
