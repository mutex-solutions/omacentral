#!/usr/bin/env bash
# Validate this plugin without Omarchy installed. Same checks the CI workflow
# runs; run it locally with: bash scripts/validate.sh
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }

test -f manifest.json || { echo "missing manifest.json" >&2; exit 1; }
jq -e '.schemaVersion == 1' manifest.json >/dev/null || { echo "schemaVersion must be 1" >&2; exit 1; }
for field in id name version kinds entryPoints; do
  jq -e "has(\"$field\")" manifest.json >/dev/null || { echo "manifest missing '$field'" >&2; exit 1; }
done
id=$(jq -r .id manifest.json)
case "$id" in omarchy.*) echo "id '$id' uses the reserved omarchy.* namespace" >&2; exit 1;; esac
test -f README.md || { echo "missing README.md" >&2; exit 1; }
test -f LICENSE || { echo "missing LICENSE" >&2; exit 1; }
while read -r ep; do
  test -f "$ep" || { echo "missing entry point: $ep" >&2; exit 1; }
done < <(jq -r '.entryPoints[]' manifest.json)

# Each section folder describes itself in deck.json: a version, and sections
# whose files exist inside the folder. Ids are unique across folders.
for m in sections/*/deck.json; do
  d="${m%/deck.json}"
  jq -e '(.version | type == "string" and length > 0) and (.sections | type == "array" and length > 0)' "$m" >/dev/null \
    || { echo "$m: needs a version and a sections list" >&2; exit 1; }
  while IFS=$'\x1f' read -r sid file page; do
    case "$file$page" in /*|*..*) echo "$m: $sid: paths stay inside the folder" >&2; exit 1;; esac
    test -f "$d/$file" || { echo "$m: $sid: missing $file" >&2; exit 1; }
    [ -z "$page" ] || test -f "$d/$page" || { echo "$m: $sid: missing $page" >&2; exit 1; }
  done < <(jq -r '.sections[] | [.id, .file, (.page // "")] | join("\u001f")' "$m")
done
for d in sections/*/; do
  test -f "$d/deck.json" || { echo "${d%/} has no deck.json" >&2; exit 1; }
done
dupes=$(jq -rs '[.[].sections[].id] | group_by(.) | map(select(length > 1) | .[0]) | join(" ")' sections/*/deck.json)
[ -z "$dupes" ] || { echo "section ids repeat across folders: $dupes" >&2; exit 1; }

# The catalog offers OmaCentral's own sections by repo + path; every folder but the
# template is in it, and every entry points at a real section.
jq -e '.sections | type == "array"' catalog.json >/dev/null || { echo "catalog.json has no sections list" >&2; exit 1; }
while IFS=$'\x1f' read -r cid repo path want; do
  [ "$repo" = https://github.com/mutex-solutions/omacentral ] || continue
  test -f "$path/deck.json" || { echo "catalog: $cid: no $path/deck.json" >&2; exit 1; }
  jq -e --arg w "$want" 'any(.sections[]; .id == $w)' "$path/deck.json" >/dev/null \
    || { echo "catalog: $cid: $path has no section $want" >&2; exit 1; }
done < <(jq -r '.sections[] | [.id, .repo, (.path // ""), (.section // .id)] | join("\u001f")' catalog.json)
for d in sections/*/; do
  d="${d%/}"; [ "$d" = sections/example ] && continue   # the template, not a control
  jq -e --arg p "$d" 'any(.sections[]; .path == $p)' catalog.json >/dev/null \
    || { echo "$d is not offered in catalog.json" >&2; exit 1; }
done

# Presets are layouts with a title; every section in one can be
# installed (it names a repository).
for f in presets/*.json; do
  bad=$(jq -r '
    if .kind != "deck-layout" or (.sections | type) != "array" then "not a omacentral-layout"
    elif (.title // "") == "" then "no title"
    else ([.sections[] | select((.repo // "") == "") | .id]
          | if length > 0 then "sections without a repo: " + join(", ") else empty end)
    end' "$f") || bad="invalid JSON"
  [ -z "$bad" ] || { echo "$f: $bad" >&2; exit 1; }
  missing=$(jq -r --slurpfile cat catalog.json '[.sections[].id] - [$cat[0].sections[].id] | join(", ")' "$f")
  [ -z "$missing" ] || { echo "$f: not in catalog.json: $missing" >&2; exit 1; }
done

# catalog.json publishes the presets: each listed one exists, and each file in
# presets/ is listed.
for f in $(jq -r '.presets[]?.file' catalog.json); do
  [ -f "$f" ] || { echo "catalog.json lists a preset that is missing: $f" >&2; exit 1; }
done
for f in presets/*.json; do
  jq -e --arg f "$f" 'any(.presets[]?; .file == $f)' catalog.json >/dev/null \
    || { echo "$f is not listed in catalog.json presets" >&2; exit 1; }
done

# A section folder is not a plugin: a manifest there would make it look like one.
stray=$(find sections -mindepth 2 -maxdepth 2 -name manifest.json | head -1)
[ -z "$stray" ] || { echo "$stray: sections are not plugins and carry no manifest" >&2; exit 1; }

# Shell scripts parse.
for f in scripts/deck-* scripts/*.sh sections/*/scripts/* sections/*/bin/* sections/*/install.sh; do
  [ -f "$f" ] || continue
  head -1 "$f" | grep -q 'bash\|/sh' || continue
  bash -n "$f" || { echo "$f does not parse" >&2; exit 1; }
done

# Manage.qml knows which OmaCentral it is, to tell a stale shell from a fresh one.
mv_code=$(sed -n 's/.*readonly property string codeVersion: "\([^"]*\)".*/\1/p' qml/Manage.qml)
mv_disk=$(jq -r .version manifest.json)
[ "$mv_code" = "$mv_disk" ] || { echo "qml/Manage.qml codeVersion $mv_code != manifest.json $mv_disk" >&2; exit 1; }

# Unit tests that ship with sections.
if command -v node >/dev/null; then
  for t in tests/*.test.js sections/*/tests/*.test.js; do
    [ -f "$t" ] || continue
    node "$t" >/dev/null || { echo "test failed: $t" >&2; exit 1; }
  done
fi
for t in sections/*/tests/test_*.py; do
  [ -f "$t" ] || continue
  (cd "${t%/tests/*}" && python3 "tests/${t##*/}" >/dev/null 2>&1) || { echo "test failed: $t" >&2; exit 1; }
done

command -v node >/dev/null || { echo "node is required" >&2; exit 1; }
node tests/grid-nav.test.js

echo "validate ok: $id"
