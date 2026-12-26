#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="${BASE_DIR:-/root/vladclaw}"
REPORT_DIR="${REPORT_DIR:-$BASE_DIR/ikabay-ops/reports}"
CHECK_TIMEOUT="${CHECK_TIMEOUT:-180}"
NETWORK_TIMEOUT="${NETWORK_TIMEOUT:-20}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)-$$"
REPORT_FILE="$REPORT_DIR/global-check-$STAMP.md"

mkdir -p "$REPORT_DIR"
# One run at a time; do not start a second worker or timer.
exec 9>"$REPORT_DIR/.global-check.lock"
if ! flock -n 9; then echo "SKIP: global check already running"; exit 75; fi

repos=(
  "DELIKREOL|npm run typecheck;npm run lint;npm run build;npm run test:e2e"
  "anbaybot|npm run typecheck;npm run lint;npm run build"
  "Kaygo|pnpm run typecheck;pnpm run build"
)
urls=(
  "DELIKREOL|https://delikreol.com/"
  "anbaybot|https://cvlad97.github.io/anbaybot/"
  "Kaygo|https://cvlad97.github.io/Kaygo/"
)

printf '# Global Checks - %s\n\n' "$STAMP" >"$REPORT_FILE"
overall_fail=0
run_cmd() {
  local repo="$1" cmd="$2" rc=0
  local -a argv=()
  read -r -a argv <<< "$cmd"
  printf -- '- `%s`\n' "$cmd" >>"$REPORT_FILE"
  (cd "$BASE_DIR/$repo" && timeout --kill-after=10s "${CHECK_TIMEOUT}s" "${argv[@]}") >>"$REPORT_FILE" 2>&1 || rc=$?
  if (( rc == 0 )); then printf '  - status: PASS\n' >>"$REPORT_FILE"
  else printf '  - status: FAIL (exit %s)\n' "$rc" >>"$REPORT_FILE"; overall_fail=1; fi
}

for entry in "${repos[@]}"; do
  repo="${entry%%|*}"; cmd_list="${entry#*|}"
  printf '## Repo: %s\n\n' "$repo" >>"$REPORT_FILE"
  if [[ ! -d "$BASE_DIR/$repo" ]] || ! git -C "$BASE_DIR/$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    printf -- '- BLOCKED: repository missing or not a Git worktree\n\n' >>"$REPORT_FILE"; overall_fail=1; continue
  fi
  local_sha="$(git -C "$BASE_DIR/$repo" rev-parse HEAD 2>/dev/null || true)"
  # HEAD resolves the actual remote default rather than assuming main.
  remote_sha="$(timeout --kill-after=5s "${NETWORK_TIMEOUT}s" git -C "$BASE_DIR/$repo" ls-remote origin HEAD 2>>"$REPORT_FILE" | awk 'NR==1 {print $1}' || true)"
  if dirty_status="$(git -C "$BASE_DIR/$repo" status --porcelain 2>>"$REPORT_FILE")"; then
    dirty="$(printf '%s\n' "$dirty_status" | awk 'NF{n++} END{print n+0}')"
  else dirty=UNKNOWN; fi
  printf -- '- local sha: `%s`\n- remote HEAD: `%s`\n- dirty files: `%s`\n' "${local_sha:-UNKNOWN}" "${remote_sha:-UNKNOWN}" "$dirty" >>"$REPORT_FILE"
  if [[ -n "$local_sha" && -n "$remote_sha" && "$local_sha" == "$remote_sha" && "$dirty" == 0 ]]; then
    printf -- '- sync: YES\n' >>"$REPORT_FILE"
  else printf -- '- sync: NO / UNKNOWN\n' >>"$REPORT_FILE"; overall_fail=1; fi
  printf '\n### Commands\n' >>"$REPORT_FILE"
  IFS=';' read -r -a commands <<<"$cmd_list"
  for cmd in "${commands[@]}"; do run_cmd "$repo" "$cmd"; done
  printf '\n' >>"$REPORT_FILE"
done

printf '## Public URLs\n\n' >>"$REPORT_FILE"
for entry in "${urls[@]}"; do
  name="${entry%%|*}"; url="${entry#*|}"
  code="$(curl --connect-timeout 5 --max-time "$NETWORK_TIMEOUT" -s -L -o /dev/null -w '%{http_code}' "$url" || true)"
  printf -- '- %s: [%s](%s) -> HTTP `%s`\n' "$name" "$url" "$url" "${code:-unknown}" >>"$REPORT_FILE"
  [[ "$code" == 200 ]] || overall_fail=1
done
if (( overall_fail == 0 )); then result=PASS; else result=FAIL; fi
printf '\n## Result: %s\n' "$result" >>"$REPORT_FILE"
echo "$result: $REPORT_FILE"
exit "$overall_fail"
