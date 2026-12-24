#!/usr/bin/env bash
# AliveHook Heartbeat action: sends one ping. Inputs arrive as AH_* environment variables (never interpolated into
# the script, so secrets and user text can't inject shell).
set -uo pipefail

warn() { echo "::warning title=AliveHook::$1"; }
die() {
  if [[ "${AH_FAIL_ON_ERROR:-false}" == "true" ]]; then echo "::error title=AliveHook::$1"; exit 1; fi
  warn "$1 (not failing the job; set fail-on-error: true to change that)"
  exit 0
}

urlencode() {
  local LC_ALL=C s="$1" out="" c i
  for ((i = 0; i < ${#s}; i++)); do
    c="${s:i:1}"
    case "$c" in
      [a-zA-Z0-9.~_-]) out+="$c" ;;
      *) out+=$(printf '%%%02X' "'$c") ;;
    esac
  done
  printf '%s' "$out"
}

slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9._-]+/-/g; s/^[-._]+//; s/[-._]+$//' | cut -c1-64 | sed -E 's/[-._]+$//'
}

# --- what to report -----------------------------------------------------------------------------------------------
if [[ -n "${AH_STATUS:-}" ]]; then
  case "$AH_STATUS" in
    success) suffix="" ;;
    start) suffix="/start" ;; # forgiving: the documented input for this is `signal: start`
    *) suffix="/fail" ;;
  esac
else
  case "${AH_SIGNAL:-success}" in
    success | "") suffix="" ;;
    start) suffix="/start" ;;
    fail | failure) suffix="/fail" ;;
    *)
      if [[ "$AH_SIGNAL" =~ ^[0-9]{1,3}$ ]] && ((AH_SIGNAL <= 255)); then suffix="/$AH_SIGNAL"
      else die "signal must be start, success, fail or an exit code (0-255), got \"$AH_SIGNAL\""; fi
      ;;
  esac
fi

# --- where to send it ---------------------------------------------------------------------------------------------
base="${AH_BASE%/}"
if [[ -n "${AH_PING_URL:-}" ]]; then
  url="${AH_PING_URL%/}$suffix"
elif [[ -n "${AH_PING_KEY:-}" ]]; then
  slug="${AH_SLUG:-}"
  [[ -z "$slug" ]] && slug=$(slugify "${AH_REPO##*/}-${AH_WORKFLOW}-${AH_JOB}")
  slug=$(slugify "$slug")
  [[ -z "$slug" ]] && die "could not derive a monitor slug; set the slug input"
  url="$base/p/$(urlencode "$AH_PING_KEY")/$slug$suffix"
  if [[ "${AH_CREATE:-true}" == "true" ]]; then
    q="create=1&grace=$(urlencode "${AH_GRACE:-1h}")"
    q+="&name=$(urlencode "${AH_NAME:-${AH_REPO##*/} / ${AH_WORKFLOW} / ${AH_JOB}}")"
    if [[ -n "${AH_SCHEDULE:-}" ]]; then
      q+="&cron=$(urlencode "$AH_SCHEDULE")&tz=$(urlencode "${AH_TZ:-UTC}")"
    elif [[ -n "${AH_PERIOD:-}" ]]; then
      q+="&period=$(urlencode "$AH_PERIOD")"
    fi
    url+="?$q"
  fi
else
  die "set ping-url, or ping-key (with an optional slug)"
fi

# --- send ---------------------------------------------------------------------------------------------------------
body="GitHub Actions: ${AH_RUN_URL}"
[[ -n "${AH_MESSAGE:-}" ]] && body+=$'\n\n'"${AH_MESSAGE}"
body="${body:0:10000}"

resp_file=$(mktemp)
# The body goes through a file, not argv: Windows re-encodes command-line arguments for native programs like curl.exe.
printf '%s' "$body" > "$resp_file.body"
code=$(curl -sS -m 15 --retry 4 --retry-all-errors --retry-delay 2 -o "$resp_file" -w '%{http_code}' \
  -X POST -H 'content-type: text/plain; charset=utf-8' -H 'user-agent: alivehook-heartbeat-action/1' \
  --data-binary "@$resp_file.body" "$url" 2>"$resp_file.err") || true
[[ "$code" =~ ^[0-9]{3}$ ]] || code="" 
resp=$(head -c 300 "$resp_file" 2>/dev/null)
[[ -z "$code" || "$code" == 000 ]] && resp=$(head -c 300 "$resp_file.err" 2>/dev/null)
rm -f "$resp_file" "$resp_file.err" "$resp_file.body"
echo "response=${resp//$'\n'/ }" >> "$GITHUB_OUTPUT"

case "$code" in
  2??) echo "AliveHook: ${resp:-OK} (${suffix:-/success})" ;;
  4??) die "AliveHook rejected the ping (HTTP $code): $resp" ;;
  *) die "could not reach AliveHook (${code:-no response}): $resp" ;;
esac
