#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# render.sh — regression tests for oczjflow's render/init pipeline.
#
# Uses an isolated fixture tree (OCZJFLOW_SRC_ROOT override) so no real org
# workspace is touched. No dependencies beyond bash, coreutils, and the
# oczjflow repo itself. Prints PASS/FAIL per assertion; exits non-zero on
# any failure.
set -uo pipefail

OCZJFLOW_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OCZJFLOW=$OCZJFLOW_ROOT/bin/oczjflow

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FAILURES=0

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILURES=$((FAILURES + 1)); }

assert_contains() { # name, needle, file
  if grep -qF -- "$2" "$3"; then pass "$1"; else fail "$1 (missing: $2)"; fi
}
assert_not_contains() { # name, needle, file
  if grep -qF -- "$2" "$3"; then fail "$1 (unexpected: $2)"; else pass "$1"; fi
}

mkdir -p "$TMP/github.com/acme/repo-a/.git" "$TMP/codeberg.org/acme/repo-c/.git"
GH_FIXTURE=$TMP/github.com/acme
CB_FIXTURE=$TMP/codeberg.org/acme
export OCZJFLOW_SRC_ROOT=$TMP

# The installed command is a symlink; resources must resolve from the target.
ln -sfn "$OCZJFLOW" "$TMP/oczjflow-symlink"
"$TMP/oczjflow-symlink" gen "$GH_FIXTURE" >"$TMP/symlink.md" 2>&1
grep -qF '<!-- BEGIN oczjflow -->' "$TMP/symlink.md" \
  && pass "z1: symlinked binary resolves templates" \
  || fail "z1: symlinked binary could not resolve templates"

# --- a. GitHub-only token section -----------------------------------------
"$OCZJFLOW" gen "$GH_FIXTURE" >"$TMP/gh.md"
"$OCZJFLOW" gen "$CB_FIXTURE" >"$TMP/cb.md"
[[ $(grep -c 'Per-session GitHub token' "$TMP/gh.md") -eq 1 ]] \
  && pass "a1: github render has token section exactly once" \
  || fail "a1: github render token-section count != 1"
[[ $(grep -c 'Per-session GitHub token' "$TMP/cb.md") -eq 0 ]] \
  && pass "a2: non-github render has no token section" \
  || fail "a2: non-github render contains token section"

# --- b. no leftover placeholders --------------------------------------------
# The rendered procedure legitimately contains __CMD_START__/__CMD_END__
# marker examples, so assert on the actual template placeholder set.
if grep -nE '__ORG_ROOT__|__HOST__|__ORG__|__SESSION__|__FIRST_REPO__|__OCZJFLOW_VERSION__|__REPO_TABLE__|__TAB_TABLE__|__SESSION_TOKEN_SECTION__' \
     "$TMP/gh.md" "$TMP/cb.md" >/dev/null; then
  fail "b: leftover template placeholders in render"
else
  pass "b: no leftover template placeholders"
fi

# --- c. shell snippets survive byte-for-byte -------------------------------
assert_contains "c1: printf escape intact (backslash-n)" \
  "printf 'GH_TOKEN=%s\n'" "$TMP/gh.md"
if grep -B1 'GH_CONFIG_DIR="$GH_CONFIG_DIR" gh auth login --with-token' "$TMP/gh.md" \
    | head -1 | grep -q '\\$'; then
  pass "c2: line continuation before gh auth login intact"
else
  fail "c2: line continuation before gh auth login mangled"
fi

# --- d. worktree bullets are host-qualified (I1 regression) -----------------
assert_contains "d1: scripts worktree bullet host-qualified" \
  "/wip/worktrees/github.com/acme/<worktree>" "$TMP/gh.md"
assert_contains "d2: tmp worktree bullet host-qualified" \
  "/wip/worktrees/github.com/acme/<worktree>/.opencode/tmp" "$TMP/gh.md"
assert_not_contains "d3: no unqualified worktree root" \
  "/wip/worktrees/acme" "$TMP/gh.md"

# --- e. init is idempotent and never writes a token -------------------------
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/init1.log" 2>&1 || fail "e0: first init failed"
ENVF=$GH_FIXTURE/.opencode/session-env.sh
[[ -f $ENVF ]] || fail "e0: session-env.sh not created"
sha_one=$(sha1sum "$ENVF" | cut -d' ' -f1)
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/init2.log" 2>&1 || fail "e0: second init failed"
sha_two=$(sha1sum "$ENVF" | cut -d' ' -f1)
[[ $sha_one == "$sha_two" ]] \
  && pass "e1: session-env.sh byte-identical across inits" \
  || fail "e1: session-env.sh changed on re-init"
if [[ -e $GH_FIXTURE/.opencode/tmp/gh.env ]]; then
  fail "e2: init created a token file"
else
  pass "e2: init never creates gh.env"
fi

# --- f. init backs up a pre-existing AGENTS.md and leaves it non-empty ------
[[ -s $GH_FIXTURE/AGENTS.md ]] || fail "f0: AGENTS.md empty after init"
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/init3.log" 2>&1
if ls "$GH_FIXTURE"/AGENTS.md.bak-* >/dev/null 2>&1 && [[ -s $GH_FIXTURE/AGENTS.md ]]; then
  pass "f: init backs up AGENTS.md and target stays non-empty"
else
  fail "f: backup missing or target empty"
fi

# --- g. init sets opencode worktree.directory safely ----------------------
CFG=$GH_FIXTURE/opencode.json
if jq -e '.worktree.directory == "/wip/worktrees/github.com/acme"' "$CFG" >/dev/null 2>&1; then
  pass "g1: init sets worktree.directory to the host-scoped root"
else
  fail "g1: worktree.directory missing or wrong"
fi
sha_cfg_one=$(sha1sum "$CFG" | cut -d' ' -f1)
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/init4.log" 2>&1
sha_cfg_two=$(sha1sum "$CFG" | cut -d' ' -f1)
[[ $sha_cfg_one == "$sha_cfg_two" ]] \
  && pass "g2: opencode.json unchanged across inits" \
  || fail "g2: opencode.json rewritten on re-init"

# pre-existing unrelated settings survive the merge
rm -f "$CFG"
printf '{\n  "$schema": "https://opencode.ai/config.json",\n  "model": "keep-me"\n}\n' >"$CFG"
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/init5.log" 2>&1
if jq -e '.model == "keep-me" and .worktree.directory == "/wip/worktrees/github.com/acme"' "$CFG" >/dev/null 2>&1; then
  pass "g3: existing opencode.json keys preserved"
else
  fail "g3: merge clobbered existing opencode.json settings"
fi

# an existing, different worktree.directory is never overwritten
jq '.worktree.directory = "/custom/place"' "$CFG" >"$TMP/cfg" && mv "$TMP/cfg" "$CFG"
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/init6.log" 2>&1
if [[ $(jq -r '.worktree.directory' "$CFG") == "/custom/place" ]]; then
  pass "g4: existing worktree.directory left untouched"
else
  fail "g4: existing worktree.directory overwritten"
fi
# --- h. cross-host GitHub contract opt-in (--github) ----------------------
"$OCZJFLOW" gen "$CB_FIXTURE" --github >"$TMP/cb-gh.md"
[[ $(grep -c 'Per-session GitHub token' "$TMP/cb-gh.md") -eq 1 ]] \
  && pass "h1: gen --github renders the token section for a non-github org" \
  || fail "h1: gen --github did not render the token section"

"$OCZJFLOW" init "$CB_FIXTURE" --github >"$TMP/init7.log" 2>&1
[[ -f $CB_FIXTURE/.oczjflow-github ]] \
  && pass "h2: init --github writes the opt-in marker" \
  || fail "h2: opt-in marker missing"
[[ $(grep -c 'Per-session GitHub token' "$CB_FIXTURE/AGENTS.md") -eq 1 ]] \
  && pass "h3: opted-in AGENTS.md contains the token section once" \
  || fail "h3: opted-in AGENTS.md token section wrong"
[[ -f $CB_FIXTURE/.opencode/session-env.sh ]] \
  && [[ $(stat -c %a "$CB_FIXTURE/.opencode/session-env.sh") == 600 ]] \
  && pass "h4: opted-in scaffold creates session-env.sh (600)" \
  || fail "h4: opted-in session-env.sh missing or bad mode"
"$OCZJFLOW" gen "$CB_FIXTURE" >"$TMP/cb-gh2.md"
[[ $(grep -c 'Per-session GitHub token' "$TMP/cb-gh2.md") -eq 1 ]] \
  && pass "h5: marker persists the opt-in without the flag" \
  || fail "h5: marker not honoured"

grep -qF 'oczjflow init codeberg.org/acme' "$TMP/cb-gh.md" \
  && pass "h6: token section uses the host-qualified init invocation" \
  || fail "h6: token section has a bare-org init invocation"

# --- j. AGENTS.md ownership: region replaced, foreign blocks preserved -----
A=$GH_FIXTURE/AGENTS.md
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/initj1.log" 2>&1
if [[ $(grep -cF '<!-- BEGIN oczjflow -->' "$A") -eq 1 \
   && $(grep -cF '<!-- END oczjflow -->' "$A") -eq 1 ]]; then
  pass "j1: init writes exactly one ownership region"
else
  fail "j1: ownership markers missing or duplicated"
fi

cat >>"$A" <<'FOREIGN'

## Convention Packs

This repository uses convention packs scaffolded by
example-tool.

<!-- SPECKIT START -->
For additional context, read the current plan
<!-- SPECKIT END -->
FOREIGN
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/initj2.log" 2>&1
grep -q 'ownership: region' "$TMP/initj2.log" \
  && pass "j2: re-init replaces only the region" \
  || fail "j2: init did not report region ownership"
if [[ $(grep -c '^## Convention Packs' "$A") -eq 1 \
   && $(grep -c 'SPECKIT START' "$A") -eq 1 ]]; then
  pass "j3: foreign blocks survive re-init exactly once"
else
  fail "j3: foreign blocks lost or duplicated"
fi
sha_after=$(sha1sum "$A" | cut -d' ' -f1)
"$OCZJFLOW" init "$GH_FIXTURE" >/dev/null 2>&1
[[ $(sha1sum "$A" | cut -d' ' -f1) == "$sha_after" ]] \
  && pass "j4: init idempotent with foreign content" \
  || fail "j4: repeated init changed the file"

# legacy layout: old-style render (no markers) plus appended uf/Speckit blocks
"$OCZJFLOW" gen "$GH_FIXTURE" | sed '1d;$d' >"$TMP/legacy.md"
cat >>"$TMP/legacy.md" <<'FOREIGN'

## Convention Packs

legacy uf section

<!-- SPECKIT START -->
legacy plan block
<!-- SPECKIT END -->
FOREIGN
cp "$TMP/legacy.md" "$A"
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/initj5.log" 2>&1
grep -q 'ownership: legacy' "$TMP/initj5.log" \
  && pass "j5: legacy file adopted" \
  || fail "j5: legacy adoption not reported"
if [[ $(grep -cF '<!-- BEGIN oczjflow -->' "$A") -eq 1 \
   && $(grep -c 'legacy uf section' "$A") -eq 1 \
   && $(grep -c 'legacy plan block' "$A") -eq 1 ]]; then
  pass "j6: legacy adoption preserves foreign blocks"
else
  fail "j6: legacy adoption lost blocks"
fi

# j5b: classification must not depend on SIGPIPE timing
j5_ok=1
for _ in 1 2 3 4 5; do
  cp "$TMP/legacy.md" "$A"
  "$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/initj5b.log" 2>&1
  if ! grep -q 'ownership: legacy' "$TMP/initj5b.log"; then
    j5_ok=0
    break
  fi
done
[[ $j5_ok -eq 1 ]] \
  && pass "j5b: legacy adoption is stable across repeated runs" \
  || fail "j5b: legacy adoption flaked"

# pre-stamp generated render (generated H1, no stamp, no markers) must be
# replaced as legacy, not preserved as foreign and duplicated
PG=$TMP/github.com/prestamp
mkdir -p "$PG/repo-a/.git"
printf '# AGENTS.md — prestamp organization workspace\n\nOld render marker.\n' >"$PG/AGENTS.md"
"$OCZJFLOW" init "$PG" >"$TMP/initj12.log" 2>&1
grep -q 'ownership: legacy' "$TMP/initj12.log" \
  && pass "j12: pre-stamp generated render adopted as legacy" \
  || fail "j12: pre-stamp generated render misclassified"
if [[ $(grep -c '^# AGENTS.md .* organization workspace$' "$PG/AGENTS.md") -eq 1 \
   && $(grep -c 'Old render marker' "$PG/AGENTS.md") -eq 0 ]]; then
  pass "j13: pre-stamp render replaced without duplication"
else
  fail "j13: pre-stamp render duplicated or not replaced"
fi

# foreign-owned file without markers or stamp
printf '# Hand-written rules\n\nCustom content.\n' >"$A"
"$OCZJFLOW" init "$GH_FIXTURE" >"$TMP/initj6.log" 2>&1
grep -q 'ownership: foreign' "$TMP/initj6.log" \
  && pass "j7: foreign file preserved and region appended" \
  || fail "j7: foreign adoption not reported"
if [[ $(grep -c 'Hand-written rules' "$A") -eq 1 \
   && $(grep -cF '<!-- BEGIN oczjflow -->' "$A") -eq 1 ]]; then
  pass "j8: foreign content retained"
else
  fail "j8: foreign content lost"
fi

status_out=$("$OCZJFLOW" status "$GH_FIXTURE")
grep -q 'up to date; .*preserved' <<<"$status_out" \
  && pass "j9: status reports region freshness with foreign content" \
  || fail "j9: status did not report region freshness"

# hand-written guide that uf appended to must not be mistaken for a legacy render
HW=$TMP/github.com/handwritten
mkdir -p "$HW/repo-a/.git"
cat >"$HW/AGENTS.md" <<'HWMD'
# Guide

Hand-written rules that must survive.

## Convention Packs

uf section.

<!-- SPECKIT START -->
plan
<!-- SPECKIT END -->
HWMD
"$OCZJFLOW" init "$HW" >"$TMP/initj10.log" 2>&1
grep -q 'ownership: foreign' "$TMP/initj10.log" \
  && pass "j10: unproven prefix is treated as foreign, not legacy" \
  || fail "j10: hand-written guide misclassified as legacy"
if [[ $(grep -c 'Hand-written rules that must survive' "$HW/AGENTS.md") -eq 1 \
   && $(grep -c 'uf section' "$HW/AGENTS.md") -eq 1 \
   && $(grep -cF '<!-- BEGIN oczjflow -->' "$HW/AGENTS.md") -eq 1 ]]; then
  pass "j11: hand-written prefix and uf block preserved"
else
  fail "j11: hand-written content lost"
fi

# --- k. archetype B: org root is a repository of submodules ----------------
B=$TMP/gogs/archetype-b
mkdir -p "$B"
git -C "$B" init -q -b main
git -C "$B" config user.email t@example.com
git -C "$B" config user.name T
for p in apps/Widget libs/widget-core libs/widget-ui; do
  mkdir -p "$B/$p"
  git -C "$B/$p" init -q -b main
  git -C "$B/$p" config user.email t@example.com
  git -C "$B/$p" config user.name T
  printf '%s\n' "$p" >"$B/$p/f"
  git -C "$B/$p" add f
  git -C "$B/$p" commit -qm init
done
app=$(git -C "$B/apps/Widget" rev-parse HEAD)
core=$(git -C "$B/libs/widget-core" rev-parse HEAD)
git -C "$B" update-index --add --cacheinfo 160000,"$app",apps/Widget
git -C "$B" update-index --add --cacheinfo 160000,"$core",libs/widget-core
git -C "$B" update-index --add --cacheinfo \
  160000,1111111111111111111111111111111111111111,apps/Ghost
printf '# Guide\n\nHand-written rules.\n\n## Convention Packs\n\nuf section.\n' >"$B/AGENTS.md"
printf '{"worktree":{}}\n' >"$B/opencode.json"
printf '^libs/widget-core$\n' >"$B/.oczjflow-ignore"
printf 'parent\n' >"$B/README.md"
git -C "$B" add README.md AGENTS.md opencode.json .oczjflow-ignore
git -C "$B" commit -qm parent
printf 'drift\n' >>"$B/apps/Widget/f"
git -C "$B/apps/Widget" commit -qam drift

"$OCZJFLOW" repos "$B" >"$TMP/b-repos.txt"
grep -qx 'apps/Widget' "$TMP/b-repos.txt" \
  && pass "k1: repo mode lists a nested gitlink path" \
  || fail "k1: nested gitlink missing"
if ! grep -qx 'libs/widget-core' "$TMP/b-repos.txt" \
   && ! grep -qx 'apps/Ghost' "$TMP/b-repos.txt"; then
  pass "k2: ignore matches the path; uninitialized gitlink omitted"
else
  fail "k2: ignored or uninitialized repo listed"
fi

"$OCZJFLOW" gen "$B" >"$TMP/b-gen.md"
assert_contains "k3: repo mode says the org root is a repository" \
  "is itself a git repository" "$TMP/b-gen.md"
assert_contains "k4: nested tab name rendered verbatim" \
  '| `apps/Widget` | `apps/Widget` |' "$TMP/b-gen.md"
assert_contains "k5: repo-mode slug definition rendered" \
  'slug=${repo//\//--}' "$TMP/b-gen.md"
assert_contains "k6: dump-screen path uses the slug" \
  'zellij-pane-$slug.txt' "$TMP/b-gen.md"

"$OCZJFLOW" status "$B" >"$TMP/b-status.txt" 2>&1
assert_contains "k7: status reports repo mode" 'mode: repo' "$TMP/b-status.txt"
assert_contains "k8: status reports uninitialized gitlink" \
  'apps/Ghost: uninitialized' "$TMP/b-status.txt"
grep -q 'apps/Widget: .*different commit' "$TMP/b-status.txt" \
  && pass "k9: status reports gitlink drift" \
  || fail "k9: gitlink drift not reported"
assert_contains "k10: status warns about a stray repository" \
  'stray repository at libs/widget-ui' "$TMP/b-status.txt"
assert_contains "k11: status reports tracked AGENTS.md" \
  'tracked in parent: AGENTS.md' "$TMP/b-status.txt"

"$OCZJFLOW" init "$B" >"$TMP/b-init1.log" 2>&1
grep -q 'ownership: foreign' "$TMP/b-init1.log" \
  && pass "k12: hand-written parent AGENTS.md preserved as foreign" \
  || fail "k12: parent AGENTS.md not adopted as foreign"
if [[ $(grep -c 'Hand-written rules' "$B/AGENTS.md") -eq 1 \
   && $(grep -c 'uf section' "$B/AGENTS.md") -eq 1 \
   && $(grep -cF '<!-- BEGIN oczjflow -->' "$B/AGENTS.md") -eq 1 ]]; then
  pass "k13: repo-mode init preserves hand-written and uf content"
else
  fail "k13: repo-mode init lost content"
fi
grep -qF '.opencode/' "$B/.git/info/exclude" \
  && pass "k14: local exclude scaffolded for repo mode" \
  || fail "k14: local exclude missing"

bhash=$(sha1sum "$B/AGENTS.md" | cut -d' ' -f1)
"$OCZJFLOW" init "$B" >"$TMP/b-init2.log" 2>&1
grep -q 'ownership: region' "$TMP/b-init2.log" \
  && pass "k15: second repo-mode init replaces the region" \
  || fail "k15: second init did not use region ownership"
[[ $(sha1sum "$B/AGENTS.md" | cut -d' ' -f1) == "$bhash" ]] \
  && pass "k16: repo-mode init is idempotent" \
  || fail "k16: repo-mode init changed the file"

# archetype A is unchanged: immediate clones, no repo-mode prose
"$OCZJFLOW" repos "$GH_FIXTURE" >"$TMP/a-repos.txt"
grep -qx 'repo-a' "$TMP/a-repos.txt" \
  && pass "k17: plain mode still lists immediate clones" \
  || fail "k17: plain-mode repo list regressed"
"$OCZJFLOW" gen "$GH_FIXTURE" >"$TMP/a-gen.md"
assert_not_contains "k18: plain mode has no repo-mode prose" \
  "is itself a git repository" "$TMP/a-gen.md"

# --- l. pre-spec plans in .opencode/plans --------------------------------
PO=$TMP/gogs/planorg
mkdir -p "$PO/repo-a"
git -C "$PO/repo-a" init -q -b main
git -C "$PO/repo-a" config user.email t@example.com
git -C "$PO/repo-a" config user.name T
printf 'fixture\n' >"$PO/repo-a/README.md"
git -C "$PO/repo-a" add README.md
git -C "$PO/repo-a" commit -qm init
"$OCZJFLOW" plan new "$PO" --target repo-a --slug demo --title "Demo feature" \
  >"$TMP/plan-new1.log" 2>&1
"$OCZJFLOW" plan new "$PO" --target repo-a --slug second \
  >"$TMP/plan-new2.log" 2>&1
if [[ -f $PO/.opencode/plans/plan-0001-demo.md \
   && -f $PO/.opencode/plans/plan-0002-second.md ]]; then
  pass "l1: plan new allocates org-global ids with the plan- prefix"
else
  fail "l1: plan files not created as expected"
fi
grep -q '^target: repo-a$' "$PO/.opencode/plans/plan-0001-demo.md" \
  && pass "l2: front matter records the target" \
  || fail "l2: target missing from front matter"

"$OCZJFLOW" plan ready "$PO" 0001 >"$TMP/plan-ready1.log" 2>&1
[[ $? -ne 0 ]] \
  && pass "l3: a skeleton plan is not ready" \
  || fail "l3: empty skeleton passed validation"

P1=$PO/.opencode/plans/plan-0001-demo.md
cat >"$P1" <<'PLAN'
---
plan: 0001
slug: demo
status: draft
created: 2026-11-24
updated: 2026-11-24
target: repo-a
speckit_root: null
speckit_branch: null
spec: null
supersedes: null
related: []
---

# Plan 0001 — Demo feature

## Objective

Deliver the demo.

## Context

Fixture.

## Spec Input

### User scenarios

A user runs the demo.

### Functional requirements

- FR-001: the demo works.

### Success criteria

- SC-001: demo verified.

## Technical Notes

Implement in repo-a.

## Decisions

Keep it small.

## Open questions

None.

## Validation

Run the demo.

## Revision history

- 2026-11-24 — created.
PLAN
"$OCZJFLOW" plan ready "$PO" 0001 >/dev/null 2>&1
grep -q '^status: ready$' "$P1" \
  && pass "l4: a completed plan becomes ready" \
  || fail "l4: ready status not recorded"

"$OCZJFLOW" plan promote "$PO" 0001 >"$TMP/plan-promote1.log" 2>&1
[[ $? -ne 0 ]] \
  && pass "l5: promote refuses a root without .specify" \
  || fail "l5: promote ignored missing .specify"

mkdir -p "$PO/repo-a/.specify"
"$OCZJFLOW" plan promote "$PO" 0001 >"$TMP/plan-promote-main.log" 2>&1
if [[ $? -ne 0 ]] && grep -q "refusing to work on 'main'" "$TMP/plan-promote-main.log"; then
  pass "l5b: promotion refuses the integration branch"
else
  fail "l5b: promotion did not refuse main"
fi

"$OCZJFLOW" plan promote "$PO" 0001 --create-branch >"$TMP/plan-promote2.log" 2>&1
grep -q 'Do NOT pass --number' "$TMP/plan-promote2.log" \
  && pass "l6: promotion warns against per-short-name numbering" \
  || fail "l6: numbering warning missing"
grep -q '^speckit_root: repo-a$' "$P1" \
  && pass "l7: plain-mode promotion targets the repository" \
  || fail "l7: speckit_root not recorded"
if [[ $(git -C "$PO/repo-a" rev-parse --abbrev-ref HEAD) == 001-demo ]] \
   && grep -q '^speckit_branch: 001-demo$' "$P1" \
   && grep -q 'created branch 001-demo from main' "$TMP/plan-promote2.log"; then
  pass "l7b: --create-branch creates and records the feature branch"
else
  fail "l7b: feature branch not created or not recorded"
fi
grep -q 'oczjflow plan link .* specs/001-demo' "$TMP/plan-promote2.log" \
  && pass "l7c: promotion ties the link to the branch name" \
  || fail "l7c: link example does not use the branch name"

mkdir -p "$PO/repo-a/specs/001-demo"
printf '# Feature Specification: demo\n' >"$PO/repo-a/specs/001-demo/spec.md"
"$OCZJFLOW" plan link "$PO" 0001 specs/001-demo >"$TMP/plan-link.log" 2>&1
if grep -q '^status: promoted$' "$P1" && grep -q '^spec: specs/001-demo$' "$P1" \
   && grep -q '^speckit_branch: 001-demo$' "$P1"; then
  pass "l8: link records the spec and promotes the plan"
else
  fail "l8: promotion not recorded"
fi

git -C "$PO/repo-a" switch -q main
"$OCZJFLOW" plan link "$PO" 0001 specs/001-demo >"$TMP/plan-link-main.log" 2>&1
if [[ $? -ne 0 ]] && grep -q "refusing to work on 'main'" "$TMP/plan-link-main.log"; then
  pass "l8b: link refuses the integration branch"
else
  fail "l8b: link accepted main"
fi

git -C "$PO/repo-a" switch -q -c 002-other main
"$OCZJFLOW" plan link "$PO" 0001 specs/001-demo >"$TMP/plan-link-mismatch.log" 2>&1
if [[ $? -ne 0 ]] \
   && grep -q "does not match spec directory '001-demo'" "$TMP/plan-link-mismatch.log"; then
  pass "l8c: link requires the branch to match the spec directory"
else
  fail "l8c: mismatched branch accepted"
fi
git -C "$PO/repo-a" switch -q 001-demo

sed -i 's/^speckit_branch: 001-demo$/speckit_branch: 002-other/' "$P1"
"$OCZJFLOW" plan link "$PO" 0001 specs/001-demo >"$TMP/plan-link-recorded.log" 2>&1
if [[ $? -ne 0 ]] \
   && grep -q "recorded speckit_branch '002-other'" "$TMP/plan-link-recorded.log"; then
  pass "l8d: link rejects a spec that does not match the recorded branch"
else
  fail "l8d: recorded branch mismatch accepted"
fi
sed -i 's/^speckit_branch: 002-other$/speckit_branch: 001-demo/' "$P1"

"$OCZJFLOW" status "$PO" >"$TMP/plan-status.log" 2>&1
grep -q '^plans: 1 draft, 0 ready, 1 promoted' "$TMP/plan-status.log" \
  && pass "l9: status reports plan counts" \
  || fail "l9: plan counts missing"

P2=$PO/.opencode/plans/plan-0002-second.md
cat >"$P2" <<'PLAN'
---
plan: 0002
slug: second
status: draft
created: 2026-11-24
updated: 2026-11-24
target: repo-a
speckit_root: null
speckit_branch: null
spec: null
supersedes: null
related: []
---

# Plan 0002 — second

## Objective

Second outcome.

## Spec Input

### User scenarios

A second story.

## Technical Notes

Approach.

## Revision history

- 2026-11-24 — created.
PLAN
"$OCZJFLOW" plan ready "$PO" 0002 >/dev/null 2>&1

git -C "$PO/repo-a" switch -q main
git -C "$PO/repo-a" branch 003-second main
"$OCZJFLOW" plan promote "$PO" 0002 --branch 003-second >"$TMP/plan-promote-branch.log" 2>&1
if [[ $(git -C "$PO/repo-a" rev-parse --abbrev-ref HEAD) == 003-second ]] \
   && grep -q '^speckit_branch: 003-second$' "$P2"; then
  pass "l9b: --branch selects and records an existing feature branch"
else
  fail "l9b: --branch did not select the existing branch"
fi

git -C "$PO/repo-a" switch -q --detach main
"$OCZJFLOW" plan promote "$PO" 0002 >"$TMP/plan-promote-detached.log" 2>&1
if [[ $? -ne 0 ]] && grep -q 'detached HEAD' "$TMP/plan-promote-detached.log"; then
  pass "l9c: promotion refuses a detached HEAD"
else
  fail "l9c: detached HEAD accepted"
fi
git -C "$PO/repo-a" switch -q 003-second

git -C "$PO/repo-a" switch -q main
mkdir -p "$PO/repo-a/specs/009-existing"
"$OCZJFLOW" plan promote "$PO" 0002 --create-branch >"$TMP/plan-promote-number.log" 2>&1
if [[ $(git -C "$PO/repo-a" rev-parse --abbrev-ref HEAD) == 010-second ]]; then
  pass "l9d: --create-branch allocates after the global specs maximum"
else
  fail "l9d: branch number not derived from specs/"
fi

# repository layout: promotion prefers the org root when it has .specify
RB=$TMP/gogs/repomode
mkdir -p "$RB/apps/Widget"
git -C "$RB" init -q -b main
git -C "$RB" config user.email t@example.com
git -C "$RB" config user.name T
git -C "$RB/apps/Widget" init -q -b main
git -C "$RB/apps/Widget" config user.email t@example.com
git -C "$RB/apps/Widget" config user.name T
printf 'x\n' >"$RB/apps/Widget/f"
git -C "$RB/apps/Widget" add f
git -C "$RB/apps/Widget" commit -qm init
sha=$(git -C "$RB/apps/Widget" rev-parse HEAD)
git -C "$RB" update-index --add --cacheinfo 160000,"$sha",apps/Widget
git -C "$RB" commit -qm parent
mkdir -p "$RB/.specify"
"$OCZJFLOW" plan new "$RB" --target apps/Widget --slug repo-demo >/dev/null 2>&1
RP=$RB/.opencode/plans/plan-0001-repo-demo.md
cat >"$RP" <<'PLAN'
---
plan: 0001
slug: repo-demo
status: draft
created: 2026-11-24
updated: 2026-11-24
target: apps/Widget
speckit_root: null
spec: null
supersedes: null
related: []
---

# Plan 0001 — repo-demo

## Objective

Outcome.

## Spec Input

### User scenarios

Story.

## Technical Notes

Approach.

## Revision history

- 2026-11-24 — created.
PLAN
"$OCZJFLOW" plan ready "$RB" 0001 >/dev/null 2>&1
"$OCZJFLOW" plan promote "$RB" 0001 --create-branch >/dev/null 2>&1
if grep -q '^speckit_root: \.$' "$RP" \
   && grep -q '^speckit_branch: 001-repo-demo$' "$RP"; then
  pass "l10: repo-mode promotion targets the org root on a feature branch"
else
  fail "l10: org-root speckit_root or branch not selected"
fi

if ! ls "$PO/.opencode/plans" | grep -qvE '^plan-[0-9]{4}-.*\.md$'; then
  pass "l11: only plan-NNNN-slug.md files are created"
else
  fail "l11: unexpected file in the plans directory"
fi

# --- m. org resolution and remediation hints -----------------------------
# bare name under a host directory that is not in HOSTS
BU=$TMP/example.test/bare-org
mkdir -p "$BU/repo-a/.git"
"$OCZJFLOW" repos bare-org >"$TMP/m-bare.log" 2>&1
grep -qx 'repo-a' "$TMP/m-bare.log" \
  && pass "m1: bare name resolves under an unlisted host directory" \
  || fail "m1: bare name did not resolve under example.test"

# ambiguous bare name must list every match
mkdir -p "$TMP/gogs/bare-org/repo-b/.git"
m_out=$("$OCZJFLOW" status bare-org 2>&1); m_rc=$?
if [[ $m_rc -ne 0 ]] && grep -q 'ambiguous' <<<"$m_out" \
   && grep -q 'example.test/bare-org' <<<"$m_out" \
   && grep -q 'gogs/bare-org' <<<"$m_out"; then
  pass "m2: ambiguous bare name lists every match"
else
  fail "m2: ambiguity not reported correctly"
fi

# remediation hints use the resolvable slash form, not the session form
HU=$TMP/example.test/hint-org
mkdir -p "$HU/repo-a/.git"
"$OCZJFLOW" status hint-org >"$TMP/m-hint.log" 2>&1
grep -q 'oczjflow init example.test/hint-org' "$TMP/m-hint.log" \
  && pass "m3: hint uses the slash form" \
  || fail "m3: hint missing or uses the wrong form"
if grep -q 'oczjflow init example.test:hint-org' "$TMP/m-hint.log"; then
  fail "m4: hint still uses the session form"
else
  pass "m4: hint does not use the session form"
fi

# an org root outside a host directory is addressed by absolute path
AU=$TMP/abs-org
mkdir -p "$AU/repo-a/.git"
"$OCZJFLOW" status "$AU" >"$TMP/m-abs.log" 2>&1
grep -q "oczjflow init $AU" "$TMP/m-abs.log" \
  && pass "m5: hint uses the absolute path when the host is unknown" \
  || fail "m5: absolute-path hint missing"

# the colon form is a session name, not an argument form
"$OCZJFLOW" status example.test:hint-org >"$TMP/m-colon.log" 2>&1
[[ $? -ne 0 ]] \
  && pass "m6: colon form is rejected" \
  || fail "m6: colon form was accepted"
grep -q "use 'example.test/hint-org'" "$TMP/m-colon.log" \
  && pass "m7: colon rejection suggests the slash form" \
  || fail "m7: colon rejection does not suggest the slash form"

"$OCZJFLOW" status '../../etc' >"$TMP/m-path.log" 2>&1
[[ $? -ne 0 ]] && grep -q 'invalid org path' "$TMP/m-path.log" \
  && pass "m8: slash-form path traversal is rejected" \
  || fail "m8: slash-form path traversal was accepted"

# --- n. pinned kubeconfigs ------------------------------------------------
if ! command -v kubectl >/dev/null 2>&1; then
  pass "n0: kubectl unavailable; kube tests skipped"
else
  KL=$TMP/kube-lab
  KO=$KL/gogs/kube-org
  mkdir -p "$KO/repo-a/.git"
  cat >"$KL/source.yaml" <<KUBE
apiVersion: v1
kind: Config
clusters:
- name: c1
  cluster: {server: "https://api.example.test:6443"}
- name: c2
  cluster: {server: "https://other.example.test:6443"}
contexts:
- name: "ctx/one"
  context: {cluster: c1, user: u1}
- name: "ctx/two"
  context: {cluster: c2, user: u1}
- name: "ctx with space"
  context: {cluster: c1, user: u1}
- name: "ctx;touch $TMP/kube-injected"
  context: {cluster: c1, user: u1}
current-context: "ctx/one"
users:
- name: u1
  user: {token: fake-token}
KUBE
  printf '<!-- BEGIN oczjflow -->\n# AGENTS.md — kube-org organization workspace\n<!-- END oczjflow -->\n\n## Custom section\n\nkeep me\n' >"$KO/AGENTS.md"

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" kube pin "$KO" --context ctx/one --profile one \
    --source "$KL/source.yaml" --server-match 'https://api.example.test:*' \
    --session gogs:kube-org --set-default >"$TMP/kube-pin.log" 2>&1
  if [[ -f $KO/.opencode/kube/one.yaml && -f $KO/.opencode/kube/one.env \
     && -f $KO/.opencode/kube/default && -f $KO/.opencode/scripts/check-kube-context.sh ]]; then
    pass "n1: kube pin creates profile, env, default and check script"
  else
    fail "n1: kube pin output incomplete"
  fi
  if [[ $(stat -c %a "$KO/.opencode/kube") == 700 \
     && $(stat -c %a "$KO/.opencode/kube/one.yaml") == 600 ]]; then
    pass "n2: kube directory 700 and kubeconfig 600"
  else
    fail "n2: kube permissions wrong"
  fi
  [[ $(kubectl --kubeconfig "$KO/.opencode/kube/one.yaml" config get-contexts -o name | wc -l) -eq 1 ]] \
    && pass "n3: pinned kubeconfig has exactly one context" \
    || fail "n3: pinned kubeconfig is not single-context"

  kube_out=$(env ZELLIJ_SESSION_NAME=gogs:kube-org bash -c '
    . "$0/.opencode/session-env.sh"
    printf "%s %s\n" "${KUBECONFIG##*/}" "$OCZJFLOW_KUBE_CONTEXT"
  ' "$KO")
  [[ $kube_out == "one.yaml ctx/one" ]] \
    && pass "n4: session mapping exports the pinned profile" \
    || fail "n4: session mapping did not select the profile"
  env ZELLIJ_SESSION_NAME=gogs:kube-org bash -c '
    . "$0/.opencode/session-env.sh"
    "$0/.opencode/scripts/check-kube-context.sh"
  ' "$KO" >/dev/null 2>&1 \
    && pass "n5: check script accepts the pinned context" \
    || fail "n5: check script rejected the pinned context"

  env -u KUBECONFIG bash -c '"$0/.opencode/scripts/check-kube-context.sh"' "$KO" >/dev/null 2>&1
  [[ $? -ne 0 ]] && pass "n6: check rejects an unset KUBECONFIG" || fail "n6: unset KUBECONFIG accepted"
  env KUBECONFIG="$KO/.opencode/kube/one.yaml" OCZJFLOW_KUBE_CONTEXT=bogus \
    bash -c '"$0/.opencode/scripts/check-kube-context.sh"' "$KO" >/dev/null 2>&1
  [[ $? -ne 0 ]] && pass "n7: check rejects a mismatched context" || fail "n7: mismatched context accepted"
  cp "$KO/.opencode/kube/one.yaml" "$KO/.opencode/kube/bad.yaml"
  chmod 644 "$KO/.opencode/kube/bad.yaml"
  env KUBECONFIG="$KO/.opencode/kube/bad.yaml" OCZJFLOW_KUBE_CONTEXT=ctx/one \
    bash -c '"$0/.opencode/scripts/check-kube-context.sh"' "$KO" >/dev/null 2>&1
  [[ $? -ne 0 ]] && pass "n8: check rejects an open kubeconfig mode" || fail "n8: mode 644 accepted"

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" kube pin "$KO" --context ctx/one --profile one \
    --source "$KL/source.yaml" >/dev/null 2>&1
  [[ $? -ne 0 ]] && pass "n9: kube pin refuses to overwrite without --force" \
    || fail "n9: kube pin overwrote an existing profile"

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" kube pin "$KO" --context ctx/two --profile two \
    --source "$KL/source.yaml" --server 'https://other.example.test:6443' \
    --session gogs:other >/dev/null 2>&1
  kube_out=$(env ZELLIJ_SESSION_NAME=gogs:other bash -c '
    . "$0/.opencode/session-env.sh"
    printf "%s %s\n" "${KUBECONFIG##*/}" "$OCZJFLOW_KUBE_CONTEXT"
  ' "$KO")
  [[ $kube_out == "two.yaml ctx/two" ]] \
    && pass "n10: a second session maps to a second profile" \
    || fail "n10: second session mapping failed"

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" kube list "$KO" >"$TMP/kube-list.log" 2>&1
  grep -q 'one.*ctx/one' "$TMP/kube-list.log" \
    && pass "n11: kube list shows the profile context" \
    || fail "n11: kube list missing the profile"

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" status "$KO" >"$TMP/kube-status.log" 2>&1
  grep -q '^kube:' "$TMP/kube-status.log" \
    && pass "n12: status reports the kube section" \
    || fail "n12: status kube section missing"

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" init "$KO" >/dev/null 2>&1
  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" init "$KO" >/dev/null 2>&1
  if [[ $(grep -c 'BEGIN oczjflow-kube' "$KO/AGENTS.md") -eq 1 \
     && $(grep -c 'keep me' "$KO/AGENTS.md") -eq 1 ]]; then
    pass "n13: kube doc block survives repeated init exactly once"
  else
    fail "n13: kube doc block duplicated or lost"
  fi

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" kube pin "$KO" --context ctx/one --profile okd \
    --source "$KL/source.yaml" --force >/dev/null 2>&1
  grep -q '^OKD_CONTEXT=ctx/one$' "$KO/.opencode/kube/okd.env" \
    && pass "n14: OKD profile exports the legacy context alias" \
    || fail "n14: OKD_CONTEXT alias missing"

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" kube pin "$KO" --context ctx/one --profile one \
    --source "$KL/source.yaml" --session '../../pwned' >/dev/null 2>&1
  if [[ $? -ne 0 && ! -e "$KO/.opencode/pwned" ]]; then
    pass "n15: kube pin rejects a traversal session name"
  else
    fail "n15: session traversal was accepted or wrote a file"
  fi

  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" kube pin "$KO" --context 'ctx with space' \
    --profile space --source "$KL/source.yaml" >/dev/null 2>&1
  space_out=$(env -u ZELLIJ_SESSION_NAME OCZJFLOW_KUBE_PROFILE=space bash -c '
    . "$0/.opencode/session-env.sh"
    printf "%s" "$OCZJFLOW_KUBE_CONTEXT"
  ' "$KO")
  [[ $space_out == 'ctx with space' ]] \
    && pass "n16: a context containing spaces survives session-env" \
    || fail "n16: space-containing context was not shell-safe"

  INJ="$TMP/kube-injected"
  rm -f "$INJ"
  OCZJFLOW_SRC_ROOT=$KL "$OCZJFLOW" kube pin "$KO" --context "ctx;touch $INJ" \
    --profile inject --source "$KL/source.yaml" >/dev/null 2>&1
  inj_out=$(env -u ZELLIJ_SESSION_NAME OCZJFLOW_KUBE_PROFILE=inject bash -c '
    . "$0/.opencode/session-env.sh"
    printf "%s" "$OCZJFLOW_KUBE_CONTEXT"
  ' "$KO")
  if [[ $inj_out == "ctx;touch $INJ" && ! -e $INJ ]]; then
    pass "n17: context values cannot inject shell commands"
  else
    fail "n17: context value was not shell-safe"
  fi
fi

# --- w. worktree scopes ---------------------------------------------------
if command -v jq >/dev/null; then
  WT=$TMP/github.com/wtorg
  WR=$WT/repo
  WTROOT=$TMP/wtroot
  mkdir -p "$WR/.specify" "$WT/.opencode/plugins" "$TMP/fakebin"
  git -C "$WR" init -q -b main
  git -C "$WR" config user.email t@example.com
  git -C "$WR" config user.name T
  printf 'fixture\n' >"$WR/README.md"
  git -C "$WR" add README.md
  git -C "$WR" commit -qm init
  git init -q --bare "$TMP/wt-remote.git"
  git -C "$WR" remote add origin "$TMP/wt-remote.git"
  git -C "$WR" push -q origin main
  printf '# Worktree org\n' >"$WT/AGENTS.md"
  printf 'export const x = 1\n' >"$WT/.opencode/plugins/p.ts"
  cat >"$WT/opencode.json" <<'JSON'
{"$schema":"https://opencode.ai/config.json","plugin":["./.opencode/plugins/p.ts"]}
JSON

  cat >"$TMP/fakebin/zellij" <<'FAKE'
#!/usr/bin/env bash
echo "zellij $*" >>"${FAKE_LOG:-/dev/null}"
if [[ ${1:-} == list-sessions ]]; then
  [[ -n ${FAKE_SESSION:-} ]] && echo "$FAKE_SESSION"
  exit 0
fi
if [[ ${1:-} == --session ]]; then shift 2; fi
[[ ${1:-} == action ]] || exit 0
shift
case ${1:-} in
  query-tab-names) cut -d'|' -f1 "$FAKE_TABS" 2>/dev/null ;;
  new-tab)
    shift; name=""; cwd=""
    while [[ $# -gt 0 ]]; do
      case $1 in
        --name) name=$2; shift 2 ;;
        --cwd) cwd=$2; shift 2 ;;
        --) shift; break ;;
        *) shift ;;
      esac
    done
    id=$(($(wc -l <"$FAKE_TABS" 2>/dev/null || echo 0) + 1))
    echo "$name|$cwd|$id" >>"$FAKE_TABS"
    echo "$id"
    ;;
  list-panes)
    if [[ -s $FAKE_TABS ]]; then
      jq -R -s 'split("\n") | map(select(length>0) | split("|") |
        {tab_name:.[0], pane_cwd:.[1], tab_id:(.[2]|tonumber), is_plugin:false})' \
        "$FAKE_TABS"
    else
      echo '[]'
    fi
    ;;
  close-tab)
    shift; id=""
    while [[ $# -gt 0 ]]; do case $1 in -t) id=$2; shift 2 ;; *) shift ;; esac; done
    if [[ -n $id ]]; then
      awk -F'|' -v id="$id" '$3!=id' "$FAKE_TABS" >"$FAKE_TABS.tmp" \
        && mv "$FAKE_TABS.tmp" "$FAKE_TABS"
    fi
    ;;
esac
FAKE
  cat >"$TMP/fakebin/opencode" <<'FAKE'
#!/usr/bin/env bash
echo "opencode $*" >>"${FAKE_LOG:-/dev/null}"
if [[ ${1:-} == api ]]; then
  shift
  case ${1:-} in
    post)
      if [[ ${2:-} == /api/session ]]; then
        n=$(cat "$FAKE_SESSION_ID_FILE" 2>/dev/null || echo 0)
        n=$((n + 1))
        echo "$n" >"$FAKE_SESSION_ID_FILE"
        echo "{\"data\":{\"id\":\"ses_fake$n\"}}"
      fi
      ;;
    get)
      if [[ ${2:-} == /api/session ]]; then
        cat "$FAKE_SESSIONS_FILE" 2>/dev/null || echo '{"data":[]}'
      else
        echo '{"data":[]}'
      fi
      ;;
    delete) : ;;
  esac
fi
exit 0
FAKE
  cat >"$TMP/fakebin/gh" <<'FAKE'
#!/usr/bin/env bash
if [[ ${1:-} == api && ${2:-} == user ]]; then
  [[ -n ${FAKE_GH_ME:-} ]] && { echo "$FAKE_GH_ME"; exit 0; }
  exit 1
fi
if [[ ${1:-} == pr && ${2:-} == view ]]; then
  field=""
  while [[ $# -gt 0 ]]; do
    case $1 in
      --json) field=$2; shift 2 ;;
      *) shift ;;
    esac
  done
  case $field in
    headRefName) [[ -n ${FAKE_GH_HEAD:-} ]] && { echo "$FAKE_GH_HEAD"; exit 0; } ;;
    headRepositoryOwner) [[ -n ${FAKE_GH_OWNER:-} ]] && { echo "$FAKE_GH_OWNER"; exit 0; } ;;
    author) [[ -n ${FAKE_GH_AUTHOR:-} ]] && { echo "$FAKE_GH_AUTHOR"; exit 0; } ;;
  esac
  exit 1
fi
exit 1
FAKE
  chmod +x "$TMP/fakebin/zellij" "$TMP/fakebin/opencode" "$TMP/fakebin/gh"
  : >"$TMP/fake-tabs"
  : >"$TMP/fake-log"
  OLD_PATH=$PATH
  export PATH="$TMP/fakebin:$PATH"
  export FAKE_LOG="$TMP/fake-log" FAKE_TABS="$TMP/fake-tabs"
  export FAKE_SESSION='github.com:wtorg' FAKE_SESSION_ID_FILE="$TMP/fake-sid"
  export FAKE_SESSIONS_FILE="$TMP/fake-sessions.json"
  export OCZJFLOW_WORKTREE_ROOT=$WTROOT
  "$OCZJFLOW" worktree add "$WT" repo demo --new-branch feature/demo \
    --base main --no-open >"$TMP/w1.log" 2>&1
  if [[ -d $WTROOT/repo-demo \
     && -f $WTROOT/.oczjflow/worktrees/repo-demo.json \
     && -f $WTROOT/opencode.json \
     && $(stat -c %a "$WTROOT/.oczjflow/env/repo-demo.sh") == 600 ]] \
     && [[ $(git -C "$WTROOT/repo-demo" rev-parse --abbrev-ref HEAD) == feature/demo ]]; then
    pass "w1: worktree add creates the scope, registry, env and overlay"
  else
    fail "w1: worktree add did not create the expected scope"
  fi

  "$OCZJFLOW" worktree list "$WT" --json >"$TMP/w2.json" 2>&1
  if jq -e '.[] | select(.scope=="repo@demo" and .role=="dev" and .branch=="feature/demo" and .active==false)' \
       "$TMP/w2.json" >/dev/null 2>&1; then
    pass "w2: worktree list reports the scope as inactive JSON"
  else
    fail "w2: worktree list JSON did not report repo@demo"
  fi

  "$OCZJFLOW" worktree add "$WT" repo second --branch feature/demo --no-open \
    >/dev/null 2>&1
  [[ $? -eq 2 ]] \
    && pass "w3: a branch checked out elsewhere is refused" \
    || fail "w3: duplicate branch checkout was accepted"

  "$OCZJFLOW" worktree add "$WT" repo issue-77 --issue 77 --no-open >/dev/null 2>&1
  [[ $(git -C "$WTROOT/repo-issue-77" rev-parse --abbrev-ref HEAD) == dev/issue-77 ]] \
    && pass "w4: an issue scope creates dev/issue-77" \
    || fail "w4: issue branch was not dev/issue-77"

  git -C "$WR" update-ref refs/remotes/origin/feature/up "$(git -C "$WR" rev-parse main)"
  "$OCZJFLOW" worktree add "$WT" repo up --branch feature/up --no-open >/dev/null 2>&1
  if [[ $(git -C "$WTROOT/repo-up" rev-parse --abbrev-ref HEAD) == feature/up ]] \
     && [[ $(git -C "$WTROOT/repo-up" rev-parse --abbrev-ref '@{u}' 2>/dev/null) == origin/feature/up ]]; then
    pass "w5: an existing upstream branch is adopted with tracking"
  else
    fail "w5: upstream branch was not adopted"
  fi

  sha=$(git -C "$WR" rev-parse main)
  git -C "$WR" update-ref refs/pull/4242/head "$sha"
  git -C "$WR" update-ref refs/pull/1413/head "$sha"
  "$OCZJFLOW" worktree review "$WT" repo 4242 --no-open >/dev/null 2>&1
  "$OCZJFLOW" worktree review "$WT" repo 1413 --no-open >/dev/null 2>&1
  if [[ $(git -C "$WTROOT/repo-pr-4242" rev-parse --abbrev-ref HEAD) == review/pr-4242 ]] \
     && [[ $(git -C "$WTROOT/repo-pr-1413" rev-parse --abbrev-ref HEAD) == review/pr-1413 ]]; then
    pass "w6: two PRs with the same head commit get unique review branches"
  else
    fail "w6: review scopes collided or were not created"
  fi

  : >"$TMP/fake-log"
  "$OCZJFLOW" worktree open "$WT" repo@demo >"$TMP/w7.log" 2>&1
  if grep -q 'repo@demo' "$TMP/fake-tabs" \
     && grep -q 'script -q -f -a' "$TMP/fake-log" \
     && grep -q "'bash -l'" "$TMP/fake-log" \
     && ! grep -q 'opencode api post' "$TMP/fake-log"; then
    pass "w7: worktree open creates a shell tab without launching an editor"
  else
    fail "w7: worktree open did not create a shell tab"
  fi
  if grep -q "$WTROOT/.oczjflow/env/repo-demo.sh" "$TMP/fake-log" \
     && ! grep -q "$WTROOT/repo-demo/.opencode/env.sh" "$TMP/fake-log"; then
    pass "w8: the tab bootstrap sources the external scope environment"
  else
    fail "w8: the tab bootstrap did not use the external environment"
  fi

  : >"$TMP/fake-log"
  "$OCZJFLOW" worktree add "$WT" repo edit --new-branch feature/edit --no-open \
    >/dev/null 2>&1
  "$OCZJFLOW" worktree open "$WT" repo@edit --editor >/dev/null 2>&1
  if grep -q 'opencode api post' "$TMP/fake-log" \
     && grep -q 'exec opencode' "$TMP/fake-log"; then
    pass "w8b: --editor explicitly launches an editor client"
  else
    fail "w8b: --editor did not launch an editor client"
  fi

  "$OCZJFLOW" tabs "$WT" --worktrees --all >/dev/null 2>&1
  grep -q 'repo@issue-77' "$TMP/fake-tabs" \
    && pass "w9: tabs --all creates a tab for an inactive scope" \
    || fail "w9: tabs --all did not create the inactive scope tab"

  "$OCZJFLOW" worktree env "$WT" repo@demo >"$TMP/w10.log" 2>&1
  if grep -q 'environment:' "$TMP/w10.log" && grep -q 'overlay:' "$TMP/w10.log"; then
    pass "w10: worktree env reports the environment and overlay"
  else
    fail "w10: worktree env did not report generated files"
  fi

  if jq -e '.instructions[] | select(endswith("/AGENTS.md"))' "$WTROOT/opencode.json" >/dev/null 2>&1 \
     && jq -e '.plugin[] | select(endswith("/plugins/p.ts"))' "$WTROOT/opencode.json" >/dev/null 2>&1 \
     && [[ -L $WTROOT/.opencode/plugins ]]; then
    pass "w11: the ancestor overlay carries instructions, plugins and links"
  else
    fail "w11: overlay did not carry organization instructions/plugins"
  fi

  cat >"$WT/.opencode/privacy.yml" <<EOF
spec_publication: public
private_specs: $WT/private
default_environment: dev
deny: []
allow: []
EOF
  chmod 600 "$WT/.opencode/privacy.yml"
  "$OCZJFLOW" privacy scan "$WT" --repo "$WTROOT/repo-demo" --check >"$TMP/w12.log" 2>&1
  [[ $? -eq 0 ]] \
    && pass "w12: privacy scanning accepts a worktree" \
    || fail "w12: privacy scanning rejected a worktree"

  "$OCZJFLOW" worktree push "$WT" repo@issue-77 >/dev/null 2>&1
  git -C "$TMP/wt-remote.git" show-ref --verify --quiet refs/heads/dev/issue-77 \
    && pass "w13: a new development branch pushes to origin" \
    || fail "w13: development push did not reach origin"

  "$OCZJFLOW" worktree push "$WT" repo@pr-4242 >/dev/null 2>&1
  [[ $? -ne 0 ]] \
    && pass "w14: a review push is refused without --to-pr" \
    || fail "w14: review scope pushed its staging branch"

  printf 'dirty\n' >>"$WTROOT/repo-up/README.md"
  "$OCZJFLOW" worktree close "$WT" repo@up >/dev/null 2>&1
  dirty_rc=$?
  "$OCZJFLOW" worktree close "$WT" repo@up --force >/dev/null 2>&1
  if [[ $dirty_rc -ne 0 && ! -d $WTROOT/repo-up ]]; then
    pass "w15: close refuses a dirty scope and --force removes it"
  else
    fail "w15: dirty close handling was wrong"
  fi

  "$OCZJFLOW" status "$WT" >"$TMP/w16.log" 2>&1
  grep -q 'repo@issue-77' "$TMP/w16.log" \
    && pass "w16: status reports worktree scopes" \
    || fail "w16: status did not report worktree scopes"

  "$OCZJFLOW" plan new "$WT" --target repo --slug wt-plan >/dev/null 2>&1
  WP=$WT/.opencode/plans/plan-0001-wt-plan.md
  cat >"$WP" <<'PLAN'
---
plan: 0001
slug: wt-plan
status: draft
created: 2026-12-08
updated: 2026-12-08
target: repo
speckit_root: null
speckit_branch: null
speckit_worktree: null
spec: null
supersedes: null
related: []
---

# Plan 0001 — wt-plan

## Objective

Deliver it.

## Spec Input

### User scenarios

A user runs it.

## Technical Notes

Small.
PLAN
  "$OCZJFLOW" plan ready "$WT" 0001 >/dev/null 2>&1
  "$OCZJFLOW" plan promote "$WT" 0001 --create-worktree >/dev/null 2>&1
  mkdir -p "$WTROOT/repo-wt-plan/specs/001-wt-plan"
  printf '# spec\n' >"$WTROOT/repo-wt-plan/specs/001-wt-plan/spec.md"
  "$OCZJFLOW" plan link "$WT" 0001 specs/001-wt-plan >/dev/null 2>&1
  if grep -q '^speckit_branch: 001-wt-plan$' "$WP" \
     && grep -q '^speckit_worktree: ' "$WP" \
     && grep -q '^status: promoted$' "$WP"; then
    pass "w17: plan promote --create-worktree creates and links the scope"
  else
    fail "w17: plan worktree promotion/link did not record the scope"
  fi

  "$OCZJFLOW" worktree add "$WT" repo det --detach main --no-open >/dev/null 2>&1
  if [[ $(git -C "$WTROOT/repo-det" rev-parse --abbrev-ref HEAD) == HEAD ]]; then
    pass "w18: a detached scope is supported"
  else
    fail "w18: detached scope was not created"
  fi

  cat >"$TMP/fake-sessions.json" <<JSON
{"data":[{"id":"ses_demo1","title":"repo@demo dev","location":{"directory":"$WTROOT/repo-demo"},"time":{"busy":2,"idle":1}}]}
JSON
  "$OCZJFLOW" sessions "$WT" >"$TMP/w19.log" 2>&1
  if grep -q 'repo@demo' "$TMP/w19.log" && grep -q 'busy' "$TMP/w19.log"; then
    pass "w19: sessions joins editor sessions to scopes"
  else
    fail "w19: sessions did not report the scope"
  fi

  git -C "$WR" worktree add -q -b pr-untrusted "$TMP/prsrc" main
  printf '{}\n' >"$TMP/prsrc/opencode.json"
  git -C "$TMP/prsrc" add opencode.json
  git -C "$TMP/prsrc" config user.email t@example.com
  git -C "$TMP/prsrc" config user.name T
  git -C "$TMP/prsrc" commit -qm untrusted
  sha2=$(git -C "$TMP/prsrc" rev-parse HEAD)
  git -C "$WR" worktree remove --force "$TMP/prsrc"
  git -C "$WR" update-ref refs/pull/1414/head "$sha2"
  "$OCZJFLOW" worktree review "$WT" repo 1414 --no-open >"$TMP/w20.log" 2>&1
  grep -q 'warning: pull request adds configuration' "$TMP/w20.log" \
    && pass "w20: review warns about repository-provided configuration" \
    || fail "w20: untrusted configuration was not reported"

  git -C "$WR" worktree add -q -b manual "$WTROOT/repo-manual" main
  "$OCZJFLOW" worktree adopt "$WT" "$WTROOT/repo-manual" --session ses_manual \
    >/dev/null 2>&1
  if jq -e '.session_id=="ses_manual" and .role=="dev"' \
       "$WTROOT/.oczjflow/worktrees/repo-manual.json" >/dev/null 2>&1; then
    pass "w21: worktree adopt binds an existing worktree and session"
  else
    fail "w21: adopt did not record the existing session"
  fi

  git -C "$WR" worktree add -q -b feature/author "$WTROOT/repo-author" main
  sha_author=$(git -C "$WR" rev-parse feature/author)
  git -C "$WR" update-ref refs/pull/20/head "$sha_author"
  FAKE_GH_HEAD=feature/author FAKE_GH_AUTHOR=me FAKE_GH_ME=me FAKE_GH_OWNER=wtorg \
    "$OCZJFLOW" worktree review "$WT" repo 20 --mode author --no-open >/dev/null 2>&1
  if jq -e --arg p "$WTROOT/repo-author" \
       '.review_mode=="author" and .path==$p and .branch=="feature/author"' \
       "$WTROOT/.oczjflow/worktrees/repo-author.json" >/dev/null 2>&1; then
    pass "w22: author review adopts the checked-out PR head worktree"
  else
    fail "w22: author review did not adopt the existing worktree"
  fi

  sha_new=$(git -C "$WR" rev-parse main)
  git -C "$WR" update-ref refs/remotes/origin/feature/newauthor "$sha_new"
  git -C "$WR" update-ref refs/pull/21/head "$sha_new"
  FAKE_GH_HEAD=feature/newauthor FAKE_GH_AUTHOR=me FAKE_GH_ME=me FAKE_GH_OWNER=wtorg \
    "$OCZJFLOW" worktree review "$WT" repo 21 --no-open >/dev/null 2>&1
  if [[ $(git -C "$WTROOT/repo-feature-newauthor" rev-parse --abbrev-ref HEAD 2>/dev/null) == feature/newauthor ]] \
     && [[ $(git -C "$WTROOT/repo-feature-newauthor" rev-parse --abbrev-ref '@{u}' 2>/dev/null) == origin/feature/newauthor ]] \
     && jq -e '.review_mode=="author"' "$WTROOT/.oczjflow/worktrees/repo-feature-newauthor.json" >/dev/null 2>&1; then
    pass "w23: author review auto-detects ownership and creates a tracking checkout"
  else
    fail "w23: author review did not create the tracking checkout"
  fi

  git -C "$WTROOT/repo-feature-newauthor" config user.email t@example.com
  git -C "$WTROOT/repo-feature-newauthor" config user.name T
  printf 'author\n' >>"$WTROOT/repo-feature-newauthor/README.md"
  git -C "$WTROOT/repo-feature-newauthor" add README.md
  git -C "$WTROOT/repo-feature-newauthor" commit -qm 'author fix'
  "$OCZJFLOW" worktree push "$WT" repo@feature-newauthor >/dev/null 2>&1
  git -C "$TMP/wt-remote.git" show-ref --verify --quiet refs/heads/feature/newauthor \
    && pass "w24: author-review push updates the PR head branch normally" \
    || fail "w24: author-review push did not reach the PR head"

  unset OCZJFLOW_WORKTREE_ROOT FAKE_LOG FAKE_TABS FAKE_SESSION FAKE_SESSION_ID_FILE FAKE_SESSIONS_FILE
  export PATH=$OLD_PATH
fi

# --- x1. version stamp: baked copies report the stamp, not unknown --------
STAMP_FILE="$OCZJFLOW_ROOT/.oczjflow-version"
created_stamp=0
if [[ ! -e "$STAMP_FILE" ]]; then
  created_stamp=1
  printf 'test-stamp-assertion\n' >"$STAMP_FILE"
fi
"$OCZJFLOW" gen "$GH_FIXTURE" >"$TMP/stamp.md" 2>&1
grep -qF 'test-stamp-assertion' "$TMP/stamp.md" \
  && pass "x1: baked .oczjflow-version is used as the version stamp" \
  || fail "x1: baked .oczjflow-version was not used"
if [[ $created_stamp == 1 ]]; then
  rm -f "$STAMP_FILE"
fi

echo "---"
if [[ $FAILURES -eq 0 ]]; then
  echo "all render tests passed"
  exit 0
fi
echo "$FAILURES assertion(s) failed"
exit 1
