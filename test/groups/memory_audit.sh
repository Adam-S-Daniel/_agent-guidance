# shellcheck shell=bash
# The memory_audit group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_memory_audit array in run-tests.sh.

# The memory curation audit (docs/decisions/0026). Its unittest module owns
# temporary memory directories of invented notes and needs no shell fixtures.
# Each test counts as one PASS or FAIL here, and a module that discovers
# nothing fails, so a renamed test file cannot pass silently.
test_memory_audit() {
    echo ""
    echo "TEST: memory_audit.py (memory curation audit and promotion proposals)"
    local counts="$TEST_DIR/memory-audit-counts" ran failed
    python3 - "$SCRIPT_DIR" "$counts" <<'PY' || true
import pathlib
import sys
import unittest

suite = unittest.TestLoader().discover(sys.argv[1], pattern="test_memory_audit.py")
result = unittest.TextTestRunner(verbosity=2).run(suite)
bad = len(result.failures) + len(result.errors) + len(result.unexpectedSuccesses)
pathlib.Path(sys.argv[2]).write_text("%d %d\n" % (result.testsRun, bad), encoding="ascii")
PY
    if ! read -r ran failed < "$counts" 2>/dev/null; then
        fail "memory-audit: the unittest module did not report a count"
        return
    fi
    if (( ran == 0 )); then
        fail "memory-audit: test_memory_audit.py ran zero tests"
        return
    fi
    PASS=$((PASS + ran - failed))
    FAIL=$((FAIL + failed))
    (( failed == 0 )) && echo "  PASS: memory-audit: $ran unittest cases" || echo "  FAIL: memory-audit: $failed of $ran unittest cases"
}
