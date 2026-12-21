#!/usr/bin/env bash
# ==============================================================================
# litm/GITHUB_litm-iso.sh
# Standalone GitHub Actions-only builder for a Debian 13 (trixie) Live ISO (amd64)
# with two boot modes only: EEVDF and LITM.
# - Supplies a CONFIG_SCHED_CLASS_EXT=y kernel (prebuilt .deb, trixie-backports, or source build)
# - Extracts target kernel BTF first (runner /sys/kernel/btf/vmlinux fallback only)
# - Hard-gates litm_swarm BPF build + struct sched_ext_ops BTF verification
# - Morton-Z (MZMO) + SwarmForm epoch rotation in cfg_map topology
# - Verifier-safe SHM mirror reads + allowlisted Bayesian-OLS ECC elision
# - Signal-safe cleanup on SIGTERM/SIGINT/exit + pre/post stats_map deltas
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
ISO_OUT="${LITM_ISO_OUT:-${REPO_ROOT}/litm-debian13-iso-${DTG}.iso}"
BUILD_DIR="${LITM_BUILD_DIR:-/tmp/debian13_litm_build}"
CHROOT_DIR="${BUILD_DIR}/chroot"
ISO_DIR="${BUILD_DIR}/iso"
GIT_SHA="$(git -C "$REPO_ROOT" rev-parse --short=12 HEAD 2>/dev/null || echo "nogit")"

LITM_SCX_DEB_DIR="${LITM_SCX_DEB_DIR:-}"
LITM_KERNEL_VER="${LITM_KERNEL_VER:-7.3.4}"
LITM_REQUIRE_SCX="${LITM_REQUIRE_SCX:-1}"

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
  debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin mtools dosfstools ca-certificates curl
endlog

rm -rf "$BUILD_DIR"
mkdir -p "$CHROOT_DIR" "$ISO_DIR/live" "$ISO_DIR/boot/grub"

log "Bootstrapping minimal Debian 13 (trixie) rootfs"
debootstrap --arch=amd64 --variant=minbase trixie "$CHROOT_DIR" http://deb.debian.org/debian/

mount --bind /dev "$CHROOT_DIR/dev"
mount --bind /dev/pts "$CHROOT_DIR/dev/pts"
mount -t proc proc "$CHROOT_DIR/proc"
mount -t sysfs sysfs "$CHROOT_DIR/sys"
endlog

log "Staging LITM / EEVDF boot controller and litm-diag"
mkdir -p "$CHROOT_DIR/opt/litm-sched-ext" "$CHROOT_DIR/usr/local/bin" "$CHROOT_DIR/etc/litm"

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

mkdir -p /etc/litm /run/litm
echo "$MODE" > /etc/litm/boot_mode
STATUS_FILE="/etc/litm/mode_status"
KVER="$(uname -r)"

check_kconfig_scx() {
  local cfg="/boot/config-${KVER}"
  [[ -r "$cfg" ]] || cfg="/usr/local/share/litm-boot/config-${KVER}"
  if [[ -r "$cfg" ]] && grep -qE '^CONFIG_SCHED_CLASS_EXT=(y|m)' "$cfg"; then
    return 0
  fi
  if [[ -r /proc/config.gz ]] && zgrep -qE '^CONFIG_SCHED_CLASS_EXT=(y|m)' /proc/config.gz; then
    return 0
  fi
  return 1
}

stop_controller() {
  pkill -x -TERM litm_ctrl 2>/dev/null || true
  for _ in $(seq 1 20); do
    pgrep -x litm_ctrl >/dev/null 2>&1 || break
    sleep 0.1
  done
  rm -f /dev/shm/litm_shm_v1 /run/litm/ctrl.pid \
    /sys/fs/bpf/litm_stats_map /sys/fs/bpf/litm_shm_state_map /sys/fs/bpf/litm_cfg_map 2>/dev/null || true
}

if [[ "$MODE" == "eevdf" ]]; then
  stop_controller
  sysctl -q -w kernel.sched_autogroup_enabled=1 2>/dev/null || true
  sysctl -q -w kernel.sched_migration_cost_ns=500000 2>/dev/null || true
  SCX_STATE="$(cat /sys/kernel/sched_ext/state 2>/dev/null || echo "n/a")"
  echo "OK: EEVDF (sched_ext=${SCX_STATE})" > "$STATUS_FILE"
  exit 0
fi

sysctl -q -w kernel.sched_autogroup_enabled=0 2>/dev/null || true
sysctl -q -w kernel.sched_migration_cost_ns=50000 2>/dev/null || true

mountpoint -q /sys/fs/bpf || mount -t bpf bpf /sys/fs/bpf 2>/dev/null || true

if [[ ! -d /sys/kernel/sched_ext ]] && check_kconfig_scx; then
  modprobe sched_ext 2>/dev/null || true
fi

if [[ ! -x /opt/litm-sched-ext/litm_ctrl ]]; then
  echo "FAIL: litm_ctrl missing" > "$STATUS_FILE"
  exit 1
fi

if [[ ! -d /sys/kernel/sched_ext ]]; then
  echo "FAIL: /sys/kernel/sched_ext missing on kernel ${KVER}" > "$STATUS_FILE"
  exit 1
fi

RESERVED_CPUS=1
if [[ "$(nproc)" -le 2 ]]; then
  RESERVED_CPUS=0
fi

echo "ATTACHING: litm_ctrl (LITM)" > "$STATUS_FILE"
LIBBPF_LOG_LEVEL=warn /opt/litm-sched-ext/litm_ctrl --twist 3 --skip-us 140 --reserved-cpus "$RESERVED_CPUS" > /var/log/litm-ctrl.log 2>&1 &
CTRL_PID=$!
echo "$CTRL_PID" > /run/litm/ctrl.pid

ATTACHED=0
for _ in $(seq 1 30); do
  if ! kill -0 "$CTRL_PID" 2>/dev/null; then
    break
  fi
  OPS="$(cat /sys/kernel/sched_ext/root/ops 2>/dev/null || echo "")"
  STATE="$(cat /sys/kernel/sched_ext/state 2>/dev/null || echo "")"
  if [[ "$STATE" == "enabled" && "$OPS" == *"litm_swarm"* ]]; then
    ATTACHED=1
    break
  fi
  sleep 0.1
done

if [[ "$ATTACHED" -ne 1 ]]; then
  echo "FAIL: sched_ext litm_swarm failed to attach (see /var/log/litm-ctrl.log)" > "$STATUS_FILE"
  exit 1
fi

echo "OK: ATTACHED litm_swarm (pid=${CTRL_PID})" > "$STATUS_FILE"
wait "$CTRL_PID"
MODE_HOOK
chmod +x "$CHROOT_DIR/usr/local/bin/litm-boot-mode"

cat << 'DIAG' > "$CHROOT_DIR/usr/local/bin/litm-diag"
#!/usr/bin/env bash
set -euo pipefail

REPS="${1:-3}"
CMDLINE="$(cat /proc/cmdline)"
MODE="$(cat /etc/litm/boot_mode 2>/dev/null || echo "eevdf")"
if [[ "$CMDLINE" == *"litm.sched=litm"* ]]; then
  MODE="litm"
elif [[ "$CMDLINE" == *"litm.sched=eevdf"* ]]; then
  MODE="eevdf"
fi

if [[ "$MODE" == "litm" ]]; then
  OUT_FILE="/litm.log.md"
  LABEL="LITM"
  BENCH_ARGS="--elide --allowlist"
  EXPECT_SCX="1"
else
  MODE="eevdf"
  OUT_FILE="/eevdf.log.md"
  LABEL="EEVDF"
  BENCH_ARGS="--exact"
  EXPECT_SCX="0"
fi

KVER="$(uname -r)"
NOW_UTC="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
BOOT_VMLINUZ="/boot/vmlinuz-${KVER}"
[[ -r "$BOOT_VMLINUZ" ]] || BOOT_VMLINUZ="/usr/local/share/litm-boot/vmlinuz-${KVER}"
if [[ -r "$BOOT_VMLINUZ" ]]; then
  KERNEL_SHA="$(sha256sum "$BOOT_VMLINUZ" | awk '{print $1}')"
else
  KERNEL_SHA="unavailable"
fi
BUILD_META="$(cat /etc/litm/build.meta 2>/dev/null || echo "unknown")"

SCX_STATE="$(cat /sys/kernel/sched_ext/state 2>/dev/null || echo "n/a")"
SCX_OPS="$(cat /sys/kernel/sched_ext/root/ops 2>/dev/null || echo "none")"
CTRL_PID="$(cat /run/litm/ctrl.pid 2>/dev/null || echo "")"
CTRL_ALIVE="no"
if [[ -n "$CTRL_PID" ]] && kill -0 "$CTRL_PID" 2>/dev/null; then
  CTRL_ALIVE="yes"
fi

VERDICT="VALID"
FAIL_REASONS=()
if [[ "$EXPECT_SCX" -eq 1 ]]; then
  [[ "$CTRL_ALIVE" == "yes" ]] || FAIL_REASONS+=("litm_ctrl not alive")
  [[ "$SCX_STATE" == "enabled" ]] || FAIL_REASONS+=("sched_ext state=${SCX_STATE}")
  [[ "$SCX_OPS" == *"litm_swarm"* ]] || FAIL_REASONS+=("sched_ext ops=${SCX_OPS}")
  [[ -e /dev/shm/litm_shm_v1 ]] || FAIL_REASONS+=("SHM missing")
  [[ -e /sys/fs/bpf/litm_stats_map ]] || FAIL_REASONS+=("pinned stats_map missing")
  [[ -e /sys/fs/bpf/litm_shm_state_map ]] || FAIL_REASONS+=("pinned shm_state_map missing")
  [[ -e /sys/fs/bpf/litm_cfg_map ]] || FAIL_REASONS+=("pinned cfg_map missing")
else
  [[ "$CTRL_ALIVE" == "no" ]] || FAIL_REASONS+=("litm_ctrl leaked into EEVDF")
  [[ "$SCX_STATE" != "enabled" ]] || FAIL_REASONS+=("sched_ext still enabled in EEVDF")
fi
[[ -r "$BOOT_VMLINUZ" ]] || FAIL_REASONS+=("boot vmlinuz missing")
if [[ "${#FAIL_REASONS[@]}" -gt 0 ]]; then
  VERDICT="INVALID"
fi

FAIL_REASON_STR="none"
if [[ "${#FAIL_REASONS[@]}" -gt 0 ]]; then
  FAIL_REASON_STR="$(IFS='; '; printf '%s' "${FAIL_REASONS[*]}")"
fi

dump_pinned_json() {
  local path="$1"
  if [[ -e "$path" ]] && command -v bpftool >/dev/null 2>&1; then
    bpftool -j map dump pinned "$path" 2>/dev/null || echo "[]"
  else
    echo "[]"
  fi
}

PRE_STATS="/run/litm/stats_pre.json"
POST_STATS="/run/litm/stats_post.json"
dump_pinned_json /sys/fs/bpf/litm_stats_map > "$PRE_STATS"

TMP_OUT="${OUT_FILE}.tmp.$$"
{
  echo "# ${LABEL} Scheduler Report"
  echo ""
  echo "- Verdict: **${VERDICT}**"
  echo "- Failure Reasons: \`${FAIL_REASON_STR}\`"
  echo "- Timestamp (UTC): \`${NOW_UTC}\`"
  echo "- Build Meta: \`${BUILD_META}\`"
  echo "- Kernel: \`${KVER}\`"
  echo "- Booted vmlinuz SHA-256: \`${KERNEL_SHA}\`"
  echo "- Cmdline: \`${CMDLINE}\`"
  echo "- Mode Status: \`$(cat /etc/litm/mode_status 2>/dev/null || echo "unknown")\`"
  echo "- sched_ext State: \`${SCX_STATE}\`"
  echo "- sched_ext Ops: \`${SCX_OPS}\`"
  echo "- Controller Alive: \`${CTRL_ALIVE}\`"
  echo ""
  echo "## Pinned cfg_map"
  echo '```text'
  if [[ -e /sys/fs/bpf/litm_cfg_map ]] && command -v bpftool >/dev/null 2>&1; then
    bpftool map dump pinned /sys/fs/bpf/litm_cfg_map 2>&1 || true
  else
    echo "not pinned"
  fi
  echo '```'
  echo ""
  echo "## Pinned shm_state_map"
  echo '```text'
  if [[ -e /sys/fs/bpf/litm_shm_state_map ]] && command -v bpftool >/dev/null 2>&1; then
    bpftool map dump pinned /sys/fs/bpf/litm_shm_state_map 2>&1 || true
  else
    echo "not pinned"
  fi
  echo '```'
  echo ""
  echo "## Repeated Runs (N=${REPS})"
  for r in $(seq 1 "$REPS"); do
    echo "### Run ${r}"
    echo '```text'
    if command -v cyclictest >/dev/null 2>&1; then
      cyclictest --smp -p 80 -D 3s -q 2>&1 || true
    fi
    if command -v stress-ng >/dev/null 2>&1; then
      stress-ng --cpu "$(nproc)" --switch 2 --timeout 5s --metrics-brief 2>&1 || true
      stress-ng --stream 1 --timeout 3s --metrics-brief 2>&1 || true
    fi
    /opt/litm-sched-ext/litm_ab_bench $BENCH_ARGS 2>&1 || true
    echo '```'
  done
  dump_pinned_json /sys/fs/bpf/litm_stats_map > "$POST_STATS"
  echo ""
  echo "## BPF Hook & Dispatch Deltas (Post - Pre)"
  echo '```text'
  python3 - "$PRE_STATS" "$POST_STATS" << 'PYEOF'
import json, sys
NAMES = {0:"SELECT_CPU",1:"ENQUEUE",2:"DISPATCH",3:"FAST_DSQ",4:"NORM_DSQ",5:"BACKUP_DSQ",6:"GLOB_DSQ"}
def load_totals(path):
    try:
        data = json.load(open(path))
    except Exception:
        return {}
    out = {}
    for row in data:
        idx = int(row.get("key", -1))
        vals = row.get("values", [])
        total = sum(int(v.get("value", 0)) for v in vals) if isinstance(vals, list) else int(row.get("value", 0))
        out[idx] = total
    return out
pre, post = load_totals(sys.argv[1]), load_totals(sys.argv[2])
if not pre and not post:
    print("no pinned stats_map data")
else:
    for k in sorted(set(pre) | set(post)):
        d = post.get(k, 0) - pre.get(k, 0)
        print(f"{NAMES.get(k, str(k))}: pre={pre.get(k,0)} post={post.get(k,0)} delta={d}")
PYEOF
  echo '```'
  if [[ "$VERDICT" == "INVALID" ]]; then
    echo ""
    echo "## Controller & Build Log Tail"
    echo '```text'
    tail -n 60 /var/log/litm-ctrl.log /var/log/litm-bpf-build.log /var/log/litm-chroot-build.log 2>/dev/null || true
    echo '```'
  fi
} > "$TMP_OUT"
mv -f "$TMP_OUT" "$OUT_FILE"
echo "Wrote ${OUT_FILE} (verdict=${VERDICT})"
DIAG
chmod +x "$CHROOT_DIR/usr/local/bin/litm-diag"
printf "git=%s dtg=%s suite=trixie\n" "$GIT_SHA" "$DTG" > "$CHROOT_DIR/etc/litm/build.meta"
endlog

if [[ -n "$LITM_SCX_DEB_DIR" && -d "$LITM_SCX_DEB_DIR" ]]; then
  log "Staging prebuilt CONFIG_SCHED_CLASS_EXT kernel .deb packages"
  mkdir -p "$CHROOT_DIR/root/scx-debs"
  cp -f "$LITM_SCX_DEB_DIR"/*.deb "$CHROOT_DIR/root/scx-debs/"
  endlog
fi

log "Installing trixie-backports toolchain, sched_ext kernel, and hard-gated LITM"
cat << 'CHROOT_EOF' > "$CHROOT_DIR/root/setup_chroot.sh"
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

LITM_KERNEL_VER="${LITM_KERNEL_VER:-7.3.4}"
LITM_REQUIRE_SCX="${LITM_REQUIRE_SCX:-1}"

echo "debian13-litm" > /etc/hostname
cat << 'HOSTS' > /etc/hosts
127.0.0.1 localhost debian13-litm
::1       localhost ip6-localhost ip6-loopback
HOSTS

cat << 'SOURCES' > /etc/apt/sources.list
deb http://deb.debian.org/debian trixie main contrib non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free-firmware
deb http://deb.debian.org/debian trixie-backports main contrib non-free-firmware
SOURCES

apt-get update -qq
apt-get install -y --no-install-recommends \
  systemd-sysv live-boot procps sudo python3 ca-certificates \
  build-essential clang llvm zlib1g-dev pkg-config stress-ng rt-tests \
  bc bison flex libssl-dev libelf-dev dwarves wget xz-utils kmod

apt-get install -y -t trixie-backports --no-install-recommends \
  bpftool libbpf-dev libelf-dev

if compgen -G "/root/scx-debs/*.deb" >/dev/null; then
  dpkg -i /root/scx-debs/*.deb || apt-get install -f -y --no-install-recommends
  rm -rf /root/scx-debs
else
  apt-get install -y -t trixie-backports --no-install-recommends \
    linux-image-amd64 linux-headers-amd64
  BASE_KVER="$(ls -1 /lib/modules | sort -V | tail -n1)"
  if [[ ! -r "/boot/config-${BASE_KVER}" ]] || ! grep -qE '^CONFIG_SCHED_CLASS_EXT=(y|m)' "/boot/config-${BASE_KVER}"; then
    if [[ "$LITM_REQUIRE_SCX" -ne 1 ]]; then
      echo "WARN: Proceeding without CONFIG_SCHED_CLASS_EXT (LITM_REQUIRE_SCX=${LITM_REQUIRE_SCX})" >&2
    else
      KSRC_DIR="/usr/src/litm-kernel"
      mkdir -p "$KSRC_DIR"
      MAJOR="${LITM_KERNEL_VER%%.*}"
      TARBALL="linux-${LITM_KERNEL_VER}.tar.xz"
      wget -q -O "/tmp/${TARBALL}" "https://cdn.kernel.org/pub/linux/kernel/v${MAJOR}.x/${TARBALL}"
      tar -xf "/tmp/${TARBALL}" -C "$KSRC_DIR" --strip-components=1
      rm -f "/tmp/${TARBALL}"

      cp "/boot/config-${BASE_KVER}" "${KSRC_DIR}/.config"
      "${KSRC_DIR}/scripts/config" --file "${KSRC_DIR}/.config" \
        --enable CONFIG_SCHED_CLASS_EXT \
        --enable CONFIG_DEBUG_INFO_BTF \
        --enable CONFIG_KALLSYMS_ALL \
        --disable SYSTEM_TRUSTED_KEYS \
        --disable SYSTEM_REVOCATION_KEYS
      make -C "$KSRC_DIR" olddefconfig
      make -C "$KSRC_DIR" -j"$(nproc)" bindeb-pkg
      dpkg -i /usr/src/linux-image-*.deb /usr/src/linux-headers-*.deb || apt-get install -f -y --no-install-recommends
      rm -rf "$KSRC_DIR" /usr/src/linux-image-*.deb /usr/src/linux-headers-*.deb /usr/src/linux-libc-dev_*.deb
    fi
  fi
fi

KVER_INSTALLED="$(ls -1 /lib/modules | sort -V | tail -n1)"
if [[ "$LITM_REQUIRE_SCX" -eq 1 ]]; then
  if [[ ! -r "/boot/config-${KVER_INSTALLED}" ]] || ! grep -qE '^CONFIG_SCHED_CLASS_EXT=(y|m)' "/boot/config-${KVER_INSTALLED}"; then
    echo "ERROR: Installed kernel ${KVER_INSTALLED} lacks CONFIG_SCHED_CLASS_EXT" >&2
    exit 1
  fi
fi

mkdir -p /usr/local/share/litm-boot
cp -f "/boot/config-${KVER_INSTALLED}" /usr/local/share/litm-boot/
[[ -r "/boot/vmlinuz-${KVER_INSTALLED}" ]] && cp -f "/boot/vmlinuz-${KVER_INSTALLED}" /usr/local/share/litm-boot/

WORKDIR="/opt/litm-sched-ext"
mkdir -p "$WORKDIR"

cat << 'HDR' > "$WORKDIR/litm_core.h"
#ifndef LITM_CORE_H
#define LITM_CORE_H
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
#define LITM_SHM_NAME "/litm_shm_v1"
#define LITM_CACHE_BUCKETS 256
typedef enum { LITM_COMPUTE = 0, LITM_ELIDE_SNAPPED = 1 } litm_decision_t;
typedef struct { double predicted_state; double drift; double posterior; bool in_transition; bool is_slow_calc; } litm_result_t;
int litm_init(bool create);
void litm_close(void);
litm_decision_t litm_evaluate(uint32_t bucket_key, uint32_t pid, double observed_state, double last_compute_ms, litm_result_t *out_res);
void litm_commit_ground_truth(uint32_t bucket_key, double actual_output_state, double actual_compute_ms);
void litm_get_counters(uint64_t *probes, uint64_t *elided, uint64_t *transitions, uint64_t *offloads, double *saved_compute_ms);
#ifdef __cplusplus
}
#endif
#endif
HDR

cat << 'LIBC' > "$WORKDIR/litm_lib.c"
#define _GNU_SOURCE
#include "litm_core.h"
#include <fcntl.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

typedef struct { uint32_t initialized, sample_count; double pts[4], prev_drift, slow_ewma_ms; uint32_t in_transition; uint64_t last_ns; } litm_bucket_t;
typedef struct {
  uint64_t magic; double bayes_thresh, max_drift;
  uint64_t total_probes, total_elided, transitions_detected, slow_offloads_requested, saved_compute_ns;
  uint32_t offload_pid_ring[1024], offload_ring_head;
  litm_bucket_t buckets[LITM_CACHE_BUCKETS];
} litm_shm_layout_t;

static litm_shm_layout_t *g_shm = NULL;
static int g_shm_fd = -1;
static uint64_t mon_ns(void) { struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts); return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec; }

int litm_init(bool create) {
  if (g_shm) return 0;
  g_shm_fd = shm_open(LITM_SHM_NAME, create ? (O_CREAT | O_RDWR) : O_RDWR, 0666);
  if (g_shm_fd < 0) return -1;
  if (create && ftruncate(g_shm_fd, (off_t)sizeof(litm_shm_layout_t)) != 0) { close(g_shm_fd); g_shm_fd = -1; return -1; }
  void *p = mmap(NULL, sizeof(litm_shm_layout_t), PROT_READ | PROT_WRITE, MAP_SHARED, g_shm_fd, 0);
  if (p == MAP_FAILED) { close(g_shm_fd); g_shm_fd = -1; return -1; }
  g_shm = (litm_shm_layout_t *)p;
  if (create && g_shm->magic != 0x4C49544D53484D31ULL) {
    memset(g_shm, 0, sizeof(*g_shm)); g_shm->magic = 0x4C49544D53484D31ULL; g_shm->bayes_thresh = 0.84; g_shm->max_drift = 0.24;
  }
  return 0;
}
void litm_close(void) { if (g_shm) { munmap(g_shm, sizeof(*g_shm)); g_shm = NULL; } if (g_shm_fd >= 0) { close(g_shm_fd); g_shm_fd = -1; } }

litm_decision_t litm_evaluate(uint32_t bucket_key, uint32_t pid, double observed_state, double last_compute_ms, litm_result_t *out_res) {
  litm_result_t r = { observed_state, 0.0, 0.0, false, false };
  if (!g_shm) { if (out_res) *out_res = r; return LITM_COMPUTE; }
  __atomic_fetch_add(&g_shm->total_probes, 1ULL, __ATOMIC_RELAXED);
  litm_bucket_t *b = &g_shm->buckets[bucket_key & (LITM_CACHE_BUCKETS - 1U)];
  if (b->sample_count < 4U) { r.in_transition = true; if (out_res) *out_res = r; return LITM_COMPUTE; }
  double y0 = b->pts[0], y1 = b->pts[1], y2 = b->pts[2], y3 = b->pts[3];
  double slope = (-1.5*y0 - 0.5*y1 + 0.5*y2 + 1.5*y3) * 0.2;
  double intercept = (y0 + y1 + y2 + y3) * 0.25 - slope * 1.5;
  double pred = intercept + slope * 4.0;
  double drift = fabs(observed_state - pred);
  double accel = fabs(drift - b->prev_drift); b->prev_drift = drift;
  if (last_compute_ms > 0.0) b->slow_ewma_ms = b->slow_ewma_ms == 0.0 ? last_compute_ms : (0.8*b->slow_ewma_ms + 0.2*last_compute_ms);
  bool is_trans = (accel > 0.14) || (drift > g_shm->max_drift * 1.35);
  if (is_trans && !b->in_transition) __atomic_fetch_add(&g_shm->transitions_detected, 1ULL, __ATOMIC_RELAXED);
  b->in_transition = is_trans ? 1U : 0U;
  double prior = is_trans ? 0.55 : 0.94;
  double z = drift / 0.05;
  double lik = exp(-0.5 * z * z);
  double post = (prior * lik) / fmax(1e-6, prior * lik + (1.0 - prior) * (1.0 - lik + 0.08));
  r.predicted_state = pred; r.drift = drift; r.posterior = post; r.in_transition = is_trans; r.is_slow_calc = b->slow_ewma_ms > 1.85;
  if (out_res) *out_res = r;
  if (!is_trans && post >= g_shm->bayes_thresh && drift <= g_shm->max_drift) {
    __atomic_fetch_add(&g_shm->total_elided, 1ULL, __ATOMIC_RELAXED);
    __atomic_fetch_add(&g_shm->saved_compute_ns, (uint64_t)(fmax(0.05, b->slow_ewma_ms) * 1e6), __ATOMIC_RELAXED);
    b->pts[0] = b->pts[1]; b->pts[1] = b->pts[2]; b->pts[2] = b->pts[3]; b->pts[3] = pred; b->last_ns = mon_ns();
    return LITM_ELIDE_SNAPPED;
  }
  if (r.is_slow_calc || is_trans) {
    uint32_t idx = __atomic_fetch_add(&g_shm->offload_ring_head, 1U, __ATOMIC_RELAXED) & 1023U;
    __atomic_store_n(&g_shm->offload_pid_ring[idx], pid, __ATOMIC_RELEASE);
    __atomic_fetch_add(&g_shm->slow_offloads_requested, 1ULL, __ATOMIC_RELAXED);
  }
  return LITM_COMPUTE;
}

void litm_commit_ground_truth(uint32_t bucket_key, double actual_output_state, double actual_compute_ms) {
  if (!g_shm) return;
  litm_bucket_t *b = &g_shm->buckets[bucket_key & (LITM_CACHE_BUCKETS - 1U)];
  if (b->sample_count < 4U) b->pts[b->sample_count++] = actual_output_state;
  else { b->pts[0] = b->pts[1]; b->pts[1] = b->pts[2]; b->pts[2] = b->pts[3]; b->pts[3] = actual_output_state; }
  if (actual_compute_ms > 0.0) b->slow_ewma_ms = b->slow_ewma_ms == 0.0 ? actual_compute_ms : (0.8*b->slow_ewma_ms + 0.2*actual_compute_ms);
  b->last_ns = mon_ns();
}

void litm_get_counters(uint64_t *probes, uint64_t *elided, uint64_t *transitions, uint64_t *offloads, double *saved_compute_ms) {
  if (!g_shm) return;
  if (probes) *probes = __atomic_load_n(&g_shm->total_probes, __ATOMIC_RELAXED);
  if (elided) *elided = __atomic_load_n(&g_shm->total_elided, __ATOMIC_RELAXED);
  if (transitions) *transitions = __atomic_load_n(&g_shm->transitions_detected, __ATOMIC_RELAXED);
  if (offloads) *offloads = __atomic_load_n(&g_shm->slow_offloads_requested, __ATOMIC_RELAXED);
  if (saved_compute_ms) *saved_compute_ms = (double)__atomic_load_n(&g_shm->saved_compute_ns, __ATOMIC_RELAXED) / 1e6;
}
LIBC

cat << 'BPFC' > "$WORKDIR/litm_swarm.bpf.c"
/* SPDX-License-Identifier: GPL-3.0 */
#include "vmlinux.h"
#include <bpf/bpf_helpers.h>
#include <bpf/bpf_tracing.h>

char _license[] SEC("license") = "GPL";

extern __s32 scx_bpf_create_dsq(__u64 dsq_id, __s32 node) __ksym __weak;
extern __s32 scx_bpf_select_cpu_dfl(struct task_struct *p, __s32 prev_cpu, __u64 wake_flags, bool *is_idle) __ksym __weak;
extern void scx_bpf_dispatch(struct task_struct *p, __u64 dsq_id, __u64 slice, __u64 enq_flags) __ksym __weak;
extern bool scx_bpf_consume(__u64 dsq_id) __ksym __weak;
extern __u32 scx_bpf_nr_cpu_ids(void) __ksym __weak;

#define DSQ_FAST_SKIP   100ULL
#define DSQ_NORMAL_BASE 200ULL
#define DSQ_BACKUP_CORE 999ULL

enum stat_idx {
    STAT_SELECT_CPU = 0,
    STAT_ENQUEUE    = 1,
    STAT_DISPATCH   = 2,
    STAT_FAST_DSQ   = 3,
    STAT_NORM_DSQ   = 4,
    STAT_BACKUP_DSQ = 5,
    STAT_GLOB_DSQ   = 6,
    STAT_MAX        = 7,
};

struct litm_config {
    __u32 nr_cpus;
    __u32 reserved_cpus;
    __u32 swarm_twist;
    __u64 skip_thresh_ns;
    __u64 fast_slice_ns;
    __u64 norm_slice_ns;
};

struct litm_shm_mirror {
    __u64 seq;
    __u64 probes;
    __u64 elided;
    __u64 transitions;
    __u64 offloads;
    __u64 saved_ns;
};

struct {
    __uint(type, BPF_MAP_TYPE_ARRAY);
    __uint(max_entries, 1);
    __type(key, __u32);
    __type(value, struct litm_config);
} cfg_map SEC(".maps");

struct {
    __uint(type, BPF_MAP_TYPE_ARRAY);
    __uint(max_entries, 1);
    __type(key, __u32);
    __type(value, struct litm_shm_mirror);
} shm_state_map SEC(".maps");

struct {
    __uint(type, BPF_MAP_TYPE_PERCPU_ARRAY);
    __uint(max_entries, STAT_MAX);
    __type(key, __u32);
    __type(value, __u64);
} stats_map SEC(".maps");

static __always_inline void bump_stat(__u32 idx)
{
    __u64 *v = bpf_map_lookup_elem(&stats_map, &idx);
    if (v) (*v)++;
}

static __always_inline __u32 morton_z_slot(__u32 key, __u32 mod_n)
{
    __u32 x = key & 0x0fU;
    __u32 y = (key >> 4) & 0x0fU;
    __u32 z = 0;
    #pragma unroll
    for (int i = 0; i < 4; i++) {
        z |= ((x & (1U << i)) << i) | ((y & (1U << i)) << (i + 1));
    }
    return mod_n > 0 ? (z % mod_n) : 0;
}

SEC("struct_ops/litm_select_cpu")
__s32 BPF_PROG(litm_select_cpu, struct task_struct *p, __s32 prev_cpu, __u64 wake_flags)
{
    bump_stat(STAT_SELECT_CPU);
    bool is_idle = false;
    __s32 cpu = scx_bpf_select_cpu_dfl(p, prev_cpu, wake_flags, &is_idle);
    if (is_idle) {
        scx_bpf_dispatch(p, SCX_DSQ_LOCAL, SCX_SLICE_DFL, 0);
    }
    return cpu;
}

SEC("struct_ops/litm_enqueue")
void BPF_PROG(litm_enqueue, struct task_struct *p, __u64 enq_flags)
{
    bump_stat(STAT_ENQUEUE);
    __u32 zero = 0;
    struct litm_config *cfg = bpf_map_lookup_elem(&cfg_map, &zero);
    struct litm_shm_mirror *m = bpf_map_lookup_elem(&shm_state_map, &zero);
    __u32 nr_cpus = (cfg && cfg->nr_cpus > 0) ? cfg->nr_cpus : scx_bpf_nr_cpu_ids();
    if (nr_cpus == 0) nr_cpus = 1;
    __u32 reserved = (cfg && cfg->reserved_cpus < nr_cpus) ? cfg->reserved_cpus : 0U;
    __u32 active_cpus = (nr_cpus > reserved) ? (nr_cpus - reserved) : 1U;
    __u32 twist = cfg ? cfg->swarm_twist : 3U;
    __u64 skip_thresh = (cfg && cfg->skip_thresh_ns > 0) ? cfg->skip_thresh_ns : 140000ULL;
    __u64 fast_slice = (cfg && cfg->fast_slice_ns > 0) ? cfg->fast_slice_ns : SCX_SLICE_DFL;
    __u64 norm_slice = (cfg && cfg->norm_slice_ns > 0) ? cfg->norm_slice_ns : SCX_SLICE_DFL;

    if (m) {
        __u64 seq_start = m->seq;
        if (seq_start > 0ULL && (seq_start & 1ULL) == 0ULL) {
            __u64 offloads = m->offloads;
            __u64 trans = m->transitions;
            __u64 seq_end = m->seq;
            if (seq_end == seq_start) {
                if (offloads > 0 && (p->scx.slice <= skip_thresh || ((__u32)p->tgid % 8U) == 0U)) {
                    scx_bpf_dispatch(p, DSQ_FAST_SKIP, fast_slice, enq_flags);
                    return;
                }
                if (trans > 0 && ((__u32)p->pid % 16U) == 0U) {
                    scx_bpf_dispatch(p, DSQ_BACKUP_CORE, norm_slice, enq_flags);
                    return;
                }
            }
        }
    }

    __u32 epoch = (__u32)(bpf_ktime_get_ns() >> 20);
    __u32 z_base = morton_z_slot(((__u32)p->tgid * 17U) ^ (__u32)p->pid, active_cpus);
    __u32 slot = (z_base + epoch * twist) % active_cpus;
    scx_bpf_dispatch(p, DSQ_NORMAL_BASE + slot, norm_slice, enq_flags);
}

SEC("struct_ops/litm_dispatch")
void BPF_PROG(litm_dispatch, __s32 cpu, struct task_struct *prev)
{
    (void)prev;
    bump_stat(STAT_DISPATCH);
    __u32 zero = 0;
    struct litm_config *cfg = bpf_map_lookup_elem(&cfg_map, &zero);
    __u32 nr_cpus = (cfg && cfg->nr_cpus > 0) ? cfg->nr_cpus : scx_bpf_nr_cpu_ids();
    if (nr_cpus == 0) nr_cpus = 1;
    __u32 reserved = (cfg && cfg->reserved_cpus < nr_cpus) ? cfg->reserved_cpus : 0U;
    __u32 active_cpus = (nr_cpus > reserved) ? (nr_cpus - reserved) : 1U;

    if ((__u32)cpu >= active_cpus && reserved > 0U) {
        if (scx_bpf_consume(DSQ_BACKUP_CORE)) { bump_stat(STAT_BACKUP_DSQ); return; }
        if (scx_bpf_consume(DSQ_FAST_SKIP))   { bump_stat(STAT_FAST_DSQ); return; }
        if (scx_bpf_consume(SCX_DSQ_GLOBAL))  { bump_stat(STAT_GLOB_DSQ); return; }
    }
    if (scx_bpf_consume(DSQ_FAST_SKIP)) { bump_stat(STAT_FAST_DSQ); return; }
    if (scx_bpf_consume(DSQ_NORMAL_BASE + ((__u32)cpu % active_cpus))) { bump_stat(STAT_NORM_DSQ); return; }
    if (scx_bpf_consume(DSQ_BACKUP_CORE)) { bump_stat(STAT_BACKUP_DSQ); return; }
    if (scx_bpf_consume(SCX_DSQ_GLOBAL)) { bump_stat(STAT_GLOB_DSQ); }
}

SEC("struct_ops/litm_init")
__s32 BPF_PROG(litm_init)
{
    __u32 zero = 0;
    struct litm_config *cfg = bpf_map_lookup_elem(&cfg_map, &zero);
    __u32 nr_cpus = (cfg && cfg->nr_cpus > 0) ? cfg->nr_cpus : scx_bpf_nr_cpu_ids();
    scx_bpf_create_dsq(DSQ_FAST_SKIP, -1);
    scx_bpf_create_dsq(DSQ_BACKUP_CORE, -1);
    for (__u32 i = 0; i < 128; i++) {
        if (i >= nr_cpus) break;
        scx_bpf_create_dsq(DSQ_NORMAL_BASE + i, -1);
    }
    return 0;
}

SEC(".struct_ops.link")
struct sched_ext_ops litm_ops = {
    .select_cpu = (void *)litm_select_cpu,
    .enqueue    = (void *)litm_enqueue,
    .dispatch   = (void *)litm_dispatch,
    .init       = (void *)litm_init,
    .name       = "litm_swarm",
};
BPFC

cat << 'CTRLC' > "$WORKDIR/litm_ctrl.c"
#define _GNU_SOURCE
#include "litm_core.h"
#include "litm_swarm.skel.h"
#include <bpf/bpf.h>
#include <bpf/libbpf.h>
#include <errno.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

struct litm_config_u {
  uint32_t nr_cpus;
  uint32_t reserved_cpus;
  uint32_t swarm_twist;
  uint64_t skip_thresh_ns;
  uint64_t fast_slice_ns;
  uint64_t norm_slice_ns;
};

struct litm_shm_mirror_u {
  uint64_t seq;
  uint64_t probes;
  uint64_t elided;
  uint64_t transitions;
  uint64_t offloads;
  uint64_t saved_ns;
};

static volatile sig_atomic_t keep_running = 1;
static struct bpf_link *g_link = NULL;
static struct litm_swarm_bpf *g_skel = NULL;

static void cleanup_all(void) {
  if (g_link) { bpf_link__destroy(g_link); g_link = NULL; }
  unlink("/sys/fs/bpf/litm_stats_map");
  unlink("/sys/fs/bpf/litm_shm_state_map");
  unlink("/sys/fs/bpf/litm_cfg_map");
  if (g_skel) { litm_swarm_bpf__destroy(g_skel); g_skel = NULL; }
  litm_close();
  shm_unlink(LITM_SHM_NAME);
}

static void on_sig(int s) { (void)s; keep_running = 0; }

static int bpf_log_cb(enum libbpf_print_level level, const char *fmt, va_list args) {
  if (level == LIBBPF_WARN) vfprintf(stderr, fmt, args);
  return 0;
}

int main(int argc, char **argv) {
  uint32_t twist = 3, skip_us = 140, reserved_cpus = 1;
  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "--twist") == 0 && i + 1 < argc) twist = (uint32_t)strtoul(argv[++i], NULL, 10);
    else if (strcmp(argv[i], "--skip-us") == 0 && i + 1 < argc) skip_us = (uint32_t)strtoul(argv[++i], NULL, 10);
    else if (strcmp(argv[i], "--reserved-cpus") == 0 && i + 1 < argc) reserved_cpus = (uint32_t)strtoul(argv[++i], NULL, 10);
  }
  libbpf_set_print(bpf_log_cb);

  struct sigaction sa = { .sa_handler = on_sig };
  sigemptyset(&sa.sa_mask);
  sigaction(SIGINT, &sa, NULL);
  sigaction(SIGTERM, &sa, NULL);
  atexit(cleanup_all);

  if (litm_init(true) != 0) { fprintf(stderr, "Failed SHM init\n"); return 1; }

  g_skel = litm_swarm_bpf__open();
  if (!g_skel || litm_swarm_bpf__load(g_skel) != 0) {
    fprintf(stderr, "sched_ext BPF load failed (errno=%d)\n", errno);
    return 1;
  }

  long ncpus = sysconf(_SC_NPROCESSORS_ONLN);
  struct litm_config_u cfg = {
    .nr_cpus = ncpus > 0 ? (uint32_t)ncpus : 1U,
    .reserved_cpus = reserved_cpus,
    .swarm_twist = twist,
    .skip_thresh_ns = (uint64_t)skip_us * 1000ULL,
    .fast_slice_ns = 1000000ULL,
    .norm_slice_ns = 5000000ULL,
  };
  uint32_t zero = 0;
  int cfg_fd = bpf_map__fd(g_skel->maps.cfg_map);
  if (cfg_fd >= 0) bpf_map_update_elem(cfg_fd, &zero, &cfg, BPF_ANY);

  unlink("/sys/fs/bpf/litm_stats_map");
  unlink("/sys/fs/bpf/litm_shm_state_map");
  unlink("/sys/fs/bpf/litm_cfg_map");
  bpf_map__pin(g_skel->maps.stats_map, "/sys/fs/bpf/litm_stats_map");
  bpf_map__pin(g_skel->maps.shm_state_map, "/sys/fs/bpf/litm_shm_state_map");
  bpf_map__pin(g_skel->maps.cfg_map, "/sys/fs/bpf/litm_cfg_map");

  g_link = bpf_map__attach_struct_ops(g_skel->maps.litm_ops);
  if (!g_link) {
    fprintf(stderr, "sched_ext struct_ops attach failed (errno=%d)\n", errno);
    return 1;
  }

  printf("[LITM-CTRL] Attached sched_ext litm_swarm (cpus=%u reserved=%u twist=%u skip_us=%u)\n",
         cfg.nr_cpus, cfg.reserved_cpus, twist, skip_us);
  fflush(stdout);

  int map_fd = bpf_map__fd(g_skel->maps.shm_state_map);
  uint64_t seq = 0;
  struct timespec ts = { .tv_sec = 0, .tv_nsec = (long)(skip_us * 1000L) };
  while (keep_running) {
    uint64_t probes = 0, elided = 0, trans = 0, offloads = 0;
    double saved_ms = 0.0;
    litm_get_counters(&probes, &elided, &trans, &offloads, &saved_ms);
    if (map_fd >= 0) {
      struct litm_shm_mirror_u odd = { .seq = seq + 1ULL };
      bpf_map_update_elem(map_fd, &zero, &odd, BPF_ANY);
      seq += 2ULL;
      struct litm_shm_mirror_u even = {
        .seq = seq,
        .probes = probes,
        .elided = elided,
        .transitions = trans,
        .offloads = offloads,
        .saved_ns = (uint64_t)(saved_ms * 1e6),
      };
      bpf_map_update_elem(map_fd, &zero, &even, BPF_ANY);
    }
    nanosleep(&ts, NULL);
  }
  return 0;
}
CTRLC

cat << 'BENCHC' > "$WORKDIR/litm_ab_bench.c"
#define _GNU_SOURCE
#include "litm_core.h"
#include <math.h>
#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

#define NUM_WORKERS 8
#define STEPS_PER_WORKER 1200
#define MAT_DIM 48
#define RING_CAP 256

static uint64_t get_ns(void) { struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts); return (uint64_t)ts.tv_sec*1000000000ULL + (uint64_t)ts.tv_nsec; }
static int cmp_u64(const void *a, const void *b) { uint64_t x = *(const uint64_t*)a, y = *(const uint64_t*)b; return (x > y) - (x < y); }

typedef struct { int id; bool allow_elide; bool allowlist; uint64_t *samples; uint64_t full, elided; } w_arg_t;
static void *worker_fn(void *arg) {
  w_arg_t *w = (w_arg_t *)arg;
  uint32_t tid = (uint32_t)syscall(SYS_gettid);
  double mat[MAT_DIM*MAT_DIM], vec[MAT_DIM], last_ms = 0.5, state = 0.5;
  for (int r = 0; r < MAT_DIM; r++) { vec[r] = 0.25 + 0.01*((r+w->id)%7); for (int c = 0; c < MAT_DIM; c++) mat[r*MAT_DIM+c] = (r==c)?0.65:(0.015/(1+abs(r-c))); }
  for (int step = 0; step < STEPS_PER_WORKER; step++) {
    uint64_t t0 = get_ns();
    bool is_exact_task = ((step + w->id) % 5) == 0;
    if (((step + w->id) % 10) >= 3) { volatile double a = state; for (int k = 0; k < 600; k++) a = a*0.9999 + 0.0001; state = a; sched_yield(); }
    else {
      uint32_t b = (uint32_t)(w->id*7 + (step%4));
      litm_result_t res;
      litm_decision_t dec = LITM_COMPUTE;
      if (w->allow_elide) {
        dec = litm_evaluate(b, tid, state, last_ms, &res);
        if (w->allowlist && is_exact_task) dec = LITM_COMPUTE;
      }
      if (dec == LITM_ELIDE_SNAPPED) {
        state = res.predicted_state;
        w->elided++;
      } else {
        uint64_t c0 = get_ns();
        for (int rep = 0; rep < 6; rep++) { double n[MAT_DIM], s = 0; for (int r = 0; r < MAT_DIM; r++) { double acc = 0.02; for (int c = 0; c < MAT_DIM; c++) acc += mat[r*MAT_DIM+c]*vec[c]; n[r] = tanh(acc); s += n[r]*n[r]; } memcpy(vec, n, sizeof(vec)); state = sqrt(s/MAT_DIM); }
        last_ms = (double)(get_ns() - c0) / 1e6; w->full++;
        if (w->allow_elide) litm_commit_ground_truth(b, state, last_ms);
      }
    }
    w->samples[step] = get_ns() - t0;
  }
  return NULL;
}

typedef struct {
  atomic_uint_fast64_t head, tail, underruns, dropped;
  atomic_bool done;
  uint64_t frames[RING_CAP];
} av_ring_t;

static void *av_producer(void *arg) {
  av_ring_t *rb = (av_ring_t *)arg;
  for (uint64_t f = 1; f <= 300; f++) {
    uint64_t h = atomic_load_explicit(&rb->head, memory_order_relaxed);
    uint64_t t = atomic_load_explicit(&rb->tail, memory_order_acquire);
    if (h - t >= RING_CAP) {
      atomic_fetch_add_explicit(&rb->dropped, 1, memory_order_relaxed);
      continue;
    }
    rb->frames[h % RING_CAP] = get_ns();
    atomic_store_explicit(&rb->head, h + 1, memory_order_release);
    struct timespec ts = { .tv_sec = 0, .tv_nsec = 2000000L };
    nanosleep(&ts, NULL);
  }
  atomic_store_explicit(&rb->done, true, memory_order_release);
  return NULL;
}

int main(int argc, char **argv) {
  bool allow_elide = false, allowlist = false;
  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "--elide") == 0) allow_elide = true;
    else if (strcmp(argv[i], "--allowlist") == 0) allowlist = true;
  }
  if (allow_elide && litm_init(false) != 0) { fprintf(stderr, "SHM attach failed\n"); return 1; }
  pthread_t th[NUM_WORKERS]; w_arg_t args[NUM_WORKERS];
  size_t total = NUM_WORKERS * STEPS_PER_WORKER;
  uint64_t *all = malloc(total * sizeof(uint64_t));

  av_ring_t rb = {0};
  pthread_t av_th;
  pthread_create(&av_th, NULL, av_producer, &rb);

  uint64_t w0 = get_ns(), fu = 0, el = 0;
  for (int i = 0; i < NUM_WORKERS; i++) { args[i] = (w_arg_t){ i, allow_elide, allowlist, &all[i*STEPS_PER_WORKER], 0, 0 }; pthread_create(&th[i], NULL, worker_fn, &args[i]); }
  for (int i = 0; i < NUM_WORKERS; i++) { pthread_join(th[i], NULL); fu += args[i].full; el += args[i].elided; }
  double wall_ms = (double)(get_ns() - w0) / 1e6;
  qsort(all, total, sizeof(uint64_t), cmp_u64);

  double drift_ms = 0.0;
  while (!atomic_load_explicit(&rb.done, memory_order_acquire) || atomic_load_explicit(&rb.tail, memory_order_acquire) < atomic_load_explicit(&rb.head, memory_order_acquire)) {
    uint64_t t = atomic_load_explicit(&rb.tail, memory_order_relaxed);
    uint64_t h = atomic_load_explicit(&rb.head, memory_order_acquire);
    if (t < h) {
      double lag_ms = (double)(get_ns() - rb.frames[t % RING_CAP]) / 1e6;
      if (lag_ms > 16.6) { atomic_fetch_add_explicit(&rb.underruns, 1, memory_order_relaxed); drift_ms += (lag_ms - 16.6); }
      atomic_store_explicit(&rb.tail, t + 1, memory_order_release);
    } else {
      sched_yield();
    }
  }
  pthread_join(av_th, NULL);

  printf("Wall: %.2f ms | Throughput: %.0f ops/s | p50: %.2f us | p95: %.2f us | p99: %.2f us | Heavy Full: %llu | Heavy Elided: %llu | SYNTHETIC_RING_AV Underruns: %llu | SYNTHETIC_RING_AV Dropped: %llu | SYNTHETIC_RING_AV Drift: %.1f ms\n",
         wall_ms, (double)total / (wall_ms / 1000.0), all[(size_t)(total*0.50)]/1000.0, all[(size_t)(total*0.95)]/1000.0, all[(size_t)(total*0.99)]/1000.0,
         (unsigned long long)fu, (unsigned long long)el,
         (unsigned long long)atomic_load(&rb.underruns), (unsigned long long)atomic_load(&rb.dropped), drift_ms);
  if (allow_elide) litm_close();
  free(all);
  return 0;
}
BENCHC

cc -O2 -Wall -fPIC -shared "$WORKDIR/litm_lib.c" -lm -lrt -o "$WORKDIR/liblitm.so"
cc -O2 -Wall -pthread "$WORKDIR/litm_ab_bench.c" -I"$WORKDIR" -L"$WORKDIR" -Wl,-rpath,"$WORKDIR" -llitm -lm -lrt -o "$WORKDIR/litm_ab_bench"

BTF_SRC=""
for cand in "/boot/vmlinux-${KVER_INSTALLED}" "/usr/lib/modules/${KVER_INSTALLED}/kernel/vmlinux.btf" "/sys/kernel/btf/vmlinux"; do
  if [[ -r "$cand" ]]; then
    BTF_SRC="$cand"
    break
  fi
done
test -n "$BTF_SRC"
command -v bpftool >/dev/null 2>&1
echo "btf_src=${BTF_SRC}" > /var/log/litm-bpf-build.log
bpftool btf dump file "$BTF_SRC" format c > "$WORKDIR/vmlinux.h" 2>>/var/log/litm-bpf-build.log
grep -q 'struct sched_ext_ops' "$WORKDIR/vmlinux.h" || { echo "ERROR: sched_ext_ops missing from BTF" >&2; exit 1; }
clang -O2 -g -target bpf -D__TARGET_ARCH_x86 -I"$WORKDIR" -c "$WORKDIR/litm_swarm.bpf.c" -o "$WORKDIR/litm_swarm.bpf.o" >>/var/log/litm-bpf-build.log 2>&1
bpftool gen skeleton "$WORKDIR/litm_swarm.bpf.o" > "$WORKDIR/litm_swarm.skel.h" 2>>/var/log/litm-bpf-build.log
cc -O2 -Wall "$WORKDIR/litm_ctrl.c" -I"$WORKDIR" -L"$WORKDIR" -Wl,-rpath,"$WORKDIR" -llitm -lbpf -lelf -lz -lrt -o "$WORKDIR/litm_ctrl"

cp "$WORKDIR/liblitm.so" /usr/local/lib/
cp "$WORKDIR/litm_core.h" /usr/local/include/
echo "/usr/local/lib" > /etc/ld.so.conf.d/litm.conf
ldconfig
ln -sf "$WORKDIR/litm_ctrl" /usr/local/bin/litm-sched
ln -sf "$WORKDIR/litm_ab_bench" /usr/local/bin/litm-bench

cat << 'UNIT' > /etc/systemd/system/litm-sched.service
[Unit]
Description=EEVDF / LITM Boot Mode Controller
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

apt-get purge -y --auto-remove build-essential clang llvm zlib1g-dev pkg-config 2>/dev/null || true
apt-get clean
rm -rf /var/lib/apt/lists/* /root/setup_chroot.sh
CHROOT_EOF

chmod +x "$CHROOT_DIR/root/setup_chroot.sh"
chroot "$CHROOT_DIR" env \
  LITM_KERNEL_VER="$LITM_KERNEL_VER" \
  LITM_REQUIRE_SCX="$LITM_REQUIRE_SCX" \
  /root/setup_chroot.sh > /tmp/litm-chroot-build.log 2>&1 || { tail -n 80 /tmp/litm-chroot-build.log >&2; exit 1; }
cp /tmp/litm-chroot-build.log "$CHROOT_DIR/var/log/litm-chroot-build.log"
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

menuentry "EEVDF" {
    linux /live/vmlinuz boot=live components quiet splash litm.sched=eevdf
    initrd /live/initrd
}

menuentry "LITM" {
    linux /live/vmlinuz boot=live components quiet splash litm.sched=litm
    initrd /live/initrd
}
GRUB

mkdir -p "$(dirname "$ISO_OUT")"
TMP_ISO="${ISO_OUT}.tmp.$$"
grub-mkrescue -o "$TMP_ISO" "$ISO_DIR" -- -volid "DEBIAN13_LITM"
mv -f "$TMP_ISO" "$ISO_OUT"
sha256sum "$ISO_OUT" > "${ISO_OUT}.sha256"
endlog