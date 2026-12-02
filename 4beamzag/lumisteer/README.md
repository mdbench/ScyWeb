# LumiSteer — MZMO Optical Phased-Array (OPA) & Free-Space Optical Steering

**2D silicon-photonic optical phased-array simulation using Morton Z-Order Middle-Out (MZMO) phase shifters for solid-state beam steering and off-axis speckle dispersion.**

---

## What `LumiSteer` Shows

`LumiSteer` (`lumisteer.html`) applies the **Morton Z-Order Middle-Out (MZMO)** traversal rule to **2D optical phased-array (OPA) emitter lattices** ($16 \times 16$, $32 \times 32$, and $64 \times 64$ emitters) for gimbal-less optical wavefront steering.

* **Free-Space Optical Beam & Wavefront:** Visualizes solid-state laser wavefronts steering toward a synchronized optical receiver while dispersing off-axis energy into low-level speckle when MZMO modulation is active.
* **Photonic Phase Shifters:** Shows per-emitter phase states across the 2D array split around Z-midpoint $M = N / 2$ along middle-out chains ($\alpha \leftarrow M \rightarrow \beta$).
* **Optical RX vs. Off-Axis Detector:** Contrasts a synchronized optical receiver (which conjugates the MZMO phase offset to focus the beam) against an unsynchronized off-axis detector, with a mode toggle to compare against a conventional coherent OPA.