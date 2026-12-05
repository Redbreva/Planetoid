#!/bin/sh
# Runs the Swift tests, building outside iCloud Drive in ~/Developer/Builds/Planetoid/.build.
cd "$(dirname "$0")" || exit 1
exec swift test --scratch-path "${PLANETOID_BUILD_DIR:-$HOME/Developer/Builds/Planetoid}/.build" "$@"
