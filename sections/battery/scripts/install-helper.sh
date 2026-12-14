#!/usr/bin/env bash
# Battery 0.2.0 needs no root helper: it drives Omarchy's own
# `omarchy-battery-limit` (UPower). This script now only RETIRES what Battery
# 0.1.x installed, so a machine that had it (the P1) is cleaned up the next time
# anything runs it (sysadmin's install.sh does, whenever the file exists).
#
#   bash scripts/install-helper.sh            # remove the 0.1.x helper if present
#   bash scripts/install-helper.sh --remove   # same (kept for old instructions)
#
# 0.1.x installed exactly two files, both root-owned:
#   /usr/local/libexec/omarchy-battery-limit                         (pkexec helper)
#   /usr/share/polkit-1/actions/com.mutex-solutions.battery.limit.policy
set -euo pipefail

helper=/usr/local/libexec/omarchy-battery-limit
policy=/usr/share/polkit-1/actions/com.mutex-solutions.battery.limit.policy

old=()
for f in "$helper" "$policy"; do [[ -e $f ]] && old+=("$f"); done
if (( ${#old[@]} == 0 )); then
  echo "nothing to remove: Battery uses omarchy-battery-limit"
  exit 0
fi
sudo rm -f -- "${old[@]}"
echo "removed ${old[*]} (Battery now uses omarchy-battery-limit)"
