# Shared by deck-sections and deck-layout (jq -L <scripts> 'include "deck"; …').
#
# A section is known by its repository, the folder in it and the section id in
# that folder's deck.json. Catalog entries, preset entries and registry entries
# all carry those three, so they are matched on them rather than on the local
# id, which can differ (owner.id after a collision).

def norm: (. // "") | tostring | sub("\\.git$"; "") | sub("/+$"; "") | ascii_downcase;

def sid: if ((.section // "") | tostring) != "" then .section else (.id // "") end;

def ekey: (.repo | norm) + "|" + ((.path // "") | tostring) + "|" + (sid | tostring);

# Does this entry (catalog or preset) name registry entry $r?
def same($r):
  (.repo | norm) == ($r.repo | norm) and (.path // "") == ($r.path // "")
  and (sid == ($r | sid) or ((.id // "") != "" and .id == $r.id));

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
