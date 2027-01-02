#!/usr/bin/env bash
# The runner of `.omaplane` apps: build.sh OUT [blood's words instead of "build"]. A program of its own, no member of
# the repo's workspace, so that the desk builds and starts without it. It is built in a folder outside the repo, where
# the engine's files lie beside its sources (Blood reads no links).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath -m "$1")
blood=${OMAPLANE_BLOOD:-$HOME/.local/share/omaplane-blood}/blood/blood
engine=$("$here/fetch.sh")
# one folder for each checkout
stage=${engine%/*}/stage-$(printf %s "$here" | sha256sum | cut -c1-12)
mkdir -p "$stage/runner/vendor/lib" "$stage/launch/src"
cp -r "$here/package.blood" "$here/src" "$here/c" "$stage/runner/"
cp -r "$here/../launch/package.blood" "$stage/launch/"
cp "$here"/../launch/src/*.blood "$stage/launch/src/"
cp -r "$engine/include" "$stage/runner/vendor/"
ln -f "$engine/lib/libwasmtime.a" "$stage/runner/vendor/lib/libwasmtime.a"
printf 'Workspace {\n    members: ["runner", "launch"]\n    toolchain: "0.0.30"\n}\n' > "$stage/workspace.blood"
cd "$stage/runner"
if [ "$#" -gt 1 ]; then exec "$blood" "${@:2}"; fi
nice "$blood" build runner.main -o "$out"
strip "$out"
cp "$here/LICENSE-wasmtime" "$(dirname "$out")/"
