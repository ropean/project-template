#!/bin/sh
# Single entry point for all pre-flight checks. Runs from the pre-commit hook
# (.githooks/pre-commit) and, on pull requests, from CI (.github/workflows/ci.yml).
#
# The commit gets a quick check: project checks that do not fit into QUICK_LIMIT_SECONDS
# are skipped, judged by how long each took the last time on this machine. CI and a
# run without --staged do all of them.
#
# Section 1 is stack-agnostic and needs only git + POSIX sh.
# Section 2 is where each project wires in its own lint / format / type / test.
#
# Prints one line per check, PASS, FAIL or SKIP, and never the output of a tool.
#
# Usage: scripts/check.sh             # check every tracked file
#        scripts/check.sh --staged    # quick check of a commit: staged files, no slow checks
#        scripts/check.sh --verbose   # also print why a check failed (CI does this)
set -eu

cd "$(git rev-parse --show-toplevel)"

MODE=all
VERBOSE=0
for arg in "$@"; do
  case "$arg" in
    --staged) MODE=staged ;;
    --verbose) VERBOSE=1 ;;
    *) echo "Unknown option: $arg"; exit 2 ;;
  esac
done

QUICK_LIMIT_SECONDS=${QUICK_LIMIT_SECONDS:-10}
START=$(date +%s)
TOTAL=0
FAILED=0
SKIPPED=0
# <name> [time]
pass() { TOTAL=$((TOTAL + 1)); printf '  \033[32mPASS\033[0m %-20s %s\n' "$1" "${2:-}"; }
# <name> <details> [time]: the details are shown with --verbose only.
fail() {
  TOTAL=$((TOTAL + 1)); FAILED=$((FAILED + 1))
  printf '  \033[31mFAIL\033[0m %-20s %s\n' "$1" "${3:-}"
  if [ "$VERBOSE" -eq 1 ]; then printf '%s\n' "$2" | sed 's/^/       /'; fi
}
skip() { printf '  \033[33mSKIP\033[0m %s\n' "$1"; }

# Paths excluded from the whitespace / line-ending checks (generated or vendored).
EXCLUDES=":(exclude)**/node_modules/** :(exclude)**/vendor/** :(exclude)**/*.min.* \
:(exclude)**/*lock.json :(exclude)**/*.lock :(exclude)**/*-lock.yaml :(exclude)**/go.sum"

# List text files, one per line (git decides what is binary via .gitattributes).
# core.quotePath=false: print non-ASCII names as they are, not as "\344\270...".
list_text_files() {
  # shellcheck disable=SC2086
  if [ "$MODE" = staged ]; then
    # numstat prints "-<TAB>-" for binary files.
    git -c core.quotePath=false diff --cached --numstat --no-renames --diff-filter=ACMR -- . $EXCLUDES \
      | awk -F '\t' '$1 != "-" { print $3 }'
  else
    git -c core.quotePath=false grep -I -l -e '' -- . $EXCLUDES 2>/dev/null || true
  fi
}

# Read file content as it will be committed (index) in staged mode, else working tree.
show() {
  if [ "$MODE" = staged ]; then git show ":$1"; else cat -- "$1"; fi
}

echo "Running checks ($MODE)..."

# ---------------------------------------------------------------------------
# 1. Stack-agnostic checks
# ---------------------------------------------------------------------------
FILES=$(list_text_files)
# Iterate per line so paths with spaces survive.
OLD_IFS=$IFS
IFS='
'

# Every listed file must be readable; otherwise the checks below would pass on
# empty input (e.g. names containing quotes or tabs, which git always escapes).
BAD=""
for f in $FILES; do
  show "$f" >/dev/null 2>&1 || BAD="$BAD $f"
done
if [ -n "$BAD" ]; then fail "readable files" "rename:$BAD"; fi

# 1a. Line endings: LF only (Windows scripts are allowed CRLF, see .gitattributes).
BAD=""
for f in $FILES; do
  case "$f" in *.bat|*.cmd|*.ps1) continue ;; esac
  if show "$f" | grep -q "$(printf '\r')"; then BAD="$BAD $f"; fi
done
if [ -n "$BAD" ]; then fail "line endings" "CRLF found:$BAD"; else pass "line endings"; fi

# 1b. Trailing whitespace (Markdown exempt: two trailing spaces = line break).
BAD=""
for f in $FILES; do
  case "$f" in *.md) continue ;; esac
  if show "$f" | grep -q '[[:blank:]]$'; then BAD="$BAD $f"; fi
done
if [ -n "$BAD" ]; then fail "trailing whitespace" "$BAD"; else pass "trailing whitespace"; fi

# 1c. Final newline.
BAD=""
for f in $FILES; do
  [ -n "$(show "$f" | tail -c 1)" ] && BAD="$BAD $f"
done
if [ -n "$BAD" ]; then fail "final newline" "missing:$BAD"; else pass "final newline"; fi

# 1d. Secret scan (optional locally; CI always runs gitleaks).
if command -v gitleaks >/dev/null 2>&1; then
  if [ "$MODE" = staged ]; then
    if out=$(gitleaks git --pre-commit --staged --redact --no-banner -v 2>&1); then
      pass "secrets"
    else
      fail "secrets" "$out"
    fi
  else
    # Scan a copy of the tracked files, so ignored ones (.env, node_modules) are
    # not reported.
    SCAN_DIR=$(mktemp -d)
    git checkout-index -a --prefix="$SCAN_DIR/"
    if out=$(cd "$SCAN_DIR" && gitleaks dir . --redact --no-banner -v 2>&1); then
      pass "secrets"
    else
      fail "secrets" "$out"
    fi
    rm -rf "$SCAN_DIR"
  fi
else
  skip "secrets (gitleaks not installed; CI will scan)"
fi

IFS=$OLD_IFS

# ---------------------------------------------------------------------------
# 2. Project checks: one run_step per check, so that each gets its own line.
#
#    Node: the package.json scripts in NODE_CHECKS; one that is missing fails. Remove
#    a name only when the project has nothing of the kind (e.g. nothing to build).
#    Other stacks: add the same kinds of checks below. Examples:
#
#    Python:  run_step "lint" ruff check .
#             run_step "format:check" ruff format --check .
#             run_step "test" pytest
#    Go:      run_step "lint" go vet ./...
#             run_step "test" go test ./...
#             run_step "build" go build ./...
# ---------------------------------------------------------------------------
NODE_CHECKS="lint type:check format:check test build"

# How long each check took, one "<name> TAB <seconds> TAB <when>" per line; never committed.
TIMES=$(git rev-parse --git-path check-times)
# After a week the time counts as unknown, so a check that got faster is tried again.
last_time() {
  [ -f "$TIMES" ] || return 0
  awk -F '\t' -v n="$1" -v oldest="$((START - 604800))" '$1 == n && $3 > oldest { print $2 }' "$TIMES"
}
save_time() {
  { [ ! -f "$TIMES" ] || awk -F '\t' -v n="$1" '$1 != n' "$TIMES"
    printf '%s\t%s\t%s\n' "$1" "$2" "$START"; } > "$TIMES.$$" && mv "$TIMES.$$" "$TIMES"
}

# <seconds> <command...>: stops the command and everything it started after that time
# and exits with 124. perl, because macOS has no `timeout`; the commit-msg hook needs it too.
limited() {
  perl -e '
    my $limit = shift;
    my $pid = fork // die "fork: $!";
    if (!$pid) { setpgrp(0, 0); exec @ARGV or exit 127; }
    my $stop = sub { kill "TERM", -$pid; select(undef, undef, undef, 0.3); kill "KILL", -$pid; exit shift; };
    $SIG{ALRM} = sub { $stop->(124) };
    $SIG{INT} = $SIG{TERM} = sub { $stop->(130) };
    alarm $limit;
    waitpid $pid, 0;
    exit($? & 127 ? 1 : $? >> 8);
  ' "$@"
}

skip_slow() { SKIPPED=$((SKIPPED + 1)); skip "$(printf '%-20s %s' "$1" "too slow for a commit ($2)")"; }

run_step() {
  name=$1; shift
  known=$(last_time "$name")
  if [ "$MODE" = staged ]; then
    left=$((QUICK_LIMIT_SECONDS - ($(date +%s) - START)))
    if [ "$left" -le "${known:-0}" ]; then skip_slow "$name" "${known:+last time ${known}s, }${left}s left"; return; fi
    set -- limited "$left" "$@"
  fi
  if [ -t 1 ]; then printf '  ...  %-20s running' "$name"; fi
  start=$(date +%s)
  if out=$("$@" 2>&1 </dev/null); then code=0; else code=$?; fi
  seconds=$(($(date +%s) - start))
  time="${seconds}s"
  # A failed or stopped check may have ended early: it only ever raises the known time.
  if [ "$code" -eq 0 ] || [ "$seconds" -gt "${known:-0}" ]; then
    save_time "$name" "$seconds" 2>/dev/null || true
  fi
  if [ -t 1 ]; then printf '\r\033[K'; fi
  if [ "$MODE" = staged ] && [ "$code" -eq 124 ]; then skip_slow "$name" "stopped after $time"
  elif [ "$code" -eq 0 ]; then pass "$name" "$time"; else fail "$name" "$out" "$time"; fi
}

if [ -f package.json ]; then
  for name in $NODE_CHECKS; do run_step "$name" pnpm --silent run "$name"; done
fi

# ---------------------------------------------------------------------------
# Reminder only: hooks must be enabled once per clone.
if [ -z "${CI:-}" ] && [ "$(git config core.hooksPath || true)" != .githooks ]; then
  skip "git hooks are not enabled; run: git config core.hooksPath .githooks"
fi

# ---------------------------------------------------------------------------
echo
echo "$((TOTAL - FAILED))/$TOTAL passed"
if [ "$SKIPPED" -gt 0 ]; then echo "$SKIPPED skipped: the pull request runs them, or scripts/check.sh"; fi
if [ "$FAILED" -gt 0 ]; then
  if [ "$VERBOSE" -eq 0 ]; then echo "Reasons: scripts/check.sh --verbose"; fi
  exit 1
fi
