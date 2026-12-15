# shellcheck shell=bash
# The guidance_record group's tests, sourced by test/run-tests.sh, which owns the
# fixtures, helpers and globals they use. Split out of run-tests.sh by
# scripts/split-run-tests.py (#757 H9); the group's run order is its
# GROUP_guidance_record array in run-tests.sh.

# The guidance-load-record Stop hook's own unit tests, counted as the lane
# module above is: unittest's real count goes into PASS, so a module that
# discovers nothing cannot pass, and under CI a skipped case is a failure
# rather than a quiet gap.
test_guidance_load_record() {
    echo ""
    echo "=== Test: guidance-load-record.sh unit tests ==="
    local count_file="$TEST_DIR/guidance-load-record-count" rc=0 passed=0 skipped=0
    python3 - "$SCRIPT_DIR" "$count_file" <<'PY' || rc=$?
import pathlib
import sys
import unittest

suite = unittest.TestLoader().discover(sys.argv[1], pattern="test_guidance_load_record.py")
result = unittest.TextTestRunner(verbosity=2).run(suite)
passed = result.testsRun - len(result.skipped) - len(result.expectedFailures)
pathlib.Path(sys.argv[2]).write_text(f"{passed} {len(result.skipped)}\n", encoding="ascii")
sys.exit(0 if result.wasSuccessful() else 1)
PY
    if [[ -s "$count_file" ]]; then read -r passed skipped < "$count_file"; fi
    if [[ $rc -ne 0 ]]; then
        fail "guidance-load-record: unit tests failed (exit $rc)"
    elif (( passed == 0 )); then
        fail "guidance-load-record: test/test_guidance_load_record.py ran zero tests"
    elif [[ "${CI:-}" == true ]] && (( skipped > 0 )); then
        fail "guidance-load-record: $skipped unit test(s) skipped under CI"
    else
        PASS=$((PASS + passed))
        echo "  guidance-load-record: $passed unit test(s) passed, $skipped skipped"
    fi
}

# ADR 0043: this repo keeps the hook script (its tests run it) but, like every
# consumer, no longer registers it; the owner's plugin runs the Stop hook.
test_self_hosted_guidance_record() {
    echo ""
    echo "=== Test: this repo keeps the guidance-load-record hook but does not register it ==="
    local reg
    reg=$(BOOTSTRAP_HOOK_EVENT="Stop" BOOTSTRAP_HOOK_BASENAME="guidance-load-record.sh" \
          BOOTSTRAP_HOOK_MATCHER="*" \
          "$REPO_ROOT/scripts/bootstrap-status.sh" "$REPO_ROOT/.claude/settings.json")
    if [[ "$reg" == "no-entry" ]]; then
        pass "self guidance-load-record: not registered on Stop in this repo's settings.json"
    else
        fail "self guidance-load-record: not registered on Stop in this repo's settings.json — got $reg"
    fi
    if [[ -x "$REPO_ROOT/$GREC_REL_PATH_T" ]] && ! grep -q $'\r' "$REPO_ROOT/$GREC_REL_PATH_T"; then
        pass "self guidance-load-record: the hook is executable and LF"
    else
        fail "self guidance-load-record: the hook is executable and LF"
    fi
}
