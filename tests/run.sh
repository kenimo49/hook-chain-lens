#!/usr/bin/env bash
# Smoke test — runs list/doctor against the bundled fixtures and checks a few
# assertions. Not a real test framework, just a portability sanity check.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HCL="$HERE/../bin/hook-chain-lens"
FIX="$HERE/fixtures"

# Substitute FIXTURE_ROOT placeholder in installed_plugins.json into a temp file
TMP_INSTALLED="$(mktemp)"
trap 'rm -f "$TMP_INSTALLED" /tmp/hcl-fixture-hello.sh' EXIT
sed "s|FIXTURE_ROOT|$FIX|g" "$FIX/installed_plugins.json" > "$TMP_INSTALLED"

# Materialize the user-settings fixture's referenced script
cat > /tmp/hcl-fixture-hello.sh <<'EOF'
#!/usr/bin/env bash
echo "hi"
EOF
chmod +x /tmp/hcl-fixture-hello.sh

export HCL_USER_SETTINGS="$FIX/user-settings.json"
export HCL_INSTALLED="$TMP_INSTALLED"
export NO_COLOR=1

pass() { printf 'PASS %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1" >&2; exit 1; }

out="$("$HCL" list --cwd /tmp 2>&1)"
grep -q '^SessionStart:' <<< "$out" || fail "list: SessionStart section missing"
grep -q '3. \[plugin:buggyplugin\]' <<< "$out" || fail "list: buggyplugin handler missing"
pass "list groups SessionStart across scopes"

out="$("$HCL" doctor --cwd /tmp 2>&1 || true)"
grep -q '\[W3\] command file not found' <<< "$out" || fail "doctor: W3 missing"
grep -q '\[W6\] unknown event' <<< "$out" || fail "doctor: W6 missing"
grep -q '\[W7\] dead matcher' <<< "$out" || fail "doctor: W7 missing"
grep -q '\[W2\]' <<< "$out" || fail "doctor: W2 missing"
grep -q '\[I1\] timeout very high' <<< "$out" || fail "doctor: I1 missing"
pass "doctor emits W2/W3/W6/W7/I1"

out="$("$HCL" list --cwd /tmp --json 2>&1)"
echo "$out" | jq -e '. | length >= 4' > /dev/null || fail "json: expected >=4 records"
pass "json output parseable"

"$HCL" --version | grep -q '^hook-chain-lens 0' || fail "--version format"
pass "--version"

printf '\nAll smoke tests passed.\n'
