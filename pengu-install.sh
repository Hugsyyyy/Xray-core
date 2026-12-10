#!/usr/bin/env bash
# Puts the pengu Xray (closes a removed user's open connections) under a
# PasarGuard node running in Docker, and can update or undo it.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/Hugsyyyy/Xray-core/pengu/pengu-install.sh)
#
# Commands: install (default) | update | status | rollback | auto-update on|off
#           bridge on|off   let the panel's "Update Xray" install pengu builds
# Options:  --tag <tag>     install this release instead of the latest
#           --force         reinstall even if that release is already installed
#           --no-rollback   keep the new Xray even if it does not come up
#           --yes           do not ask before restarting the node
#           --no-wait       do not wait for Xray (a node the panel does not run yet,
#                           e.g. right after a fresh install); no automatic rollback
#
# The node is restarted (its users reconnect within seconds). If the new Xray
# is not running within WAIT seconds, the previous setup is put back.
# install also puts the bridge in place (see bridge_script below).
set -euo pipefail

REPO="${PENGU_XRAY_REPO:-Hugsyyyy/Xray-core}"
BIN_NAME="xray-pengu"
NODE_DATA_IN="/var/lib/pg-node"            # data dir as the node container sees it
WAIT="${PENGU_XRAY_WAIT:-120}"
SELF_URL="https://raw.githubusercontent.com/${REPO}/pengu/pengu-install.sh"
SELF_BIN="/usr/local/sbin/pengu-xray-install"     # installed copy of this script
BRIDGE="/usr/local/sbin/pg-node"                  # found before /usr/local/bin/pg-node
REAL_PG_NODE="/usr/local/bin/pg-node"

CMD="install"; TAG=""; FORCE=0; ROLLBACK=1; YES=0; AUTO_ARG=""; FROM_PANEL=0; NO_WAIT=0; WD_ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    install|update|status|rollback|uninstall|forget) CMD="$1" ;;
    auto-update|bridge) CMD="$1"; AUTO_ARG="${2:-}"; shift || true ;;
    watchdog) CMD="watchdog"; shift; WD_ARGS=("$@"); break ;;
    --tag) TAG="${2:?--tag needs a value}"; shift ;;
    --force) FORCE=1 ;;
    --no-rollback) ROLLBACK=0 ;;
    --yes|-y) YES=1 ;;
    --from-panel) FROM_PANEL=1; YES=1 ;;
    --no-wait) NO_WAIT=1; YES=1 ;;
    -h|--help) sed -n '2,17p' "$0" 2>/dev/null || true; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

say()  { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run as root"
command -v docker >/dev/null || die "docker not found (only Docker installs of the node are supported)"
docker compose version >/dev/null 2>&1 || die "'docker compose' not found"

# ---------- find the node ----------
CONTAINER=$(docker ps -a --format '{{.Names}} {{.Image}}' | awk '$2 ~ /pasarguard\/node/ {print $1}' | head -1 || true)
[ -n "$CONTAINER" ] || die "no PasarGuard node container (image pasarguard/node) found"
WORKDIR=$(docker inspect "$CONTAINER" --format '{{ index .Config.Labels "com.docker.compose.project.working_dir" }}')
[ -n "$WORKDIR" ] && [ -f "$WORKDIR/.env" ] || die "cannot find the node's compose dir/.env (container $CONTAINER)"
ENVF="$WORKDIR/.env"
DATA=$(docker inspect "$CONTAINER" --format "{{range .Mounts}}{{if eq .Destination \"$NODE_DATA_IN\"}}{{.Source}}{{end}}{{end}}")
[ -n "$DATA" ] && [ -d "$DATA" ] || die "the node has no $NODE_DATA_IN volume; cannot place the binary"
BIN_HOST="$DATA/$BIN_NAME"
BIN_IN="$NODE_DATA_IN/$BIN_NAME"
TAGFILE="$DATA/$BIN_NAME.tag"

env_line()     { grep -E '^[[:space:]]*XRAY_EXECUTABLE_PATH[[:space:]]*=' "$ENVF" | tail -1 | sed -E 's/^[^=]*=[[:space:]]*//; s/[[:space:]"]*$//; s/^"//' || true; }
running_xray() { docker exec "$CONTAINER" sh -c 'ps -o args 2>/dev/null' 2>/dev/null | grep -E '(^|/)xray[^ ]* (run|-c)' | grep -v grep | awk '{print $1}' | head -1 || true; }
installed_tag(){ cat "$TAGFILE" 2>/dev/null || true; }

recreate() {
  (cd "$WORKDIR" && docker compose up -d --force-recreate) >/dev/null 2>&1 || die "docker compose up failed in $WORKDIR"
}

# waits until the node runs the given binary; 0 = it does
wait_for() {
  local want="$1" t=0 got
  while [ "$t" -lt "$WAIT" ]; do
    got=$(running_xray)
    if [ "$got" = "$want" ]; then
      sleep 10                                  # still alive a bit later?
      [ "$(running_xray)" = "$want" ] && return 0
    fi
    sleep 3; t=$((t + 3))
  done
  return 1
}

confirm() {
  [ "$YES" = 1 ] && return 0
  [ -t 0 ] || return 0
  printf '%s [y/N] ' "$1"; read -r a; case "$a" in y|Y|yes) return 0 ;; *) die "cancelled" ;; esac
}

latest_tag() {
  curl -fsSL "https://api.github.com/repos/${REPO}/releases/latest" | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1 || true
}

asset_name() {
  case "$(uname -m)" in
    x86_64|amd64) echo "Xray-linux-64.zip" ;;
    aarch64|arm64) echo "Xray-linux-arm64-v8a.zip" ;;
    armv7l|armv7*) echo "Xray-linux-arm32-v7a.zip" ;;
    *) die "unsupported CPU: $(uname -m)" ;;
  esac
}

unzip_xray() {   # $1 zip, $2 out dir
  if command -v unzip >/dev/null; then unzip -oq "$1" xray -d "$2"
  elif command -v python3 >/dev/null; then python3 -c 'import sys,zipfile; zipfile.ZipFile(sys.argv[1]).extract("xray", sys.argv[2])' "$1" "$2"
  else die "need unzip or python3"; fi
}

do_status() {
  echo "node container : $CONTAINER ($(docker inspect -f '{{.State.Status}}' "$CONTAINER"))"
  echo "compose dir    : $WORKDIR"
  echo "XRAY_EXECUTABLE_PATH in .env: $(env_line || true)"
  echo "running xray   : $(running_xray || true)"
  echo "pengu release  : $(installed_tag || true)"
  [ -x "$BIN_HOST" ] && echo "pengu binary   : $("$BIN_HOST" version 2>/dev/null | head -1)"
  systemctl is-enabled pengu-xray-update.timer >/dev/null 2>&1 && echo "auto-update    : on" || echo "auto-update    : off"
  grep -q 'pengu bridge' "$BRIDGE" 2>/dev/null && echo "panel bridge   : on" || echo "panel bridge   : off"
}

set_env_path() {  # $1 path, or empty to remove the line
  local tmp; tmp=$(mktemp)
  grep -vE '^[[:space:]]*XRAY_EXECUTABLE_PATH[[:space:]]*=' "$ENVF" > "$tmp" || true
  [ -n "$1" ] && printf 'XRAY_EXECUTABLE_PATH = %s\n' "$1" >> "$tmp"
  cat "$tmp" > "$ENVF"; rm -f "$tmp"
}

do_install() {
  [ -n "$TAG" ] || TAG=$(latest_tag)
  [ -n "$TAG" ] || die "cannot read the latest release of $REPO"
  if [ "$FORCE" = 0 ] && [ "$(installed_tag)" = "$TAG" ] && [ "$(running_xray)" = "$BIN_IN" ]; then
    say "already running $TAG"; return 0
  fi
  local asset; asset=$(asset_name)
  local tmp; tmp=$(mktemp -d); trap "rm -rf '$tmp'" EXIT
  say "downloading $asset from $REPO $TAG"
  curl -fsSL -o "$tmp/x.zip" "https://github.com/${REPO}/releases/download/${TAG}/${asset}"
  curl -fsSL -o "$tmp/x.dgst" "https://github.com/${REPO}/releases/download/${TAG}/${asset}.dgst"
  local want got
  want=$(grep -iE '^SHA2?-?256' "$tmp/x.dgst" | head -1 | awk '{print $NF}')
  got=$(sha256sum "$tmp/x.zip" | awk '{print $1}')
  [ -n "$want" ] && [ "$want" = "$got" ] || die "checksum mismatch (want $want, got $got)"
  unzip_xray "$tmp/x.zip" "$tmp"
  chmod 755 "$tmp/xray"
  "$tmp/xray" version >/dev/null 2>&1 || die "the downloaded xray does not run on this server"

  local prev_env; prev_env=$(env_line)
  confirm "Restart node $CONTAINER with $TAG? Its users reconnect within seconds."

  local stamp; stamp=$(date +%Y%m%d-%H%M%S)
  cp "$ENVF" "$ENVF.before-pengu-xray-$stamp"
  [ -f "$BIN_HOST" ] && cp -f "$BIN_HOST" "$BIN_HOST.prev"
  install -m 755 "$tmp/xray" "$BIN_HOST.new" && mv -f "$BIN_HOST.new" "$BIN_HOST"

  set_env_path "$BIN_IN"
  say "restarting the node"
  recreate
  if [ "$NO_WAIT" = 1 ]; then
    # Nothing runs Xray yet (the node is not in a panel): the panel will start
    # this binary when it connects; whoever adds the node checks that.
    echo "$TAG" > "$TAGFILE"
    bridge_on || warn "panel bridge not installed"
    say "node set to $TAG; Xray starts when the panel connects the node"
    return 0
  fi
  if [ "$FROM_PANEL" = 1 ]; then
    # The panel waits for this command and starts Xray only after it returns,
    # so check (and roll back if needed) in the background.
    start_watchdog "$stamp" "$prev_env" "$TAG"
    say "node restarted with $TAG; the panel reconnects it now"
    return 0
  fi
  say "waiting for the node to start $BIN_IN (up to ${WAIT}s; the panel starts Xray on its next health check)"
  if wait_for "$BIN_IN"; then
    echo "$TAG" > "$TAGFILE"
    say "done: node $CONTAINER runs $TAG ($("$BIN_HOST" version | head -1))"
    say ".env backup: $ENVF.before-pengu-xray-$stamp"
    bridge_on || warn "panel bridge not installed (the node still runs $TAG)"
    return 0
  fi
  warn "the new Xray is not running after ${WAIT}s (running: '$(running_xray)')"
  [ "$ROLLBACK" = 1 ] || die "left as is (--no-rollback)"
  restore_previous "$stamp" "$prev_env"
  die "install failed and was rolled back; check the panel shows the node as connected"
}

restore_previous() {  # $1 stamp, $2 previous XRAY_EXECUTABLE_PATH
  warn "putting the previous setup back"
  cp "$ENVF.before-pengu-xray-$1" "$ENVF"
  [ -f "$BIN_HOST.prev" ] && [ "$2" = "$BIN_IN" ] && cp -f "$BIN_HOST.prev" "$BIN_HOST"
  recreate
}

start_watchdog() {  # $1 stamp, $2 previous path, $3 tag
  local self="$SELF_BIN"; [ -x "$self" ] || self="$0"
  local log=/var/log/pengu-xray-watchdog.log
  if command -v systemd-run >/dev/null; then
    # own unit, so a restart of the node service does not kill it
    systemd-run --quiet --collect --unit "pengu-xray-watchdog-$1" \
      /bin/bash -c "exec '$self' watchdog '$1' '$2' '$3' >>$log 2>&1" </dev/null >/dev/null 2>&1 && return 0
  fi
  setsid nohup /bin/bash "$self" watchdog "$1" "$2" "$3" </dev/null >>"$log" 2>&1 &
}

do_watchdog() {  # $1 stamp, $2 previous path, $3 tag
  local stamp="${1:?}" prev="${2:-}" tag="${3:?}"
  echo "$(date -u +%FT%TZ) watching $tag"
  if wait_for "$BIN_IN"; then
    echo "$tag" > "$TAGFILE"
    echo "$(date -u +%FT%TZ) ok: running $BIN_IN"
  else
    echo "$(date -u +%FT%TZ) $BIN_IN not running after ${WAIT}s (running: '$(running_xray)'); rolling back"
    restore_previous "$stamp" "$prev"
    echo "$(date -u +%FT%TZ) rolled back"
  fi
}

# Hand the node back to pg-node: drop our XRAY_EXECUTABLE_PATH, no restart.
# The bridge runs this before an official "Update Xray" from the panel.
do_forget() {
  [ -n "$(env_line)" ] || return 0
  cp "$ENVF" "$ENVF.before-pengu-forget-$(date +%Y%m%d-%H%M%S)"
  set_env_path ""
  rm -f "$TAGFILE"
}

# ---------- panel bridge ----------
# The panel's "Update Xray" reaches the node as `pg-node core-update --version vX.Y.Z`
# (pg-node-service accepts only vX.Y.Z and runs pg-node from its PATH, where
# /usr/local/sbin comes first). Our panel sends a pengu release as
# vX.Y.(Z*1000+N), e.g. v26.10.31002 = v26.10.31-pengu.2, the same number our
# build reports in `xray version`.
bridge_script() {
  cat <<'EOF'
#!/usr/bin/env bash
# pengu bridge, installed by pengu-install.sh (Hugsyyyy/Xray-core).
# core-update with a version whose patch is >= 1000 installs our Xray build
# (vX.Y.(Z*1000+N) = vX.Y.Z-pengu.N); any other core-update first hands the
# node back to pg-node; everything else goes to pg-node unchanged.
REAL=/usr/local/bin/pg-node
if [ "${1:-}" = core-update ]; then
  ver=""; prev=""
  for a in "$@"; do
    if [ "$prev" = --version ] || [ "$prev" = -v ]; then ver="$a"; fi
    prev="$a"
  done
  if [[ "$ver" =~ ^v?([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] && [ "${BASH_REMATCH[3]}" -ge 1000 ]; then
    z=${BASH_REMATCH[3]}
    exec /usr/local/sbin/pengu-xray-install install --from-panel       --tag "v${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((z / 1000))-pengu.$((z % 1000))"
  fi
  /usr/local/sbin/pengu-xray-install forget >/dev/null 2>&1 || true
fi
exec "$REAL" "$@"
EOF
}

bridge_on() {
  [ -x "$REAL_PG_NODE" ] && systemctl cat pg-node-service >/dev/null 2>&1 || { warn "no pg-node-service on this server; bridge skipped"; return 0; }
  local path; path=$(systemctl show pg-node-service -p Environment --value 2>/dev/null | tr ' ' '\n' | sed -n 's/^PATH=//p')
  case ":${path:-/usr/local/sbin:/usr/local/bin}:" in
    *:/usr/local/bin:*:/usr/local/sbin:*|*:/usr/local/bin:*) [[ ":$path:" == *:/usr/local/sbin:* ]] && [[ "${path%%/usr/local/bin*}" == *"/usr/local/sbin"* ]] || {
        warn "pg-node-service does not look in /usr/local/sbin before /usr/local/bin; bridge skipped"; return 1; } ;;
    *:/usr/local/sbin:*) ;;
    *) warn "pg-node-service does not look in /usr/local/sbin; bridge skipped"; return 1 ;;
  esac
  if [ -e "$BRIDGE" ] && ! grep -q 'pengu bridge' "$BRIDGE"; then warn "$BRIDGE exists and is not ours; bridge skipped"; return 1; fi
  if [ -f "$0" ] && grep -q 'pengu bridge' "$0" 2>/dev/null && [ "$(readlink -f "$0")" != "$SELF_BIN" ]; then
    install -m 755 "$0" "$SELF_BIN"
  elif [ "$(readlink -f "$0" 2>/dev/null)" != "$SELF_BIN" ]; then
    curl -fsSL "$SELF_URL" -o "$SELF_BIN.new" && install -m 755 "$SELF_BIN.new" "$SELF_BIN" && rm -f "$SELF_BIN.new"
  fi
  [ -x "$SELF_BIN" ] || { warn "could not install $SELF_BIN"; return 1; }
  bridge_script > "$BRIDGE.new" && chmod 755 "$BRIDGE.new" && mv -f "$BRIDGE.new" "$BRIDGE"
  say "panel bridge on: the panel's \"Update Xray\" can install pengu builds on this node"
}

bridge_off() {
  if grep -q 'pengu bridge' "$BRIDGE" 2>/dev/null; then rm -f "$BRIDGE"; say "panel bridge off"; else say "no bridge here"; fi
}

do_rollback() {
  [ -n "$(env_line)" ] || { say "the node already uses its own Xray"; return 0; }
  confirm "Restart node $CONTAINER with the image's own Xray?"
  cp "$ENVF" "$ENVF.before-pengu-rollback-$(date +%Y%m%d-%H%M%S)"
  set_env_path ""
  recreate
  rm -f "$TAGFILE"
  say "the node now uses the Xray of its image (binary $BIN_HOST left in place)"
}

do_auto() {
  case "$AUTO_ARG" in
    on)
      curl -fsSL "$SELF_URL" -o "$SELF_BIN" && chmod 755 "$SELF_BIN"
      cat > /etc/systemd/system/pengu-xray-update.service <<EOF
[Unit]
Description=Update the pengu Xray of the PasarGuard node to the latest release
After=docker.service network-online.target
[Service]
Type=oneshot
ExecStart=/bin/bash -c 'curl -fsSL $SELF_URL -o /usr/local/sbin/pengu-xray-install.new && install -m 755 /usr/local/sbin/pengu-xray-install.new /usr/local/sbin/pengu-xray-install; exec /usr/local/sbin/pengu-xray-install update --yes'
EOF
      cat > /etc/systemd/system/pengu-xray-update.timer <<'EOF'
[Unit]
Description=Daily check for a new pengu Xray release (05:00 Tehran)
[Timer]
OnCalendar=*-*-* 01:30:00 UTC
RandomizedDelaySec=15min
Persistent=true
[Install]
WantedBy=timers.target
EOF
      systemctl daemon-reload && systemctl enable --now pengu-xray-update.timer >/dev/null
      say "auto-update on: every day ~05:00 Tehran the node moves to a new release, if there is one"
      ;;
    off)
      systemctl disable --now pengu-xray-update.timer >/dev/null 2>&1 || true
      rm -f /etc/systemd/system/pengu-xray-update.timer /etc/systemd/system/pengu-xray-update.service
      systemctl daemon-reload
      say "auto-update off"
      ;;
    *) die "use: auto-update on|off" ;;
  esac
}

case "$CMD" in
  install|update) do_install ;;
  status) do_status ;;
  rollback|uninstall) do_rollback ;;
  auto-update) do_auto ;;
  forget) do_forget ;;
  watchdog) do_watchdog "${WD_ARGS[@]}" ;;
  bridge)
    case "$AUTO_ARG" in on) bridge_on ;; off) bridge_off ;; *) die "use: bridge on|off" ;; esac ;;
esac
