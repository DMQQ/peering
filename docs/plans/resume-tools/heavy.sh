#!/bin/zsh
# Runs at most two heavy commands at a time across all agents: heavy.sh <command...>
# The text @SLOT@ in any argument becomes the slot number (1 or 2), also exported as HEAVY_SLOT,
# so builds of the shared tree can reuse one warm build folder per slot.
base=/private/tmp/claude-501/s/421486133619/scratchpad/locks/heavy
waited=0
lock=""
slot=0
while [[ -z "$lock" ]]; do
  n=0
  for candidate in "$base.lock" "$base.2.lock"; do
    n=$(( n + 1 ))
    if mkdir "$candidate" 2>/dev/null; then lock="$candidate"; slot=$n; break; fi
    age=$(( $(date +%s) - $(stat -f %m "$candidate" 2>/dev/null || date +%s) ))
    if (( age > 2400 )); then rmdir "$candidate" 2>/dev/null; fi
  done
  [[ -n "$lock" ]] && break
  sleep 10; waited=$(( waited + 10 ))
  if (( waited > 3000 )); then echo "heavy.sh: gave up waiting for the build lock" >&2; exit 75; fi
done
trap 'rmdir "$lock" 2>/dev/null' EXIT INT TERM
export HEAVY_SLOT=$slot
"${(@)@//@SLOT@/$slot}"
