#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# privacy.sh — tests for the privacy policy, scanner, bindings, publication,
# hooks and history helpers. Uses isolated fixtures and fake values only.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OCZJFLOW=$ROOT/bin/oczjflow
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export OCZJFLOW_SRC_ROOT=$TMP
FAILURES=0

FAKE_IP=$(printf '%s.%s.1.10' 192 168)
FAKE_IP2=$(printf '%s.0.0.1' 10)
FAKE_HOME=$(printf '/%s/alice/project' home)

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILURES=$((FAILURES + 1)); }

ORG=$TMP/gogs/acme
REPO=$ORG/repo
mkdir -p "$REPO/specs/001-demo"
git -C "$REPO" init -q -b main
git -C "$REPO" config user.email t@example.com
git -C "$REPO" config user.name T
cat >"$REPO/specs/001-demo/spec.md" <<'SPEC'
# Feature: demo

## Why

Deploy to `${NAMESPACE}` using `${REGISTRY}`.

## Capabilities

- demo
SPEC
git -C "$REPO" add .
git -C "$REPO" commit -qm init

# --- policy ---------------------------------------------------------------
"$OCZJFLOW" privacy init "$ORG" --mode public >"$TMP/init.log" 2>&1
if [[ -f $ORG/.opencode/privacy.yml \
   && $(stat -c %a "$ORG/.opencode/privacy.yml") == 600 ]]; then
  pass "p1: privacy init writes a 600 policy"
else
  fail "p1: privacy policy missing or wrong mode"
fi
"$OCZJFLOW" privacy init "$ORG" --mode public >/dev/null 2>&1
[[ $? -ne 0 ]] && pass "p2: init refuses to overwrite without --force" || fail "p2: init overwrote policy"
"$OCZJFLOW" privacy init "$ORG" --mode bogus >/dev/null 2>&1
[[ $? -ne 0 ]] && pass "p3: invalid mode is rejected" || fail "p3: invalid mode accepted"
[[ ! -e $ORG/.gitmodules ]] && pass "p4: no submodule is created" || fail "p4: unexpected .gitmodules"

# --- bind and render ------------------------------------------------------
"$OCZJFLOW" spec bind "$ORG" 001-demo --repo "$REPO" >/dev/null 2>&1
BINDING=$ORG/.opencode/private-specs/projects/acme/bindings/001-demo/dev.yaml
if [[ -f $BINDING && $(stat -c %a "$BINDING") == 600 ]]; then
  pass "p5: bind writes a 600 private binding"
else
  fail "p5: binding missing or wrong mode"
fi
[[ -f $REPO/specs/001-demo/binding.example.yaml ]] \
  && pass "p6: binding example is generated" \
  || fail "p6: binding example missing"
"$OCZJFLOW" spec render "$ORG" 001-demo --repo "$REPO" >/dev/null 2>&1
RENDERED=$ORG/.opencode/tmp/001-demo-dev.md
if [[ -f $RENDERED && $(stat -c %a "$RENDERED") == 600 ]] \
   && grep -q 'example-namespace' "$RENDERED"; then
  pass "p7: render substitutes placeholders into a 600 file"
else
  fail "p7: render output missing or wrong mode"
fi
printf 'EXTRA: value\n' >>"$BINDING"
"$OCZJFLOW" spec render "$ORG" 001-demo --repo "$REPO" >/dev/null 2>&1
[[ $? -ne 0 ]] && pass "p8: unknown binding key is rejected" || fail "p8: unknown binding key accepted"
sed -i '/^EXTRA:/d' "$BINDING"
"$OCZJFLOW" spec bind "$ORG" 001-demo --env prod --repo "$REPO" >/dev/null 2>&1
PROD=$ORG/.opencode/private-specs/projects/acme/bindings/001-demo/prod.yaml
sed -i 's/^REGISTRY:.*/REGISTRY: example-prod/' "$PROD"
"$OCZJFLOW" spec render "$ORG" 001-demo --env prod --repo "$REPO" >/dev/null 2>&1
grep -q 'example-prod' "$ORG/.opencode/tmp/001-demo-prod.md" \
  && pass "p9: explicit environment selects its binding" \
  || fail "p9: environment selection failed"

# --- scanner --------------------------------------------------------------
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --check >"$TMP/clean.log" 2>&1
[[ $? -eq 0 ]] && pass "p10: clean tree passes" || fail "p10: clean tree flagged"

printf '%s\n' "$FAKE_IP" >"$REPO/leak.txt"
git -C "$REPO" add leak.txt
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --check >"$TMP/ip.log" 2>&1
[[ $? -ne 0 ]] && grep -q private-address "$TMP/ip.log" \
  && pass "p11: private address is blocked" \
  || fail "p11: private address not blocked"
git -C "$REPO" reset -q; rm -f "$REPO/leak.txt"

TOKEN="ghp_$(printf 'a%.0s' $(seq 1 30))"
printf 'token=%s\n' "$TOKEN" >"$REPO/token.txt"
git -C "$REPO" add token.txt
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --check >"$TMP/token.log" 2>&1
if [[ $? -ne 0 ]] && ! grep -q "$TOKEN" "$TMP/token.log"; then
  pass "p12: token is blocked and redacted"
else
  fail "p12: token not blocked or leaked in output"
fi
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --json --check >"$TMP/token.json" 2>&1
if ! grep -q "$TOKEN" "$TMP/token.json"; then
  pass "p13: JSON output redacts secrets"
else
  fail "p13: JSON output leaked a secret"
fi
git -C "$REPO" reset -q; rm -f "$REPO/token.txt"

printf '%s\n' "$FAKE_HOME" >"$REPO/home.txt"
git -C "$REPO" add home.txt
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --check >"$TMP/home.log" 2>&1
[[ $? -ne 0 ]] && grep -q home-path "$TMP/home.log" \
  && pass "p14: home path is blocked" \
  || fail "p14: home path not blocked"
git -C "$REPO" reset -q; rm -f "$REPO/home.txt"

printf '[submodule "x"]\n\tpath = x\n\turl = %s/private-specs\n' '..' >"$REPO/.gitmodules"
git -C "$REPO" add .gitmodules
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --check >"$TMP/sub.log" 2>&1
[[ $? -ne 0 ]] && grep -q private-submodule "$TMP/sub.log" \
  && pass "p15: private submodule reference is blocked" \
  || fail "p15: private submodule reference not blocked"
git -C "$REPO" reset -q; rm -f "$REPO/.gitmodules"

printf 'visit example.com for details\n' >"$REPO/ok.txt"
git -C "$REPO" add ok.txt
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --check >/dev/null 2>&1
[[ $? -eq 0 ]] && pass "p16: allowlisted example passes" || fail "p16: allowlisted example blocked"
git -C "$REPO" reset -q; rm -f "$REPO/ok.txt"

printf '%s\n' "$FAKE_IP" >"$REPO/fix.txt"
git -C "$REPO" add fix.txt
printf '%s=>example-address\n' "$FAKE_IP" >"$TMP/mapping"
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --fix --mapping "$TMP/mapping" >/dev/null 2>&1
grep -q 'example-address' "$REPO/fix.txt" \
  && pass "p17: fix replaces a non-secret mapping" \
  || fail "p17: fix did not replace the value"
git -C "$REPO" add fix.txt

# --- hooks ----------------------------------------------------------------
"$OCZJFLOW" privacy install-hook "$ORG" --repo "$REPO" >/dev/null 2>&1
"$OCZJFLOW" privacy install-hook "$ORG" --repo "$REPO" >/dev/null 2>&1
HOOK=$REPO/.git/hooks/pre-commit
[[ $(grep -c 'Managed by oczjflow privacy install-hook' "$HOOK") -eq 1 ]] \
  && pass "p18: hook installation is idempotent" \
  || fail "p18: hook duplicated or missing"

echo "$FAKE_IP2" >"$REPO/hook-leak.txt"
git -C "$REPO" add hook-leak.txt
if git -C "$REPO" commit -m "add leak" >"$TMP/commit.log" 2>&1; then
  fail "p19: pre-commit hook did not block"
else
  pass "p19: pre-commit hook blocks a finding"
fi
git -C "$REPO" reset -q; rm -f "$REPO/hook-leak.txt"

if [[ -f $ORG/.opencode/privacy.yml ]]; then
  awk 'BEGIN{done=0} /^deny: \[\]/{print "deny:\n  - \x27private-org\x27"; done=1; next} {print}' \
    "$ORG/.opencode/privacy.yml" >"$TMP/policy" && mv "$TMP/policy" "$ORG/.opencode/privacy.yml"
fi
chmod 600 "$ORG/.opencode/privacy.yml"
printf 'contact private-org\n' >"$TMP/msg"
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --message-file "$TMP/msg" --check >/dev/null 2>&1
[[ $? -ne 0 ]] && pass "p20: commit message deny rule is enforced" \
  || fail "p20: commit message deny rule not enforced"

# --- history --------------------------------------------------------------
printf '%s\n' "$FAKE_IP" >"$REPO/history-leak.txt"
git -C "$REPO" add history-leak.txt
git -C "$REPO" commit -qm "history leak" --no-verify
rm -f "$REPO/history-leak.txt"
git -C "$REPO" add -A
git -C "$REPO" commit -qm "remove leak" --no-verify
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --history --check >"$TMP/history.log" 2>&1
[[ $? -ne 0 ]] && grep -q private-address "$TMP/history.log" \
  && pass "p21: history scan finds a removed leak" \
  || fail "p21: history scan missed a removed leak"

# --- publication ----------------------------------------------------------
"$OCZJFLOW" spec publish "$ORG" 001-demo --repo "$REPO" --mode public >"$TMP/publish.log" 2>&1
if [[ -f $REPO/specs/001-demo/spec.md \
   && -f $REPO/specs/001-demo/binding.example.yaml \
   && -f $ORG/.opencode/private-specs/projects/acme/provenance/001-demo.yaml ]]; then
  pass "p22: public publish writes spec, example and provenance"
else
  fail "p22: public publish artifacts missing"
fi

ORG2=$TMP/gogs/private-org
REPO2=$ORG2/repo
mkdir -p "$REPO2"
git -C "$REPO2" init -q -b main
git -C "$REPO2" config user.email t@example.com
git -C "$REPO2" config user.name T
mkdir -p "$ORG2/.opencode/private-specs/projects/private-org/specs/001-demo"
cat >"$ORG2/.opencode/private-specs/projects/private-org/specs/001-demo/spec.md" <<'SPEC'
# Feature: private demo

## Why

A private deployment.

## Capabilities

- demo
SPEC
"$OCZJFLOW" privacy init "$ORG2" --mode private >/dev/null 2>&1
"$OCZJFLOW" spec publish "$ORG2" 001-demo --repo "$REPO2" >/dev/null 2>&1
if [[ -f $REPO2/docs/specs/001-demo.md && ! -d $REPO2/specs/001-demo ]]; then
  pass "p23: private publish writes only a public summary"
else
  fail "p23: private publish wrote a full spec or no summary"
fi

# --- status, backup and rewrite -------------------------------------------
"$OCZJFLOW" privacy status "$ORG" --repo "$REPO" >"$TMP/status.log" 2>&1
grep -q 'hooks: installed' "$TMP/status.log" \
  && pass "p24: status reports installed hooks" \
  || fail "p24: status hook state missing"

ORG3=$TMP/gogs/advisory
mkdir -p "$ORG3/repo"
"$OCZJFLOW" privacy status "$ORG3" >"$TMP/advisory.log" 2>&1
grep -q 'policy: none' "$TMP/advisory.log" \
  && pass "p25: status is advisory without a policy" \
  || fail "p25: advisory status missing"

"$OCZJFLOW" privacy backup "$ORG" --repo "$REPO" --out "$TMP/pre-rewrite.bundle" >/dev/null 2>&1
[[ -f $TMP/pre-rewrite.bundle ]] \
  && pass "p26: backup creates a bundle" \
  || fail "p26: backup bundle missing"
printf 'example-old=>example-new\n' >"$TMP/rewrite.map"
"$OCZJFLOW" privacy rewrite "$ORG" --repo "$REPO" --mapping "$TMP/rewrite.map" \
  --bundle "$TMP/pre-rewrite.bundle" --dry-run >"$TMP/rewrite.log" 2>&1
[[ $? -eq 0 ]] && grep -q 'dry-run' "$TMP/rewrite.log" \
  && pass "p27: rewrite dry-run is non-destructive" \
  || fail "p27: rewrite dry-run failed"
"$OCZJFLOW" privacy rewrite "$ORG" --repo "$REPO" --mapping "$TMP/rewrite.map" \
  --bundle "$TMP/missing.bundle" --dry-run >/dev/null 2>&1
[[ $? -ne 0 ]] && pass "p28: rewrite requires a bundle" || fail "p28: rewrite ignored a missing bundle"

# --- annex guard ----------------------------------------------------------
ORG4=$TMP/gogs/repo-mode
mkdir -p "$ORG4/.opencode"
git -C "$ORG4" init -q -b main
cat >"$ORG4/.opencode/privacy.yml" <<EOF
spec_publication: public
private_specs: $ORG4/private
default_environment: dev
deny: []
allow: []
EOF
chmod 600 "$ORG4/.opencode/privacy.yml"
"$OCZJFLOW" privacy status "$ORG4" >/dev/null 2>&1
[[ $? -ne 0 ]] && pass "p29: tracked private annex path is rejected" \
  || fail "p29: tracked private annex path accepted"

# --- built-in generic floor ------------------------------------------------
FAKE_LL=$(printf '%s.%s.1.1' 169 254)
printf '%s\n' "$FAKE_LL" >"$REPO/ll.txt"
git -C "$REPO" add ll.txt
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --check >"$TMP/ll.log" 2>&1
[[ $? -ne 0 ]] && grep -q private-link-local "$TMP/ll.log" \
  && pass "p30: link-local address is blocked" \
  || fail "p30: link-local address not blocked"
git -C "$REPO" reset -q; rm -f "$REPO/ll.txt"

FAKE_HOST=$(printf 'db.%s' internal)
printf '%s\n' "$FAKE_HOST" >"$REPO/host.txt"
git -C "$REPO" add host.txt
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --check >"$TMP/ih.log" 2>&1
[[ $? -ne 0 ]] && grep -q internal-host "$TMP/ih.log" \
  && pass "p31: internal host suffix is blocked" \
  || fail "p31: internal host suffix not blocked"
git -C "$REPO" reset -q; rm -f "$REPO/host.txt"

printf 'host: %s\n' "$(printf 'db.%s' cluster.local)" >"$REPO/k8s.txt"
git -C "$REPO" add k8s.txt
"$OCZJFLOW" privacy scan "$ORG" --repo "$REPO" --staged --check >"$TMP/k8s.log" 2>&1
[[ $? -eq 0 ]] && pass "p32: cluster.local is allowed" \
  || fail "p32: cluster.local was blocked"
git -C "$REPO" reset -q; rm -f "$REPO/k8s.txt"

# --- explicit --repo outside the org root (publish Job layout) ---------------
OUTSIDE=$TMP/elsewhere
make_outside_repo() {
  mkdir -p "$1"
  git -C "$1" init -q -b main
  git -C "$1" config user.email t@example.com
  git -C "$1" config user.name T
  git -C "$1" commit -qm init --allow-empty
}
make_outside_repo "$OUTSIDE"
printf 'x\n' >"$OUTSIDE/probe.txt"
git -C "$OUTSIDE" add probe.txt
git -C "$OUTSIDE" commit -qm probe
printf '%s\n' "$FAKE_IP2" >"$OUTSIDE/leak.txt"
git -C "$OUTSIDE" add leak.txt
git -C "$OUTSIDE" commit -qm leak
"$OCZJFLOW" privacy scan "$ORG" --repo "$OUTSIDE" --range HEAD~1..HEAD --check >"$TMP/outside.log" 2>&1
[[ $? -ne 0 ]] && grep -q private-address "$TMP/outside.log" \
  && pass "p33: explicit --repo outside the org root is scanned (publish Job layout)" \
  || fail "p33: explicit --repo outside the org root was not scanned"

echo "---"
if [[ $FAILURES -eq 0 ]]; then
  echo "all privacy tests passed"
  exit 0
fi
echo "$FAILURES assertion(s) failed"
exit 1
