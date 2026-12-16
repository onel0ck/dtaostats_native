#!/bin/sh
# Check out the two dependencies this tool builds with a patch, at their pinned commits,
# and apply the patches in patches/ (DESIGN.md, "Patched dependencies"):
#
#   vendor/subtensor     subtensor release (the runtime); patches/pallet-subtensor-step.patch
#                        adds the forecast's time step: block emission, price moving
#                        averages and Null epoch cap of a block standing for K (1 = unchanged)
#                        patches/runtime-spec-in-force.patch: the spec version and
#                        metadata hash the runtime answers with can be set (a newer
#                        release followed with this code; unset = its own)
#   vendor/safe-bigmath  the swap's fixed-point pow; patches/safe-bigmath-ln2-cache.patch
#                        computes ln 2 once per precision and memoizes results (bit-identical)
#
# .cargo/config.toml points cargo at these directories ([patch] ... path = "vendor/...").
# Run before any cargo command; the Dockerfile and `docker compose run test` do. Needs git
# and github.com. Idempotent: a checkout that is already at the commit with the patch is
# kept. scripts/bump_subtensor.py rewrites the subtensor pin.
set -eu

# --- pins (SUBTENSOR_* written by scripts/bump_subtensor.py) ---
SUBTENSOR_URL=https://github.com/opentensor/subtensor
SUBTENSOR_TAG=v507
SUBTENSOR_COMMIT=c105acbefb108ef76170fcffeedd01a676ae2b40
SAFE_BIGMATH_URL=https://github.com/sam0x17/safe-bigmath
SAFE_BIGMATH_COMMIT=c37eadb7bfafea2ba4d5bf23d58beb4fcd12825b

ROOT=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$ROOT/vendor"

checkout() { # name url commit patch...
    dir="$ROOT/vendor/$1" name=$1 url=$2 commit=$3
    shift 3
    want="$commit $(cd "$ROOT/patches" && cat "$@" | sha256sum | cut -d' ' -f1)"
    if [ -f "$dir/.dtaostats-vendored" ] && [ "$(cat "$dir/.dtaostats-vendored")" = "$want" ]; then
        echo "vendor/$name: $commit with $* (unchanged)"
        return
    fi
    rm -rf "$dir"
    git init -q "$dir"
    git -C "$dir" fetch -q --depth 1 "$url" "$commit"
    git -C "$dir" -c advice.detachedHead=false checkout -q FETCH_HEAD
    [ "$(git -C "$dir" rev-parse HEAD)" = "$commit" ] || { echo "vendor/$name: fetched the wrong commit" >&2; exit 1; }
    for patch in "$@"; do git -C "$dir" apply "$ROOT/patches/$patch"; done
    rm -rf "$dir/.git"
    echo "$want" > "$dir/.dtaostats-vendored"
    echo "vendor/$name: $commit with $*"
}

checkout subtensor "$SUBTENSOR_URL" "$SUBTENSOR_COMMIT" pallet-subtensor-step.patch runtime-spec-in-force.patch
checkout safe-bigmath "$SAFE_BIGMATH_URL" "$SAFE_BIGMATH_COMMIT" safe-bigmath-ln2-cache.patch
