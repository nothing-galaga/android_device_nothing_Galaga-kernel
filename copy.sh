#!/bin/bash

set -e

info()  { echo -e "\033[1;32m[INFO]\033[0m $*"; }
warn()  { echo -e "\033[1;33m[WARN]\033[0m $*"; }
error() { echo -e "\033[1;31m[ERROR]\033[0m $*" >&2; }

# ────────────────────────────────────────────────────────────
# Validate input
# ────────────────────────────────────────────────────────────
[ $# -ne 1 ] && { error "Usage: $0 ROOT_DIR"; exit 1; }

ROOT_DIR="$1"

MODULES_DIR="${ROOT_DIR}/out/dist/kernel_device_modules-6.1/mgk_64_k61_customer_modules_install.user"

[ ! -d "$MODULES_DIR" ] && { error "Modules dir not found: $MODULES_DIR"; exit 1; }

# Strip tool
CLANG_VERSION="clang-r487747c"
STRIP_BIN="${ROOT_DIR}/prebuilts/clang/host/linux-x86/${CLANG_VERSION}/bin/llvm-strip"

[ ! -x "$STRIP_BIN" ] && { error "strip tool missing: $STRIP_BIN"; exit 1; }

# ────────────────────────────────────────────────────────────
# External modules (NOT in modules.load but required by init scripts)
# Add anything here:
# Example: init scripts load mtk_foo.ko and mtk_bar.ko but they are NOT in modules.load
# ────────────────────────────────────────────────────────────
EXTERNAL_SYSTEM_MODULES=(
)
EXTERNAL_VENDOR_MODULES=(
msync2_dms.ko
msync2_frd.ko
bt_drv_6878.ko
ccci_plat.ko
ccci.ko
gps_pwr.ko
gps_scp.ko
tui-common.ko
focaltech_tp.ko
ft3683g.ko
eph861.ko
)

EXTERNAL_RAMDISK_MODULES=(
)

EXTERNAL_RECOVERY_MODULES=(
)

# ────────────────────────────────────────────────────────────
# Directory mapping
# ────────────────────────────────────────────────────────────
TARGETS=(
    "system"
    "vendor"
    "vendor_ramdisk"
    "recovery"
)

LOAD_FILES=(
    "system/modules.load"
    "vendor/modules.load"
    "vendor_ramdisk/modules.load"
    "recovery/modules.load"
)

EXTERNAL_LISTS=(
    "EXTERNAL_SYSTEM_MODULES[@]"
    "EXTERNAL_VENDOR_MODULES[@]"
    "EXTERNAL_RAMDISK_MODULES[@]"
    "EXTERNAL_RECOVERY_MODULES[@]"
)

# Create dirs
for t in "${TARGETS[@]}"; do
    mkdir -p "$t"
done

# ────────────────────────────────────────────────────────────
# Helper to copy missing modules with warnings/errors
# ────────────────────────────────────────────────────────────
copy_module() {
    local module="$1"
    local target="$2"

    # module in modules.load is like:
    # mtk_camera.ko
    # but it may also contain path
    local filename=$(basename "$module")

    local src="${MODULES_DIR}/${filename}"

    if [[ -f "$src" ]]; then
        cp -v "$src" "$target/"
    else
        warn "Missing module: $filename (not in module folder)"
    fi
}

# ────────────────────────────────────────────────────────────
# Process each target
# ────────────────────────────────────────────────────────────
for i in "${!TARGETS[@]}"; do
    TARGET="${TARGETS[$i]}"
    LOAD_FILE="${LOAD_FILES[$i]}"
    EXTERNAL_VAR="${EXTERNAL_LISTS[$i]}"

    info "Processing ${TARGET}..."

    # Handle modules.load
    if [[ -f "$LOAD_FILE" ]]; then
        info "Reading $LOAD_FILE"
        while IFS= read -r module; do
            [[ -z "$module" ]] && continue
            copy_module "$module" "$TARGET"
        done < "$LOAD_FILE"
    else
        warn "modules.load missing: $LOAD_FILE"
    fi

    # Handle external modules
    EXTERNAL_MODULES=("${!EXTERNAL_VAR}")
    if (( ${#EXTERNAL_MODULES[@]} > 0 )); then
        info "Copying external modules → $TARGET"
        for m in "${EXTERNAL_MODULES[@]}"; do
            copy_module "$m" "$TARGET"
        done
    fi
done

# ────────────────────────────────────────────────────────────
# Strip symbols ONLY from copied modules
# ────────────────────────────────────────────────────────────
info "Stripping copied modules..."
find system vendor vendor_ramdisk recovery -type f -name "*.ko" -exec "$STRIP_BIN" --strip-debug {} +

info "✔ Extraction complete!"
