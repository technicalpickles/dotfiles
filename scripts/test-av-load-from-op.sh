#!/usr/bin/env bash
# Tests for bin/av-load-from-op using stub `op` and `av` shims on PATH.
# The real op and av are never called. Runs in CI and locally.
#
# Usage:
#   ./scripts/test-av-load-from-op.sh

set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOL="$DIR/bin/av-load-from-op"
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT

SECRET="s3cr3t-value-must-never-print"
SHIMS="$TEST_DIR/shims"
mkdir -p "$SHIMS" "$TEST_DIR/repo"

# op stub: logs argv, emits the secret for `read`. The item name in the reference picks a
# failure: BOOM is a missing item, PARTIAL dies after printing half a value, EMPTY has no
# value, BINARY ends in a NUL and a newline, SIGINT is Ctrl-C at the prompt.
cat > "$SHIMS/op" << 'SH'
#!/usr/bin/env bash
echo "op $*" >> "$STUB_LOG"
env >> "$STUB_LOG.env"
case "$*" in
  *BOOM*) echo "op: item not found" >&2; exit 1 ;;
  *PARTIAL*) head -c 10 "$STUB_SECRET_FILE"; exit 1 ;;
  *EMPTY*) exit 0 ;;
  *BINARY*) cat "$STUB_SECRET_FILE"; printf '\0\n'; exit 0 ;;
  *SIGINT*) kill -INT "$(cat "$STUB_TOOL_PID")"; exit 130 ;;
esac
cat "$STUB_SECRET_FILE"
SH
# av stub: logs argv, cwd, environment and the process list, and replaces the stored value
# only when it has read all of stdin. STUB_AV_FAIL names a key whose save dies partway in.
cat > "$SHIMS/av" << 'SH'
#!/usr/bin/env bash
echo "av $* (cwd $PWD)" >> "$STUB_LOG"
env >> "$STUB_LOG.env"
ps -A -ww -o args >> "$STUB_LOG.ps"
key="${@: -1}"
[[ "${STUB_AV_FAIL:-}" == "$key" ]] && { head -c 5 > /dev/null; echo "av: denied" >&2; exit 1; }
cat > "$STUB_STORE.tmp"
[[ -s "$STUB_STORE.tmp" ]] || { echo "av: empty input" >&2; exit 1; }
mv "$STUB_STORE.tmp" "$STUB_STORE.$key"
SH
chmod +x "$SHIMS/op" "$SHIMS/av"

export STUB_LOG="$TEST_DIR/log" STUB_SECRET_FILE="$TEST_DIR/secret" STUB_STORE="$TEST_DIR/store"
export STUB_TOOL_PID="$TEST_DIR/pid"
printf '%s' "$SECRET" > "$STUB_SECRET_FILE"
export PATH="$SHIMS:$PATH"

cat > "$TEST_DIR/repo/secrets.map" << 'MAP'
# comment line
ALPHA=op://Vault/alpha/field

BETA=op://Vault/beta/field
GAMMA=TODO
MAP

cat > "$TEST_DIR/repo/.env.template" << 'TPL'
# a template
PLAIN=just-a-value
ALPHA={{ op://Vault/alpha/field }}
BETA={{op://Vault/beta/field}}
GAMMA={{ TODO }}
TPL

fail=0
pass() { echo "PASS: $1"; }
bad() {
  echo "FAIL: $1"
  fail=1
}
check() { # check "name" expected-rc
  if [[ "$RC" -eq "$2" ]]; then pass "$1"; else bad "$1 (exit $RC, wanted $2)"; fi
}
ALLOUT=""
run() { # run args... ; sets OUT (stdout+stderr) and RC, resets log and store
  : > "$STUB_LOG"
  rm -f "$STUB_STORE".*
  OUT=$("$TOOL" "$@" 2>&1)
  RC=$?
  ALLOUT+="$OUT"$'\n'
}
calls() { wc -l < "$STUB_LOG" | tr -d ' '; }

cd "$TEST_DIR/repo" || exit 1

# dry-run: lists keys, calls nothing
run --map secrets.map --dry-run
check "dry-run exits 0" 0
[[ "$(calls)" == 0 ]] && pass "dry-run never calls op or av" || bad "dry-run called op or av"
grep -q "ALPHA: would load from op://Vault/alpha/field" <<< "$OUT" && pass "dry-run lists ALPHA" || bad "dry-run lists ALPHA"
grep -q "GAMMA: skipped" <<< "$OUT" && pass "dry-run skips TODO when loading all" || bad "dry-run skips TODO"

# full load: pipes op into av for each real key, in the cwd
run --map secrets.map
check "load all exits 0" 0
grep -q "ALPHA: loaded" <<< "$OUT" && grep -q "BETA: loaded" <<< "$OUT" && pass "status line per key" || bad "status line per key"
grep -q "op read -n op://Vault/alpha/field" "$STUB_LOG" && pass "uses op read -n" || bad "uses op read -n"
grep -q "av save --stdin --project-directory=. ALPHA (cwd .*repo)" "$STUB_LOG" && pass "av save --stdin in the repo dir" || bad "av save invocation"
[[ "$(cat "$STUB_STORE.ALPHA")" == "$SECRET" ]] && pass "value reached av via stdin untouched" || bad "value did not reach av"
[[ ! -e "$STUB_STORE.GAMMA" ]] && pass "TODO key not loaded" || bad "TODO key was loaded"

# subset
run --map secrets.map BETA
check "subset exits 0" 0
[[ -e "$STUB_STORE.BETA" && ! -e "$STUB_STORE.ALPHA" ]] && pass "subset loads only BETA" || bad "subset loads only BETA"

# TODO refusal when named
run --map secrets.map GAMMA
check "named TODO is refused" 1
[[ "$(calls)" == 0 ]] && pass "TODO refusal calls nothing" || bad "TODO refusal called op or av"

# unknown key: validated before anything loads
run --map secrets.map ALPHA NOPE
check "unknown key exits 2" 2
[[ "$(calls)" == 0 ]] && pass "unknown key loads nothing, even valid ones" || bad "unknown key half-loaded"
grep -q "unknown key NOPE" <<< "$OUT" && pass "unknown key is named" || bad "unknown key message"

# template parsing
run --template .env.template --dry-run
check "template dry-run exits 0" 0
if grep -q "ALPHA: would load from op://Vault/alpha/field" <<< "$OUT" && grep -q "BETA: would load from op://Vault/beta/field" <<< "$OUT"; then
  pass "template refs parsed (with and without spaces)"
else
  bad "template parsing"
fi
if grep -q PLAIN <<< "$OUT"; then bad "template plain value treated as key"; else pass "template plain values ignored"; fi
run --template .env.template ALPHA
check "template load exits 0" 0

# -C
cd "$TEST_DIR" || exit 1
run -C repo --map secrets.map ALPHA
check "-C exits 0" 0
grep -q "(cwd .*repo)" "$STUB_LOG" && pass "-C runs av in the target dir" || bad "-C cwd"
cd "$TEST_DIR/repo" || exit 1

# failure propagation: op fails for one key, the rest still run, exit nonzero
cat > fail.map << 'MAP'
ALPHA=op://Vault/alpha/field
BAD=op://Vault/BOOM/field
BETA=op://Vault/beta/field
MAP
run --map fail.map
check "op failure exits 1" 1
grep -q "BAD: FAILED, op read exit 1" <<< "$OUT" && pass "failed key reported" || bad "failed key reported"
grep -q "BETA: loaded" <<< "$OUT" && pass "later keys still load after a failure" || bad "later keys skipped"

# a read that fails must leave the value av already has alone
cat > reads.map << 'MAP'
PARTIAL=op://Vault/PARTIAL/field
EMPTY=op://Vault/EMPTY/field
MAP
: > "$STUB_LOG"
for key in PARTIAL EMPTY; do
  printf old > "$STUB_STORE.$key"
  OUT=$("$TOOL" --map reads.map "$key" 2>&1)
  RC=$?
  ALLOUT+="$OUT"$'\n'
  check "$key read exits 1" 1
  [[ "$(cat "$STUB_STORE.$key")" == old ]] && pass "$key read keeps the old value" || bad "$key read replaced the old value"
done
if grep -q '^av' "$STUB_LOG"; then bad "av was called after a failed read"; else pass "av isn't called after a failed read"; fi

# av dies partway through one save: reported, and the keys around it still load
cat > three.map << 'MAP'
ALPHA=op://Vault/alpha/field
BETA=op://Vault/beta/field
DELTA=op://Vault/delta/field
MAP
export STUB_AV_FAIL=BETA
run --map three.map
unset STUB_AV_FAIL
check "av failure exits 1" 1
grep -q "BETA: FAILED, av save exit 1" <<< "$OUT" && pass "failed save reported" || bad "failed save reported"
if grep -q "BETA: loaded" <<< "$OUT"; then bad "failed save also reported as loaded"; else pass "failed save not reported as loaded"; fi
[[ -e "$STUB_STORE.ALPHA" && ! -e "$STUB_STORE.BETA" && -e "$STUB_STORE.DELTA" ]] && pass "keys around a failed save still load" || bad "keys around a failed save"

# av gets op's bytes unchanged, including what a shell variable would drop
printf 'BINARY=op://Vault/BINARY/field\n' > binary.map
run --map binary.map
check "binary value exits 0" 0
{
  cat "$STUB_SECRET_FILE"
  printf '\0\n'
} | cmp -s - "$STUB_STORE.BINARY" && pass "NUL and trailing newline survive" || bad "value changed on the way to av"

# Ctrl-C stops the run instead of moving on to the next key
printf 'INT=op://Vault/SIGINT/field\nALPHA=op://Vault/alpha/field\n' > int.map
: > "$STUB_LOG"
rm -f "$STUB_STORE".*
OUT=$(bash -c 'echo $$ > "$STUB_TOOL_PID"; exec "$@"' _ "$TOOL" --map int.map 2>&1)
RC=$?
check "Ctrl-C exits 130" 130
[[ ! -e "$STUB_STORE.ALPHA" ]] && pass "Ctrl-C stops before the next key" || bad "Ctrl-C moved on to the next key"

# tracing and exported variables don't leak the value
export encoded=x
OUT=$(bash -ax "$TOOL" --map secrets.map ALPHA 2>&1)
RC=$?
unset encoded
ALLOUT+="$OUT"$'\n'
check "load under bash -ax exits 0" 0

# bad input
run --map secrets.map --template .env.template
check "map and template together is a usage error" 2
run
check "no input file is a usage error" 2
printf 'ALPHA=op://V/i/f\nALPHA=op://V/i/g\n' > dup.map
run --map dup.map
check "duplicate key is an error" 2
printf 'ALPHA=not-a-reference\n' > nonop.map
run --map nonop.map
check "non-op reference is refused" 1
for line in 'A="{{ op://V/i/f }}"' 'export A={{ op://V/i/f }}' 'A={{ op://V/i/f }}-{{ op://V/i/g }}' 'A=op://V/i/f'; do
  printf 'GOOD={{ op://V/i/f }}\n%s\n' "$line" > odd.template
  run --template odd.template
  check "template line not skipped silently: $line" 2
done

# The value never shows up anywhere, plain or base64. The ps and env logs are checked for
# something known first, so an empty capture can't pass.
grep -q "av-load-from-op --map" "$STUB_LOG.ps" && pass "process list was captured" || bad "process list was not captured"
grep -q "^STUB_STORE=" "$STUB_LOG.env" && pass "environment was captured" || bad "environment was not captured"
printf '%s' "$ALLOUT" > "$TEST_DIR/allout"
for where in allout:output log:arguments log.ps:"process list" log.env:environment; do
  if grep -qF -e "$SECRET" -e "$(printf '%s' "$SECRET" | base64)" -e "${SECRET:0:10}" "$TEST_DIR/${where%%:*}"; then
    bad "secret value appeared in ${where#*:}"
  else
    pass "secret value never in ${where#*:}"
  fi
done

exit "$fail"
