#!/usr/bin/env bash
# ==============================================================================
# DISTRO_mzmo_sched.sh
# Standalone Bootable Debian Bookworm Live ISO (amd64) Builder Pre-Configured with:
#   1. Linux 6.12+ Kernel (bookworm-backports) with CONFIG_SCHED_CLASS_EXT=y & BTF
#   2. Real `vmlinux.h` BTF-compiled MZMO + SwarmForm + HiveCircuit Jump-Skip
#      BPF scheduler (`mzmo_swarm_ecc`)
#   3. Installed `libmzmo_ecc.so` + `/usr/local/include/mzmo_ecc.h` for real apps
#   4. Enabled `mzmo-sched.service` + dual GRUB boot entries (MZMO vs EEVDF)
#
# Usage:
#   chmod +x DISTRO_mzmo_sched.sh
#   sudo ./DISTRO_mzmo_sched.sh
# ==============================================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Run as root: sudo $0"
    exit 1
fi

DISTRO_NAME="Debian-MZMO-Kernel"
ISO_OUT="$(pwd)/${DISTRO_NAME}-amd64.iso"
BUILD_DIR="/tmp/debian_mzmo_build"
CHROOT_DIR="$BUILD_DIR/chroot"
ISO_DIR="$BUILD_DIR/iso"

log() { echo -e "\033[1;36m[DEBIAN-MZMO-ISO]\033[0m $*"; }

log "Installing host ISO build prerequisites..."
apt-get update
apt-get install -y --no-install-recommends \
    debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin mtools

rm -rf "$BUILD_DIR"
mkdir -p "$CHROOT_DIR" "$ISO_DIR/live" "$ISO_DIR/boot/grub"

log "Bootstrapping minimal Debian Bookworm base system..."
debootstrap --arch=amd64 --variant=minbase bookworm "$CHROOT_DIR" http://deb.debian.org/debian/

mount --bind /dev "$CHROOT_DIR/dev"
mount --bind /dev/pts "$CHROOT_DIR/dev/pts"
mount -t proc proc "$CHROOT_DIR/proc"
mount -t sysfs sysfs "$CHROOT_DIR/sys"

cleanup() {
    umount -lf "$CHROOT_DIR/dev/pts" 2>/dev/null || true
    umount -lf "$CHROOT_DIR/dev" 2>/dev/null || true
    umount -lf "$CHROOT_DIR/proc" 2>/dev/null || true
    umount -lf "$CHROOT_DIR/sys" 2>/dev/null || true
}
trap cleanup EXIT

log "Installing Linux 6.12+ backports kernel & compiling standalone MZMO scheduler inside chroot..."
cat << 'EOF' > "$CHROOT_DIR/root/setup_chroot.sh"
#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "debian-mzmo" > /etc/hostname

cat << 'SOURCES' > /etc/apt/sources.list
deb http://deb.debian.org/debian bookworm main contrib non-free-firmware
deb http://deb.debian.org/debian bookworm-updates main contrib non-free-firmware
deb http://security.debian.org/debian-security bookworm-security main contrib non-free-firmware
deb http://deb.debian.org/debian bookworm-backports main contrib non-free-firmware
SOURCES

apt-get update
apt-get install -y --no-install-recommends \
    systemd-sysv live-boot network-manager iproute2 iputils-ping curl ca-certificates \
    sudo vim-tiny htop procps

# Install Linux 6.12+ kernel & headers from bookworm-backports (CONFIG_SCHED_CLASS_EXT=y + BTF)
apt-get install -y -t bookworm-backports \
    linux-image-amd64 linux-headers-amd64 bpftool

apt-get install -y --no-install-recommends \
    build-essential clang llvm libbpf-dev libelf-dev zlib1g-dev pkg-config

WORKDIR="/opt/mzmo-sched-ext"
mkdir -p "$WORKDIR"

cat << 'INNER_BUILD' > "$WORKDIR/build_mzmo_local.sh"
#!/usr/bin/env bash
set -euo pipefail

WORKDIR="${MZMO_WORKDIR:-/opt/mzmo-sched-ext}"
VMLINUX_H="$WORKDIR/vmlinux.h"
BPF_SRC="$WORKDIR/mzmo_swarm_ecc.bpf.c"
BPF_OBJ="$WORKDIR/mzmo_swarm_ecc.bpf.o"
SKEL_HDR="$WORKDIR/mzmo_swarm_ecc.skel.h"
LIB_HDR="$WORKDIR/mzmo_ecc.h"
LIB_SRC="$WORKDIR/mzmo_ecc_lib.c"
LIB_SO="$WORKDIR/libmzmo_ecc.so"
CTRL_SRC="$WORKDIR/mzmo_ecc_ctrl.c"
CTRL_BIN="$WORKDIR/mzmo_ecc_ctrl"
BENCH_SRC="$WORKDIR/mzmo_ab_bench.c"
BENCH_BIN="$WORKDIR/mzmo_ab_bench"

mkdir -p "$WORKDIR"

cat << 'C_HDR' > "$LIB_HDR"
#ifndef MZMO_ECC_H
#define MZMO_ECC_H

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

#define MZMO_SHM_NAME "/mzmo_ecc_shm_v1"
#define MZMO_CACHE_BUCKETS 256

typedef enum {
    MZMO_ECC_COMPUTE = 0,
    MZMO_ECC_ELIDE_SNAPPED = 1
} mzmo_ecc_decision_t;

typedef struct {
    double predicted_state;
    double drift;
    double posterior;
    bool   in_transition;
    bool   is_slow_calc;
} mzmo_ecc_result_t;

int mzmo_ecc_init(bool create);
void mzmo_ecc_close(void);

mzmo_ecc_decision_t mzmo_ecc_evaluate(
    uint32_t bucket_key,
    uint32_t pid,
    double observed_state,
    double last_compute_ms,
    mzmo_ecc_result_t *out_res
);

void mzmo_ecc_commit_ground_truth(
    uint32_t bucket_key,
    double actual_output_state,
    double actual_compute_ms
);

void mzmo_ecc_get_counters(
    uint64_t *probes,
    uint64_t *elided,
    uint64_t *transitions,
    uint64_t *offloads,
    double   *saved_compute_ms
);

#ifdef __cplusplus
}
#endif
#endif /* MZMO_ECC_H */
C_HDR

cat << 'C_LIB' > "$LIB_SRC"
#define _GNU_SOURCE
#include "mzmo_ecc.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <time.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/stat.h>

typedef struct {
    uint32_t initialized;
    uint32_t sample_count;
    double   pts[4];
    double   prev_drift;
    double   slow_ewma_ms;
    uint32_t in_transition;
    uint64_t last_ns;
} mzmo_bucket_t;

typedef struct {
    uint64_t magic;
    double   bayes_thresh;
    double   max_drift;
    uint64_t total_probes;
    uint64_t total_elided;
    uint64_t transitions_detected;
    uint64_t slow_offloads_requested;
    uint64_t saved_compute_ns;
    uint32_t offload_pid_ring[1024];
    uint32_t offload_ring_head;
    mzmo_bucket_t buckets[MZMO_CACHE_BUCKETS];
} mzmo_shm_layout_t;

static mzmo_shm_layout_t *g_shm = NULL;
static int g_shm_fd = -1;

static uint64_t monotonic_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

int mzmo_ecc_init(bool create) {
    if (g_shm) return 0;
    int flags = create ? (O_CREAT | O_RDWR) : O_RDWR;
    g_shm_fd = shm_open(MZMO_SHM_NAME, flags, 0666);
    if (g_shm_fd < 0) return -1;

    if (create) {
        if (ftruncate(g_shm_fd, sizeof(mzmo_shm_layout_t)) != 0) {
            close(g_shm_fd);
            g_shm_fd = -1;
            return -1;
        }
    }

    void *ptr = mmap(NULL, sizeof(mzmo_shm_layout_t), PROT_READ | PROT_WRITE, MAP_SHARED, g_shm_fd, 0);
    if (ptr == MAP_FAILED) {
        close(g_shm_fd);
        g_shm_fd = -1;
        return -1;
    }

    g_shm = (mzmo_shm_layout_t *)ptr;
    if (create && g_shm->magic != 0x4D5A4D4F45434331ULL) {
        memset(g_shm, 0, sizeof(mzmo_shm_layout_t));
        g_shm->magic = 0x4D5A4D4F45434331ULL;
        g_shm->bayes_thresh = 0.84;
        g_shm->max_drift = 0.24;
    }
    return 0;
}

void mzmo_ecc_close(void) {
    if (g_shm) {
        munmap(g_shm, sizeof(mzmo_shm_layout_t));
        g_shm = NULL;
    }
    if (g_shm_fd >= 0) {
        close(g_shm_fd);
        g_shm_fd = -1;
    }
}

static void push_offload_pid(uint32_t pid) {
    if (!g_shm || pid == 0) return;
    uint32_t idx = __atomic_fetch_add(&g_shm->offload_ring_head, 1U, __ATOMIC_RELAXED) & 1023U;
    __atomic_store_n(&g_shm->offload_pid_ring[idx], pid, __ATOMIC_RELEASE);
}

mzmo_ecc_decision_t mzmo_ecc_evaluate(
    uint32_t bucket_key,
    uint32_t pid,
    double observed_state,
    double last_compute_ms,
    mzmo_ecc_result_t *out_res
) {
    mzmo_ecc_result_t local_res = { observed_state, 0.0, 0.0, false, false };
    if (!g_shm) {
        if (out_res) *out_res = local_res;
        return MZMO_ECC_COMPUTE;
    }

    __atomic_fetch_add(&g_shm->total_probes, 1ULL, __ATOMIC_RELAXED);
    mzmo_bucket_t *b = &g_shm->buckets[bucket_key & (MZMO_CACHE_BUCKETS - 1U)];
    uint64_t now = monotonic_ns();

    if (b->sample_count < 4U) {
        local_res.in_transition = true;
        if (out_res) *out_res = local_res;
        return MZMO_ECC_COMPUTE;
    }

    double y0 = b->pts[0], y1 = b->pts[1], y2 = b->pts[2], y3 = b->pts[3];
    double mean_y = (y0 + y1 + y2 + y3) * 0.25;
    double slope = (-1.5 * y0 - 0.5 * y1 + 0.5 * y2 + 1.5 * y3) * 0.2;
    double intercept = mean_y - slope * 1.5;
    double pred = intercept + slope * 4.0;

    double e0 = y0 - intercept;
    double e1 = y1 - (intercept + slope);
    double e2 = y2 - (intercept + 2.0 * slope);
    double e3 = y3 - (intercept + 3.0 * slope);
    double ss_res = e0 * e0 + e1 * e1 + e2 * e2 + e3 * e3;
    double sigma_fit = sqrt(ss_res * 0.5) + 0.012;

    double drift = fabs(observed_state - pred);
    double accel = fabs(drift - b->prev_drift);
    b->prev_drift = drift;

    if (last_compute_ms > 0.0) {
        b->slow_ewma_ms = (b->slow_ewma_ms == 0.0)
            ? last_compute_ms
            : (0.8 * b->slow_ewma_ms + 0.2 * last_compute_ms);
    }

    bool is_slow = (b->slow_ewma_ms > 1.85);
    bool is_trans = (accel > 0.14) || (drift > g_shm->max_drift * 1.35);

    if (is_trans && !b->in_transition) {
        __atomic_fetch_add(&g_shm->transitions_detected, 1ULL, __ATOMIC_RELAXED);
    }
    b->in_transition = is_trans ? 1U : 0U;

    double age_ms = (now > b->last_ns) ? ((double)(now - b->last_ns) / 1e6) : 0.0;
    double age_pen = fmin(0.25, age_ms * 0.004);
    double prior = fmax(0.05, (is_trans ? 0.55 : 0.94) - age_pen);
    double z = drift / (sigma_fit * 2.4);
    double lik = exp(-0.5 * z * z);
    double post = (prior * lik) / fmax(1e-6, prior * lik + (1.0 - prior) * (1.0 - lik + 0.08));

    local_res.predicted_state = pred;
    local_res.drift = drift;
    local_res.posterior = post;
    local_res.in_transition = is_trans;
    local_res.is_slow_calc = is_slow;
    if (out_res) *out_res = local_res;

    if (!is_trans && post >= g_shm->bayes_thresh && drift <= g_shm->max_drift) {
        __atomic_fetch_add(&g_shm->total_elided, 1ULL, __ATOMIC_RELAXED);
        uint64_t saved_ns = (uint64_t)(fmax(0.05, b->slow_ewma_ms) * 1e6);
        __atomic_fetch_add(&g_shm->saved_compute_ns, saved_ns, __ATOMIC_RELAXED);
        b->pts[0] = b->pts[1];
        b->pts[1] = b->pts[2];
        b->pts[2] = b->pts[3];
        b->pts[3] = pred;
        b->last_ns = now;
        return MZMO_ECC_ELIDE_SNAPPED;
    }

    if (is_slow || is_trans) {
        __atomic_fetch_add(&g_shm->slow_offloads_requested, 1ULL, __ATOMIC_RELAXED);
        push_offload_pid(pid);
    }
    return MZMO_ECC_COMPUTE;
}

void mzmo_ecc_commit_ground_truth(
    uint32_t bucket_key,
    double actual_output_state,
    double actual_compute_ms
) {
    if (!g_shm) return;
    mzmo_bucket_t *b = &g_shm->buckets[bucket_key & (MZMO_CACHE_BUCKETS - 1U)];
    uint64_t now = monotonic_ns();

    if (b->sample_count < 4U) {
        b->pts[b->sample_count++] = actual_output_state;
    } else {
        b->pts[0] = b->pts[1];
        b->pts[1] = b->pts[2];
        b->pts[2] = b->pts[3];
        b->pts[3] = actual_output_state;
    }
    if (actual_compute_ms > 0.0) {
        b->slow_ewma_ms = (b->slow_ewma_ms == 0.0)
            ? actual_compute_ms
            : (0.8 * b->slow_ewma_ms + 0.2 * actual_compute_ms);
    }
    b->last_ns = now;
}

void mzmo_ecc_get_counters(
    uint64_t *probes,
    uint64_t *elided,
    uint64_t *transitions,
    uint64_t *offloads,
    double   *saved_compute_ms
) {
    if (!g_shm) return;
    if (probes) *probes = __atomic_load_n(&g_shm->total_probes, __ATOMIC_RELAXED);
    if (elided) *elided = __atomic_load_n(&g_shm->total_elided, __ATOMIC_RELAXED);
    if (transitions) *transitions = __atomic_load_n(&g_shm->transitions_detected, __ATOMIC_RELAXED);
    if (offloads) *offloads = __atomic_load_n(&g_shm->slow_offloads_requested, __ATOMIC_RELAXED);
    if (saved_compute_ms) {
        uint64_t ns = __atomic_load_n(&g_shm->saved_compute_ns, __ATOMIC_RELAXED);
        *saved_compute_ms = (double)ns / 1e6;
    }
}
C_LIB

cat << 'BPF_C' > "$BPF_SRC"
/* SPDX-License-Identifier: GPL-3.0 */
#include "vmlinux.h"
#include <bpf/bpf_helpers.h>
#include <bpf/bpf_tracing.h>

char _license[] SEC("license") = "GPL";

extern void scx_bpf_create_dsq(__u64 dsq_id, __s32 node) __ksym;
extern __s32 scx_bpf_select_cpu_dfl(struct task_struct *p, __s32 prev_cpu, __u64 wake_flags, bool *is_idle) __ksym;
extern void scx_bpf_dispatch(struct task_struct *p, __u64 dsq_id, __u64 slice, __u64 enq_flags) __ksym;
extern bool scx_bpf_consume(__u64 dsq_id) __ksym;
extern void scx_bpf_kick_cpu(__s32 cpu, __u64 flags) __ksym;
extern __u32 scx_bpf_nr_cpu_ids(void) __ksym;

#define DSQ_FAST_SKIP    100ULL
#define DSQ_NORMAL_BASE  200ULL
#define DSQ_BACKUP_CORE  999ULL

struct mzmo_config {
    __u32 nr_cpus;
    __u32 reserved_cpus;
    __u32 swarm_twist;
    __u64 skip_thresh_ns;
    __u64 fast_slice_ns;
    __u64 norm_slice_ns;
};

struct mzmo_telemetry {
    __u64 total_enqueued;
    __u64 fast_jump_skips;
    __u64 normal_dispatches;
    __u64 backup_offloads;
    __u64 overrun_demotions;
};

struct task_profile {
    __u64 avg_runtime_ns;
    __u64 last_start_ns;
    __u32 demoted;
    __u32 offload_flag;
};

struct runtime_sample_event {
    __u32 pid;
    __u32 tgid;
    __u32 cpu;
    __u32 flags;
    __u64 runtime_ns;
};

struct {
    __uint(type, BPF_MAP_TYPE_ARRAY);
    __uint(max_entries, 1);
    __type(key, __u32);
    __type(value, struct mzmo_config);
} cfg_map SEC(".maps");

struct {
    __uint(type, BPF_MAP_TYPE_PERCPU_ARRAY);
    __uint(max_entries, 1);
    __type(key, __u32);
    __type(value, struct mzmo_telemetry);
} stats_map SEC(".maps");

struct {
    __uint(type, BPF_MAP_TYPE_HASH);
    __uint(max_entries, 65536);
    __type(key, __u32);
    __type(value, struct task_profile);
} task_map SEC(".maps");

struct {
    __uint(type, BPF_MAP_TYPE_RINGBUF);
    __uint(max_entries, 256 * 1024);
} sample_ringbuf SEC(".maps");

static __always_inline __u32 morton_z_slot(__u32 key, __u32 mod_n)
{
    __u32 x = key & 0x0f;
    __u32 y = (key >> 4) & 0x0f;
    __u32 z = 0;
    #pragma unroll
    for (int i = 0; i < 4; i++) {
        z |= ((x & (1U << i)) << i) | ((y & (1U << i)) << (i + 1));
    }
    return mod_n > 0 ? (z % mod_n) : 0;
}

SEC("struct_ops/mzmo_select_cpu")
__s32 BPF_PROG(mzmo_select_cpu, struct task_struct *p, __s32 prev_cpu, __u64 wake_flags)
{
    bool is_idle = false;
    __s32 cpu = scx_bpf_select_cpu_dfl(p, prev_cpu, wake_flags, &is_idle);
    if (is_idle) {
        scx_bpf_dispatch(p, SCX_DSQ_LOCAL, SCX_SLICE_DFL, 0);
    }
    return cpu;
}

SEC("struct_ops/mzmo_enqueue")
void BPF_PROG(mzmo_enqueue, struct task_struct *p, __u64 enq_flags)
{
    __u32 zero = 0;
    struct mzmo_config *cfg = bpf_map_lookup_elem(&cfg_map, &zero);
    struct mzmo_telemetry *st = bpf_map_lookup_elem(&stats_map, &zero);
    __u32 pid = p->pid;
    struct task_profile *tp = bpf_map_lookup_elem(&task_map, &pid);

    __u32 nr_cpus = (cfg && cfg->nr_cpus > 0) ? cfg->nr_cpus : scx_bpf_nr_cpu_ids();
    if (nr_cpus == 0) nr_cpus = 1;
    __u32 res_cpus = (cfg && cfg->reserved_cpus < nr_cpus) ? cfg->reserved_cpus : (nr_cpus > 2 ? 1 : 0);
    __u32 active_cpus = nr_cpus - res_cpus;
    if (active_cpus == 0) active_cpus = 1;

    __u32 twist = cfg ? cfg->swarm_twist : 3;
    __u64 skip_ns = (cfg && cfg->skip_thresh_ns > 0) ? cfg->skip_thresh_ns : 140000ULL;
    __u64 fast_slice = (cfg && cfg->fast_slice_ns > 0) ? cfg->fast_slice_ns : 250000ULL;
    __u64 norm_slice = (cfg && cfg->norm_slice_ns > 0) ? cfg->norm_slice_ns : 1500000ULL;

    if (st) __sync_fetch_and_add(&st->total_enqueued, 1);

    bool is_high_prio = (p->prio < 110);
    bool is_offload = (tp && tp->offload_flag != 0);

    if ((is_high_prio || is_offload) && res_cpus > 0) {
        if (st) __sync_fetch_and_add(&st->backup_offloads, 1);
        scx_bpf_dispatch(p, DSQ_BACKUP_CORE, norm_slice, enq_flags);
        scx_bpf_kick_cpu((__s32)(nr_cpus - 1), SCX_KICK_PREEMPT);
        return;
    }

    __u64 est_ns = tp ? tp->avg_runtime_ns : 80000ULL;
    bool demoted = tp ? (tp->demoted != 0) : false;

    if (est_ns <= skip_ns && !demoted) {
        if (st) __sync_fetch_and_add(&st->fast_jump_skips, 1);
        scx_bpf_dispatch(p, DSQ_FAST_SKIP, fast_slice, enq_flags);
        return;
    }

    __u64 now_ns = bpf_ktime_get_ns();
    __u32 epoch = (__u32)(now_ns >> 20);
    __u32 z_base = morton_z_slot(((__u32)p->tgid * 17U) ^ pid, active_cpus);
    __u32 slot = (z_base + epoch * twist) % active_cpus;

    if (st) __sync_fetch_and_add(&st->normal_dispatches, 1);
    scx_bpf_dispatch(p, DSQ_NORMAL_BASE + slot, norm_slice, enq_flags);
}

SEC("struct_ops/mzmo_dispatch")
void BPF_PROG(mzmo_dispatch, __s32 cpu, struct task_struct *prev)
{
    __u32 zero = 0;
    struct mzmo_config *cfg = bpf_map_lookup_elem(&cfg_map, &zero);
    __u32 nr_cpus = (cfg && cfg->nr_cpus > 0) ? cfg->nr_cpus : scx_bpf_nr_cpu_ids();
    if (nr_cpus == 0) nr_cpus = 1;
    __u32 res_cpus = (cfg && cfg->reserved_cpus < nr_cpus) ? cfg->reserved_cpus : (nr_cpus > 2 ? 1 : 0);
    __u32 active_cpus = nr_cpus - res_cpus;
    if (active_cpus == 0) active_cpus = 1;

    if ((__u32)cpu >= active_cpus) {
        if (scx_bpf_consume(DSQ_BACKUP_CORE))
            return;
        if (scx_bpf_consume(DSQ_FAST_SKIP))
            return;
    }

    if (scx_bpf_consume(DSQ_FAST_SKIP))
        return;

    if ((__u32)cpu < active_cpus) {
        if (scx_bpf_consume(DSQ_NORMAL_BASE + (__u32)cpu))
            return;
        __u32 neighbor = ((__u32)cpu + 1) % active_cpus;
        if (scx_bpf_consume(DSQ_NORMAL_BASE + neighbor))
            return;
    }

    scx_bpf_consume(SCX_DSQ_GLOBAL);
}

SEC("struct_ops/mzmo_running")
void BPF_PROG(mzmo_running, struct task_struct *p)
{
    __u32 pid = p->pid;
    __u64 now = bpf_ktime_get_ns();
    struct task_profile *tp = bpf_map_lookup_elem(&task_map, &pid);
    if (!tp) {
        struct task_profile init_tp = {
            .avg_runtime_ns = 80000ULL,
            .last_start_ns = now,
            .demoted = 0,
            .offload_flag = 0
        };
        bpf_map_update_elem(&task_map, &pid, &init_tp, BPF_ANY);
    } else {
        tp->last_start_ns = now;
    }
}

SEC("struct_ops/mzmo_stopping")
void BPF_PROG(mzmo_stopping, struct task_struct *p, bool runnable)
{
    __u32 zero = 0;
    __u32 pid = p->pid;
    __u64 now = bpf_ktime_get_ns();
    struct mzmo_config *cfg = bpf_map_lookup_elem(&cfg_map, &zero);
    struct mzmo_telemetry *st = bpf_map_lookup_elem(&stats_map, &zero);
    struct task_profile *tp = bpf_map_lookup_elem(&task_map, &pid);
    if (!tp || tp->last_start_ns == 0)
        return;

    __u64 delta = now - tp->last_start_ns;
    tp->avg_runtime_ns = (tp->avg_runtime_ns * 7ULL + delta) >> 3;

    __u64 skip_ns = (cfg && cfg->skip_thresh_ns > 0) ? cfg->skip_thresh_ns : 140000ULL;
    if (runnable && delta > (skip_ns + (skip_ns >> 2)) && tp->demoted == 0) {
        tp->demoted = 1;
        if (st) __sync_fetch_and_add(&st->overrun_demotions, 1);
    } else if (!runnable && tp->avg_runtime_ns <= skip_ns) {
        tp->demoted = 0;
    }

    if (delta > 400000ULL) {
        struct runtime_sample_event *ev = bpf_ringbuf_reserve(&sample_ringbuf, sizeof(*ev), 0);
        if (ev) {
            ev->pid = pid;
            ev->tgid = p->tgid;
            ev->cpu = bpf_get_smp_processor_id();
            ev->flags = runnable ? 1U : 0U;
            ev->runtime_ns = delta;
            bpf_ringbuf_submit(ev, 0);
        }
    }
}

SEC("struct_ops/mzmo_init")
__s32 BPF_PROG(mzmo_init)
{
    __u32 zero = 0;
    struct mzmo_config *cfg = bpf_map_lookup_elem(&cfg_map, &zero);
    __u32 nr_cpus = (cfg && cfg->nr_cpus > 0) ? cfg->nr_cpus : scx_bpf_nr_cpu_ids();

    scx_bpf_create_dsq(DSQ_FAST_SKIP, -1);
    scx_bpf_create_dsq(DSQ_BACKUP_CORE, -1);
    for (__u32 i = 0; i < 256; i++) {
        if (i >= nr_cpus) break;
        scx_bpf_create_dsq(DSQ_NORMAL_BASE + i, -1);
    }
    return 0;
}

SEC("struct_ops/mzmo_exit")
void BPF_PROG(mzmo_exit, struct scx_exit_info *ei)
{
}

SEC(".struct_ops.link")
struct sched_ext_ops mzmo_ops = {
    .select_cpu = (void *)mzmo_select_cpu,
    .enqueue    = (void *)mzmo_enqueue,
    .dispatch   = (void *)mzmo_dispatch,
    .running    = (void *)mzmo_running,
    .stopping   = (void *)mzmo_stopping,
    .init       = (void *)mzmo_init,
    .exit       = (void *)mzmo_exit,
    .name       = "mzmo_swarm_ecc",
};
BPF_C

cat << 'CTRL_C' > "$CTRL_SRC"
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdbool.h>
#include <unistd.h>
#include <signal.h>
#include <string.h>
#include <errno.h>
#include <bpf/libbpf.h>
#include <bpf/bpf.h>
#include "mzmo_swarm_ecc.skel.h"
#include "mzmo_ecc.h"

struct mzmo_config {
    uint32_t nr_cpus;
    uint32_t reserved_cpus;
    uint32_t swarm_twist;
    uint64_t skip_thresh_ns;
    uint64_t fast_slice_ns;
    uint64_t norm_slice_ns;
};

struct mzmo_telemetry {
    uint64_t total_enqueued;
    uint64_t fast_jump_skips;
    uint64_t normal_dispatches;
    uint64_t backup_offloads;
    uint64_t overrun_demotions;
};

struct task_profile {
    uint64_t avg_runtime_ns;
    uint64_t last_start_ns;
    uint32_t demoted;
    uint32_t offload_flag;
};

struct runtime_sample_event {
    uint32_t pid;
    uint32_t tgid;
    uint32_t cpu;
    uint32_t flags;
    uint64_t runtime_ns;
};

static volatile sig_atomic_t keep_running = 1;
static int g_task_map_fd = -1;

static void sig_handler(int sig) {
    (void)sig;
    keep_running = 0;
}

static int handle_ringbuf_sample(void *ctx, void *data, size_t data_sz) {
    (void)ctx;
    if (data_sz < sizeof(struct runtime_sample_event) || g_task_map_fd < 0)
        return 0;

    const struct runtime_sample_event *ev = (const struct runtime_sample_event *)data;
    double rt_ms = (double)ev->runtime_ns / 1e6;

    mzmo_ecc_result_t res;
    uint32_t bucket = (ev->tgid * 17U) ^ ev->pid;
    mzmo_ecc_evaluate(bucket, ev->pid, rt_ms, rt_ms, &res);

    struct task_profile tp;
    uint32_t pid = ev->pid;
    if (bpf_map_lookup_elem(g_task_map_fd, &pid, &tp) == 0) {
        uint32_t want_offload = (res.is_slow_calc || res.in_transition) ? 1U : 0U;
        if (tp.offload_flag != want_offload) {
            tp.offload_flag = want_offload;
            bpf_map_update_elem(g_task_map_fd, &pid, &tp, BPF_ANY);
        }
    }
    return 0;
}

int main(int argc, char **argv) {
    uint32_t twist = 3;
    uint64_t skip_us = 140;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--twist") == 0 && i + 1 < argc) twist = (uint32_t)atoi(argv[++i]);
        if (strcmp(argv[i], "--skip-us") == 0 && i + 1 < argc) skip_us = (uint64_t)atoll(argv[++i]);
    }

    signal(SIGINT, sig_handler);
    signal(SIGTERM, sig_handler);

    if (mzmo_ecc_init(true) != 0) {
        fprintf(stderr, "Failed to initialize shared memory %s\n", MZMO_SHM_NAME);
        return 1;
    }

    struct mzmo_swarm_ecc_bpf *skel = mzmo_swarm_ecc_bpf__open();
    if (!skel) {
        fprintf(stderr, "Failed to open BPF skeleton\n");
        mzmo_ecc_close();
        return 1;
    }

    if (mzmo_swarm_ecc_bpf__load(skel)) {
        fprintf(stderr, "Failed to load BPF scheduler into kernel (verify CONFIG_SCHED_CLASS_EXT=y)\n");
        mzmo_swarm_ecc_bpf__destroy(skel);
        mzmo_ecc_close();
        return 1;
    }

    int nr_cpus = libbpf_num_possible_cpus();
    if (nr_cpus <= 0) nr_cpus = 4;

    uint32_t zero = 0;
    struct mzmo_config cfg = {
        .nr_cpus = (uint32_t)nr_cpus,
        .reserved_cpus = (nr_cpus > 2) ? 1 : 0,
        .swarm_twist = twist,
        .skip_thresh_ns = skip_us * 1000ULL,
        .fast_slice_ns = 250000ULL,
        .norm_slice_ns = 1500000ULL
    };
    bpf_map_update_elem(bpf_map__fd(skel->maps.cfg_map), &zero, &cfg, BPF_ANY);

    struct bpf_link *link = bpf_map__attach_struct_ops(skel->maps.mzmo_ops);
    if (!link) {
        fprintf(stderr, "Failed to attach struct_ops mzmo_swarm_ecc\n");
        mzmo_swarm_ecc_bpf__destroy(skel);
        mzmo_ecc_close();
        return 1;
    }

    g_task_map_fd = bpf_map__fd(skel->maps.task_map);
    int stats_fd = bpf_map__fd(skel->maps.stats_map);
    int rb_fd = bpf_map__fd(skel->maps.sample_ringbuf);

    struct ring_buffer *rb = ring_buffer__new(rb_fd, handle_ringbuf_sample, NULL, NULL);
    if (!rb) {
        fprintf(stderr, "Failed to create ring buffer consumer\n");
        bpf_link__destroy(link);
        mzmo_swarm_ecc_bpf__destroy(skel);
        mzmo_ecc_close();
        return 1;
    }

    struct mzmo_telemetry *percpu = calloc((size_t)nr_cpus, sizeof(struct mzmo_telemetry));
    uint32_t sec = 0;

    printf("[MZMO-CTRL] Live kernel sched_ext 'mzmo_swarm_ecc' active on %d CPUs (reserved=%u, twist=%u, skip=%lluus)\n",
           nr_cpus, cfg.reserved_cpus, cfg.swarm_twist, (unsigned long long)skip_us);

    while (keep_running) {
        ring_buffer__poll(rb, 250);
        static uint32_t polls = 0;
        if (++polls % 4 == 0) {
            sec++;
            if (bpf_map_lookup_elem(stats_fd, &zero, percpu) == 0) {
                uint64_t tot = 0, skips = 0, norm = 0, bkp = 0, dem = 0;
                for (int c = 0; c < nr_cpus; c++) {
                    tot   += percpu[c].total_enqueued;
                    skips += percpu[c].fast_jump_skips;
                    norm  += percpu[c].normal_dispatches;
                    bkp   += percpu[c].backup_offloads;
                    dem   += percpu[c].overrun_demotions;
                }
                uint64_t probes = 0, elided = 0, trans = 0, offloads = 0;
                double saved_ms = 0.0;
                mzmo_ecc_get_counters(&probes, &elided, &trans, &offloads, &saved_ms);

                printf("[t=%us] enq=%llu | jump_skip=%llu | mzmo_norm=%llu | backup_offload=%llu | dem=%llu | probes=%llu | ecc_elided=%llu | trans=%llu | saved=%.1fms\n",
                       sec,
                       (unsigned long long)tot,
                       (unsigned long long)skips,
                       (unsigned long long)norm,
                       (unsigned long long)bkp,
                       (unsigned long long)dem,
                       (unsigned long long)probes,
                       (unsigned long long)elided,
                       (unsigned long long)trans,
                       saved_ms);
                fflush(stdout);
            }
        }
    }

    free(percpu);
    ring_buffer__free(rb);
    bpf_link__destroy(link);
    mzmo_swarm_ecc_bpf__destroy(skel);
    mzmo_ecc_close();
    return 0;
}
CTRL_C

cat << 'BENCH_C' > "$BENCH_SRC"
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdbool.h>
#include <math.h>
#include <pthread.h>
#include <time.h>
#include <unistd.h>
#include <sched.h>
#include <sys/syscall.h>
#include "mzmo_ecc.h"

#define NUM_WORKERS 8
#define STEPS_PER_WORKER 1200
#define MAT_DIM 48

static uint64_t get_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

static int cmp_u64(const void *a, const void *b) {
    uint64_t va = *(const uint64_t *)a;
    uint64_t vb = *(const uint64_t *)b;
    return (va > vb) - (va < vb);
}

static double compute_tensor_step(double *vec, const double *mat, int dim, double driving_input) {
    double next[MAT_DIM];
    double norm_sq = 0.0;
    for (int r = 0; r < dim; r++) {
        double acc = driving_input * 0.05;
        const double *row = &mat[r * dim];
        for (int c = 0; c < dim; c++) {
            acc += row[c] * vec[c];
        }
        next[r] = tanh(acc);
        norm_sq += next[r] * next[r];
    }
    for (int i = 0; i < dim; i++) vec[i] = next[i];
    return sqrt(norm_sq / (double)dim);
}

typedef struct {
    int id;
    bool use_ecc_shm;
    uint64_t *samples_ns;
    uint64_t elided_steps;
    uint64_t full_steps;
} worker_arg_t;

static void *worker_fn(void *arg) {
    worker_arg_t *w = (worker_arg_t *)arg;
    uint32_t tid = (uint32_t)syscall(SYS_gettid);
    double mat[MAT_DIM * MAT_DIM];
    double vec[MAT_DIM];

    for (int r = 0; r < MAT_DIM; r++) {
        vec[r] = 0.25 + 0.01 * (double)((r + w->id) % 7);
        for (int c = 0; c < MAT_DIM; c++) {
            mat[r * MAT_DIM + c] = (r == c) ? 0.65 : (0.015 / (double)(1 + abs(r - c)));
        }
    }

    double last_compute_ms = 0.5;
    double state_norm = 0.5;

    for (int step = 0; step < STEPS_PER_WORKER; step++) {
        uint64_t t0 = get_ns();
        bool is_heavy = ((step + w->id) % 10 < 3);
        double regime_input = (step > 600 && step < 640) ? 1.85 : (0.35 + 0.0002 * (double)step);

        if (!is_heavy) {
            volatile double acc = state_norm;
            for (int k = 0; k < 600; k++) {
                acc = acc * 0.9999 + 0.0001 * regime_input;
            }
            state_norm = acc;
            sched_yield();
        } else {
            uint32_t bucket = (uint32_t)(w->id * 7 + (step % 4));
            mzmo_ecc_result_t res;
            mzmo_ecc_decision_t dec = MZMO_ECC_COMPUTE;

            if (w->use_ecc_shm) {
                dec = mzmo_ecc_evaluate(bucket, tid, state_norm, last_compute_ms, &res);
            }

            if (dec == MZMO_ECC_ELIDE_SNAPPED) {
                state_norm = res.predicted_state;
                w->elided_steps++;
            } else {
                uint64_t c0 = get_ns();
                for (int repeat = 0; repeat < 6; repeat++) {
                    state_norm = compute_tensor_step(vec, mat, MAT_DIM, regime_input);
                }
                uint64_t c1 = get_ns();
                last_compute_ms = (double)(c1 - c0) / 1e6;
                w->full_steps++;
                if (w->use_ecc_shm) {
                    mzmo_ecc_commit_ground_truth(bucket, state_norm, last_compute_ms);
                }
            }
        }
        uint64_t t1 = get_ns();
        w->samples_ns[step] = t1 - t0;
    }
    return NULL;
}

int main(int argc, char **argv) {
    bool use_ecc = (argc > 1 && argv[1][0] == '1');
    if (use_ecc) {
        if (mzmo_ecc_init(false) != 0) {
            fprintf(stderr, "Warning: shared memory %s not open; running without SHM ECC.\n", MZMO_SHM_NAME);
            use_ecc = false;
        }
    }

    pthread_t th[NUM_WORKERS];
    worker_arg_t args[NUM_WORKERS];
    size_t total = NUM_WORKERS * STEPS_PER_WORKER;
    uint64_t *all = malloc(total * sizeof(uint64_t));

    uint64_t wall0 = get_ns();
    for (int i = 0; i < NUM_WORKERS; i++) {
        args[i].id = i;
        args[i].use_ecc_shm = use_ecc;
        args[i].samples_ns = &all[i * STEPS_PER_WORKER];
        args[i].elided_steps = 0;
        args[i].full_steps = 0;
        pthread_create(&th[i], NULL, worker_fn, &args[i]);
    }

    uint64_t tot_elided = 0, tot_full = 0;
    for (int i = 0; i < NUM_WORKERS; i++) {
        pthread_join(th[i], NULL);
        tot_elided += args[i].elided_steps;
        tot_full += args[i].full_steps;
    }
    uint64_t wall1 = get_ns();

    qsort(all, total, sizeof(uint64_t), cmp_u64);
    double p50_us = (double)all[(size_t)(total * 0.50)] / 1000.0;
    double p95_us = (double)all[(size_t)(total * 0.95)] / 1000.0;
    double p99_us = (double)all[(size_t)(total * 0.99)] / 1000.0;
    double wall_ms = (double)(wall1 - wall0) / 1e6;
    double thru = (double)total / (wall_ms / 1000.0);

    printf("Wall: %.2f ms | Throughput: %.0f ops/s | p50: %.2f us | p95: %.2f us | p99: %.2f us | Heavy Full: %llu | Heavy Elided: %llu\n",
           wall_ms, thru, p50_us, p95_us, p99_us,
           (unsigned long long)tot_full, (unsigned long long)tot_elided);

    if (use_ecc) mzmo_ecc_close();
    free(all);
    return 0;
}
BENCH_C

bpftool btf dump file /sys/kernel/btf/vmlinux format c > "$VMLINUX_H"
arch="$(uname -m | sed 's/x86_64/x86/;s/aarch64/arm64/')"
clang -O2 -g -target bpf -D__TARGET_ARCH_"$arch" -I"$WORKDIR" -c "$BPF_SRC" -o "$BPF_OBJ"
bpftool gen skeleton "$BPF_OBJ" > "$SKEL_HDR"
gcc -O2 -Wall -fPIC -shared "$LIB_SRC" -lm -lrt -o "$LIB_SO"
gcc -O2 -Wall "$CTRL_SRC" -I"$WORKDIR" -L"$WORKDIR" -Wl,-rpath,"$WORKDIR" -lmzmo_ecc -lbpf -lelf -lz -lm -lrt -o "$CTRL_BIN"
gcc -O2 -Wall -pthread "$BENCH_SRC" -I"$WORKDIR" -L"$WORKDIR" -Wl,-rpath,"$WORKDIR" -lmzmo_ecc -lm -lrt -o "$BENCH_BIN"

cp "$LIB_SO" /usr/local/lib/
cp "$LIB_HDR" /usr/local/include/
ldconfig
ln -sf "$CTRL_BIN" /usr/local/bin/mzmo-sched
ln -sf "$BENCH_BIN" /usr/local/bin/mzmo-bench
INNER_BUILD
chmod +x "$WORKDIR/build_mzmo_local.sh"

if [[ -r /sys/kernel/btf/vmlinux ]]; then
    "$WORKDIR/build_mzmo_local.sh"
fi

cat << 'UNIT' > /etc/systemd/system/mzmo-sched.service
[Unit]
Description=MZMO + SwarmForm + Jump-Skip + Bayesian-OLS ECC Kernel Scheduler (sched_ext)
After=local-fs.target sys-kernel-debug.mount
ConditionPathExists=/sys/kernel/sched_ext

[Service]
Type=simple
ExecStartPre=/bin/bash -c '[ -x /opt/mzmo-sched-ext/mzmo_ecc_ctrl ] || /opt/mzmo-sched-ext/build_mzmo_local.sh'
ExecStart=/opt/mzmo-sched-ext/mzmo_ecc_ctrl --twist 3 --skip-us 140
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT

systemctl enable mzmo-sched.service
echo "root:mzmo" | chpasswd

apt-get clean
rm -rf /var/lib/apt/lists/* /root/setup_chroot.sh
EOF

chmod +x "$CHROOT_DIR/root/setup_chroot.sh"
chroot "$CHROOT_DIR" /root/setup_chroot.sh

log "Extracting vmlinuz and initrd for ISO boot..."
VMLINUZ=$(ls -1 "$CHROOT_DIR"/boot/vmlinuz-* | sort -V | tail -n1)
INITRD=$(ls -1 "$CHROOT_DIR"/boot/initrd.img-* | sort -V | tail -n1)
cp "$VMLINUZ" "$ISO_DIR/live/vmlinuz"
cp "$INITRD" "$ISO_DIR/live/initrd"

cleanup
trap - EXIT

log "Compressing rootfs into squashfs..."
mksquashfs "$CHROOT_DIR" "$ISO_DIR/live/filesystem.squashfs" -comp zstd -Xcompression-level 6 -e boot

log "Writing GRUB bootloader configuration..."
cat << 'GRUB' > "$ISO_DIR/boot/grub/grub.cfg"
set default="0"
set timeout=5

menuentry "Debian Bookworm + MZMO SwarmForm & Bayesian-OLS ECC Kernel Scheduler (Live)" {
    linux /live/vmlinuz boot=live components quiet splash
    initrd /live/initrd
}

menuentry "Debian Bookworm + Standard Linux EEVDF Kernel Scheduler (Baseline Comparison)" {
    linux /live/vmlinuz boot=live components systemd.mask=mzmo-sched.service
    initrd /live/initrd
}
GRUB

log "Generating bootable hybrid UEFI/BIOS ISO at $ISO_OUT..."
grub-mkrescue -o "$ISO_OUT" "$ISO_DIR" -- -volid "DEBIAN_MZMO"

log "Done! Bootable ISO generated at: $ISO_OUT"
log "Login: root / mzmo | Active scheduler: cat /sys/kernel/sched_ext/root/ops | Benchmark: mzmo-bench"