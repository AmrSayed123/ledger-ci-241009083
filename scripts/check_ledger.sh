#!/usr/bin/env bash

failures=0

check_structure() {
  echo "=== Phase 1: Structure Check ==="
  local dirs=("batches" "scripts" "tests/sample_batches")
  for d in "${dirs[@]}"; do
    if [[ ! -d "$d" ]]; then
      echo "[FAIL] Missing directory: $d" >&2
      (( failures++ ))
    else
      echo "[PASS] Directory exists: $d"
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "[FAIL] Missing file: tests/expected_output.txt" >&2
    (( failures++ ))
  else
    echo "[PASS] File exists: tests/expected_output.txt"
  fi
}

check_scripts() {
  echo "=== Phase 2: Script Hygiene & Syntax Check ==="
  local script shebang
  for script in scripts/*.sh; do
    shebang=$(head -n 1 "$script")
    shebang="${shebang%$'\r'}"
    if [[ "$shebang" != "#!/usr/bin/env bash" && "$shebang" != "#!/bin/bash" ]]; then
      echo "[FAIL] Invalid shebang in $script: $shebang" >&2
      (( failures++ ))
    else
      echo "[PASS] Valid shebang in $script"
    fi

    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Script is not executable: $script" >&2
      (( failures++ ))
    else
      echo "[PASS] Script is executable: $script"
    fi

    if ! bash -n "$script"; then
      echo "[FAIL] Syntax error in $script" >&2
      (( failures++ ))
    else
      echo "[PASS] Syntax OK: $script"
    fi
  done
}

check_secrets() {
  echo "=== Phase 3: Secret Scan ==="
  if grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/; then
    echo "[FAIL] Secret pattern detected in batches/ or scripts/" >&2
    (( failures++ ))
  else
    echo "[PASS] No leaked secrets found"
  fi
}

check_batches() {
  echo "=== Phase 4: CSV Schema Validation ==="
  local csv line_num tx_id category status amount extra
  for csv in batches/*.csv; do
    if [[ ! -s "$csv" ]]; then
      echo "[FAIL] CSV file is empty or missing: $csv" >&2
      (( failures++ ))
      continue
    fi

    line_num=0
    while IFS=, read -r tx_id category status amount extra; do
      (( line_num++ ))
      amount="${amount%$'\r'}"
      extra="${extra%$'\r'}"

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] $csv:$line_num invalid column count" >&2
        (( failures++ ))
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $csv:$line_num invalid status '$status'" >&2
        (( failures++ ))
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $csv:$line_num invalid amount '$amount'" >&2
        (( failures++ ))
      fi
    done < "$csv"
    echo "[PASS] Validated $csv"
  done
}

check_functional_test() {
  echo "=== Phase 5: Automated Functional Test ==="
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[PASS] Functional test matches expected_output.txt"
  else
    echo "[FAIL] Functional test output mismatch" >&2
    (( failures++ ))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
