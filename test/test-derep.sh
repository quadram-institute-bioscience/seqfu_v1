#!/bin/bash
# Sourced by mini.sh; also usable directly after building bin/seqfu.
if [[ -z ${BIN:-} ]]; then
  DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null && pwd )"
  BIN="$DIR/../bin/seqfu"
  OK=OK
  FAIL=FAIL
  PASS=0
  ERRORS=0
fi

TMP_DEREP=$(mktemp -d)
cat > "$TMP_DEREP/reads.fa" <<'EOF'
>a1
ACGT
>a2
ACGT
>a3
ACGT
>g1
GG
>g2
GG
>t1
T
EOF

if "$BIN" derep --min-size 3 --json "$TMP_DEREP/meta.json" "$TMP_DEREP/reads.fa" > "$TMP_DEREP/out.fa" 2> "$TMP_DEREP/err" &&
   [[ $(cat "$TMP_DEREP/out.fa") == $'>seq.1;size=3\nACGT' ]] &&
   grep -q 'Skipped 2 clusters' "$TMP_DEREP/err" &&
   python3 - "$TMP_DEREP/meta.json" "$TMP_DEREP/reads.fa" <<'PY'
import hashlib
import json
import sys

with open(sys.argv[1]) as handle:
    actual = json.load(handle)
expected = {
    hashlib.md5(sequence.encode()).hexdigest(): {sys.argv[2]: names}
    for sequence, names in (("ACGT", ["a1", "a2", "a3"]),
                            ("GG", ["g1", "g2"]), ("T", ["t1"]))
}
assert actual == expected, (actual, expected)
PY
then
  echo -e "$OK: Dereplicate writes complete JSON after skipping clusters"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: Dereplicate lost JSON or emitted incorrect clusters"
  ERRORS=$((ERRORS+1))
fi

if "$BIN" derep --min-size 4 --json "$TMP_DEREP/none.json" "$TMP_DEREP/reads.fa" > "$TMP_DEREP/out.fa" 2> "$TMP_DEREP/err" &&
   [[ ! -s "$TMP_DEREP/out.fa" ]] &&
   grep -q 'Skipped 3 clusters' "$TMP_DEREP/err" &&
   python3 - "$TMP_DEREP/none.json" <<'PY'
import json
import sys

with open(sys.argv[1]) as handle:
    assert len(json.load(handle)) == 3
PY
then
  echo -e "$OK: Dereplicate writes JSON when no clusters pass"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: Dereplicate lost JSON when all clusters were skipped"
  ERRORS=$((ERRORS+1))
fi

if [[ $("$BIN" derep --min-length 3 --max-length 4 "$TMP_DEREP/reads.fa") == $'>seq.1;size=3\nACGT' ]] &&
   [[ $("$BIN" derep --min-length 5 "$TMP_DEREP/reads.fa") == '' ]] &&
   [[ $("$BIN" derep --max-length 2 "$TMP_DEREP/reads.fa") == $'>seq.1;size=2\nGG\n>seq.2;size=1\nT' ]]; then
  echo -e "$OK: Dereplicate length limits"
  PASS=$((PASS+1))
else
  echo -e "$FAIL: Dereplicate length limits"
  ERRORS=$((ERRORS+1))
fi

for option in --min-length --max-length --min-size; do
  for value in bogus -1; do
    if "$BIN" derep "$option" "$value" "$TMP_DEREP/missing.fa" > "$TMP_DEREP/out.fa" 2> "$TMP_DEREP/err"; then
      echo -e "$FAIL: Dereplicate accepted $option $value"
      ERRORS=$((ERRORS+1))
    elif [[ ! -s "$TMP_DEREP/out.fa" ]] &&
         grep -q "ERROR: $option must be a non-negative integer" "$TMP_DEREP/err" &&
         ! grep -q 'Traceback' "$TMP_DEREP/err"; then
      echo -e "$OK: Dereplicate rejects $option $value before opening input"
      PASS=$((PASS+1))
    else
      echo -e "$FAIL: Dereplicate did not report $option $value cleanly at startup"
      ERRORS=$((ERRORS+1))
    fi
  done
done

rm -rf "$TMP_DEREP"
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  (( ERRORS == 0 ))
fi
