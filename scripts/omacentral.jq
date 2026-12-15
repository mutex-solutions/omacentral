# Shared by omacentral-sections and omacentral-layout (jq -L <scripts> 'include "omacentral"; …').
#
# A section is known by its repository, the folder in it and the section id in
# that folder's deck.json. Catalog entries, preset entries and registry entries
# all carry those three, so they are matched on them rather than on the local
# id, which can differ (owner.id after a collision).

# The repository was mutex-solutions/omarchy-deck until OmaCentral 0.16.0;
# GitHub redirects it, and an old code, link or registry entry means the new.
def norm: (. // "") | tostring | sub("\\.git$"; "") | sub("/+$"; "") | ascii_downcase
  | sub("^https://github\\.com/mutex-solutions/omarchy-deck$"; "https://github.com/mutex-solutions/omacentral");

def sid: if ((.section // "") | tostring) != "" then .section else (.id // "") end;

# Sections that moved: an old code, preset, link or installed copy that names
# the old place means the new one. `omacentral-sections` moves installed copies over
# (apply_renames); everything that compares entries goes through `upgrade`.
def renames: [
  {repo: "https://github.com/mutex-solutions/omacentral", path: "sections/battery",
   section: "battery", to: {path: "sections/power", section: "power", id: "power"}}
];

def upgrade:
  . as $e
  | ([renames[] | select((.repo | norm) == ($e.repo | norm) and .path == ($e.path // "")
                         and (($e | sid) == .section or ($e | sid) == ""))] | first) as $m
  | if $m == null then .
    else .path = $m.to.path
         | (if ((.section // "") | tostring) != "" then .section = $m.to.section else . end)
         | (if (.id // "") == $m.section then .id = $m.to.id else . end) end;

def ekey: upgrade | (.repo | norm) + "|" + ((.path // "") | tostring) + "|" + (sid | tostring);

# Does this entry (catalog or preset) name registry entry $r?
def same($r):
  upgrade as $a | ($r | upgrade) as $b
  | ($a.repo | norm) == ($b.repo | norm) and ($a.path // "") == ($b.path // "")
    and (($a | sid) == ($b | sid) or (($a.id // "") != "" and $a.id == $b.id));

# The registry entry this entry names, or null. A preset entry with no
# repository (a local section) falls back to the id.
def match_in($reg):
  . as $e
  | ([$reg[] | select(. as $r | $e | same($r))] | first)
    // (if ($e.repo // "") == "" then ([$reg[] | select(.id == $e.id)] | first) else null end);

# Where registry entry $s sits under layout $l: what the main page shows.
def eff($l):
  . as $s | (($l.entries // {})[$s.id] // {}) as $o
  | { shown: (if $o.shown != null then $o.shown == true else ($s.hidden != true) end),
      span: ($o.span // $s.span // 2), rows: ($o.rows // $s.rows // 1),
      col: ($o.col // null), row: ($o.row // null) };
