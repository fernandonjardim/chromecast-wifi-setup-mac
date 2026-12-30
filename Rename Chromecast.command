#!/bin/bash
# Renames a Chromecast without the Google Home app.
# Protocol worked out by others; see Credits in README.md.
# Talks only to Cast devices on your own network, or to a Chromecast in setup
# mode. It downloads and installs nothing. Its temporary folder is deleted on exit.

SETUP_IP="${CHROMECAST_IP:-192.168.255.249}"
TMP="$(mktemp -d)" || exit 1
P=""
trap '[ -n "$P" ] && kill "$P" 2>/dev/null; rm -rf "$TMP"' EXIT

finish() { echo; read -r -p "Press Enter to close." _; exit "$1"; }
fail()   { echo; echo "PROBLEM: $1"; finish 1; }
# Data from the network must never look like an option to osascript.
js()     { local code="$1"; shift; case "$1" in -*) return 1;; esac; osascript -l JavaScript -e "$code" "$@" 2>/dev/null; }
get()    { curl -q -sk --noproxy '*' --tlsv1.2 --tls-max 1.2 -f --connect-timeout 4 --max-time 10 "$1/setup/eureka_info" | head -c 65536; }
post()   { printf '%s' "$2" | curl -q -sk --noproxy '*' --tlsv1.2 --tls-max 1.2 -o /dev/null -w '%{http_code}' \
             --connect-timeout 4 --max-time 15 -H 'Content-Type: application/json' --data-binary @- "$1/setup/set_eureka_info"; }
CLEAN='function clean(x){return String(x).replace(/[\x00-\x1f\x7f-\x9f\u061c\ufeff\u200b-\u200f\u2028-\u202e\u2066-\u2069]/g,"?").slice(0,80)}'

HOSTS=(); NAMES=()
# Adds a device to the list if it answers. $1 = address
try_host() {
  local h="$1" info name b
  case "$h" in ''|-*|*[!A-Za-z0-9.-]*) return 1;; esac
  for b in "https://$h:8443" "http://$h:8008"; do
    info="$(get "$b")" || continue
    name="$(js "$CLEAN function run(a){var n=JSON.parse(a[0]).name;if(typeof n!=='string')throw 1;return clean(n)}" "$info")" || continue
    [ -n "$name" ] || continue
    HOSTS+=("$h"); NAMES+=("$name"); return 0
  done
  return 1
}
# Runs a macOS network search for some seconds. $1 = seconds
search() {
  local secs="$1"; shift
  dns-sd "$@" > "$TMP/out" 2>/dev/null & P=$!
  sleep "$secs"; kill "$P" 2>/dev/null; wait "$P" 2>/dev/null; P=""
}

clear 2>/dev/null
echo "=== Rename Chromecast ==="
echo
echo "This Mac must be on the same Wi-Fi as the Chromecast. Turn off any VPN."
echo
read -r -p "Press Enter to start. " _
echo; echo "Looking for Cast devices (about 15 seconds)..."

SETUP=""
if try_host "$SETUP_IP"; then
  SETUP=1
else
  search 8 -B _googlecast._tcp local.
  LC_ALL=C grep ' Add ' "$TMP/out" | LC_ALL=C sed 's/.*_googlecast\._tcp\. *//' | LC_ALL=C sort -u | head -20 > "$TMP/list"
  while IFS= read -r inst <&3; do
    case "$inst" in ''|-*) continue;; esac
    search 2 -L "$inst" _googlecast._tcp local.
    host="$(LC_ALL=C sed -n 's/.*can be reached at \([A-Za-z0-9.-]*\):[0-9]*.*/\1/p' "$TMP/out" | head -1)"
    # Only names that belong to the local network, never an internet address.
    host="${host%.}"
    case "$host" in *.local) try_host "$host";; esac
  done 3< "$TMP/list"
fi

if [ "${#HOSTS[@]}" -eq 0 ]; then
  echo "None found automatically."
  echo "Your router's list of connected devices may show the Chromecast's IP address."
  read -r -p "Type its IP address, or press Enter to stop: " IPADDR
  [ -n "$IPADDR" ] || fail "No Chromecast found. Check that it is on and on the same Wi-Fi as this Mac."
  try_host "$IPADDR" || fail "Nothing that looks like a Chromecast answered at that address."
fi

echo; echo "Devices found:"
i=0
while [ "$i" -lt "${#HOSTS[@]}" ]; do
  printf '  %d) %s  [%s]\n' "$((i+1))" "${NAMES[$i]}" "${HOSTS[$i]}"; i=$((i+1))
done
echo
while :; do
  read -r -p "Number of the one to rename: " N || exit 1
  case "$N" in ''|*[!0-9]*|????*) ;; *) N=$((10#$N)); [ "$N" -ge 1 ] && [ "$N" -le "${#HOSTS[@]}" ] && break;; esac
  echo "Type a number from 1 to ${#HOSTS[@]}."
done
H="${HOSTS[$((N-1))]}"; OLD="${NAMES[$((N-1))]}"

read -r -p "New name for \"$OLD\": " NEW
[ -n "$NEW" ] || fail "No name typed. Nothing was changed."
case "$NEW" in *[[:cntrl:]]*) fail "The name has hidden characters (arrow keys can cause this). Nothing was changed.";; esac
[ "$NEW" != "$OLD" ] || fail "That is already its name. Nothing was changed."
[ "${#NEW}" -le 40 ] || fail "Please use 40 characters or fewer. Nothing was changed."
BODY="$(js 'function run(a){return JSON.stringify({name:a[1]})}' '{}' "$NEW")"
[ -n "$BODY" ] || fail "Could not prepare the request. Nothing was changed."

echo; echo "Renaming..."
CODES=""
for b in "https://$H:8443" "http://$H:8008"; do
  CODE="$(post "$b" "$BODY")"; CODES="$CODES $CODE"
  [ "$CODE" = 200 ] && break
done
sleep 2
NOW=""
for b in "https://$H:8443" "http://$H:8008"; do
  INFO="$(get "$b")" || continue
  NOW="$(js 'function run(a){return JSON.parse(a[0]).name===a[1]?"same":"different"}' "$INFO" "$NEW")"
  [ -n "$NOW" ] && break
done

if [ "$NOW" = same ]; then
  echo "Done. The Chromecast is now called \"$NEW\"."
  echo "Phones can take a few minutes to show it. If not, close and reopen the app."
  [ -n "$SETUP" ] && echo "Next: run 'Connect Chromecast.command' to put it on your Wi-Fi."
  finish 0
fi
case "$CODES" in
  *401*|*403*)
    echo; echo "The Chromecast refuses to be renamed while it is on your home network."
    echo "It may accept a new name in setup mode instead:"
    echo "  1. Hold its button about 25 seconds to reset it."
    echo "  2. Join the ChromecastXXXX Wi-Fi shown on the TV."
    echo "  3. Run this file again, then 'Connect Chromecast.command'."
    finish 1;;
esac
fail "The name did not change (codes:$CODES)."
