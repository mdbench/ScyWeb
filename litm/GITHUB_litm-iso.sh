#!/usr/bin/env bash
# ==============================================================================
# litm/GITHUB_litm-iso.sh
# GitHub Actions-only builder for a minimal Debian Bookworm Live ISO (amd64)
# with exact GRUB entries: "LITM" and "EEVDF".
# ==============================================================================
set -euo pipefail

if [[ "${GITHUB_ACTIONS:-}" != "true" && -z "${GITHUB_RUN_ID:-}" ]]; then
  echo "Error: GITHUB_litm-iso.sh is restricted to GitHub Actions runners." >&2
  exit 1
fi

if [[ "$EUID" -ne 0 ]]; then
  echo "Error: run with sudo GITHUB_ACTIONS=true GITHUB_WORKSPACE=\"\$GITHUB_WORKSPACE\" bash litm/GITHUB_litm-iso.sh" >&2
  exit 1
fi

REPO_ROOT="${GITHUB_WORKSPACE:-$(pwd)}"
DTG="${LITM_DTG:-$(date -u +"%Y%m%d-%H%M%SZ")}"
DISTRO_NAME="Debian-MZMO-Kernel"
ISO_OUT="${LITM_ISO_OUT:-${REPO_ROOT}/litm-debian-iso-${DTG}.iso}"
BUILD_DIR="${LITM_BUILD_DIR:-/tmp/debian_mzmo_build}"
CHROOT_DIR="${BUILD_DIR}/chroot"
ISO_DIR="${BUILD_DIR}/iso"

DISTRO_SRC="${REPO_ROOT}/litm/DISTRO_mzmo_sched.sh"
UPDATER_SRC="${REPO_ROOT}/litm/UPDATER_mzmo_sched.sh"

[[ -f "$UPDATER_SRC" ]] || { echo "Missing required script: $UPDATER_SRC" >&2; exit 1; }

log() { echo "::group::[GITHUB-LITM-ISO] $*"; }
endlog() { echo "::endgroup::"; }

cleanup() {
  for mp in dev/pts dev proc sys; do
    umount -lf "${CHROOT_DIR}/${mp}" 2>/dev/null || true
  done
}
trap cleanup EXIT

log "Checking runner disk space and installing ISO prerequisites"
df -h
apt-get update -qq
apt-get install -y --no-install-recommends \
  debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin mtools dosfstools
endlog

rm -rf "$BUILD_DIR"
mkdir -p "$CHROOT_DIR" "$ISO_DIR/live" "$ISO_DIR/boot/grub"

log "Bootstrapping minimal Debian Bookworm rootfs"
debootstrap --arch=amd64 --variant=minbase bookworm "$CHROOT_DIR" http://deb.debian.org/debian/

mount --bind /dev "$CHROOT_DIR/dev"
mount --bind /dev/pts "$CHROOT_DIR/dev/pts"
mount -t proc proc "$CHROOT_DIR/proc"
mount -t sysfs sysfs "$CHROOT_DIR/sys"
endlog

log "Staging UPDATER_mzmo_sched.sh, BPF prototype patch, and /usr/local/bin/litm-diag"
mkdir -p "$CHROOT_DIR/opt/mzmo-sched-ext" "$CHROOT_DIR/usr/local/bin" "$CHROOT_DIR/etc/litm"
cp "$UPDATER_SRC" "$CHROOT_DIR/opt/mzmo-sched-ext/UPDATER_mzmo_sched.sh"
chmod +x "$CHROOT_DIR/opt/mzmo-sched-ext/UPDATER_mzmo_sched.sh"

patch_bpf_ksym() {
  local target="$1"
  [[ -f "$target" ]] || return 0
  python3 - "$target" << 'PY'
import re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8", errors="replace").read()
updated = re.sub(
    r"extern\s+void\s+scx_bpf_create_dsq\s*\(\s*__u64\s+dsq_id\s*,\s*__s32\s+node\s*\)\s*__ksym\s*;",
    "extern __s32 scx_bpf_create_dsq(__u64 dsq_id, __s32 node) __ksym __weak;",
    text,
)
if updated != text:
    with open(path, "w", encoding="utf-8") as f:
        f.write(updated)
PY
}

patch_bpf_ksym "$CHROOT_DIR/opt/mzmo-sched-ext/UPDATER_mzmo_sched.sh"

if [[ -f "$DISTRO_SRC" ]]; then
  cp "$DISTRO_SRC" "$CHROOT_DIR/opt/mzmo-sched-ext/DISTRO_mzmo_sched.sh"
  patch_bpf_ksym "$CHROOT_DIR/opt/mzmo-sched-ext/DISTRO_mzmo_sched.sh"
  python3 - "$CHROOT_DIR/opt/mzmo-sched-ext/DISTRO_mzmo_sched.sh" "$CHROOT_DIR/opt/mzmo-sched-ext/build_mzmo_local.sh" << 'PY'
import re, sys
src, dst = sys.argv[1], sys.argv[2]
txt = open(src, encoding="utf-8", errors="replace").read()
m = re.search(r"cat << 'INNER_BUILD' > \"\$WORKDIR/build_mzmo_local\.sh\"\n(.*?)\nINNER_BUILD", txt, re.S)
if m:
    with open(dst, "w", encoding="utf-8") as out:
        out.write(m.group(1) + "\n")
PY
  if [[ -s "$CHROOT_DIR/opt/mzmo-sched-ext/build_mzmo_local.sh" ]]; then
    chmod +x "$CHROOT_DIR/opt/mzmo-sched-ext/build_mzmo_local.sh"
  fi
fi

cat << 'MODE_HOOK' > "$CHROOT_DIR/usr/local/bin/litm-boot-mode"
#!/usr/bin/env bash
set -euo pipefail

CMDLINE="$(cat /proc/cmdline)"
MODE="eevdf"
if [[ "$CMDLINE" == *"litm.sched=litm"* ]]; then
  MODE="litm"
elif [[ "$CMDLINE" == *"litm.sched=eevdf"* ]]; then
  MODE="eevdf"
fi

mkdir -p /etc/litm
echo "$MODE" > /etc/litm/boot_mode
STATUS_FILE="/etc/litm/mode_status"

if [[ "$MODE" == "eevdf" ]]; then
  pkill -x -TERM mzmo_ecc_ctrl 2>/dev/null || true
  rm -f /dev/shm/mzmo_ecc_shm_v1 2>/dev/null || true
  sysctl -q -w kernel.sched_autogroup_enabled=1 2>/dev/null || true
  sysctl -q -w kernel.sched_migration_cost_ns=500000 2>/dev/null || true
  echo "OK: baseline EEVDF enforced (sched_ext controller stopped)" > "$STATUS_FILE"
  exit 0
fi

sysctl -q -w kernel.sched_autogroup_enabled=0 2>/dev/null || true
sysctl -q -w kernel.sched_migration_cost_ns=50000 2>/dev/null || true

if [[ ! -x /opt/mzmo-sched-ext/mzmo_ecc_ctrl ]] && [[ -r /sys/kernel/btf/vmlinux ]] && [[ -d /sys/kernel/sched_ext ]]; then
  /opt/mzmo-sched-ext/UPDATER_mzmo_sched.sh build > /var/log/litm-build.log 2>&1 || true
fi

if [[ -x /opt/mzmo-sched-ext/mzmo_ecc_ctrl ]] && [[ -d /sys/kernel/sched_ext ]]; then
  echo "ATTACHING: mzmo_ecc_ctrl" > "$STATUS_FILE"
  exec /opt/mzmo-sched-ext/mzmo_ecc_ctrl --twist 3 --skip-us 140
fi

echo "DEGRADED: /sys/kernel/sched_ext missing or mzmo_ecc_ctrl not built; stock kernel active" > "$STATUS_FILE"
sleep infinity
MODE_HOOK
chmod +x "$CHROOT_DIR/usr/local/bin/litm-boot-mode"

cat << 'DIAG' > "$CHROOT_DIR/usr/local/bin/litm-diag"
#!/usr/bin/env bash
set -euo pipefail

CMDLINE="$(cat /proc/cmdline)"
MODE="$(cat /etc/litm/boot_mode 2>/dev/null || echo "")"
if [[ "$CMDLINE" == *"litm.sched=litm"* ]]; then
  MODE="litm"
elif [[ "$CMDLINE" == *"litm.sched=eevdf"* ]]; then
  MODE="eevdf"
fi
[[ -n "$MODE" ]] || MODE="eevdf"

if [[ "$MODE" == "litm" ]]; then
  OUT_FILE="/litm.log.md"
  LABEL="LITM"
  BENCH_FLAG="1"
else
  OUT_FILE="/eevdf.log.md"
  LABEL="EEVDF"
  BENCH_FLAG="0"
fi

BENCH="/opt/mzmo-sched-ext/mzmo_ab_bench"
NOW_UTC="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
WARNINGS=()
SCX_PRESENT="no"
[[ -d /sys/kernel/sched_ext ]] && SCX_PRESENT="yes"

if [[ "$MODE" == "eevdf" ]]; then
  pkill -x -TERM mzmo_ecc_ctrl 2>/dev/null || true
  rm -f /dev/shm/mzmo_ecc_shm_v1 2>/dev/null || true
  if pgrep -x mzmo_ecc_ctrl >/dev/null 2>&1; then
    WARNINGS+=("mzmo_ecc_ctrl still running during EEVDF test")
  fi
else
  if [[ "$SCX_PRESENT" != "yes" ]]; then
    WARNINGS+=("/sys/kernel/sched_ext missing on booted kernel")
  fi
  if ! pgrep -x mzmo_ecc_ctrl >/dev/null 2>&1; then
    WARNINGS+=("mzmo_ecc_ctrl is NOT running; LITM results are unattached/fallback")
  fi
  if [[ ! -e /dev/shm/mzmo_ecc_shm_v1 ]]; then
    WARNINGS+=("/dev/shm/mzmo_ecc_shm_v1 missing (SHM ECC fallback)")
    BENCH_FLAG="0"
  fi
fi

PREFLIGHT_WARN="none"
if [[ "${#WARNINGS[@]}" -gt 0 ]]; then
  PREFLIGHT_WARN="$(IFS='; '; echo "${WARNINGS[*]}")"
fi

TMP_OUT="${OUT_FILE}.tmp.$$"
{
  echo "# ${LABEL} Scheduler Diagnostic Report"
  echo ""
  echo "- Timestamp (UTC): \`${NOW_UTC}\`"
  echo "- Boot Mode: \`${MODE}\`"
  echo "- Mode Status: \`$(cat /etc/litm/mode_status 2>/dev/null || echo "unknown")\`"
  echo "- sched_ext Present: \`${SCX_PRESENT}\`"
  echo "- Preflight Warning: \`${PREFLIGHT_WARN}\`"
  echo "- Kernel: \`$(uname -r)\`"
  echo "- Cmdline: \`${CMDLINE}\`"
  echo "- sched_ext State: \`$(cat /sys/kernel/sched_ext/state 2>/dev/null || echo "n/a")\`"
  echo "- sched_ext Ops: \`$(cat /sys/kernel/sched_ext/root/ops 2>/dev/null || echo "none")\`"
  echo "- SHM State: \`$(ls -la /dev/shm/mzmo* 2>/dev/null || echo "none")\`"
  echo ""
  echo "## Condition 1: Baseline / Wakeup Latency"
  echo '```text'
  if command -v cyclictest >/dev/null 2>&1; then
    cyclictest --smp -p 80 -D 5s -q 2>&1 || true
  else
    python3 - << 'PY'
import time
deltas = []
for _ in range(2000):
    t0 = time.perf_counter_ns()
    time.sleep(0.0005)
    deltas.append((time.perf_counter_ns() - t0 - 500_000) / 1000.0)
deltas.sort()
print(f"samples={len(deltas)} p50_jitter_us={deltas[1000]:.2f} p99_jitter_us={deltas[1980]:.2f}")
PY
  fi
  echo '```'
  echo ""
  echo "## Condition 2: Multi-Core CPU & Context-Switch Saturation"
  echo '```text'
  if command -v stress-ng >/dev/null 2>&1; then
    stress-ng --cpu "$(nproc)" --switch 2 --timeout 8s --metrics-brief 2>&1 || true
  else
    python3 - << 'PY'
import concurrent.futures, os, time
def spin(n):
    s = 0
    for i in range(n):
        s += (i * 2654435761) & 0xffffffff
    return s
t0 = time.perf_counter()
with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, os.cpu_count() or 1)) as ex:
    list(ex.map(spin, [2_000_000] * (os.cpu_count() or 1)))
dt = time.perf_counter() - t0
print(f"threads={os.cpu_count()} elapsed_s={dt:.3f}")
PY
  fi
  echo '```'
  echo ""
  echo "## Condition 3: Memory & Cache Churn"
  echo '```text'
  if command -v stress-ng >/dev/null 2>&1; then
    stress-ng --stream 1 --timeout 5s --metrics-brief 2>&1 || true
  else
    python3 - << 'PY'
import time
buf = bytearray(64 * 1024 * 1024)
t0 = time.perf_counter()
for _ in range(10):
    for i in range(0, len(buf), 4096):
        buf[i] = (buf[i] + 1) & 0xff
print(f"churn_elapsed_s={time.perf_counter() - t0:.3f}")
PY
  fi
  echo '```'
  echo ""
  echo "## Condition 4: MZMO / ECC Workload Harness"
  echo '```text'
  if [[ -x "$BENCH" ]]; then
    echo "bench_flag=${BENCH_FLAG}"
    "$BENCH" "$BENCH_FLAG" 2>&1 || true
  else
    echo "mzmo_ab_bench binary not present in this build."
  fi
  echo '```'
  if [[ "$PREFLIGHT_WARN" != "none" ]]; then
    echo ""
    echo "## Build / Service Log Tail"
    echo '```text'
    tail -n 30 /var/log/litm-build.log /var/log/litm-chroot-build.log 2>/dev/null || true
    echo '```'
  fi
} > "$TMP_OUT"
mv -f "$TMP_OUT" "$OUT_FILE"

echo "Wrote ${OUT_FILE} (view with: cat ${OUT_FILE})"
DIAG
chmod +x "$CHROOT_DIR/usr/local/bin/litm-diag"
endlog

log "Installing minimal bookworm-backports kernel and toolchain"
cat << 'CHROOT_EOF' > "$CHROOT_DIR/root/setup_chroot.sh"
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "debian-litm" > /etc/hostname
cat << 'HOSTS' > /etc/hosts
127.0.0.1 localhost debian-litm
::1       localhost ip6-localhost ip6-loopback
HOSTS

cat << 'SOURCES' > /etc/apt/sources.list
deb http://deb.debian.org/debian bookworm main contrib non-free-firmware
deb http://deb.debian.org/debian bookworm-backports main contrib non-free-firmware
SOURCES

apt-get update -qq
apt-get install -y --no-install-recommends \
  systemd-sysv live-boot procps sudo python3 ca-certificates

apt-get install -y -t bookworm-backports --no-install-recommends \
  linux-image-amd64 linux-headers-amd64 bpftool

apt-get install -y --no-install-recommends \
  build-essential clang llvm zlib1g-dev pkg-config stress-ng rt-tests

if ! apt-get install -y -t bookworm-backports --no-install-recommends libbpf-dev libelf-dev; then
  echo "Warning: backports -dev packages unavailable; attempting base bookworm -dev install." >&2
  apt-get install -y --no-install-recommends libbpf-dev libelf-dev || true
fi

BUILD_OK=0
if /opt/mzmo-sched-ext/UPDATER_mzmo_sched.sh build > /var/log/litm-chroot-build.log 2>&1; then
  if [[ -x /opt/mzmo-sched-ext/mzmo_ecc_ctrl && -x /opt/mzmo-sched-ext/mzmo_ab_bench && -f /opt/mzmo-sched-ext/libmzmo_ecc.so ]]; then
    BUILD_OK=1
  fi
fi

if [[ -f /opt/mzmo-sched-ext/libmzmo_ecc.so ]]; then
  cp /opt/mzmo-sched-ext/libmzmo_ecc.so /usr/local/lib/
  cp /opt/mzmo-sched-ext/mzmo_ecc.h /usr/local/include/
  echo "/usr/local/lib" > /etc/ld.so.conf.d/mzmo-ecc.conf
  ldconfig
  ln -sf /opt/mzmo-sched-ext/mzmo_ecc_ctrl /usr/local/bin/mzmo-sched
  ln -sf /opt/mzmo-sched-ext/mzmo_ab_bench /usr/local/bin/mzmo-bench
fi

cat << 'UNIT' > /etc/systemd/system/litm-sched.service
[Unit]
Description=LITM / EEVDF Boot Mode Controller
After=local-fs.target

[Service]
Type=simple
ExecStart=/usr/local/bin/litm-boot-mode
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT

systemctl enable litm-sched.service
echo "root:litm" | chpasswd

if [[ "$BUILD_OK" -eq 1 ]]; then
  apt-get purge -y --auto-remove build-essential clang llvm libbpf-dev libelf-dev zlib1g-dev pkg-config 2>/dev/null || true
fi
apt-get clean
rm -rf /var/lib/apt/lists/* /root/setup_chroot.sh
CHROOT_EOF

chmod +x "$CHROOT_DIR/root/setup_chroot.sh"
chroot "$CHROOT_DIR" /root/setup_chroot.sh
endlog

log "Packaging squashfs and GRUB hybrid ISO"
VMLINUZ="$(ls -1 "$CHROOT_DIR"/boot/vmlinuz-* | sort -V | tail -n1)"
INITRD="$(ls -1 "$CHROOT_DIR"/boot/initrd.img-* | sort -V | tail -n1)"
cp "$VMLINUZ" "$ISO_DIR/live/vmlinuz"
cp "$INITRD" "$ISO_DIR/live/initrd"

cleanup
trap - EXIT

mksquashfs "$CHROOT_DIR" "$ISO_DIR/live/filesystem.squashfs" -comp zstd -Xcompression-level 6 -e boot

cat << 'GRUB' > "$ISO_DIR/boot/grub/grub.cfg"
set default="0"
set timeout=5

menuentry "LITM" {
    linux /live/vmlinuz boot=live components quiet splash litm.sched=litm
    initrd /live/initrd
}

menuentry "EEVDF" {
    linux /live/vmlinuz boot=live components quiet splash litm.sched=eevdf
    initrd /live/initrd
}
GRUB

mkdir -p "$(dirname "$ISO_OUT")"
TMP_ISO="${ISO_OUT}.tmp.$$"
grub-mkrescue -o "$TMP_ISO" "$ISO_DIR" -- -volid "DEBIAN_LITM"
mv -f "$TMP_ISO" "$ISO_OUT"
sha256sum "$ISO_OUT" > "${ISO_OUT}.sha256"
endlog