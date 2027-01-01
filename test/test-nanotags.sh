#!/bin/bash
# Sourced by mini.sh, or run directly with NANOTAGS_BIN set to a built binary.
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
NANOTAGS_BIN="${NANOTAGS_BIN:-${BINDIR:-$DIR/../bin}/fu-nanotags}"
OK="${OK:-OK}"
FAIL="${FAIL:-FAIL}"
if [[ -z ${PASS+x} ]]; then PASS=0; fi
if [[ -z ${ERRORS+x} ]]; then ERRORS=0; fi

NANOTAGS_TMP=$(mktemp -d)
cat > "$NANOTAGS_TMP/reads.fq" <<'EOF'
@hit1
ACGTACGTACGT
+
IIIIIIIIIIII
@hit2
GATTACAGATTA
+
IIIIIIIIIIII
@partial
ACGTGGGGGGGG
+
IIIIIIIIIIII
EOF
cat > "$NANOTAGS_TMP/expected.fq" <<'EOF'
@hit1  tags=acgtacgtacgt;
ACGTACGTACGT
+
IIIIIIIIIIII
EOF
printf '>ACGTACGTACGT\nACGTACGTACGT\n' > "$NANOTAGS_TMP/query.fa"
sed 's/tags=acgtacgtacgt;/tags=ACGTACGTACGT;/' "$NANOTAGS_TMP/expected.fq" > "$NANOTAGS_TMP/expected-file.fq"

for mode in plain verbose explicit file; do
  case "$mode" in
    plain) NANOTAGS_ARGS=(-q acgtacgtacgt) ;;
    verbose) NANOTAGS_ARGS=(-v -q acgtacgtacgt) ;;
    explicit) NANOTAGS_ARGS=(-q acgtacgtacgt --min-score 30) ;;
    file) NANOTAGS_ARGS=(-q "$NANOTAGS_TMP/query.fa") ;;
  esac
  expected="$NANOTAGS_TMP/expected.fq"
  if [[ $mode == file ]]; then expected="$NANOTAGS_TMP/expected-file.fq"; fi
  "$NANOTAGS_BIN" "${NANOTAGS_ARGS[@]}" --disable-rev-comp "$NANOTAGS_TMP/reads.fq" > "$NANOTAGS_TMP/out" 2> "$NANOTAGS_TMP/err"
  status=$?
  if [[ $status -eq 0 ]] && cmp -s "$expected" "$NANOTAGS_TMP/out" &&
     grep -q '1/3) sequences printed' "$NANOTAGS_TMP/err" &&
     ! grep -q 'Traceback' "$NANOTAGS_TMP/err"; then
    echo -e "$OK: fu-nanotags $mode query selects only the matching read"
    PASS=$((PASS+1))
  else
    echo -e "$FAIL: fu-nanotags $mode query, exit=$status: $(cat "$NANOTAGS_TMP/err")"
    ERRORS=$((ERRORS+1))
  fi
done

cat >> "$NANOTAGS_TMP/query.fa" <<'EOF'
>second
GATTACAGATTA
EOF
"$NANOTAGS_BIN" -q "$NANOTAGS_TMP/query.fa" --disable-rev-comp "$NANOTAGS_TMP/reads.fq" > "$NANOTAGS_TMP/out" 2> "$NANOTAGS_TMP/err"
status=$?
if [[ $status -eq 0 && $(grep -c '^@' "$NANOTAGS_TMP/out") -eq 2 ]] &&
   grep -q '^@hit2  tags=second;$' "$NANOTAGS_TMP/out" &&
   ! grep -q '^@partial' "$NANOTAGS_TMP/out"; then
  echo -e "$OK: fu-nanotags file queries retain per-query auto scores"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: fu-nanotags multi-tag file query, exit=$status: $(cat "$NANOTAGS_TMP/err")"
  ERRORS=$((ERRORS+1))
fi

"$NANOTAGS_BIN" -q ACXG "$NANOTAGS_TMP/no-such-input.fq" > "$NANOTAGS_TMP/out" 2> "$NANOTAGS_TMP/err"
status=$?
if [[ $status -ne 0 && ! -s "$NANOTAGS_TMP/out" ]] &&
   grep -q 'can either be a FILE or a DNA Sequence' "$NANOTAGS_TMP/err" &&
   ! grep -q 'Traceback' "$NANOTAGS_TMP/err"; then
  echo -e "$OK: fu-nanotags rejects invalid string queries without --verbose"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: fu-nanotags invalid string query, exit=$status: $(cat "$NANOTAGS_TMP/err")"
  ERRORS=$((ERRORS+1))
fi

rm -r "$NANOTAGS_TMP"
if [[ "${BASH_SOURCE[0]}" == "$0" && $ERRORS -ne 0 ]]; then
  exit 1
fi
