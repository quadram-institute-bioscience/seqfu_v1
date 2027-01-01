#!/bin/bash
# Sourced by mini.sh; run directly with BIN set to a built seqfu binary.
if [[ -z ${BIN:-} ]]; then
  DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
  BIN="$DIR/../bin/seqfu"
fi
OK=${OK:-OK}
FAIL=${FAIL:-FAIL}
PASS=${PASS:-0}
ERRORS=${ERRORS:-0}

CAT_TMP=$(mktemp -d)
printf '>r1\nACGT\n' > "$CAT_TMP/reads.fa"
printf '@q1\nACGT\n+\nIIII\n' > "$CAT_TMP/reads.fq"

"$BIN" cat --fastq-qual invalid "$CAT_TMP/missing.fa" > "$CAT_TMP/out" 2> "$CAT_TMP/err"
status=$?
if [[ $status -ne 0 && ! -s "$CAT_TMP/out" ]] &&
   grep -q 'unexpected parameter value' "$CAT_TMP/err" &&
   ! grep -q 'Traceback' "$CAT_TMP/err"; then
  echo -e "$OK: cat rejects invalid --fastq-qual before reading input"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: cat --fastq-qual invalid: status=$status: $(cat "$CAT_TMP/err")"
  ERRORS=$((ERRORS+1))
fi

"$BIN" cat --report "$CAT_TMP/missing/report.tsv" "$CAT_TMP/reads.fa" > "$CAT_TMP/out" 2> "$CAT_TMP/err"
status=$?
if [[ $status -ne 0 && $(cat "$CAT_TMP/out") == $'>r1\nACGT' ]] &&
   grep -q 'ERROR: Unable to write rename report to' "$CAT_TMP/err" &&
   grep -q "$CAT_TMP/missing/report.tsv" "$CAT_TMP/err" &&
   ! grep -q 'KeyError\|Traceback' "$CAT_TMP/err"; then
  echo -e "$OK: cat reports failed rename-report write without corrupting FASTX output"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: cat failed rename-report write: status=$status: $(cat "$CAT_TMP/err")"
  ERRORS=$((ERRORS+1))
fi

if "$BIN" cat --report "$CAT_TMP/report.tsv" "$CAT_TMP/reads.fa" > "$CAT_TMP/out" &&
   [[ $(cat "$CAT_TMP/report.tsv") == $'r1\tr1' ]] &&
   [[ $(cat "$CAT_TMP/out") == $'>r1\nACGT' ]]; then
  echo -e "$OK: cat writes rename report on success"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: cat did not write rename report on success"
  ERRORS=$((ERRORS+1))
fi

# A FASTA record after a FASTQ record requires --fasta or --fastq.
"$BIN" cat "$CAT_TMP/reads.fq" "$CAT_TMP/reads.fa" > "$CAT_TMP/out" 2> "$CAT_TMP/err"
status=$?
if [[ $status -ne 0 && $(grep -c '^@' "$CAT_TMP/out") -eq 1 ]] &&
   grep -q 'found a record without quality' "$CAT_TMP/err" &&
   ! grep -q 'Traceback' "$CAT_TMP/err"; then
  echo -e "$OK: cat returns cleanly when input changes from FASTQ to FASTA"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: cat mixed FASTQ/FASTA: status=$status: $(cat "$CAT_TMP/err")"
  ERRORS=$((ERRORS+1))
fi

cp "$CAT_TMP/reads.fa" "$CAT_TMP/first.one.fa"
cp "$CAT_TMP/reads.fa" "$CAT_TMP/second"
"$BIN" cat --basename --part 2 "$CAT_TMP/first.one.fa" "$CAT_TMP/second" > "$CAT_TMP/out" 2> "$CAT_TMP/err"
status=$?
if [[ $status -ne 0 && $(grep -c '^>' "$CAT_TMP/out") -eq 1 ]] &&
   grep -q -- '--part 2 is out of range' "$CAT_TMP/err" &&
   ! grep -q 'Traceback' "$CAT_TMP/err"; then
  echo -e "$OK: cat returns cleanly on basename part error in a later file"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: cat basename part error: status=$status: $(cat "$CAT_TMP/err")"
  ERRORS=$((ERRORS+1))
fi

rm -r "$CAT_TMP"
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  (( ERRORS == 0 ))
fi
