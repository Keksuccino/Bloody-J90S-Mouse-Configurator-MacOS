#!/bin/zsh
# Renders every UI scenario off-screen and fails if any window of the app reached the screen.
# Usage: Tools/screenshots.sh [language] [--dark]    e.g. Tools/screenshots.sh de --dark
# Output: build/screenshots[-<language>][-dark]/<scenario>.png
set -euo pipefail
root=${0:A:h:h}
app="$root/build/DerivedData/Build/Products/Debug/Mouse Configurator.app/Contents/MacOS/Mouse Configurator"
watcher="$root/build/tools/window-watch"

[[ -x $app ]] || { print -u2 "Build the app first (see TESTING_GUIDELINES.md)."; exit 1 }
# Compiled once and cached: an interpreted `swift` script starts too slowly to see the first window.
if [[ ! -x $watcher || $root/Tools/window-watch.swift -nt $watcher ]]; then
    mkdir -p ${watcher:h}
    swiftc -O -o $watcher $root/Tools/window-watch.swift
fi

language="" dark=()
for argument in "$@"; do
    if [[ $argument == --dark ]]; then dark=(--dark); else language=$argument; fi
done
output="$root/build/screenshots${language:+-$language}${dark:+-dark}"
languageArguments=()
[[ -n $language ]] && languageArguments=(-AppleLanguages "($language)")

"$app" --screenshot-dir "$output" $dark $languageArguments &
pid=$!
watchStatus=0
$watcher $pid || watchStatus=$?
wait $pid
print "Screenshots in $output"
exit $watchStatus
