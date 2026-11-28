#!/usr/bin/env bash
# Concept-object helpers — the graph of immutable atomic concepts in concept/.
# Spec: AGENTS.md "Concept objects". Merge guard: .githooks/post-commit.
#
# Usage:
#   scripts/concept.sh next            # next free concept/<number>-<slug> number
#   scripts/concept.sh list            # number | id | status | title (whole graph)
#   scripts/concept.sh check <file>    # validate a candidate before landing
#   scripts/concept.sh link <file>     # regenerate the "## Anchors" links section
#   scripts/concept.sh status          # id | status pairs (root/in-force/cancelled)
#   scripts/concept.sh usage           # this help
set -u

cmd="${1:-usage}"

die()  { echo "concept.sh: error: $*" >&2; exit 1; }
warn() { echo "concept.sh: warning: $*" >&2; }
ok()   { echo "concept.sh: $*"; }

# --- parsing helpers ---------------------------------------------------------

# front matter = the lines between line 1 ('---') and the next '---'.
front() { awk 'NR==1 && $0!="---" {exit} /^---$/{c++; next} c==1{print} c==2{exit}' "$1" 2>/dev/null; }

# body = everything after the closing '---' (or the whole file if it has none).
body() { awk 'NR==1 && $0!="---" {print; exit} /^---$/{c++; next} c>=2{print}' "$1" 2>/dev/null; }

keyval() { # keyval <file> <key> — first "key: value" value from the front matter
  front "$1" | sed -n "s/^${2}:[[:space:]]*//p" | head -1
}

anchors_of() { # every anchor as "<relation>:<target>" (relation: supplement|cancel)
  front "$1" | sed -n 's/^[[:space:]]*-[[:space:]]*\(supplement\|cancel\):\([0-9a-f]\{8\}\|genesis\)[[:space:]]*$/\1:\2/p'
}

id_of() { # path → concept id: "genesis" or the 8-hex hash
  local b; b=$(basename "$1" 2>/dev/null) || { echo ""; return; }
  case "$b" in
    Genesis.md)    echo "genesis" ;;
    Concept-*.md)  b=${b#Concept-}; echo "${b%.md}" ;;
    *)             echo "" ;;
  esac
}

concept_files() { ls concept/Concept-*.md 2>/dev/null | sort; }

all_files() { # genesis first (it is the root), then the Concept-<hash>.md files
  [ -f concept/Genesis.md ] && echo concept/Genesis.md
  concept_files
}

resolve() { # resolve <target> — succeeds iff the target concept exists on disk
  case "$1" in
    genesis) [ -f concept/Genesis.md ] ;;
    [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f])
             [ -f "concept/Concept-$1.md" ] ;;
    *)       return 1 ;;
  esac
}

# --- next number -------------------------------------------------------------

# The branch number ledger lives in dev's landing-commit subjects
# ("merge: squash concept/<number>-<slug>"); branches are deleted after
# landing, so history is the only durable source.
next() {
  local n
  n=$(git log --format=%s dev 2>/dev/null \
      | grep -oE 'concept/[0-9]+-' | grep -oE '[0-9]+' | sort -n | tail -1) || n=""
  echo $(( ${n:-0} + 1 ))
}

# --- graph status ------------------------------------------------------------

# Prints "<id> <status>" per concept, status in: root | in-force | cancelled.
# Rule: a concept is in force unless it is cancelled by an in-force concept
# (recomputed to a fixpoint so cancellation chains resolve deterministically;
# mutual cancellation stabilizes with both cancelled). Genesis cannot be
# cancelled — it is the root ("cancel:genesis" is rejected by the hook).
status_map() {
  local all changed cancelled pass passmax
  all=$(all_files)
  passmax=$( [ -n "$all" ] && echo "$all" | wc -l || echo 0 )
  cancelled=""
  pass=0
  while :; do
    pass=$((pass+1))
    local new="" id f a t
    changed=0
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      id=$(id_of "$f")
      case " $new " in *" $id "*) continue ;; esac   # already cancelled this pass
      while IFS= read -r a; do
        case "$a" in
          cancel:*) t=${a#cancel:}
            [ "$t" = "genesis" ] && continue        # the root cannot be cancelled
            case " $new $cancelled " in *" $t "*) continue ;; esac
            new="$new $t"; changed=1 ;;
        esac
      done < <(anchors_of "$f")
    done <<< "$all"
    cancelled="$cancelled$new"
    [ "$changed" = 1 ] && [ "$pass" -le "$passmax" ] || break
  done
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    id=$(id_of "$f")
    if   [ "$id" = "genesis" ]; then echo "$id root"
    elif echo " $cancelled " | grep -q " $id "; then echo "$id cancelled"
    else echo "$id in-force"; fi
  done <<< "$all"
}

# --- list --------------------------------------------------------------------

number_map() { # "<id> <number>" pairs derived from dev's landing subjects
  git log --format='%H %s' dev 2>/dev/null | while read -r sha subj; do
    case "$subj" in
      "merge: squash concept/"[0-9]*-*)
        local num file id
        num=${subj#"merge: squash concept/"}; num=${num%%-*}
        file=$(git diff-tree --no-commit-id --name-only -r --diff-filter=A "$sha" -- concept/ 2>/dev/null | head -1)
        [ -n "$file" ] || continue
        id=$(id_of "$file")
        [ -n "$id" ] && echo "$id $num"
        ;;
    esac
  done
}

list() {
  local statusfile; statusfile=$(status_map)
  [ -n "$statusfile" ] || { echo "no concepts yet — the graph starts with concept/Genesis.md"; return 0; }
  local nums; nums=$(number_map)
  printf "%-6s %-9s %-10s %s\n" NUMBER ID STATUS TITLE
  printf "%-6s %-9s %-10s %s\n" ------ --------- ---------- -----
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    set -- $line
    local id=$1 status=$2 f title num="-"
    f="concept/Genesis.md"
    [ "$id" = "genesis" ] || f="concept/Concept-$id.md"
    title=$(keyval "$f" title)
    while IFS= read -r pair; do
      case "$pair" in "$id "*) num=${pair#"$id "} ;; esac
    done <<< "$nums"
    printf "%-6s %-9s %-10s %s\n" "$num" "$id" "$status" "$title"
  done <<< "$statusfile"
}

# --- check -------------------------------------------------------------------

check() {
  local f="${1:-}"
  [ -n "$f" ] || die "usage: scripts/concept.sh check concept/Concept-<hash>.md"
  [ -f "$f" ] || die "file not found: $f"
  local base; base=$(basename "$f")
  local rc=0

  # front matter must be well-formed: starts with '---' and is closed
  [ "$(head -1 "$f")" = "---" ] || { warn "$base: no YAML front matter (must start with '---')"; rc=1; }
  [ "$(grep -c '^---$' "$f")" -ge 2 ] || { warn "$base: front matter not closed (needs a second '---')"; rc=1; }

  if [ "$base" = "Genesis.md" ]; then
    # Genesis: title only — no description, no anchors, no body.
    [ -n "$(keyval "$f" title)" ] || { warn "$base: missing 'title:'"; rc=1; }
    front "$f" | grep -qE '^(description|anchors):' \
      && { warn "$base: Genesis.md contains only a title — no description, no anchors"; rc=1; }
    front "$f" | grep -qE '^[[:space:]]*-[[:space:]]*(supplement|cancel):' \
      && { warn "$base: Genesis.md takes no anchors"; rc=1; }
    [ -n "$(body "$f" | tr -d '[:space:]')" ] \
      && { warn "$base: Genesis.md has a body — it must contain only the title"; rc=1; }
    [ $rc = 0 ] && ok "$base: valid Genesis (root)"
    return $rc
  fi

  echo "$base" | grep -qE '^Concept-[0-9a-f]{8}\.md$' \
    || { warn "$base: filename must be Concept-<8-lowercase-hex>.md"; rc=1; }
  local id; id=$(id_of "$f")

  local k
  for k in title description author approved; do
    [ -n "$(keyval "$f" "$k")" ] || { warn "$base: missing '$k:'"; rc=1; }
  done
  keyval "$f" approved | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' \
    || { warn "$base: 'approved:' must be YYYY-MM-DD (the date of the author's approval)"; rc=1; }

  # anchors: at least one, well-formed, resolvable, sane
  local anchors; anchors=$(anchors_of "$f")
  [ -n "$anchors" ] || { warn "$base: no anchors — a concept must supplement or cancel something (Genesis is the last resort)"; rc=1; }
  local bad
  bad=$(front "$f" | grep -E '^[[:space:]]*-[[:space:]]' | grep -vE '^[[:space:]]*-[[:space:]]*(supplement|cancel):([0-9a-f]{8}|genesis)[[:space:]]*$' || true)
  [ -n "$bad" ] && { warn "$base: malformed anchor line(s): $bad"; rc=1; }
  local a t
  while IFS= read -r a; do
    [ -n "$a" ] || continue
    t=${a#*:}
    if [ "$t" = "$id" ]; then warn "$base: anchor targets itself"; rc=1; fi
    if ! resolve "$t"; then warn "$base: anchor target not found: $t"; rc=1; fi
    case "$a" in cancel:genesis) warn "$base: Genesis is the root — it cannot be cancelled"; rc=1 ;; esac
  done <<< "$anchors"

  # soft discipline: prefer anchoring an in-force concept over Genesis
  if [ $rc = 0 ]; then
    local others genesis_only=1
    others=$(status_map | awk '$2=="in-force"{print $1}')
    while IFS= read -r a; do
      case "$a" in *:genesis) ;; *) genesis_only=0 ;; esac
    done <<< "$anchors"
    if [ "$genesis_only" = 1 ] && [ -n "$others" ] && [ "$(echo "$others" | wc -l)" -gt 0 ]; then
      warn "$base: anchors only Genesis while other concepts are in force — anchor the concept you actually supplement or cancel (Genesis is the last resort)"
    fi
  fi

  [ $rc = 0 ] && ok "$base: valid"
  return $rc
}

# --- link --------------------------------------------------------------------

# Regenerates the "## Anchors" section in a concept file's body: one bullet
# per front-matter anchor, with a markdown link to the target concept and
# its title. The agent runs this automatically after choosing anchors; the
# author just approves the whole concept and may read this section to
# explore the graph.
link() {
  local f="${1:-}"
  [ -n "$f" ] || die "usage: scripts/concept.sh link concept/Concept-<hash>.md"
  [ -f "$f" ] || die "file not found: $f"
  local base; base=$(basename "$f")
  [ "$base" = "Genesis.md" ] && die "Genesis.md takes no anchors — nothing to link"
  local anchors; anchors=$(anchors_of "$f")
  [ -n "$anchors" ] || die "$base has no anchors — choose supplement/cancel targets first"
  # strip any existing "## Anchors" section (header to EOF or next '## ')
  local kept
  kept=$(body "$f" | awk 'BEGIN{skip=0} /^## Anchors/{skip=1; next} skip==1 && /^## /{skip=0} skip==0{print}')
  {
    awk 'NR==1 && $0!="---" {exit} /^---$/{c++; print; if(c==2) exit; next} c==1{print}' "$f"
    echo
    if [ -n "$(printf '%s' "$kept" | tr -d '[:space:]')" ]; then
      printf '%s\n\n' "$kept"
    fi
    echo "## Anchors"
    echo
    printf '%s\n' "$anchors" | while IFS= read -r a; do
      [ -n "$a" ] || continue
      local rel t path title
      rel=${a%%:*}; t=${a#*:}
      if [ "$t" = "genesis" ]; then path="concept/Genesis.md"; else path="concept/Concept-$t.md"; fi
      if [ -f "$path" ]; then
        title=$(keyval "$path" title)
        echo "- $rel: [$title]($(basename "$path"))"
      else
        echo "- $rel: $t (target not on disk)"
      fi
    done
  } > "$f.tmp" && mv "$f.tmp" "$f"
  ok "anchors section regenerated: $base"
}

# --- dispatch ----------------------------------------------------------------

case "$cmd" in
  next)   next ;;
  list)   list ;;
  check)  shift; check "${1:-}" ;;
  link)   shift; link "${1:-}" ;;
  status) status_map ;;
  usage|help|-h|--help)
    sed -n '2,10p' "$0" ;;
  *) die "unknown command: $cmd (try: next | list | check <file> | link <file> | status)" ;;
esac
