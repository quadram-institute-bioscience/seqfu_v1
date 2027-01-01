#!/bin/bash
# Sourced by mini.sh, or run directly with MERGESEQS_BIN set to a built binary.
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
MERGESEQS_BIN="${MERGESEQS_BIN:-${BINDIR:-$DIR/../bin}/dadaist2-mergeseqs}"
OK="${OK:-OK}"
FAIL="${FAIL:-FAIL}"
if [[ -z ${PASS+x} ]]; then PASS=0; fi
if [[ -z ${ERRORS+x} ]]; then ERRORS=0; fi

MERGESEQS_TMP=$(mktemp -d)
printf '#OTU ID\tSampleA\nAACCGGNNNNNNNNNNGGTTAA\t1\nAACCGGNNNNNNNNNNGGTTAACC\t2\nAACCGGTTAANNNNNNNNNNGGTT\t3\nAACCGGNNNNNNNNNNTGTAA\t4\nAAAANNNNNNNNNNCCCC\t5\n' > "$MERGESEQS_TMP/input.tsv"
printf '#OTU ID\tSampleA\nAACCGGTTAA\t1\nAACCGGTTAACC\t2\nAACCGGTTAA\t3\nAACCGGNNNNNNNNNNTGTAA\t4\nAAAANNNNNNNNNNCCCC\t5\n' > "$MERGESEQS_TMP/exact.tsv"
printf '#OTU ID\tSampleA\nAACCGGTTAA\t1\nAACCGGTTAACC\t2\nAACCGGTTAA\t3\nAACCTGTAA\t4\nAAAANNNNNNNNNNCCCC\t5\n' > "$MERGESEQS_TMP/mismatch.tsv"

for mode in exact mismatch; do
  MERGESEQS_ARGS=()
  if [[ $mode == mismatch ]]; then MERGESEQS_ARGS=(-m 1); fi
  "$MERGESEQS_BIN" -i "$MERGESEQS_TMP/input.tsv" "${MERGESEQS_ARGS[@]}" > "$MERGESEQS_TMP/out" 2> "$MERGESEQS_TMP/err"
  status=$?
  if [[ $status -eq 0 ]] && cmp -s "$MERGESEQS_TMP/$mode.tsv" "$MERGESEQS_TMP/out" &&
     ! grep -q 'Traceback' "$MERGESEQS_TMP/err"; then
    echo -e "$OK: dadaist2-mergeseqs $mode merges unequal fragments into clean TSV"
    PASS=$((PASS+1))
  else
    echo -e "$FAIL: dadaist2-mergeseqs $mode merge, exit=$status: $(cat "$MERGESEQS_TMP/err")"
    ERRORS=$((ERRORS+1))
  fi
done

for mode in plain verbose; do
  MERGESEQS_ARGS=()
  if [[ $mode == verbose ]]; then MERGESEQS_ARGS=(--verbose); fi
  "$MERGESEQS_BIN" -i "$MERGESEQS_TMP/input.tsv" --id Missing "${MERGESEQS_ARGS[@]}" > "$MERGESEQS_TMP/out" 2> "$MERGESEQS_TMP/err"
  status=$?
  if [[ $status -ne 0 && ! -s "$MERGESEQS_TMP/out" ]] &&
     grep -q 'Missing not found in the input header line' "$MERGESEQS_TMP/err" &&
     ! grep -q 'Traceback' "$MERGESEQS_TMP/err"; then
    echo -e "$OK: dadaist2-mergeseqs $mode missing --id fails before TSV output"
    PASS=$((PASS+1))
  else
    echo -e "$FAIL: dadaist2-mergeseqs $mode missing --id, exit=$status: $(cat "$MERGESEQS_TMP/err")"
    ERRORS=$((ERRORS+1))
  fi
done

printf 'Sequence\tSampleA\nAACCGGNNNNNNNNNNGGTTAACC\t2\n' > "$MERGESEQS_TMP/custom.tsv"
printf 'Sequence\tSampleA\nAACCGGTTAACC\t2\n' > "$MERGESEQS_TMP/custom-expected.tsv"
"$MERGESEQS_BIN" -i "$MERGESEQS_TMP/custom.tsv" --id Sequence > "$MERGESEQS_TMP/out" 2> "$MERGESEQS_TMP/err"
status=$?
if [[ $status -eq 0 ]] && cmp -s "$MERGESEQS_TMP/custom-expected.tsv" "$MERGESEQS_TMP/out"; then
  echo -e "$OK: dadaist2-mergeseqs accepts a valid custom --id column"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: dadaist2-mergeseqs valid custom --id, exit=$status: $(cat "$MERGESEQS_TMP/err")"
  ERRORS=$((ERRORS+1))
fi

rm -r "$MERGESEQS_TMP"
if [[ "${BASH_SOURCE[0]}" == "$0" && $ERRORS -ne 0 ]]; then
  exit 1
fi
