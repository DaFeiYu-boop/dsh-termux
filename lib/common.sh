#!/usr/bin/env bash
# Shared helpers for dsh-termux.
# Sourced by install.sh and bin/dsh-t — never executed directly.

set -euo pipefail

APP_NAME="dsh-termux"
APP_VERSION="$(tr -d '[:space:]' < "${ROOT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}/VERSION" 2>/dev/null || echo dev)"
NODE_PIN="$(tr -d '[:space:]' < "${ROOT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}/NODE_VERSION" 2>/dev/null || echo 24.23.0)"

# Prefer the new runtime name; keep an existing legacy install directory usable.
_dsh_default_root="$HOME/.local/share/dsh-termux"
if [ ! -d "$_dsh_default_root" ] && [ -d "$HOME/.local/share/dsh-termux-alpha" ] && [ ! -L "$HOME/.local/share/dsh-termux-alpha" ]; then
  _dsh_default_root="$HOME/.local/share/dsh-termux-alpha"
fi
: "${DSH_TERMUX_ROOT:=$_dsh_default_root}"
unset _dsh_default_root
# 华为镜像实测比 npmmirror 快；慢时可用
# DSH_NPM_REGISTRY=https://registry.npmmirror.com 搭配 mihomo 7890 回退。
: "${DSH_NPM_REGISTRY:=https://repo.huaweicloud.com/repository/npm}"
: "${DSH_NODE_MIRROR:=https://npmmirror.com/mirrors/node}"
: "${DSH_HOME:=${DSH_HOME:-$HOME/.dsh}}"
: "${DSH_PERMISSION_MODE:=danger-full-access}"
# Each dsh tree is ~800 MB, so keep the previous version for rollback and no more.
: "${DSH_KEEP_VERSIONS:=1}"
# Clear npm's download cache after a successful update once it grows past this
# many MB; set 0 to never clear it automatically.
: "${DSH_NPM_CACHE_MAX_MB:=1024}"
# Refuse to start an update with less free space than this (MB).
: "${DSH_UPDATE_MIN_FREE_MB:=1536}"
# Hook used by `dsh-t update --restart`; it must detach itself (sleep/setsid/kill/start).
: "${DSH_RESTART_SCRIPT:=$HOME/dsh-tools/restart-web.sh}"

if [ -t 1 ]; then
  C_RED=$'\033[31m'; C_GRN=$'\033[32m'; C_YEL=$'\033[33m'
  C_BLU=$'\033[34m'; C_DIM=$'\033[2m'; C_OFF=$'\033[0m'
else
  C_RED=''; C_GRN=''; C_YEL=''; C_BLU=''; C_DIM=''; C_OFF=''
fi

log()  { printf '%s==>%s %s\n' "$C_BLU" "$C_OFF" "$*"; }
ok()   { printf '%s  ok%s %s\n' "$C_GRN" "$C_OFF" "$*"; }
warn() { printf '%s[!]%s %s\n' "$C_YEL" "$C_OFF" "$*" >&2; }
die()  { printf '%s[!!]%s %s\n' "$C_RED" "$C_OFF" "$*" >&2; exit 1; }
dim()  { printf '%s%s%s\n' "$C_DIM" "$*" "$C_OFF"; }

is_termux() {
  [ -n "${TERMUX_VERSION:-}" ] || [ -d /data/data/com.termux/files/usr ]
}

termux_prefix() {
  printf '%s' "${PREFIX:-/data/data/com.termux/files/usr}"
}

termux_glibc_prefix() {
  printf '%s' "${GLIBC_PREFIX:-$(termux_prefix)/glibc}"
}

arch() {
  case "$(uname -m)" in
    aarch64|arm64) printf 'arm64' ;;
    *) uname -m ;;
  esac
}

# Resolve one npm dist-tag to an exact version, using the glibc node's npm.
#   npm_resolve_version <dist-tag>   -> prints version or nothing
npm_resolve_version() {
  local tag="${1:-latest}" out
  local cli
  cli="$(npm_cli 2>/dev/null)" || return 1
  local dns=()
  [ -f "$DSH_TERMUX_ROOT/shim/android-dns.cjs" ] && dns=(--require "$DSH_TERMUX_ROOT/shim/android-dns.cjs")
  out="$("$DSH_TERMUX_ROOT/node/bin/node" ${dns[@]+"${dns[@]}"} "$cli" \
    view "@deepseek-ai/dsh@${tag}" version \
    --registry "$DSH_NPM_REGISTRY" 2>/dev/null | tail -1 | tr -d '[:space:]' || true)"
  [ -n "$out" ] && [ "$out" != "undefined" ] || return 1
  printf '%s' "$out"
}

# Every npm dist-tag as "tag version" lines. Channels do NOT move together
# (measured 2026-12: alpha=0.3.0-alpha.1, next=0.3.0-rc.1, latest=0.2.2-rc.5),
# so callers must never assume "alpha" is the newest.
npm_dist_tags() {
  local cli
  cli="$(npm_cli 2>/dev/null)" || return 1
  local dns=()
  [ -f "$DSH_TERMUX_ROOT/shim/android-dns.cjs" ] && dns=(--require "$DSH_TERMUX_ROOT/shim/android-dns.cjs")
  "$DSH_TERMUX_ROOT/node/bin/node" ${dns[@]+"${dns[@]}"} "$cli" \
    view @deepseek-ai/dsh dist-tags --json --registry "$DSH_NPM_REGISTRY" 2>/dev/null |
    "$DSH_TERMUX_ROOT/node/bin/node" -e '
let s = "";
process.stdin.on("data", (d) => (s += d)).on("end", () => {
  let t = {};
  try { t = JSON.parse(s); } catch { return; }
  for (const [k, v] of Object.entries(t)) process.stdout.write(`${k} ${v}\n`);
});'
}

# Semantically newest dist-tag as "tag version" (semver order, not tag order).
newest_release() {
  local rows
  rows="$(npm_dist_tags)" || return 1
  [ -n "$rows" ] || return 1
  printf '%s\n' "$rows" | "$DSH_TERMUX_ROOT/node/bin/node" -e '
let s = "";
process.stdin.on("data", (d) => (s += d)).on("end", () => {
  const rank = (v) => {
    const m = /^(\d+)\.(\d+)\.(\d+)(?:-([a-z]+)\.?(\d+))?/i.exec(v) || [];
    const pre = m[4] ? ({ alpha: 0, beta: 1, rc: 2 }[m[4].toLowerCase()] ?? 1) : 3;
    return [Number(m[1] || 0), Number(m[2] || 0), Number(m[3] || 0), pre, Number(m[5] || 0)];
  };
  const cmp = (a, b) => {
    const x = rank(a), y = rank(b);
    for (let i = 0; i < 5; i++) if (x[i] !== y[i]) return x[i] - y[i];
    return 0;
  };
  const rows = s.trim().split("\n").map((l) => l.split(" ")).filter((r) => r.length === 2);
  if (!rows.length) return;
  rows.sort((a, b) => cmp(b[1], a[1]));
  process.stdout.write(`${rows[0][0]} ${rows[0][1]}`);
});'
}

current_version() {
  if [ -L "$DSH_TERMUX_ROOT/current" ]; then
    basename "$(readlink "$DSH_TERMUX_ROOT/current")"
  fi
}

version_dir() {
  printf '%s/versions/%s' "$DSH_TERMUX_ROOT" "$1"
}

# Human-facing summary used by install.sh and dsh-t status.
print_status() {
  local cur node_ver
  cur="$(current_version || true)"
  node_ver="$("$DSH_TERMUX_ROOT/node/bin/node" --version 2>/dev/null || echo missing)"
  printf '  runtime : %s\n' "$DSH_TERMUX_ROOT"
  printf '  node    : %s (glibc)\n' "$node_ver"
  printf '  dsh     : %s\n' "${cur:-not installed}"
  printf '  home    : %s\n' "$DSH_HOME"
}
