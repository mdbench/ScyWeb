# PulseMesh — MZMO Distributed MIMO & Cooperative Relay Beamforming

**Distributed virtual-aperture beamforming simulation using Morton Z-Order Middle-Out (MZMO) phase coordination across relay nodes.**

---

## What `PulseMesh` Shows

`PulseMesh` (`pulsemesh.html`) applies the **Morton Z-Order Middle-Out (MZMO)** phase-dispersion rule to **distributed relay / virtual MIMO arrays** ($16 \times 16$, $32 \times 32$, and $64 \times 64$ virtual node scales).

* **Distributed Relay Topology & Beam:** Shows coordinated relay nodes steering a combined wavefront toward a cooperative target station while dispersing off-axis energy when MZMO modulation is active.
* **Relay Node Phase Weights:** Displays per-node phase states mapped across a Z-indexed aperture split around Z-midpoint $M = N / 2$ along dual middle-out chains ($\alpha \leftarrow M \rightarrow \beta$).
* **Target Station vs. External Observer:** Contrasts a cooperative receiver (which applies the conjugate MZMO phase offset to recover full array gain) against an external observer (which sees dispersed off-axis response), alongside a toggle to compare against a conventional coherent distributed beam.