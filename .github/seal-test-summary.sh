#!/usr/bin/env bash
# Prints a compact test report from a `go test -v` log written by
# tests/tests_all.sh (GORM_VERBOSE=1): package results, pass/fail/skip
# counts, and one line per skipped test with its reason. Many gorm tests call
# a bare t.Skip() inside a dialect guard, so when the skip message is empty
# the guard's source line is printed as the reason.
log="$1"
if [ ! -f "$log" ]; then
  echo "TEST SUMMARY: no test log at $log"
  exit 0
fi

echo "================ PACKAGE RESULTS ================"
grep -E '^(ok|FAIL|---)[[:space:]]' "$log" | grep -E '^(ok|FAIL)[[:space:]]' || true

pass=$(grep -cE '^[[:space:]]*--- PASS: ' "$log")
fail=$(grep -cE '^[[:space:]]*--- FAIL: ' "$log")
skip=$(grep -cE '^[[:space:]]*--- SKIP: ' "$log")

if [ "$fail" -gt 0 ]; then
  echo "================ FAILED TESTS ================"
  grep -E '^[[:space:]]*--- FAIL: ' "$log" | sed 's/^[[:space:]]*//'
fi

echo "================ SKIPPED TESTS (name: reason) ================"
awk '
  /^[[:space:]]+[A-Za-z0-9_]+\.go:[0-9]+:/ { last=$0; next }
  /^[[:space:]]*--- SKIP: / {
    name=$0; sub(/^[[:space:]]*--- SKIP: /, "", name); sub(/ \(.*$/, "", name)
    loc=last; sub(/^[[:space:]]+/, "", loc)
    print name "\t" loc
    last=""; next
  }
  { last="" }
' "$log" | while IFS=$'\t' read -r name loc; do
  file=${loc%%:*}
  rest=${loc#*:}
  line=${rest%%:*}
  msg=${rest#*:}
  msg=$(echo "$msg" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
  if [ -z "$msg" ] && [ -n "$line" ]; then
    src=$(find . -name "$file" -not -path './.git/*' | head -1)
    if [ -n "$src" ]; then
      guard=$(sed -n "$((line - 1))p" "$src" | sed 's/^[[:space:]]*//')
      msg="t.Skip() under dialect guard \`$guard\` ($file:$line)"
    fi
  fi
  if [ -z "$msg" ] && [ -z "$file" ]; then
    # t.SkipNow() prints no location: show the guard at the top of the test.
    base=${name%%/*}
    src=$(grep -rlE "^func ${base}\(" --include='*_test.go' . 2>/dev/null | head -1)
    if [ -n "$src" ]; then
      guard=$(grep -A6 -E "^func ${base}\(" "$src" | grep -m1 -E '^[[:space:]]*if ' | sed 's/^[[:space:]]*//')
      msg="t.SkipNow() under dialect guard \`$guard\` (${src#./})"
    fi
  fi
  echo "SKIPPED $name: ${msg:-no message} [$file:$line]"
done | sort -u

echo "================ TEST SUMMARY ================"
echo "TEST SUMMARY: ${pass} passed, ${fail} failed, ${skip} skipped (go test -v, tests and subtests)"
