#!/bin/bash
# Ask the public hostname, not the box, whether versioned media is cached the way it should be.
#
#   relay/tools/check-media-cache.sh /media/v1/clips/control.mp4 /media/v1/photos/hero-1280.avif
#   PEERING_PUBLIC=https://staging.example relay/tools/check-media-cache.sh /media/v1/...
#
# For each path it checks what a browser would see: the type, a one year immutable Cache-Control,
# byte ranges (Safari will not play a clip without them), and that the second request is answered
# by Cloudflare's cache rather than by the relay. Exits non-zero if any path fails.
#
# Asked of the edge on purpose. The origin sends the right header, and Cloudflare's Browser Cache
# TTL has replaced it before (see relay/README.md), so a check run on the box proves nothing about
# what a visitor gets.

set -euo pipefail

PUBLIC="${PEERING_PUBLIC:-https://getpeering.app}"

if [ "$#" -eq 0 ]; then
    echo "usage: $(basename "$0") /media/v1/<file> [more paths]" >&2
    exit 1
fi

failures=0

fail() {
    echo "    FAIL $1" >&2
    failures=$((failures + 1))
}

# One header's value, lowercased name, from a header dump, with the carriage return removed.
header_value() {
    printf '%s\n' "$1" | tr -d '\r' | awk -F': ' -v name="$2" 'tolower($1) == name { print substr($0, length($1) + 3); exit }'
}

expected_type() {
    case "$1" in
        *.mp4) echo "video/mp4" ;;
        *.webm) echo "video/webm" ;;
        *.webp) echo "image/webp" ;;
        *.avif) echo "image/avif" ;;
        *.jpg|*.jpeg) echo "image/jpeg" ;;
        *.png) echo "image/png" ;;
        *) echo "" ;;
    esac
}

for path in "$@"; do
    echo "$path"
    url="$PUBLIC$path"
    failures_before="$failures"

    # Twice: the first request may be the one that fills the cache.
    curl -s --max-time 30 -o /dev/null -D "${TMPDIR:-/tmp}/media-cache-first.$$" "$url" || true
    curl -s --max-time 30 -o /dev/null -D "${TMPDIR:-/tmp}/media-cache-second.$$" "$url" || true
    second="$(cat "${TMPDIR:-/tmp}/media-cache-second.$$")"
    rm -f "${TMPDIR:-/tmp}/media-cache-first.$$" "${TMPDIR:-/tmp}/media-cache-second.$$"

    status="$(printf '%s\n' "$second" | tr -d '\r' | awk 'NR == 1 { print $2 }')"
    if [ "$status" != "200" ]; then
        fail "answered $status, not 200"
        continue
    fi

    type="$(header_value "$second" content-type)"
    want="$(expected_type "$path")"
    if [ -n "$want" ] && [ "$type" != "$want" ]; then
        fail "content-type is '$type', expected '$want'. The relay needs the web.rs change deployed (tools/deploy-relay.sh)."
    fi

    control="$(header_value "$second" cache-control)"
    case "$control" in
        *max-age=31536000*immutable*) ;;
        *) fail "cache-control is '$control'. If the origin sends the immutable header, Cloudflare is overriding it: set Browser Cache TTL to Respect Existing Headers, or add the /media/* cache rule." ;;
    esac

    cache="$(header_value "$second" cf-cache-status)"
    case "$cache" in
        HIT) ;;
        *) fail "cf-cache-status is '${cache:-absent}' on the second request, expected HIT. Check the /media/* cache rule is set to Eligible for cache." ;;
    esac

    ranges="$(header_value "$second" accept-ranges)"
    [ "$ranges" = "bytes" ] || fail "accept-ranges is '${ranges:-absent}', expected bytes"

    partial="$(curl -s --max-time 30 -o /dev/null -D - -H 'Range: bytes=0-1023' "$url" | tr -d '\r' | awk 'NR == 1 { print $2 }')"
    [ "$partial" = "206" ] || fail "a range request answered ${partial:-nothing}, expected 206"

    if [ "$failures" -eq "$failures_before" ]; then
        echo "    ok  $type  $control  cf-cache-status=$cache"
    fi
done

if [ "$failures" -ne 0 ]; then
    echo "$failures check(s) failed" >&2
    exit 1
fi
