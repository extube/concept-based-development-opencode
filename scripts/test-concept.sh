#!/usr/bin/env bash
# Test suite for the concept-object system: .githooks/post-commit (the dev
# merge guard) and scripts/concept.sh. Runs entirely in a scratch repository
# under /tmp/opencode — the real repo, branches and history are untouched.
# Usage: scripts/test-concept.sh   (from the repository root)
set -u

REPO="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
SCRATCH="$(mktemp -d /tmp/opencode/concepttest.XXXXXX)"
trap 'rm -rf "$SCRATCH"' EXIT

PASS=0
FAIL=0
ok()   { PASS=$((PASS+1)); }
fail() { FAIL=$((FAIL+1)); echo "FAIL: $*"; }

# --- scratch repo ------------------------------------------------------------

cd "$SCRATCH"
git init --quiet -b dev .
git config core.hooksPath "$REPO/.githooks"
# Throwaway scratch repo: the identity is irrelevant here, but git wants one.
printf '[user]\n\tname = concept-test\n\temail = concept-test@example.com\n' >> .git/config

mkdir -p concept docs
echo base > README.md
git add README.md
git commit --quiet -m "base"
BASE=$(git rev-parse HEAD)

# --- helpers -----------------------------------------------------------------

place() { # place <file> <content> — write + stage (mkdir -p, reset-proof)
  mkdir -p "$(dirname "$1")"
  printf '%s' "$2" > "$1"
  git add -A
}
stage_change() { # stage_change <file> — touch an existing tracked file + stage
  echo changed >> "$1"
  git add "$1"
}
commit() { # commit <subject>
  git commit --quiet -m "$1" 2>&1
}
cleanup() { git reset --hard "$1" --quiet; mkdir -p concept; }

expect_landed() { # expect_landed <before-sha> <desc>
  local now; now=$(git rev-parse HEAD)
  if [ "$now" != "$1" ]; then ok; else
    fail "$2: commit was unwound (should have landed)"
    echo "    hook said: $(git log -1 --format=%B HEAD | head -3 | tr '\n' ' ')"
  fi
}
expect_blocked() { # expect_blocked <before-sha> <desc>
  local now; now=$(git rev-parse HEAD)
  if [ "$now" = "$1" ]; then ok; else
    fail "$2: commit landed (should have been blocked)"
    cleanup "$1"
  fi
}

GENESIS='---
title: Genesis — the root of the system
author: concept-test
approved: 2026-11-28
---
'
GOOD='---
title: Product definition
description: >
  The product is a tool that does the thing.
author: concept-test
approved: 2026-11-28
anchors:
  - supplement:genesis
---
'

# --------------------------------------------------- genesis-first discipline —

# A Concept file may not be the first concept ever — Genesis is the root.
place concept/Concept-aaaaaaaa.md "$GOOD"
commit "merge: squash concept/1-product" >/dev/null
expect_blocked "$BASE" "Concept file before Genesis blocked"
cleanup "$BASE"

# Genesis with a description is invalid (title only).
place concept/Genesis.md '---
title: Genesis
description: >
  the app
---
'
commit "merge: squash concept/1-genesis" >/dev/null
expect_blocked "$BASE" "Genesis with description blocked"
cleanup "$BASE"

# Genesis with a body is invalid.
place concept/Genesis.md "$GENESIS
some body text
"
commit "merge: squash concept/1-genesis" >/dev/null
expect_blocked "$BASE" "Genesis with a body blocked"
cleanup "$BASE"

# ------------------------------------------------------------- valid landings —

place concept/Genesis.md "$GENESIS"
commit "merge: squash concept/1-genesis" >/dev/null
expect_landed "$BASE" "Genesis lands as the first concept"
G1=$(git rev-parse HEAD)

place concept/Concept-aaaaaaaa.md "$GOOD"
commit "merge: squash concept/2-product" >/dev/null
expect_landed "$G1" "valid concept lands"
G2=$(git rev-parse HEAD)

# ------------------------------------------------------- blocked: shape rules —

# Two files added in one landing.
place concept/Concept-bbbbbbbb.md "$GOOD"
echo extra > extra.txt && git add extra.txt
commit "merge: squash concept/3-two-files" >/dev/null
expect_blocked "$G2" "landing with two added files blocked"
cleanup "$G2"

# Concept landing that also changes an existing file.
place concept/Concept-bbbbbbbb.md "$GOOD"
stage_change README.md
commit "merge: squash concept/3-mixed" >/dev/null
expect_blocked "$G2" "landing that also changes a file blocked"
cleanup "$G2"

# Wrong filename patterns.
for badname in concept/Idea.md concept/Concept-GHIJKLMN.md concept/Concept-ABCDEF01.md; do
  place "$badname" "$GOOD"
  commit "merge: squash concept/3-badname" >/dev/null
  expect_blocked "$G2" "bad filename $badname blocked"
  cleanup "$G2"
done

# Wrong commit subject.
place concept/Concept-bbbbbbbb.md "$GOOD"
commit "add concept" >/dev/null
expect_blocked "$G2" "wrong landing subject blocked"
cleanup "$G2"

# Duplicate number (2 is taken by the product concept).
place concept/Concept-bbbbbbbb.md "$GOOD"
commit "merge: squash concept/2-dup" >/dev/null
expect_blocked "$G2" "duplicate concept number blocked"
cleanup "$G2"

# Second Genesis — the root is landed once and only once.
place concept/Genesis.md "$GENESIS"
commit "merge: squash concept/3-genesis-again" >/dev/null
expect_blocked "$G2" "second Genesis blocked"
cleanup "$G2"

# ------------------------------------------------------ blocked: content rules —

no_anchor() { # concept without anchors
  printf -- '---\ntitle: X\ndescription: >\n  x\nauthor: concept-test\napproved: 2026-11-28\n---\n'
}
bad_anchor() { # anchor to an unknown hash
  printf -- '---\ntitle: X\ndescription: >\n  x\nauthor: concept-test\napproved: 2026-11-28\nanchors:\n  - supplement:cccccccc\n---\n'
}
self_anchor() { # anchor to itself
  printf -- '---\ntitle: X\ndescription: >\n  x\nauthor: concept-test\napproved: 2026-11-28\nanchors:\n  - cancel:bbbbbbbb\n---\n'
}
no_approved() { # no author sign
  printf -- '---\ntitle: X\ndescription: >\n  x\nauthor: concept-test\nanchors:\n  - supplement:genesis\n---\n'
}
cancel_genesis() { # Genesis cannot be cancelled
  printf -- '---\ntitle: X\ndescription: >\n  x\nauthor: concept-test\napproved: 2026-11-28\nanchors:\n  - cancel:genesis\n---\n'
}

place concept/Concept-bbbbbbbb.md "$(no_anchor)"
commit "merge: squash concept/3-noanchor" >/dev/null
expect_blocked "$G2" "concept without anchors blocked"
cleanup "$G2"

place concept/Concept-bbbbbbbb.md "$(bad_anchor)"
commit "merge: squash concept/3-badanchor" >/dev/null
expect_blocked "$G2" "anchor to unknown hash blocked"
cleanup "$G2"

place concept/Concept-bbbbbbbb.md "$(self_anchor)"
commit "merge: squash concept/3-selfanchor" >/dev/null
expect_blocked "$G2" "self-anchored concept blocked"
cleanup "$G2"

place concept/Concept-bbbbbbbb.md "$(no_approved)"
commit "merge: squash concept/3-noapproved" >/dev/null
expect_blocked "$G2" "concept without author sign blocked"
cleanup "$G2"

place concept/Concept-bbbbbbbb.md "$(cancel_genesis)"
commit "merge: squash concept/3-cancelgen" >/dev/null
expect_blocked "$G2" "cancel:genesis blocked"
cleanup "$G2"

# ------------------------------------------------------------ immutability —

place concept/Concept-aaaaaaaa.md '---
title: Product definition (v2)
description: >
  Changed text.
author: concept-test
approved: 2026-11-28
anchors:
  - supplement:genesis
---
'
commit "merge: squash concept/3-mutate" >/dev/null
expect_blocked "$G2" "modifying a committed concept blocked"
cleanup "$G2"

git rm --quiet concept/Concept-aaaaaaaa.md
commit "merge: squash concept/3-delete" >/dev/null
expect_blocked "$G2" "deleting a committed concept blocked"
cleanup "$G2"

# ---------------------------------------------------------- valid follow-ups —

place concept/Concept-dddddddd.md '---
title: Product definition, replaced
description: >
  The product is a different tool now.
author: concept-test
approved: 2026-11-28
anchors:
  - cancel:aaaaaaaa
---
'
commit "merge: squash concept/3-cancel" >/dev/null
expect_landed "$G2" "cancelling concept lands"
G3=$(git rev-parse HEAD)

place concept/Concept-eeeeeeee.md '---
title: Aims and restrictions
description: >
  Scope and limits of the product.
author: concept-test
approved: 2026-11-28
anchors:
  - supplement:dddddddd
  - supplement:genesis
---
'
commit "merge: squash concept/4-aims" >/dev/null
expect_landed "$G3" "multi-anchor concept lands"
G4=$(git rev-parse HEAD)

# ------------------------------------------------------------- concept.sh ----

run() { bash "$REPO/scripts/concept.sh" "$@"; }

out=$(run next)
[ "$out" = "5" ] && ok || fail "next: expected 5, got '$out'"

# link: regenerate the anchors section with links + titles
out=$(run link concept/Concept-eeeeeeee.md 2>&1)
grep -q '^## Anchors$' concept/Concept-eeeeeeee.md || fail "link: no Anchors section"
grep -q -- '- supplement: \[Product definition, replaced\](Concept-dddddddd.md)' concept/Concept-eeeeeeee.md \
  || fail "link: missing supplement link: $(grep -A3 '## Anchors' concept/Concept-eeeeeeee.md | tr '\n' '|')"
grep -q -- '- supplement: \[Genesis — the root of the system\](Genesis.md)' concept/Concept-eeeeeeee.md \
  || fail "link: missing genesis link"
run check concept/Concept-eeeeeeee.md >/dev/null 2>&1
[ $? -eq 0 ] && ok || fail "check: linked concept no longer valid"

run check concept/Concept-dddddddd.md >/dev/null 2>&1
[ $? -eq 0 ] && ok || fail "check: valid cancelling concept rejected"

run check concept/Concept-eeeeeeee.md >/dev/null 2>&1
[ $? -eq 0 ] && ok || fail "check: valid multi-anchor concept rejected"

place concept/Concept-bbbbbbbb.md "$(no_anchor)"
run check concept/Concept-bbbbbbbb.md >/dev/null 2>&1
[ $? -eq 1 ] && ok || fail "check: concept without anchors accepted"
rm -f concept/Concept-bbbbbbbb.md

place "$SCRATCH/gentest/Genesis.md" "$GENESIS"
run check "$SCRATCH/gentest/Genesis.md" >/dev/null 2>&1
[ $? -eq 0 ] && ok || fail "check: valid Genesis rejected"
rm -rf "$SCRATCH/gentest"

place concept/Concept-bbbbbbbb.md "$GOOD"
out=$(run check concept/Concept-bbbbbbbb.md 2>&1)
echo "$out" | grep -q 'warning.*anchors only Genesis' \
  && ok || fail "check: no Genesis-last-resort warning: $out"
rm -f concept/Concept-bbbbbbbb.md

out=$(run status)
echo "$out" | grep -q "^aaaaaaaa cancelled$" || fail "status: aaaaaaaa should be cancelled: $out"
echo "$out" | grep -q "^dddddddd in-force$"   || fail "status: dddddddd should be in-force: $out"
echo "$out" | grep -q "^genesis root$"        || fail "status: genesis should be root: $out"

out=$(run list)
echo "$out" | grep -q "genesis *root"                             || fail "list: genesis row wrong: $out"
echo "$out" | grep -Eq "cancelled +Product definition *$"         || fail "list: cancelled concept missing: $out"
echo "$out" | grep -Eq "in-force.*replaced"                       || fail "list: in-force cancelling concept missing: $out"
echo "$out" | grep -Eq "in-force.*Aims"                           || fail "list: in-force aims missing: $out"
echo "$out" | grep -Eq "^ *1 +genesis"                            || fail "list: genesis number 1 wrong: $out"

# ------------------------------------------------------------------ summary —

echo
echo "concept-object test suite: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
