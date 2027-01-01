#!/bin/bash
# Sourced by mini.sh, or run directly with BIN set to a seqfu binary.
if [[ -z ${BIN:-} ]]; then
  DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
  BIN="$DIR/../bin/seqfu"
fi
OK=${OK:-OK}
FAIL=${FAIL:-FAIL}
PASS=${PASS:-0}
ERRORS=${ERRORS:-0}

META_TMP=$(mktemp -d)
touch "$META_TMP/SampleA_batchA_runX_R1.fastq" "$META_TMP/SampleA_batchA_runX_R2.fastq"
touch "$META_TMP/README" "$META_TMP/README_R1.txt" "$META_TMP/orphan.fastq.gz"

for form in adjacent repeated; do
  if [[ $form == adjacent ]]; then
    "$BIN" metadata --pos 1 3 "$META_TMP" > "$META_TMP/out" 2> "$META_TMP/err"
  else
    "$BIN" metadata --pos 1 --pos 3 "$META_TMP" > "$META_TMP/out" 2> "$META_TMP/err"
  fi
  status=$?
  if [[ $status -eq 0 && $(wc -l < "$META_TMP/out") -eq 2 ]] &&
     grep -q $'^SampleArunX\t' "$META_TMP/out" &&
     grep -q 'SampleA_batchA_runX_R1.fastq' "$META_TMP/out" &&
     grep -q 'SampleA_batchA_runX_R2.fastq' "$META_TMP/out" &&
     grep -q "Skipping file 'orphan.fastq.gz'" "$META_TMP/err"; then
    echo -e "$OK: metadata --pos 1 3 ($form) skips unrelated/short files"
    PASS=$((PASS+1))
  else
    echo -e "$FAIL: metadata --pos 1 3 ($form), status=$status: $(cat "$META_TMP/err")"
    ERRORS=$((ERRORS+1))
  fi
done

"$BIN" metadata "$META_TMP" > "$META_TMP/out" 2> "$META_TMP/err"
status=$?
if [[ $status -eq 0 && $(wc -l < "$META_TMP/out") -eq 2 ]] &&
   grep -q $'^SampleA\t' "$META_TMP/out"; then
  echo -e "$OK: metadata default --pos 1 remains compatible"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: metadata default --pos, status=$status: $(cat "$META_TMP/err")"
  ERRORS=$((ERRORS+1))
fi

for invalid in abc 0 -1 999999999999999999999999999999; do
  "$BIN" metadata "--pos=$invalid" "$META_TMP/no-such-directory" > "$META_TMP/out" 2> "$META_TMP/err"
  status=$?
  if [[ $status -ne 0 && ! -s "$META_TMP/out" ]] &&
     grep -q 'ERROR: --pos must contain positive integers' "$META_TMP/err" &&
     ! grep -q 'Traceback' "$META_TMP/err"; then
    echo -e "$OK: metadata rejects --pos=$invalid before scanning"
    PASS=$((PASS+1))
  else
    echo -e "$FAIL: metadata --pos=$invalid, status=$status: $(cat "$META_TMP/err")"
    ERRORS=$((ERRORS+1))
  fi
done

rm -r "$META_TMP"
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  (( ERRORS == 0 ))
fi
