#!/usr/bin/env bash
# Only run on a disposable hosted desktop with its own settings and tray.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && -n ${RUNNER_TEMP:-} ]]
cd "$(dirname "$0")/.."
if [[ $(uname -s) == Linux ]]; then
  runner=build/linux/x64/release/bundle/cedarflake_shizuku
  export LIBGL_ALWAYS_SOFTWARE=1
  export SHIZUKU_DATA_DIRECTORY="$RUNNER_TEMP/shizuku-launch-$$"
else
  runner=build/macos/Build/Products/Release/Shizuku.app/Contents/MacOS/Shizuku
  export SHIZUKU_DATA_DIRECTORY="$HOME/Library/Containers/dev.cedarflake.shizuku/Data/Library/Caches/shizuku-launch-$$"
fi
[[ ! -e "$SHIZUKU_DATA_DIRECTORY" ]]
"$runner" >"$RUNNER_TEMP/shizuku-launch.log" 2>&1 &
app=$!
finish() {
  kill "$app" 2>/dev/null || true
  wait "$app" || true
  tail -n 25 "$RUNNER_TEMP/shizuku-launch.log"
}
trap finish EXIT
for ((i=0; i<60; i++)); do
  kill -0 "$app"
  if [[ -s "$SHIZUKU_DATA_DIRECTORY/library.sqlite" ]]; then
    sleep 2
    kill -0 "$app"
    if grep -E 'Unhandled Exception|MissingPluginException|Failed to start' "$RUNNER_TEMP/shizuku-launch.log"; then
      exit 1
    fi
    exit 0
  fi
  sleep 0.5
done
echo "The release did not create its isolated catalog." >&2
exit 1
