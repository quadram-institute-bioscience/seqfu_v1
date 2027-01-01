#!/bin/bash
# Sourced by mini.sh; run directly with TRIM_BIN pointing to a built seqfu.
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
TRIM_BIN="${TRIM_BIN:-$DIR/../bin/seqfu}"
OK="${OK:-OK}"
FAIL="${FAIL:-FAIL}"
if [[ -z ${PASS+x} ]]; then PASS=0; fi
if [[ -z ${ERRORS+x} ]]; then ERRORS=0; fi

TRIM_TMP=$(mktemp -d)
printf '@offset\nACGT\n+\n@@@@\n' > "$TRIM_TMP/offset.fq"
"$TRIM_BIN" trim "$TRIM_TMP/offset.fq" -o "$TRIM_TMP/q33.fq" --offset 33 --cut-tail-qual 0 --qualified-qual 15 -l 1 2>"$TRIM_TMP/err"
status33=$?
"$TRIM_BIN" trim "$TRIM_TMP/offset.fq" -o "$TRIM_TMP/q64.fq" --offset 64 --cut-tail-qual 0 --qualified-qual 15 -l 1 2>"$TRIM_TMP/err"
status64=$?
if [[ $status33 -eq 0 && $status64 -eq 0 ]] &&
   grep -q '^@offset ' "$TRIM_TMP/q33.fq" &&
   grep -qx 'ACGT' "$TRIM_TMP/q33.fq" && [[ ! -s "$TRIM_TMP/q64.fq" ]]; then
  echo -e "$OK: trim quality filtering honors Phred+33 and Phred+64"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: trim quality filtering ignored --offset"
  ERRORS=$((ERRORS+1))
fi

"$TRIM_BIN" trim "$TRIM_TMP/offset.fq" -o "$TRIM_TMP/avg33.fq" --offset 33 --no-cut-tail --avg-qual 15 -Q -l 1 2>"$TRIM_TMP/err"
status33=$?
"$TRIM_BIN" trim "$TRIM_TMP/offset.fq" -o "$TRIM_TMP/avg64.fq" --offset 64 --no-cut-tail --avg-qual 15 -Q -l 1 2>"$TRIM_TMP/err"
status64=$?
if [[ $status33 -eq 0 && $status64 -eq 0 ]] &&
   grep -q '^@offset ' "$TRIM_TMP/avg33.fq" &&
   grep -qx 'ACGT' "$TRIM_TMP/avg33.fq" && [[ ! -s "$TRIM_TMP/avg64.fq" ]]; then
  echo -e "$OK: trim average-quality filtering honors --offset"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: trim average-quality filtering ignored --offset"
  ERRORS=$((ERRORS+1))
fi

printf '@both\nAACCGGTT\n+\n!!IIII!!\n' > "$TRIM_TMP/both.fq"
printf '@both \nCCG\n+\nIII\n' > "$TRIM_TMP/both.expected.fq"
printf '@both \nCCGGTT\n+\nIIII!!\n' > "$TRIM_TMP/front.expected.fq"
"$TRIM_BIN" trim "$TRIM_TMP/both.fq" -o "$TRIM_TMP/both.out.fq" --cut-front --cut-front-window 2 --cut-front-qual 21 --cut-tail-window 2 --cut-tail-qual 21 -Q -l 1 2>"$TRIM_TMP/err"
statusBoth=$?
"$TRIM_BIN" trim "$TRIM_TMP/both.fq" -o "$TRIM_TMP/explicit.out.fq" --cut-front --cut-tail --cut-front-window 2 --cut-front-qual 21 --cut-tail-window 2 --cut-tail-qual 21 -Q -l 1 2>"$TRIM_TMP/err"
statusExplicit=$?
"$TRIM_BIN" trim "$TRIM_TMP/both.fq" -o "$TRIM_TMP/front.out.fq" --cut-front --no-cut-tail --cut-front-window 2 --cut-front-qual 21 -Q -l 1 2>"$TRIM_TMP/err"
statusFront=$?
if [[ $statusBoth -eq 0 && $statusExplicit -eq 0 && $statusFront -eq 0 ]] &&
   cmp -s "$TRIM_TMP/both.expected.fq" "$TRIM_TMP/both.out.fq" &&
   cmp -s "$TRIM_TMP/explicit.out.fq" "$TRIM_TMP/both.out.fq" &&
   cmp -s "$TRIM_TMP/front.expected.fq" "$TRIM_TMP/front.out.fq"; then
  echo -e "$OK: trim --cut-front retains default cut-tail unless explicitly disabled"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: trim --cut-front changed cut-tail defaults"
  ERRORS=$((ERRORS+1))
fi

numericFailures=0
for invalid in '--threads abc' '--batch-size 0' '--avg-qual nope' '--complexity-threshold nan'; do
  rm -f "$TRIM_TMP/invalid.fq"
  # The fixed cases above deliberately expand to an option and its value.
  "$TRIM_BIN" trim "$TRIM_TMP/both.fq" -o "$TRIM_TMP/invalid.fq" $invalid > "$TRIM_TMP/out" 2> "$TRIM_TMP/err"
  if [[ $? -eq 0 || -e "$TRIM_TMP/invalid.fq" ]] ||
     ! grep -q 'ERROR:' "$TRIM_TMP/err" || grep -q 'Traceback' "$TRIM_TMP/err"; then
    numericFailures=$((numericFailures+1))
  fi
done
if [[ $numericFailures -eq 0 ]]; then
  echo -e "$OK: trim rejects invalid numbers before creating output"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: trim accepted $numericFailures invalid numeric option(s)"
  ERRORS=$((ERRORS+1))
fi

printf '>fasta\nACGTACGT\n' > "$TRIM_TMP/fasta.fa"
for threads in 1 4; do
  "$TRIM_BIN" trim "$TRIM_TMP/fasta.fa" -o "$TRIM_TMP/fasta-$threads.fq" --threads "$threads" > "$TRIM_TMP/out" 2> "$TRIM_TMP/err"
  status=$?
  if [[ $status -ne 0 ]] && grep -q 'trim requires FASTQ input' "$TRIM_TMP/err" &&
     ! grep -q 'Traceback' "$TRIM_TMP/err"; then
    echo -e "$OK: trim rejects missing qualities with --threads $threads"
    PASS=$((PASS+1))
  else
    echo -e "$FAIL: trim missing qualities with --threads $threads, exit=$status"
    ERRORS=$((ERRORS+1))
  fi
done

printf '@first\nACGT\n+\nIIII\n@second\nACGT\n+\nIIII\n' > "$TRIM_TMP/r1.fq"
printf '@first\nACGT\n+\nIIII\n' > "$TRIM_TMP/r2.fq"
for threads in 1 4; do
  "$TRIM_BIN" trim -1 "$TRIM_TMP/r1.fq" -2 "$TRIM_TMP/r2.fq" -o "$TRIM_TMP/pe-$threads" --threads "$threads" --batch-size 1 --no-cut-tail -Q -l 1 > "$TRIM_TMP/out" 2> "$TRIM_TMP/err"
  status=$?
  if [[ $status -ne 0 ]] && grep -q 'R2 ended prematurely' "$TRIM_TMP/err" &&
     ! grep -q 'Traceback' "$TRIM_TMP/err"; then
    echo -e "$OK: trim paired mismatch exits cleanly with --threads $threads"
    PASS=$((PASS+1))
  else
    echo -e "$FAIL: trim paired mismatch with --threads $threads, exit=$status"
    ERRORS=$((ERRORS+1))
  fi

  "$TRIM_BIN" trim -1 "$TRIM_TMP/r2.fq" -2 "$TRIM_TMP/r1.fq" -o "$TRIM_TMP/pe-reverse-$threads" --threads "$threads" --batch-size 1 --no-cut-tail -Q -l 1 > "$TRIM_TMP/out" 2> "$TRIM_TMP/err"
  status=$?
  if [[ $status -ne 0 ]] && grep -q 'R1 ended prematurely' "$TRIM_TMP/err" &&
     ! grep -q 'Traceback' "$TRIM_TMP/err"; then
    echo -e "$OK: trim extra R2 read exits cleanly with --threads $threads"
    PASS=$((PASS+1))
  else
    echo -e "$FAIL: trim extra R2 read with --threads $threads, exit=$status"
    ERRORS=$((ERRORS+1))
  fi
done

if [[ $("$TRIM_BIN" trim --version) == "$("$TRIM_BIN" version)" ]]; then
  echo -e "$OK: trim --version matches seqfu version"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: trim --version differs from seqfu version"
  ERRORS=$((ERRORS+1))
fi

rm -r "$TRIM_TMP"
if [[ "${BASH_SOURCE[0]}" == "$0" && $ERRORS -ne 0 ]]; then
  exit 1
fi
