import QtQuick
import Quickshell
import qs.Commons

// Tailscale state. The engine is Omarchy's own Service.qml, loaded by URL:
// status parsing, login, exit-node selection and account switching all live
// there, so an Omarchy update to the stock panel reaches this section without
// a merge. What is ours is the shape the OmaCentral tile and page read.
Item {
  id: s

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Loader {
    id: upstream

    // Absolute and deliberate: this is the panel that ships with Omarchy 4.x.
    // scripts/check-upstream.sh fails loudly if the file or its members move.
    source: "file:///usr/share/omarchy/shell/plugins/panels/tailscale/Service.qml"

    onStatusChanged: {
      if (status === Loader.Error)
        console.warn("tailscale: upstream Service.qml failed to load", errorString)
    }
  }

  readonly property var svc: upstream.item

  readonly property bool installed: svc ? svc.installed === true : false
  readonly property bool active: svc ? svc.active === true : false
  readonly property bool running: svc ? svc.running === true : false
  readonly property bool needsLogin: svc ? svc.needsLogin === true : false
  readonly property bool busy: svc ? svc.busy === true : false

  readonly property string statusText: svc
    ? String(svc.statusText || "")
    : "Tailscale service unavailable"
  readonly property string backendState: svc ? String(svc.backendState || "") : ""
  readonly property string userName: svc ? String(svc.userName || "") : ""

  readonly property string selfName: svc ? String(svc.selfName || "") : ""
  readonly property string selfDnsName: svc ? String(svc.selfDnsName || "") : ""
  readonly property string selfIp: svc ? String(svc.selfIp || "") : ""

  readonly property var peers: svc ? (svc.peers || []) : []
  readonly property bool peersLoaded: svc ? svc.peersLoaded === true : false
  readonly property var exitNodes: svc ? (svc.exitNodes || []) : []
  property bool pageDetailsWanted: false
  property int fullTileUsers: 0
  readonly property bool detailsWanted: pageDetailsWanted || fullTileUsers > 0
  onDetailsWantedChanged: syncPeerRequest()
  onSvcChanged: syncPeerRequest()
  function setFullTilePeers(on) {
    if (on) fullTileUsers += 1
    else fullTileUsers = Math.max(0, fullTileUsers - 1)
  }
  function syncPeerRequest() {
    if (!svc) return
    svc.peersWanted = detailsWanted
    if (detailsWanted && typeof svc.refresh === "function") svc.refresh(true, true)
  }

  readonly property var accounts: svc ? (svc.accounts || []) : []
  readonly property string selectedAccountId: svc
    ? String(svc.selectedAccountId || "") : ""
  readonly property string selectedAccountLabel: svc
    ? String(svc.selectedAccountLabel || "") : ""
  readonly property bool accountsAccessDenied: svc
    ? svc.accountsAccessDenied === true : false

  readonly property string actionStatus: svc ? String(svc.actionStatus || "") : ""
  readonly property string lastError: svc ? String(svc.lastError || "") : ""
  readonly property string authUrl: svc ? String(svc.authUrl || "") : ""

  readonly property int onlineCount: {
    var n = 0
    for (var i = 0; i < peers.length; i++)
      if (peers[i] && peers[i].Online === true) n++
    return n
  }

  readonly property bool hasExitNode: {
    for (var i = 0; i < exitNodes.length; i++)
      if (exitNodes[i] && exitNodes[i].ExitNode === true) return true
    return false
  }

  readonly property string activeExitName: {
    for (var i = 0; i < exitNodes.length; i++)
      if (exitNodes[i] && exitNodes[i].ExitNode === true) return displayName(exitNodes[i])
    return ""
  }

  // ---- the five members OmaCentral reads ----
  readonly property string label: strings.t("tailscale.tailscale")
  readonly property string icon: "󱗼"
  readonly property string detail: {
    if (!installed) return "not installed"
    if (needsLogin) return "needs sign-in"
    if (!active) return "off"
    if (selfName !== "") return selfName
    return statusText !== "" ? statusText : "on"
  }

  function toggle() {
    if (svc && typeof svc.toggleTailscale === "function") svc.toggleTailscale()
  }

  function login() {
    if (svc && typeof svc.loginOrUp === "function") svc.loginOrUp()
  }

  function setExitNode(peer) {
    if (svc && typeof svc.setExitNode === "function") svc.setExitNode(peer)
  }

  // Omarchy 4.6: rename a connection (`tailscale set --nickname`, switching to
  // it and back when it is not the selected one; Model.renamePlan).
  readonly property string renamingAccountId: svc ? String(svc.renamingAccountId || "") : ""
  readonly property string switchingAccountId: svc ? String(svc.switchingAccountId || "") : ""
  readonly property bool canRename: !!svc && typeof svc.renameAccount === "function"
  function renameAccount(id, nickname) {
    if (canRename) svc.renameAccount(id, nickname)
  }
  function switchAccount(id) {
    if (renamingAccountId !== "") return
    if (svc && typeof svc.switchAccount === "function") svc.switchAccount(id)
  }

  function authorizeOperator() {
    if (svc && typeof svc.authorizeTailscaleOperator === "function")
      svc.authorizeTailscaleOperator()
  }

  function refresh(force, fullPeers) {
    if (svc && typeof svc.refresh === "function")
      svc.refresh(force === true, fullPeers === true || detailsWanted)
  }

  function copyPeerIp(peer) {
    if (svc && typeof svc.copyPeerIp === "function") svc.copyPeerIp(peer)
  }
  function copyPeerName(peer) {
    if (svc && typeof svc.copyPeerName === "function") svc.copyPeerName(peer)
  }
  function copyPeerDnsName(peer) {
    if (svc && typeof svc.copyPeerDnsName === "function") svc.copyPeerDnsName(peer)
  }
  function canSendFiles(peer) {
    return svc && typeof svc.canSendFiles === "function" ? svc.canSendFiles(peer) : false
  }
  function sendFile(peer) {
    if (svc && typeof svc.sendFile === "function") svc.sendFile(peer)
  }

  // ---- shape helpers, so the page never parses a peer itself ----
  function osIcon(os) {
    return svc && typeof svc.osIcon === "function" ? String(svc.osIcon(os) || "") : ""
  }

  function displayName(peer) {
    if (!peer) return ""
    if (peer.Mullvad === true) {
      var country = String(peer.Country || "")
      var city = String(peer.City || "")
      if (country !== "" && city !== "") return country + " · " + city
      return country !== "" ? country : (city !== "" ? city : "Mullvad")
    }
    var name = String(peer.DisplayName || "")
    if (name !== "") return name
    name = String(peer.HostName || "")
    if (name !== "") return name
    name = String(peer.DNSName || "")
    return name !== "" ? name.replace(/\.$/, "") : "Unknown"
  }

  function peerIp(peer) {
    if (!peer) return ""
    var ips = peer.TailscaleIPs || []
    for (var i = 0; i < ips.length; i++)
      if (String(ips[i]).indexOf(":") === -1) return String(ips[i])
    return ips.length > 0 ? String(ips[0]) : ""
  }

  function isOnline(peer) {
    return !!(peer && peer.Online === true)
  }

  function isExitNode(peer) {
    return !!(peer && peer.ExitNode === true)
  }

  function accountLabel(account) {
    if (!account) return ""
    if (svc && typeof svc.accountLabel === "function") {
      var label = String(svc.accountLabel(account) || "")
      if (label !== "") return label
    }
    return String(account.LoginName || account.TailnetName || account.id || "Account")
  }

  function accountId(account) {
    return account ? String(account.id || "") : ""
  }

  function isCurrentAccount(account) {
    return accountId(account) !== "" && accountId(account) === selectedAccountId
  }

  Component.onCompleted: refresh(true)
}
