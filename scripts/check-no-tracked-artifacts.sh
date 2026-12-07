#!/usr/bin/env bash
# Fails if generated or agent-local artifacts are tracked in git.
# Past mistakes this catches:
# - BenchmarkResults.xcresult + benchmark-results.log (fd13993)
# - .cursor/debug-*.log (0498df0, a5384e5; cleaned in #6)
# - .codex-artifacts/*.png (61cbe65)
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -z "${ROOT}" ]]; then
  echo "error: run from inside the git repository" >&2
  exit 1
fi

cd "${ROOT}"

mapfile -t TRACKED < <(
  git ls-files -z -- \
    '.cursor' \
    '.cursor/**' \
    '.codex-artifacts' \
    '.codex-artifacts/**' \
    'benchmark-results.log' \
    '*.xcresult' \
    '*.xcresult/**' \
    | tr '\0' '\n' \
    | sed '/^$/d' \
    | sort -u
)

if ((${#TRACKED[@]} == 0)); then
  echo "OK: no tracked local/agent/build artifacts"
  exit 0
fi

cat >&2 <<'MSG'
error: generated or agent-local artifacts are tracked in git.

Do not commit Xcode result bundles, benchmark logs, .cursor debug logs,
or .codex-artifacts screenshots. They belong in .gitignore and CI uploads.

Fix:
  1. Ensure .gitignore lists *.xcresult/, benchmark-results.log, .cursor/, .codex-artifacts/
  2. Remove them from the index: git rm -r --cached -- <paths>
  3. Keep producing them locally / in CI; upload via Actions artifacts instead

Tracked paths:
MSG

printf '  %s\n' "${TRACKED[@]}" >&2
exit 1
