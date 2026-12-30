#!/bin/bash
# Connects a 1st-gen Chromecast to Wi-Fi without the Google Home app.
# Protocol worked out by others; see Credits in README.md.
# Talks only to the device at the address below. Your Wi-Fi password is encrypted
# with the key that device gives, and is never saved on this Mac. The device's
# identity cannot be proven, so join only the exact network name shown on the TV.

IP="${CHROMECAST_IP:-192.168.255.249}"
SCAN_WAIT="${SCAN_WAIT:-20}"
BASE=""
TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT

finish() { echo; read -r -p "Press Enter to close." _; exit "$1"; }
fail()   { echo; echo "PROBLEM: $1"; finish 1; }
# Data from the network must never look like an option to osascript.
js()     { local code="$1"; shift; case "$1" in -*) return 1;; esac; osascript -l JavaScript -e "$code" "$@"; }
get()    { curl -q -sk --noproxy "$IP" --tlsv1.2 --tls-max 1.2 -f --connect-timeout 4 --max-time 15 "$BASE$1"; }
# Prints the HTTP status; 000 means no answer.
post()   { printf '%s' "$2" | curl -q -sk --noproxy "$IP" --tlsv1.2 --tls-max 1.2 -o "$TMP/reply" -w '%{http_code}' \
             --connect-timeout 4 --max-time 30 -H 'Content-Type: application/json' --data-binary @- "$BASE$1"; }

find_device() {
  local b
  for b in "https://$IP:8443" "http://$IP:8008"; do
    BASE="$b"
    INFO="$(get /setup/eureka_info)" && [ -n "$INFO" ] && return 0
  done
  return 1
}

clear 2>/dev/null
echo "=== Connect Chromecast to Wi-Fi ==="
echo
echo "1. The TV should show the Chromecast setup screen."
echo "   If not: hold the Chromecast's button about 25 seconds to reset it."
echo "2. On this Mac, click the Wi-Fi icon and join the network"
echo "   named like 'ChromecastXXXX'. It has no internet; that is normal."
echo "3. Turn off any VPN."
echo
read -r -p "Press Enter when the Mac is on the Chromecast's network. " _

echo; echo "Looking for the Chromecast..."
found=""
for _i in 1 2 3 4 5; do
  if find_device; then found=1; break; fi
  sleep 2
done
[ -n "$found" ] || fail "No answer from the Chromecast at $IP. Check that the Mac is still on the ChromecastXXXX network, then run this again."

CLEAN='function clean(x){return String(x).replace(/[\x00-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\u2066-\u2069]/g,"?")}'
NAME="$(js "$CLEAN function run(a){return clean(JSON.parse(a[0]).name||'(no name)')}" "$INFO")"
KEY="$(js 'function run(a){return (JSON.parse(a[0]).public_key||"").replace(/\s/g,"")}' "$INFO")"
printf 'Found: %s\n' "$NAME"
read -r -p "Is this the same name the TV shows? (y/n) " OK
case "$OK" in y|Y|yes|s|S|sim) ;; *) fail "Stopped. Nothing was sent. Join the exact network name shown on the TV.";; esac
[ -n "$KEY" ] || fail "The Chromecast did not share its encryption key. Reset it and try again."

echo "Asking it to look for Wi-Fi networks (about $SCAN_WAIT seconds)..."
post /setup/scan_wifi '' >/dev/null
sleep "$SCAN_WAIT"
SCAN="$(get /setup/scan_results)"
[ -n "$SCAN" ] || fail "The Chromecast did not return a network list. Check the Mac is still on its network, then run this again."

PICK="$CLEAN"' function nets(s){var at=Object.create(null),out=[];JSON.parse(s).forEach(function(n){if(!n.ssid)return;var k=at[n.ssid];if(k===undefined){at[n.ssid]=out.length;out.push(n)}else if(n.wpa_auth>out[k].wpa_auth)out[k]=n});return out}'
COUNT="$(js "$PICK function run(a){return String(nets(a[0]).length)}" "$SCAN")"
case "$COUNT" in ''|*[!0-9]*) fail "Could not read the network list.";; esac
[ "$COUNT" -gt 0 ] || fail "The Chromecast sees no networks. Move it closer to the router and check 2.4 GHz is on."

echo; echo "Networks the Chromecast can see (2.4 GHz only):"
js "$PICK function run(a){return nets(a[0]).map(function(n,i){return '  '+(i+1)+') '+clean(n.ssid)}).join('\n')}" "$SCAN"
echo
while :; do
  read -r -p "Number of your home network: " N || exit 1
  case "$N" in ''|*[!0-9]*) ;; *) N=$((10#$N)); [ "$N" -ge 1 ] && [ "$N" -le "$COUNT" ] && break;; esac
  echo "Type a number from 1 to $COUNT."
done
SSID="$(js "$PICK function run(a){return clean(nets(a[0])[a[1]-1].ssid)}" "$SCAN" "$N")"

AUTH="$(js "$PICK function run(a){return String(nets(a[0])[a[1]-1].wpa_auth)}" "$SCAN" "$N")"
unset PASS
IFS= read -r -s -p "Wi-Fi password for \"$SSID\" (nothing shows as you type; Enter if none): " PASS; echo
[ -n "$PASS" ] || [ "$AUTH" = 1 ] || fail "That network needs a password. Nothing was sent; run this again."
ENC=""
if [ -n "$PASS" ]; then
  { echo "-----BEGIN RSA PUBLIC KEY-----"; printf '%s\n' "$KEY" | fold -w 64; echo "-----END RSA PUBLIC KEY-----"; } > "$TMP/raw.pem"
  if ! openssl rsa -RSAPublicKey_in -in "$TMP/raw.pem" -pubout -out "$TMP/pub.pem" 2>/dev/null; then
    # Same 2048-bit key with the standard public-key header put in front.
    { echo "-----BEGIN PUBLIC KEY-----"; printf '%s\n' "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8A$KEY" | fold -w 64; echo "-----END PUBLIC KEY-----"; } > "$TMP/pub.pem"
  fi
  ENC="$(printf '%s' "$PASS" | openssl pkeyutl -encrypt -pubin -inkey "$TMP/pub.pem" -pkeyopt rsa_padding_mode:pkcs1 2>/dev/null | openssl base64 -A)"
  [ -n "$ENC" ] || fail "Could not encrypt the password on this Mac."
fi
unset PASS

BODY="$(js "$PICK function run(a){var n=nets(a[0])[a[1]-1];var b={ssid:n.ssid,wpa_auth:n.wpa_auth,wpa_cipher:n.wpa_cipher};if(a[2])b.enc_passwd=a[2];return JSON.stringify(b)}" "$SCAN" "$N" "$ENC")"
[ -n "$BODY" ] || fail "Could not prepare the request."

echo; echo "Sending the Wi-Fi details..."
CODE="$(post /setup/connect_wifi "$BODY")"
case "$CODE" in
  200) ;;
  000) echo "No reply. That can happen while it switches networks; carrying on.";;
  *)   fail "The Chromecast refused the Wi-Fi details (code $CODE). Reset it and try again.";;
esac
sleep 3
CODE="$(post /setup/save_wifi '{"keep_hotspot_until_connected": true}')"
case "$CODE" in
  200) echo "Saved.";;
  000) echo "No reply to the save step; it may already have switched networks.";;
  *)   echo "Warning: the save step returned code $CODE.";;
esac

echo
echo "Look at the TV: it should leave the setup screen within a minute or two."
echo "Now put this Mac back on your home Wi-Fi: $SSID"
read -r -p "Press Enter once the Mac is back on it, to check. " _
if command -v dns-sd >/dev/null; then
  echo "Searching your network for 15 seconds..."
  dns-sd -B _googlecast._tcp local. > "$TMP/found" 2>/dev/null & P=$!
  sleep 15; kill "$P" 2>/dev/null; wait "$P" 2>/dev/null
  if grep -q ' Add ' "$TMP/found"; then
    echo "Cast devices found on your network:"
    grep ' Add ' "$TMP/found" | sed 's/.*_googlecast\._tcp\. */  /' | LC_ALL=C tr -d '\000-\011\013-\037\177' | sort -u
    echo "If one of these is your Chromecast, it is connected. Try casting a video."
  else
    echo "No cast device found yet. If the TV still shows the setup screen,"
    echo "the password was probably wrong: run this again."
  fi
fi
finish 0
