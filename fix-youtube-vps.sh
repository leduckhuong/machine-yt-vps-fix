#!/usr/bin/env bash
set -Eeuo pipefail

# Mitigate YouTube UMP/SABR playback rejection around 43–45 seconds on some
# Linux VPS sessions whose browser runs in a year-round UTC time zone.

DEFAULT_TIMEZONE="America/New_York"
STATE_FILE="${STATE_FILE:-/var/lib/machine-yt-vps-fix/state.conf}"
AGENT_SERVICE="yt-controller-agent.service"
ACTION="fix"
TARGET_TIMEZONE="${DEFAULT_TIMEZONE}"
RESTART_AGENT=1

usage() {
  cat <<'EOF'
Usage:
  sudo ./fix-youtube-vps.sh [OPTIONS]
  sudo ./fix-youtube-vps.sh --restore
  ./fix-youtube-vps.sh --show

Options:
  -t, --timezone ZONE   IANA time zone to apply (default: America/New_York)
      --restore         Restore the time zone saved before the first fix
      --show            Show current and saved time zones without changes
      --no-agent-restart
                        Do not restart yt-controller-agent.service
  -h, --help            Show this help

Examples:
  sudo ./fix-youtube-vps.sh
  sudo ./fix-youtube-vps.sh --timezone Asia/Ho_Chi_Minh
  sudo ./fix-youtube-vps.sh --restore

The script does not kill ordinary Chrome/Chromium processes. Reload the
YouTube tab after applying the fix; fully restart Chrome if the error remains.
EOF
}

log() {
  printf '[yt-vps-fix] %s\n' "$*"
}

die() {
  printf '[yt-vps-fix] ERROR: %s\n' "$*" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -t|--timezone)
      [[ $# -ge 2 ]] || die "Missing value after $1"
      TARGET_TIMEZONE="$2"
      shift 2
      ;;
    --restore)
      ACTION="restore"
      shift
      ;;
    --show)
      ACTION="show"
      shift
      ;;
    --no-agent-restart)
      RESTART_AGENT=0
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown option: $1 (use --help)"
      ;;
  esac
done

valid_timezone() {
  local zone="$1"
  [[ "${zone}" =~ ^[A-Za-z0-9_+./-]+$ ]] || return 1
  [[ "${zone}" != *".."* ]] || return 1
  [[ -f "/usr/share/zoneinfo/${zone}" ]]
}

current_timezone() {
  local zone=""
  if command -v timedatectl >/dev/null 2>&1; then
    zone="$(timedatectl show --property=Timezone --value 2>/dev/null || true)"
  fi
  if [[ -z "${zone}" && -f /etc/timezone ]]; then
    zone="$(head -n 1 /etc/timezone | tr -d '[:space:]')"
  fi
  if [[ -z "${zone}" && -e /etc/localtime ]]; then
    zone="$(readlink -f /etc/localtime | sed -e 's#^.*/usr/share/zoneinfo/##')"
  fi
  printf '%s\n' "${zone:-unknown}"
}

saved_original_timezone() {
  if [[ -f "${STATE_FILE}" ]]; then
    sed -n 's/^ORIGINAL_TIMEZONE=//p' "${STATE_FILE}" | head -n 1
  fi
}

restart_agent_if_present() {
  [[ ${RESTART_AGENT} -eq 1 ]] || return 0
  command -v systemctl >/dev/null 2>&1 || return 0
  if systemctl is-active --quiet "${AGENT_SERVICE}" 2>/dev/null; then
    log "Restarting ${AGENT_SERVICE} so Chrome picks up the new time zone"
    systemctl restart "${AGENT_SERVICE}"
  fi
}

show_status() {
  local saved
  saved="$(saved_original_timezone)"
  log "Current time zone: $(current_timezone)"
  log "Saved original:    ${saved:-none}"
  log "Date:              $(date)"
  if command -v timedatectl >/dev/null 2>&1; then
    log "timedatectl:       $(timedatectl show --property=Timezone --value 2>/dev/null || printf unavailable)"
  fi
}

if [[ "${ACTION}" == "show" ]]; then
  show_status
  exit 0
fi

[[ ${EUID} -eq 0 ]] || die "Run as root, for example: sudo bash $0"

if [[ "${ACTION}" == "restore" ]]; then
  TARGET_TIMEZONE="$(saved_original_timezone)"
  [[ -n "${TARGET_TIMEZONE}" ]] || die "No saved time zone was found at ${STATE_FILE}"
fi

valid_timezone "${TARGET_TIMEZONE}" || die "Invalid or unsupported IANA time zone: ${TARGET_TIMEZONE}"

BEFORE="$(current_timezone)"
if [[ "${ACTION}" == "fix" ]]; then
  ORIGINAL="$(saved_original_timezone)"
  if [[ -z "${ORIGINAL}" ]]; then
    ORIGINAL="${BEFORE}"
  fi
  valid_timezone "${ORIGINAL}" || die "Cannot save unsupported original time zone: ${ORIGINAL}"

  STATE_DIR="$(dirname "${STATE_FILE}")"
  install -d -m 700 "${STATE_DIR}"
  umask 077
  STATE_TEMP="${STATE_FILE}.tmp.$$"
  printf 'ORIGINAL_TIMEZONE=%s\n' "${ORIGINAL}" > "${STATE_TEMP}"
  printf 'LAST_APPLIED_TIMEZONE=%s\n' "${TARGET_TIMEZONE}" >> "${STATE_TEMP}"
  mv -f "${STATE_TEMP}" "${STATE_FILE}"
fi

if [[ "${BEFORE}" == "${TARGET_TIMEZONE}" ]]; then
  log "Time zone is already ${TARGET_TIMEZONE}; no time-zone change needed"
else
  log "Changing time zone: ${BEFORE} -> ${TARGET_TIMEZONE}"
  if command -v timedatectl >/dev/null 2>&1; then
    timedatectl set-timezone "${TARGET_TIMEZONE}"
  else
    # Fallback for minimal Linux images without systemd.
    ln -snf "/usr/share/zoneinfo/${TARGET_TIMEZONE}" /etc/localtime
    if [[ -f /etc/timezone ]]; then
      printf '%s\n' "${TARGET_TIMEZONE}" > /etc/timezone
    fi
  fi
fi

AFTER="$(current_timezone)"
[[ "${AFTER}" == "${TARGET_TIMEZONE}" ]] || die "Verification failed: current time zone is ${AFTER}"

if [[ "${ACTION}" == "restore" ]]; then
  log "Restored time zone: ${AFTER}"
else
  log "Applied time zone: ${AFTER}"
  log "Original saved at: ${STATE_FILE}"
fi
log "System date: $(date)"
log "Unix/UTC time is not changed; only the displayed time-zone rules changed"

restart_agent_if_present

cat <<'EOF'
[yt-vps-fix] Next steps:
  1. Reload the YouTube tab and test playback beyond 60–90 seconds.
  2. If the error remains, fully close and reopen Chrome/Chromium.
  3. Right-click the player -> Copy debug info if it still fails.

This fix targets ump.spsrejectfailure / HTML5_SPS_UMP_STATUS_REJECTED.
It does not fix CAPTCHA, sign-in verification, or unrelated network errors.
EOF
