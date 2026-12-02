# AcousticGrid — MZMO Underwater Transducer Array & Covert Sonar

**2D acoustic transducer beamforming simulation using Morton Z-Order Middle-Out (MZMO) phase dispersion for directional underwater telemetry.**

---

## What `AcousticGrid` Shows

`AcousticGrid` (`acousticgrid.html`) extends the **Morton Z-Order Middle-Out (MZMO)** traversal rule from electromagnetic phased arrays to **planar underwater acoustic transducer grids** ($16 \times 16$, $32 \times 32$, and $64 \times 64$ elements).

* **Water Column & Acoustic Wavefront:** Visualizes directional acoustic wavefronts steered toward a cooperative hydrophone or AUV while scattering off-axis energy when MZMO modulation is active.
* **Transducer Phase Delays:** Shows element-level phase values across the planar transducer lattice split around Z-midpoint $M = N / 2$ along dual middle-out chains ($\alpha \leftarrow M \rightarrow \beta$).
* **Cooperative vs. Passive Listener:** Contrasts a synchronized receiver (which conjugates the MZMO phase offset to recover full directivity gain) against an unsynchronized passive listener (which sees dispersed off-axis energy and scrambled bearing cues), alongside a toggle to compare against a conventional unmodulated sonar beam.