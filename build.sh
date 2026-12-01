#!/usr/bin/env bash
# Build fcitx5 on this Kan-Linux host: configure + compile only, NO install.
#
# Strategy: probe host dependencies and disable features whose deps are
# missing (X11 needs xcbimdkit, enchant is optional). Use the in-tree
# third_party/yoga and the plasma wayland XML bundled under
# src/lib/fcitx-wayland (USE_SYSTEM_PLASMA_WAYLAND_PROTOCOLS=Off).
set -euo pipefail

cd "$(dirname "$0")"

BUILD_DIR="${BUILD_DIR:-build}"
JOBS="${JOBS:-$(nproc)}"

log() { printf '[build.sh] %s\n' "$*"; }
die() { printf '[build.sh] error: %s\n' "$*" >&2; exit 1; }

# third_party/yoga is a git submodule and is empty in fresh checkouts.
# Prefer the vendored tree from the local "kan" branch (works offline),
# fall back to git submodule init (needs network).
ensure_yoga() {
    if [[ -f third_party/yoga/cmake/project-defaults.cmake ]]; then
        log "third_party/yoga already populated"
        return
    fi
    if git cat-file -e kan:third_party/yoga/CMakeLists.txt 2>/dev/null; then
        log "populating third_party/yoga from vendored 'kan' branch tree"
        git archive kan third_party/yoga | tar -x
    else
        log "no vendored yoga found, trying git submodule update --init"
        git submodule update --init third_party/yoga
    fi
    [[ -f third_party/yoga/cmake/project-defaults.cmake ]] ||
        die "third_party/yoga is incomplete (missing cmake/project-defaults.cmake)"
}

CMAKE_OPTS=(
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_PREFIX=/usr
    -G Ninja
)

if pkg-config --exists xcbimdkit; then
    log "xcbimdkit found: keeping X11 support"
else
    log "xcbimdkit NOT found: -DENABLE_X11=Off"
    CMAKE_OPTS+=(-DENABLE_X11=Off)
fi

if pkg-config --exists enchant-2 || pkg-config --exists enchant; then
    log "enchant found: keeping spell prediction"
else
    log "enchant NOT found: -DENABLE_ENCHANT=Off"
    CMAKE_OPTS+=(-DENABLE_ENCHANT=Off)
fi

# System PlasmaWaylandProtocols is absent; the XML is bundled in-tree.
CMAKE_OPTS+=(-DUSE_SYSTEM_PLASMA_WAYLAND_PROTOCOLS=Off)
# Use third_party/yoga instead of a system yoga package.
CMAKE_OPTS+=(-DUSE_SYSTEM_YOGA=Off)
# Keep the build lean: skip tests and testing addons.
CMAKE_OPTS+=(-DENABLE_TEST=Off -DENABLE_TESTING_ADDONS=Off)

ensure_yoga

log "configure: cmake -B ${BUILD_DIR} ${CMAKE_OPTS[*]}"
cmake -B "$BUILD_DIR" "${CMAKE_OPTS[@]}"

log "compile: cmake --build ${BUILD_DIR} -j ${JOBS}"
cmake --build "$BUILD_DIR" -j "$JOBS"

log "done (compile only, nothing installed). artifacts in ${BUILD_DIR}/"
