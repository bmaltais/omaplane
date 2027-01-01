#!/usr/bin/env bash
# The engine: Wasmtime's official C API release, the LTS line, pinned by version and SHA-256, unpacked into a cache
# folder outside the repo. Nothing is installed. Prints the folder of the release. Its licence (Apache-2.0 with LLVM
# exception) is LICENSE-wasmtime, which is shipped beside the program.
set -euo pipefail
name=wasmtime-v48.0.12-x86_64-linux-c-api
sum=90dc896b79480ac4725cad43cb2a3b9173eaf7501e3bdae919dc1c285723455c
cache=${OMAPLANE_WASMTIME:-${XDG_CACHE_HOME:-$HOME/.cache}/omaplane-wasmtime}
mkdir -p "$cache"
if [ ! -f "$cache/$name/lib/libwasmtime.a" ]; then
    # unpacked in a new folder, moved to its place in one step
    new=$(mktemp -d "$cache/new.XXXXXX")
    curl -fsSL --max-time 300 -o "$new/$name.tar.xz" "https://github.com/bytecodealliance/wasmtime/releases/download/v48.0.12/$name.tar.xz"
    echo "$sum  $new/$name.tar.xz" | sha256sum -c - >/dev/null
    tar -xJf "$new/$name.tar.xz" -C "$new"
    mv -T "$new/$name" "$cache/$name"
    rm "${new:?}/$name.tar.xz"
    rmdir "$new"
fi
echo "$cache/$name"
