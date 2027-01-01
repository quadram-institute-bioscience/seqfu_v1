#!/bin/bash

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
SEQFU_BIN="${BIN:-${BINDIR:-$DIR/../bin}/seqfu}"
FILES="${FILES:-$DIR/../data}"

OK="${OK:-\\033[0;32mOK\\033[0m}"
FAIL="${FAIL:-\\033[0;31mFAIL\\033[0m}"
if [[ -z ${PASS+x} ]]; then PASS=0; fi
if [[ -z ${ERRORS+x} ]]; then ERRORS=0; fi

DEINTERLEAVE_TMP=$(mktemp -d)

deinterleave_ok() {
  echo -e "$OK: $1"
  PASS=$((PASS+1))
}

deinterleave_fail() {
  echo -e "$FAIL: $1"
  ERRORS=$((ERRORS+1))
}

deinterleave_eq() {
  local msg="$1"
  local got="$2"
  local exp="$3"
  if [[ "$got" == "$exp" ]]; then
    deinterleave_ok "$msg"
  else
    deinterleave_fail "$msg: expected <$exp>, got <$got>"
  fi
}

fastq_payload() {
  awk 'NR % 4 == 2 || NR % 4 == 0' "$1"
}

INTERLEAVED="$FILES/interleaved.fq.gz"

gzip -dc "$INTERLEAVED" > "$DEINTERLEAVE_TMP/interleaved.fq"
awk -v r1="$DEINTERLEAVE_TMP/expected_R1.fq" -v r2="$DEINTERLEAVE_TMP/expected_R2.fq" '
  {
    rec = int((NR - 1) / 4)
    if (rec % 2 == 0) print > r1
    else print > r2
  }
' "$DEINTERLEAVE_TMP/interleaved.fq"

"$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/out" "$INTERLEAVED" > "$DEINTERLEAVE_TMP/dei.out" 2>"$DEINTERLEAVE_TMP/dei.err"
DEI_CODE=$?
if [[ $DEI_CODE -eq 0 ]]; then
  deinterleave_ok "Deinterleave exits successfully for existing gzip interleaved file"
else
  deinterleave_fail "Deinterleave failed for existing gzip interleaved file [exit=$DEI_CODE err=$(cat "$DEINTERLEAVE_TMP/dei.err")]"
fi

if diff -q <(fastq_payload "$DEINTERLEAVE_TMP/expected_R1.fq") <(fastq_payload "$DEINTERLEAVE_TMP/out_R1.fq") >/dev/null 2>&1; then
  deinterleave_ok "Deinterleave preserves R1 sequences and qualities exactly"
else
  deinterleave_fail "Deinterleave changed R1 sequences or qualities"
fi

if diff -q <(fastq_payload "$DEINTERLEAVE_TMP/expected_R2.fq") <(fastq_payload "$DEINTERLEAVE_TMP/out_R2.fq") >/dev/null 2>&1; then
  deinterleave_ok "Deinterleave preserves R2 sequences and qualities exactly"
else
  deinterleave_fail "Deinterleave changed R2 sequences or qualities"
fi

R1_COUNT=$("$SEQFU_BIN" count "$DEINTERLEAVE_TMP/out_R1.fq" 2>/dev/null | cut -f 2)
R2_COUNT=$("$SEQFU_BIN" count "$DEINTERLEAVE_TMP/out_R2.fq" 2>/dev/null | cut -f 2)
EXP_R1=$(( $(wc -l < "$DEINTERLEAVE_TMP/expected_R1.fq") / 4 ))
EXP_R2=$(( $(wc -l < "$DEINTERLEAVE_TMP/expected_R2.fq") / 4 ))
deinterleave_eq "Deinterleaved R1 has expected read count" "$R1_COUNT" "$EXP_R1"
deinterleave_eq "Deinterleaved R2 has expected read count" "$R2_COUNT" "$EXP_R2"

cat "$INTERLEAVED" | "$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/stdin" - > "$DEINTERLEAVE_TMP/stdin.out" 2>"$DEINTERLEAVE_TMP/stdin.err"
STDIN_CODE=$?
if [[ $STDIN_CODE -eq 0 ]] &&
   diff -q <(fastq_payload "$DEINTERLEAVE_TMP/expected_R1.fq") <(fastq_payload "$DEINTERLEAVE_TMP/stdin_R1.fq") >/dev/null 2>&1 &&
   diff -q <(fastq_payload "$DEINTERLEAVE_TMP/expected_R2.fq") <(fastq_payload "$DEINTERLEAVE_TMP/stdin_R2.fq") >/dev/null 2>&1; then
  deinterleave_ok "Deinterleave reads gzip interleaved data from stdin"
else
  deinterleave_fail "Deinterleave gzip stdin handling [exit=$STDIN_CODE err=$(cat "$DEINTERLEAVE_TMP/stdin.err")]"
fi

"$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/custom" --for-ext .forward.fq --rev-ext .reverse.fq "$INTERLEAVED" > "$DEINTERLEAVE_TMP/custom.out" 2>"$DEINTERLEAVE_TMP/custom.err"
if [[ -f "$DEINTERLEAVE_TMP/custom.forward.fq" && -f "$DEINTERLEAVE_TMP/custom.reverse.fq" ]]; then
  deinterleave_ok "Deinterleave custom output extensions are honored"
else
  deinterleave_fail "Deinterleave custom output extensions missing"
fi

"$SEQFU_BIN" deinterleave --check -o "$DEINTERLEAVE_TMP/checked" "$INTERLEAVED" > /dev/null 2>"$DEINTERLEAVE_TMP/checked.err"
if [[ $? -eq 0 ]] &&
   diff -q <(fastq_payload "$DEINTERLEAVE_TMP/expected_R1.fq") <(fastq_payload "$DEINTERLEAVE_TMP/checked_R1.fq") >/dev/null 2>&1 &&
   diff -q <(fastq_payload "$DEINTERLEAVE_TMP/expected_R2.fq") <(fastq_payload "$DEINTERLEAVE_TMP/checked_R2.fq") >/dev/null 2>&1; then
  deinterleave_ok "Deinterleave --check accepts real interleaved read names"
else
  deinterleave_fail "Deinterleave --check rejected real interleaved input"
fi

head -n 4 "$DEINTERLEAVE_TMP/interleaved.fq" > "$DEINTERLEAVE_TMP/odd.fq"
"$SEQFU_BIN" deinterleave --check -o "$DEINTERLEAVE_TMP/odd" "$DEINTERLEAVE_TMP/odd.fq" > "$DEINTERLEAVE_TMP/odd.out" 2>"$DEINTERLEAVE_TMP/odd.err"
ODD_CODE=$?
if [[ $ODD_CODE -ne 0 && ! -s "$DEINTERLEAVE_TMP/odd_R2.fq" ]] &&
   grep -q 'Unpaired final read' "$DEINTERLEAVE_TMP/odd.err"; then
  deinterleave_ok "Deinterleave --check rejects odd-record input with a diagnostic"
else
  deinterleave_fail "Deinterleave --check accepted odd-record input [exit=$ODD_CODE]"
fi

"$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/odd-default" "$DEINTERLEAVE_TMP/odd.fq" > "$DEINTERLEAVE_TMP/odd-default.out" 2>"$DEINTERLEAVE_TMP/odd-default.err"
if [[ $? -ne 0 && ! -s "$DEINTERLEAVE_TMP/odd-default_R2.fq" ]] &&
   grep -q 'Unpaired final read' "$DEINTERLEAVE_TMP/odd-default.err"; then
  deinterleave_ok "Deinterleave also rejects odd-record input without --check"
else
  deinterleave_fail "Deinterleave silently discarded an unpaired read without --check"
fi

cat > "$DEINTERLEAVE_TMP/name-mismatch.fq" <<'EOF'
@same/1
ACGT
+
!!!!
@other/2
TGCA
+
####
EOF

"$SEQFU_BIN" deinterleave --check -o "$DEINTERLEAVE_TMP/name" "$DEINTERLEAVE_TMP/name-mismatch.fq" > "$DEINTERLEAVE_TMP/name.out" 2>"$DEINTERLEAVE_TMP/name.err"
NAME_CODE=$?
if [[ $NAME_CODE -ne 0 && ! -s "$DEINTERLEAVE_TMP/name_R1.fq" && ! -s "$DEINTERLEAVE_TMP/name_R2.fq" ]] &&
   grep -qi 'mismatch' "$DEINTERLEAVE_TMP/name.err"; then
  deinterleave_ok "Deinterleave --check rejects mismatched adjacent mate names"
else
  deinterleave_fail "Deinterleave --check did not reject mismatched mate names [exit=$NAME_CODE]"
fi

sed 's/@other\/2/@same\/2/' "$DEINTERLEAVE_TMP/name-mismatch.fq" > "$DEINTERLEAVE_TMP/matching.fq"
"$SEQFU_BIN" deinterleave --check -o "$DEINTERLEAVE_TMP/matching" "$DEINTERLEAVE_TMP/matching.fq" > /dev/null 2>"$DEINTERLEAVE_TMP/matching.err"
if [[ $? -eq 0 ]] && grep -q '^@same/1' "$DEINTERLEAVE_TMP/matching_R1.fq" &&
   grep -q '^@same/2' "$DEINTERLEAVE_TMP/matching_R2.fq"; then
  deinterleave_ok "Deinterleave --check accepts matching /1 and /2 names"
else
  deinterleave_fail "Deinterleave --check rejected matching /1 and /2 names"
fi

sed 's/@same\/1/@same\/2/' "$DEINTERLEAVE_TMP/matching.fq" > "$DEINTERLEAVE_TMP/wrong-mate.fq"
"$SEQFU_BIN" deinterleave --check -o "$DEINTERLEAVE_TMP/wrong-mate" "$DEINTERLEAVE_TMP/wrong-mate.fq" > /dev/null 2>"$DEINTERLEAVE_TMP/wrong-mate.err"
if [[ $? -ne 0 ]] && grep -qi 'mismatch' "$DEINTERLEAVE_TMP/wrong-mate.err"; then
  deinterleave_ok "Deinterleave --check rejects wrong /1 and /2 mate order"
else
  deinterleave_fail "Deinterleave --check accepted wrong mate order"
fi

printf 'keep R1\n' > "$DEINTERLEAVE_TMP/preserve_R1.fq"
printf 'keep R2\n' > "$DEINTERLEAVE_TMP/preserve_R2.fq"
"$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/preserve" "$DEINTERLEAVE_TMP/nonexistent.fq" > /dev/null 2>"$DEINTERLEAVE_TMP/missing.err"
if [[ $? -ne 0 && $(cat "$DEINTERLEAVE_TMP/preserve_R1.fq") == 'keep R1' &&
      $(cat "$DEINTERLEAVE_TMP/preserve_R2.fq") == 'keep R2' ]]; then
  deinterleave_ok "Deinterleave missing input leaves existing outputs untouched"
else
  deinterleave_fail "Deinterleave truncated outputs before validating input"
fi

"$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/no-parent/output" "$DEINTERLEAVE_TMP/matching.fq" > /dev/null 2>"$DEINTERLEAVE_TMP/open.err"
if [[ $? -ne 0 ]] && grep -q 'Unable to open R1 output' "$DEINTERLEAVE_TMP/open.err" &&
   ! grep -q 'Traceback' "$DEINTERLEAVE_TMP/open.err"; then
  deinterleave_ok "Deinterleave reports output-open failure without a stack trace"
else
  deinterleave_fail "Deinterleave did not report output-open failure cleanly"
fi

"$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/partial" --rev-ext /missing/file.fq "$DEINTERLEAVE_TMP/matching.fq" > /dev/null 2>"$DEINTERLEAVE_TMP/open-r2.err"
if [[ $? -ne 0 && -f "$DEINTERLEAVE_TMP/partial_R1.fq" ]] &&
   grep -q 'Unable to open R2 output' "$DEINTERLEAVE_TMP/open-r2.err" &&
   ! grep -q 'Traceback' "$DEINTERLEAVE_TMP/open-r2.err"; then
  deinterleave_ok "Deinterleave reports R2 output-open failure without a stack trace"
else
  deinterleave_fail "Deinterleave did not report R2 output-open failure cleanly"
fi

cp "$DEINTERLEAVE_TMP/matching.fq" "$DEINTERLEAVE_TMP/protect_R1.fq"
"$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/protect" "$DEINTERLEAVE_TMP/protect_R1.fq" > /dev/null 2>"$DEINTERLEAVE_TMP/protect.err"
if [[ $? -ne 0 ]] && cmp -s "$DEINTERLEAVE_TMP/protect_R1.fq" "$DEINTERLEAVE_TMP/matching.fq"; then
  deinterleave_ok "Deinterleave refuses to overwrite its input"
else
  deinterleave_fail "Deinterleave overwrote its input"
fi

printf 'keep output\n' > "$DEINTERLEAVE_TMP/collision.fq"
"$SEQFU_BIN" deinterleave -o "$DEINTERLEAVE_TMP/collision" --for-ext .fq --rev-ext .fq "$DEINTERLEAVE_TMP/matching.fq" > /dev/null 2>"$DEINTERLEAVE_TMP/collision.err"
if [[ $? -ne 0 && $(cat "$DEINTERLEAVE_TMP/collision.fq") == 'keep output' ]] &&
   grep -q 'same file' "$DEINTERLEAVE_TMP/collision.err"; then
  deinterleave_ok "Deinterleave rejects colliding R1/R2 output paths"
else
  deinterleave_fail "Deinterleave truncated colliding R1/R2 output paths"
fi

rm -rf "$DEINTERLEAVE_TMP"

if [[ "${BASH_SOURCE[0]}" == "$0" ]] && [[ $ERRORS -gt 0 ]]; then
  exit 1
fi
