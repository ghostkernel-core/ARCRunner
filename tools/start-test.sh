#!/usr/bin/env bash
# Start test of the runner image. Runs inside the image, as the image's own user:
#   docker run --rm --network none -v "$PWD/tools/start-test.sh:/tmp/start-test.sh:ro" <image> bash /tmp/start-test.sh
# One line per check. All checks run; exit 1 if any of them failed.
set -uo pipefail

runner_home=/home/runner
toolcache=/opt/hostedtoolcache
browsers=/opt/ms-playwright
failed=0

pass() { echo "ok    $1: $2"; }
fail() {
  echo "FAIL  $1: expected $2; got $3"
  failed=$((failed + 1))
}

# check NAME EXPECTED PATTERN COMMAND...
# The command must exit 0 and print a line that matches PATTERN.
check() {
  local name="$1" expected="$2" pattern="$3" out rc line
  shift 3
  out="$(timeout 60 "$@" 2>&1)"
  rc=$?
  line="$(grep -E -m1 -- "$pattern" <<<"$out")"
  if [[ $rc -eq 0 && -n $line ]]; then
    pass "$name" "$line"
  else
    fail "$name" "$expected" "exit $rc: $(tail -n1 <<<"$out")"
  fi
}

# The pools start run.sh as this user; the job work folder is created under its home.
check "user" "runner (uid 1001)" '^1001 runner$' bash -c 'echo "$(id -u) $(id -un)"'
check "home and start folder" "$runner_home" "^$runner_home $runner_home\$" bash -c 'echo "$HOME $PWD"'
check "work folder" "a writable $runner_home/_work" '^writable$' \
  bash -c 'mkdir -p "$1/_work" && test -w "$1/_work" && echo writable' _ "$runner_home"
check "run.sh" "an executable $runner_home/run.sh" '^executable$' \
  bash -c 'test -x "$1" && echo executable' _ "$runner_home/run.sh"
check "tool cache setting" "RUNNER_TOOL_CACHE and AGENT_TOOLSDIRECTORY = $toolcache" "^$toolcache $toolcache\$" \
  bash -c 'echo "${RUNNER_TOOL_CACHE:-} ${AGENT_TOOLSDIRECTORY:-}"'
check "tool cache writable" "a writable $toolcache" '^writable$' \
  bash -c 'test -w "$1" && echo writable' _ "$toolcache"
check "sudo apt-get" "passwordless sudo for apt-get" '^apt [0-9]' sudo -n /usr/bin/apt-get --version
check "sudo for other commands" "a refusal" '^refused$' \
  bash -c 'if sudo -n /usr/bin/id >/dev/null 2>&1; then echo allowed; else echo refused; fi'

check "runner" "a version from bin/Runner.Listener" '^[0-9]+\.[0-9]+\.[0-9]+$' \
  "$runner_home/bin/Runner.Listener" --version
# JavaScript actions run on the runner's own Node.
check "runner externals node" "Node 24" '^v24\.' "$runner_home/externals/node24/bin/node" --version

check "docker client" "a Docker version" '^Docker version [0-9]' docker --version
check "buildx" "a buildx version" 'buildx v?[0-9]' docker buildx version

check "system python" "Python 3" '^Python 3\.' python3 --version
# setup-python and setup-node take a cached version only with the marker beside the x64 folder.
for minor in 3.11 3.12 3.13; do
  dir=""
  for candidate in "$toolcache/Python/$minor".*/x64; do
    [[ -f "$candidate.complete" ]] && dir="$candidate"
  done
  if [[ -z $dir ]]; then
    fail "tool cache python $minor" "$toolcache/Python/$minor.*/x64 with x64.complete" "none"
    continue
  fi
  check "tool cache python $minor" "Python $minor with ssl, sqlite3, ctypes" "^Python ${minor//./\\.}\\." \
    "$dir/bin/python3" -c 'import ssl, sqlite3, ctypes, platform; print("Python", platform.python_version())'
done

for major in 22 24; do
  dir=""
  for candidate in "$toolcache/node/$major".*/x64; do
    [[ -f "$candidate.complete" ]] && dir="$candidate"
  done
  if [[ -z $dir ]]; then
    fail "tool cache node $major" "$toolcache/node/$major.*/x64 with x64.complete" "none"
    continue
  fi
  check "tool cache node $major" "Node $major" "^v$major\\." "$dir/bin/node" --version
done

check "system node" "Node 24" '^v24\.' node --version
check "npm" "an npm version" '^[0-9]+\.[0-9]+\.[0-9]+' npm --version
check "gh" "a gh version" '^gh version [0-9]' gh --version
check "git" "a git version" '^git version [0-9]' git --version
check "git lfs" "a git-lfs version" '^git-lfs/[0-9]' git lfs version
check "jq" "a jq version" '^jq-[0-9]' jq --version
check "pwsh" "PowerShell 7" '^7\.' pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'
check "rclone" "an rclone version" '^rclone v[0-9]' rclone version
check "ripgrep" "a ripgrep version" '^ripgrep [0-9]' rg --version
check "eatmydata" "libeatmydata.so" '^present$' \
  bash -c 'test -f /usr/lib/x86_64-linux-gnu/libeatmydata.so && echo present'

# One headless page per baked browser build: Playwright's own choice first, then every
# headless shell in the shared folder (the npm release bakes its own revision).
page='
import sys
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    browser = p.chromium.launch(
        executable_path=sys.argv[1] or None,
        args=["--no-sandbox", "--disable-dev-shm-usage", "--disable-gpu"],
    )
    tab = browser.new_context().new_page()
    tab.set_content("<p>started</p>")
    print("page", tab.inner_text("p"))
    browser.close()
'
check "headless page" "a page in the baked Chromium" '^page started$' python3 -c "$page" ""
shells=0
for shell in "$browsers"/chromium_headless_shell-*/*/{headless_shell,chrome-headless-shell}; do
  [[ -f $shell ]] || continue
  shells=$((shells + 1))
  check "headless page ${shell#"$browsers"/}" "a page in this browser" '^page started$' python3 -c "$page" "$shell"
done
[[ $shells -gt 0 ]] || fail "baked headless shells" "$browsers/chromium_headless_shell-*" "none"

if [[ $failed -gt 0 ]]; then
  echo "start test FAILED: $failed check(s)"
  exit 1
fi
echo "start test passed"
