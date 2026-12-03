# HiveCircuit

An experimental hardware and systems simulation comparing **HiveCircuit**—a coordinate-addressed architecture combining a **16 GB Morton Z-order eMMC cell array**, a **volatile 2D Spiral RAM micro-module cache**, and a **pruned circular deep-border eMMC flash tier (up to 256 GB)** with **jump-skip routing**—against a conventional shared-bus motherboard.

---

## Architectural Overview

Traditional motherboard designs route memory and storage requests centrally through an Integrated Memory Controller (IMC), shared bus traces, filesystem/inode metadata lookups, Logical Block Address (LBA) translation tables, and a single Flash Translation Layer (FTL) queue. Under concurrent workloads, queue buildup and bus contention increase access latency.

**HiveCircuit** explores an alternative layout built around spatial coordinates and direct chord traversal:

* **Central CPU Core (`M`):** Initiates requests and coordinates coordinate-based lookups without forcing every read/write through a single centralized FTL/bus choke point.
* **Volatile 2D Spiral RAM Micro-Modules (`R0..Rn`):** Arranged along a 2D spiral around the core with calibrated phase lag (`Δt`) to avoid RAM collisions. Acts as a fast volatile staging/working cache that clears on power cycle (`Power Cycle`).
* **16 GB Morton Z-Order eMMC Array:** A 2D grid (`8×8`, `16×16`, or `32×32`) of compact pixel-sized eMMC cells mapped via 2D bit-interleaved Morton Z-order (`morton2D(x, y)`), totaling **16.0 GB** across the array (`256 MB`, `64 MB`, or `16 MB` per cell).
* **Pruned Circular Deep-Border eMMC Flash (Up to 256 GB):** Concentric circular border rings (`D0`–`D7`) around the inner Morton grid store long-term persistent files addressed by coordinate and depth (`F(x,y)@Z:D#`). Circular geometry eliminates rectangular corner dead zones, while **average-hit pruning** omits low-probability sectors/banks below a configurable hit-rate cutoff.
* **Jump-Skip Routing:** Spiral micro-modules and the core route across radial/spiral chords directly to active border coordinates and inner Morton cells, bypassing traditional pointer/inode chases and staging retrieved data into the 16 GB Morton eMMC tier and volatile spiral RAM cache.

---

## Coordinate Addressing & Capacity Math

* **Morton Z-Order Interleaving:** Maps 2D coordinates `(x, y)` to a single Z-order index `Z` by interleaving the bits of `x` and `y`.
* **Deep Border File Coordinates:** Formatted as `F(xx,yy)@Z<z>:D<depth>`, linking a 2D Morton coordinate, Z-index, and circular depth ring (`D0` through `D7`).
* **16 GB Morton Grid Scaling:**
  $$\text{MB per eMMC Cell} = \frac{16,384\text{ MB}}{\text{dim}^2}$$
  * `8 × 8` (`64` cells): `256 MB` per cell (`16.0 GB` total)
  * `16 × 16` (`256` cells): `64 MB` per cell (`16.0 GB` total)
  * `32 × 32` (`1024` cells): `16 MB` per cell (`16.0 GB` total)
* **Circular Border Pruning:** Evaluates angular alignment with spiral RAM micro-modules and depth-ring bias (`D0` vs. deeper rings), keeping banks meeting or exceeding `cutoff × average_expected_hits` and pruning colder banks.

---

## Simulation Controls (`hivecircuit_real.html`)

* **Expandable Border eMMC:** Scales nominal outer border flash (`32 GB`, `64 GB`, `128 GB`, `256 GB`) across concentric depth rings (`D0`–`D7`), showing active vs. pruned banks and effective active capacity.
* **Avg-Hit Pruning Cutoff:** Adjusts the threshold (`0.40x`–`1.60x` average hit rate) used to prune low-hit circular border sectors.
* **16 GB Morton eMMC Grid:** Switches the Morton grid between `8×8`, `16×16`, and `32×32` while maintaining a **16.0 GB** total Morton eMMC capacity.
* **Rate, Speed, Depth Bias & Cache/Border Mix:** Controls request arrival rate, simulation speed multiplier, shallow-to-deep ring bias, and the split between cached spiral RAM reads and border fetches.
* **Pause / Burst / Power Cycle:**
  * **Pause / Resume Simulation:** Freezes or resumes real-time animation and telemetry.
  * **Fetch 32 Deep Border Files:** Dispatches a burst of coordinate-addressed border requests.
  * **Power Cycle (Wipe Volatile Cache):** Clears volatile spiral RAM cache occupancy back to `0 MB` while preserving persistent Morton eMMC and border eMMC state.

---

## Real-Time Usage, Longevity & OS / Firmware Notes

* **Multi-Year Endurance & Wear:** While a board's passive/interconnect hardware can run for years, flash/eMMC cells have finite program/erase (P/E) endurance and temperature-sensitive retention. Keeping hot reads in volatile spiral RAM, avoiding unnecessary outer-ring rewrites, and applying wear leveling + write coalescing are critical for multi-year real-time operation—especially when pruning concentrates traffic onto high-hit sectors.
* **OS & BIOS/Firmware Interface:**
  * **Linux** is the most adaptable mainstream OS via custom device trees/ACPI tables and kernel block/memory drivers translating standard I/O into Morton/border coordinates.
  * **Windows** requires standard platform firmware expectations (UEFI/ACPI) and compatible/signed storage or memory drivers abstracting non-standard memory/storage semantics.
  * **macOS** faces steep platform, firmware, and hardware-ecosystem constraints on custom non-Apple hardware.
  * **BIOS / Early Firmware:** Needs a minimal memory/boot interface that reports usable address maps, initializes memory/cache regions, and loads boot artifacts while handing off detailed coordinate routing, wear leveling, and staging policy to OS-level drivers.

---

## Status

Prototype browser simulation (`hivecircuit_real.html`) for exploring spatial routing, pruning, and latency trade-offs. Simulation timing figures represent relative architectural behavior rather than silicon-verified benchmarks.