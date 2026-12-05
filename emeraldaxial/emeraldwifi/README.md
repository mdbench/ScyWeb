# EmeraldWiFi

**EmeraldWiFi** is a browser-based RF link-budget simulator and hardware design blueprint exploring **spiral / Orbital Angular Momentum (OAM) phase fronts**, **multi-zone / spatial-phase MZMO routing**, and a manufacturing-oriented **EA-MZMO-RF1** transceiver SoC and **Uniform Circular Array (UCA)** reference specification.

> **Scope & Physics Note:** This project pairs real electromagnetic wave-propagation and link-budget physics (free-space path loss, thermal noise floor, multipath fading, wall attenuation, off-axis beam divergence, timing jitter, and Shannon capacity bounds) with simulated deterministic slot/jump packet routing and MAC/ARQ behavior. Browser tabs cannot directly drive raw RF hardware or transmit live 802.11 frames; physical RF experiments require dedicated RF front-ends, phased-array/UCA hardware, SDRs, or test instruments.

---

## Architecture Overview

EmeraldWiFi is organized around two complementary views in a single-file, zero-dependency HTML/CSS/JavaScript architecture:

1. **RF Physics & Packet Simulator**
   * **Link Budget & Noise:** Models Free-Space Path Loss (FSPL), thermal noise floor across channel bandwidth and receiver noise figure, wall attenuation (e.g., drywall, brick, concrete), Rician/Rayleigh fading, off-axis OAM divergence, and clock jitter against slot guard windows.
   * **Flat 2D Planar Coverage & UCA Aperture:** Renders expanding 2D spiral wavefronts, constructive/destructive multipath zones, pruned high-hit outer sectors, deterministic jump/auth/return packet paths, and an 8-element UCA phase and inter-mode crosstalk view across OAM modes $l \in \{-2, -1, 0, +1, +2\}$.
   * **Framing, Auth & ARQ:** Simulates MTU payload fragmentation, WPA3-SAE passphrase validation, CRC error checks, and automatic ARQ retransmissions under degraded SNR or jitter.

2. **EA-MZMO-RF1 Transceiver SoC & UCA Blueprint**
   * **Silicon & PCB Reference:** Targets a **28nm RF-CMOS QFN-68** transceiver SoC paired with a **4-layer Rogers RO4350B / FR4** RF PCB layout.
   * **Dynamic Geometry & BOM:** Computes half-wavelength ($\lambda/2$) element spacing and UCA ring radii across configurable bands (**2.45 GHz**, **5.8 GHz**, **6.0 GHz**, and **28 GHz**), alongside a production Bill of Materials (BOM), MMIO register map, and JSON specification export.

---

## Supported Bands & Key Parameters

| Parameter / Band | Typical Range / Options | Physical & System Role |
| :--- | :--- | :--- |
| **Carrier Bands** | 2.45 GHz, 5.8 GHz, 6.0 GHz, 28 GHz | Sets wavelength $\lambda$, array spacing, wall penetration, and channel bandwidth |
| **Array Topology** | Uniform Circular Array (UCA) + MZMO core | Generates progressive spiral/helical phase shifts and spatial/mode separation |
| **Obstructions** | Clear LOS, Drywall, Brick, Concrete | Models penetration loss and multipath scattering/fading |
| **Timing & Jitter** | Deterministic slot schedule + clock jitter | Tests guard-window margin and frame retransmission recovery |
| **Hardware Target** | 28nm RF-CMOS QFN-68 + 4-layer PCB | Provides a manufacturable silicon, register, and BOM baseline |

---

## Getting Started

Because EmeraldWiFi is built as a standalone, offline-first single-file HTML application:

1. Open the simulator HTML file directly in any modern desktop or mobile browser (no build step, bundler, or external CDN required).
2. Adjust **frequency band**, **distance**, **wall obstruction**, **turbulence/jitter**, and **WPA3 passphrase / payload** in the **RF Physics & Packet Simulator** tab to observe SNR, modulation/coding adaptation, packet delivery, and ARQ retries.
3. Switch to the **EA-MZMO-RF1 Blueprint** tab to inspect calculated $\lambda/2$ spacing, UCA dimensions, BOM items, and MMIO registers, or export the specification as JSON.

---

## Project Goals & Next Steps

* Validate link-budget assumptions and mode crosstalk across sub-6 GHz and mmWave parameters.
* Prototype baseband/MAC packet framing and authentication logic on Linux/OpenWrt or SDR testbeds before committing to PCB/IC bring-up.
* Maintain clear separation between simulated deterministic scheduling/routing and real-world physical RF channel impairments.