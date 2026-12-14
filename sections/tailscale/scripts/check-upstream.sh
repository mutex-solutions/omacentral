#!/usr/bin/env bash
# Fail if the upstream Tailscale panel moves the members this plugin reads.
# Run after an Omarchy update: bash scripts/check-upstream.sh
set -euo pipefail

SERVICE=/usr/share/omarchy/shell/plugins/panels/tailscale/Service.qml
ICON=/usr/share/omarchy/shell/plugins/panels/tailscale/TailscaleIcon.qml

fail() { printf 'check-upstream: %s\n' "$*" >&2; exit 1; }

[ -r "$SERVICE" ] || fail "missing $SERVICE (the stock Tailscale panel moved?)"
[ -r "$ICON" ] || fail "missing $ICON"

for member in installed running needsLogin active statusText busy \
              selfName selfDnsName selfIp peers exitNodes accounts \
              selectedAccountId accountsAccessDenied actionStatus lastError \
              authUrl userName backendState peersWanted peersLoaded \
              renamingAccountId switchingAccountId; do
  grep -qE "^  (readonly )?property [^ ]+ $member([ :]|$)" "$SERVICE" \
    || fail "Service.qml no longer has property '$member'"
done

for fn in toggleTailscale loginOrUp down refresh setExitNode switchAccount \
          authorizeTailscaleOperator copyPeerIp copyPeerName copyPeerDnsName \
          canSendFiles sendFile osIcon accountLabel renameAccount; do
  grep -qE "^  function $fn\(" "$SERVICE" \
    || fail "Service.qml no longer has function '$fn()'"
done

printf 'check-upstream ok: Service.qml and its members are where this plugin reads them\n'
