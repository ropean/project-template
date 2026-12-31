#!/bin/sh
# Regression tests for scripts/check.sh, scripts/check-commit-msg.sh and .gitignore.
# Runs in a throwaway repo; needs only git, perl and POSIX sh.
#
# Usage: scripts/test-checks.sh
set -eu

ROOT=$(git rev-parse --show-toplevel)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Ignore the developer's own git configuration (signing, global hooks, excludes).
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# A git hook exports these; they would point the commands below at the real repo.
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

mkdir "$TMP/repo"
cp -R "$ROOT/scripts" "$ROOT/.gitignore" "$ROOT/.gitattributes" "$TMP/repo/"
cd "$TMP/repo"
git init -q
git config user.name test
git config user.email test@example.invalid
git add .
git commit -q -m "chore: init"

FAILED=0
ok() { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; FAILED=$((FAILED + 1)); }
expect_pass() { label=$1; shift; if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi; }
expect_fail() { label=$1; shift; if "$@" >/dev/null 2>&1; then bad "$label"; else ok "$label"; fi; }

# CJK text is built from escapes so that this file stays ASCII.
CJK=$(printf '\344\270\255\346\226\207')

echo "Commit messages"
echo "feat: add search" > "$TMP/msg"
expect_pass "English message" scripts/check-commit-msg.sh "$TMP/msg"
echo "feat: $CJK" > "$TMP/msg"
expect_fail "CJK message" scripts/check-commit-msg.sh "$TMP/msg"
printf 'feat: add zh strings\n# ------------------------ >8 ------------------------\n+%s\n' "$CJK" > "$TMP/msg"
expect_pass "CJK only in the 'git commit -v' diff" scripts/check-commit-msg.sh "$TMP/msg"
expect_pass "valid range" scripts/check-commit-msg.sh --range HEAD
expect_fail "unknown base commit" scripts/check-commit-msg.sh --range 1111111111111111111111111111111111111111..HEAD
git commit -q --allow-empty -m "feat: $CJK"
expect_fail "CJK message in range" scripts/check-commit-msg.sh --range HEAD~1..HEAD

echo "File checks"
for name in plain.txt "with space.txt" "$CJK.txt"; do
  printf 'clean\n' > "$name"
  git add -- "$name"
  expect_pass "clean file: $name" scripts/check.sh --staged
  printf 'trailing  \n' > "$name"
  git add -- "$name"
  expect_fail "trailing whitespace, staged: $name" scripts/check.sh --staged
  expect_fail "trailing whitespace, all files: $name" scripts/check.sh
  git rm -q --cached -- "$name"
  rm -- "$name"
done

echo "Output"
printf 'trailing  \n' > secret-name.txt
git add secret-name.txt
expect_fail "failure hides the details" sh -c 'scripts/check.sh | grep -q secret-name'
expect_pass "--verbose shows them" sh -c 'scripts/check.sh --verbose | grep -q secret-name'
git rm -q --cached secret-name.txt
rm secret-name.txt
expect_fail "unknown option" scripts/check.sh --unknown

# A stand-in for pnpm: fails for the script named in $BROKEN, always printing noise.
mkdir "$TMP/bin"
printf '#!/bin/sh\necho "noise from $3"\n[ "$3" != "${BROKEN:-}" ]\n' > "$TMP/bin/pnpm"
chmod +x "$TMP/bin/pnpm"
PATH="$TMP/bin:$PATH"
echo '{}' > package.json
expect_pass "Node checks pass" scripts/check.sh
for name in lint type:check format:check test build; do
  expect_pass "own line: $name" sh -c "scripts/check.sh | grep -q 'PASS.* $name '"
  expect_fail "stops the commit: $name" env BROKEN="$name" scripts/check.sh --staged
done
expect_fail "failed tool stays silent" sh -c 'BROKEN=test scripts/check.sh | grep -q noise'
expect_pass "--verbose shows its output" sh -c 'BROKEN=test scripts/check.sh --verbose | grep -q "noise from test"'

echo "Quick check of a commit"
# A pnpm whose "test" takes 3 s, with a limit of 2 s; it leaves a file when it got to the end.
printf '#!/bin/sh\n[ "$3" != test ] || { sleep 3; touch "%s/finished"; }\n' "$TMP" > "$TMP/bin/pnpm"
export QUICK_LIMIT_SECONDS=2
rm -f .git/check-times
expect_pass "slow check is stopped" sh -c 'scripts/check.sh --staged | grep -q "SKIP.* test .*stopped"'
sleep 2
expect_fail "and does not run on" test -e "$TMP/finished"
expect_pass "full run does not skip it" sh -c 'scripts/check.sh | grep -q "PASS.* test "'
expect_pass "known as slow: not started" sh -c 'scripts/check.sh --staged | grep -q "SKIP.* test .*last time"'
expect_pass "a skipped check does not stop the commit" scripts/check.sh --staged
printf '#!/bin/sh\n' > "$TMP/bin/pnpm"
expect_pass "full run learns that it got faster" scripts/check.sh
QUICK_LIMIT_SECONDS=10
expect_pass "then it runs again" sh -c 'scripts/check.sh --staged | grep -q "PASS.* test "'
printf 'test\t99\t1\n' > .git/check-times
expect_pass "an old time is tried again" sh -c 'scripts/check.sh --staged | grep -q "PASS.* test "'
unset QUICK_LIMIT_SECONDS
rm package.json

echo "Ignore rules"
for path in .env apps/api/.env.local deploy/docker/app.env db.env .dev.vars apps/api/.dev.vars.production \
  dist/a.js apps/web/dist/a.js packages/a/build/a.js apps/web/coverage/a tags logs/a; do
  expect_pass "ignored: $path" git check-ignore -q "$path"
done
for path in .env.example deploy/docker/app.env.example db.env.example apps/api/.dev.vars.example src/tags/index.ts src/logs/view.ts \
  src/build/index.ts; do
  expect_fail "not ignored: $path" git check-ignore -q "$path"
done

echo
if [ "$FAILED" -eq 0 ]; then echo "All tests passed."; else echo "$FAILED test(s) failed."; exit 1; fi
