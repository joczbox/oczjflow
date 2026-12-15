#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# token-contract.sh — regression tests for the Forgejo session token contract.
#
# Isolated fixture trees under a mktemp dir; no real org is touched, no
# network is used. Prints PASS/FAIL; exits non-zero on any failure.
set -uo pipefail

OCZJFLOW_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OCZJFLOW=$OCZJFLOW_ROOT/bin/oczjflow
HELPER=$OCZJFLOW_ROOT/bin/fj-git-credential

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FAILURES=0

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILURES=$((FAILURES + 1)); }

assert_eq() { # name, expected, actual
  if [[ $2 == "$3" ]]; then pass "$1"; else fail "$1 (want [$2], got [$3])"; fi
}
assert_contains() { # name, needle, file-or-string-file
  if grep -qF -- "$2" "$3"; then pass "$1"; else fail "$1 (missing: $2 in $3)"; fi
}
assert_not_contains() { # name, needle, file
  if grep -qF -- "$2" "$3"; then fail "$1 (unexpected: $2 in $3)"; else pass "$1"; fi
}

# ---------------------------------------------------------------- a. helper
mkdir -p "$TMP/org/.opencode/tmp" "$TMP/org/.opencode/scripts"
mkdir -p "$TMP/org/.git"
install -m 755 "$HELPER" "$TMP/org/.opencode/scripts/fj-git-credential"
H="$TMP/org/.opencode/scripts/fj-git-credential"

printf 'FJ_TOKEN=testtoken123\nFJ_USER=alice\n' > "$TMP/org/.opencode/tmp/fj.env"
env_out=$(printf 'protocol=https\nhost=forgejo.example.com\npath=alice/repo\n\n' | "$H")
assert_eq 'a1: helper prints username from env file' 'username=alice' "$(printf '%s\n' "$env_out" | sed -n 1p)"
assert_eq 'a2: helper prints password from env file' 'password=testtoken123' "$(printf '%s\n' "$env_out" | sed -n 2p)"
assert_eq 'a3: helper output is exactly two lines' '2' "$(printf '%s\n' "$env_out" | wc -l)"

printf 'FJ_TOKEN=othertoken\n' > "$TMP/org/.opencode/tmp/fj.env"
env_out=$(printf 'protocol=https\nhost=forgejo.example.com\npath=alice/repo\n\n' | "$H")
assert_eq 'a4: default username is fj when FJ_USER unset' 'username=fj' "$(printf '%s\n' "$env_out" | sed -n 1p)"

printf 'FJ_TOKEN=bobtoken\nFJ_USER=bob\n' > "$TMP/org/.opencode/tmp/fj-bob.env"
env_out=$(printf 'protocol=https\nhost=forgejo.example.com\npath=bob/repo\n\n' | "$H")
assert_eq 'a5: per-path env file wins over default' 'username=bob' "$(printf '%s\n' "$env_out" | sed -n 1p)"
assert_eq 'a6: per-path env file token wins' 'password=bobtoken' "$(printf '%s\n' "$env_out" | sed -n 2p)"

env_out=$(printf 'protocol=https\nhost=forgejo.example.com\npath=alice/repo\n\n' | "$H")
assert_eq 'a7: default still applies for other paths' 'password=othertoken' "$(printf '%s\n' "$env_out" | sed -n 2p)"

rm "$TMP/org/.opencode/tmp/fj.env" "$TMP/org/.opencode/tmp/fj-bob.env"
out=$(printf 'protocol=https\nhost=forgejo.example.com\npath=alice/repo\n\n' | "$H")
assert_eq 'a8: missing env file exits non-zero' '1' "$?"
assert_eq 'a8b: missing env file prints nothing' '' "$out"

printf 'FJ_TOKEN=tok\n' > "$TMP/org/.opencode/tmp/fj.env"
out=$(printf 'protocol=https\nhost=evil.example.com\npath=../escape\n\n' | "$H")
assert_eq 'a9: traversal-ish owner falls back to fj.env' 'password=tok' "$(printf '%s\n' "$out" | sed -n 2p)"

printf 'protocol=https\nhost=forgejo.example.com\n\n' | "$H" >/dev/null 2>"$TMP/err"
assert_eq 'a10: no path -> host-scoped default fj.env works' '0' "$?"

# stderr must never contain the token, on success or failure
printf 'protocol=https\nhost=forgejo.example.com\npath=x\n\n' | "$H" >"$TMP/out" 2>"$TMP/err"
assert_eq 'a11: success leaves stderr empty' '' "$(cat "$TMP/err")"
if grep -qF 'tok' "$TMP/err"; then fail 'a12: token leaked to stderr'; else pass 'a12: no token on stderr'; fi

# ---------------------------------------------------------------- b. scaffold
mkdir -p "$TMP/fj/github.com/acme/repo-a" "$TMP/fj/forgejo.example.com/acme/repo-b"
git -C "$TMP/fj/github.com/acme/repo-a" init -q
git -C "$TMP/fj/forgejo.example.com/acme/repo-b" init -q
git -C "$TMP/fj/forgejo.example.com/acme/repo-b" remote add origin 'https://forgejo.example.com/acme/repo-b.git'
export OCZJFLOW_SRC_ROOT="$TMP/fj"
GH_ORG="github.com/acme"
FJ_ORG="forgejo.example.com/acme"

# github-only fixture must NOT grow a forgejo contract
"$OCZJFLOW" scaffold "$GH_ORG" >/dev/null 2>&1
if [[ -f "$TMP/fj/github.com/acme/.opencode/session-env.sh" ]]; then pass 'b1: session-env written'; else fail 'b1: session-env missing'; fi
"$OCZJFLOW" init "$GH_ORG" >/dev/null 2>&1
if [[ -f "$TMP/fj/github.com/acme/.oczjflow-forgejo" ]]; then fail 'b2: github-only org got forgejo marker'; else pass 'b2: github-only org has no forgejo marker'; fi
if grep -qF 'fj-git-credential' "$TMP/fj/github.com/acme/.opencode/session-env.sh"; then fail 'b2b: github-only org got forgejo wiring'; else pass 'b2b: github-only org has no forgejo wiring'; fi
grep -qF 'tmp/*.env' "$TMP/fj/github.com/acme/.opencode/session-env.sh" \
  && pass 'b3: session-env contains generic env loop' \
  || fail 'b3: session-env missing generic env loop'

# forgejo clone fixture: auto-detection enables the contract
"$OCZJFLOW" scaffold "$FJ_ORG" >/dev/null 2>&1
if [[ -f "$TMP/fj/forgejo.example.com/acme/.opencode/scripts/fj-git-credential" ]]; then
  pass 'b4: auto-detected forgejo clone installs helper'
else
  fail 'b4: forgejo clone did not get helper installed'
fi
[[ -x "$TMP/fj/forgejo.example.com/acme/.opencode/scripts/fj-git-credential" ]] \
  && pass 'b5: installed helper is executable' \
  || fail 'b5: helper not executable'
[[ $(stat -c %a "$TMP/fj/forgejo.example.com/acme/.opencode/tmp") == 700 ]] \
  && pass 'b6: tmp dir mode 700' \
  || fail 'b6: tmp dir wrong mode'
grep -qF 'tmp/*.env' "$TMP/fj/forgejo.example.com/acme/.opencode/session-env.sh" \
  && pass 'b7: forgejo session-env contains env loop' \
  || fail 'b7: forgejo session-env missing env loop'
if [[ -f "$TMP/fj/forgejo.example.com/acme/.opencode/tmp/fj.env" ]]; then
  fail 'b8: scaffold created fj.env'
else
  pass 'b8: scaffold never creates fj.env'
fi

# explicit flag creates the marker
"$OCZJFLOW" scaffold --forgejo "$GH_ORG" >/dev/null 2>&1
if [[ -f "$TMP/fj/github.com/acme/.oczjflow-forgejo" ]]; then
  pass 'b9: --forgejo writes the marker'
else
  fail 'b9: --forgejo did not write marker'
fi

# marker enables the contract on re-run, idempotently
"$OCZJFLOW" scaffold "$GH_ORG" >/dev/null 2>&1
[[ -f "$TMP/fj/github.com/acme/.opencode/scripts/fj-git-credential" ]] \
  && pass 'b10: marker enables contract on re-run' \
  || fail 'b10: marker did not enable contract'
loops=$(grep -c 'tmp/\*\.env' "$TMP/fj/github.com/acme/.opencode/session-env.sh")
assert_eq 'b11: re-run does not duplicate the env loop' '1' "$loops"

# session sourcing: GH_TOKEN and FJ_TOKEN both visible from the same env
printf 'GH_TOKEN=ghfixture123\n' > "$TMP/fj/github.com/acme/.opencode/tmp/gh.env"
printf 'FJ_TOKEN=fjfixture123\nFJ_USER=bob\n' > "$TMP/fj/github.com/acme/.opencode/tmp/fj.env"
out=$(env -i bash -c '. "'"$TMP"'/fj/github.com/acme/.opencode/session-env.sh"; printf "%s|%s|%s" "$GH_TOKEN" "$FJ_TOKEN" "$GH_CONFIG_DIR"')
assert_eq 'b12: sourced session env exposes both tokens + ghconfig' \
  "ghfixture123|fjfixture123|$TMP/fj/github.com/acme/.opencode/ghconfig" "$out"

# ---------------------------------------------------------------- c. finish
if [[ $FAILURES -gt 0 ]]; then
  echo "token-contract: $FAILURES failure(s)" >&2
  exit 1
fi
echo "token-contract: all tests passed"
