# ReflectGrid — MZMO Reconfigurable Intelligent Surface (RIS) Beam Shaping

**Programmable metasurface reflection simulation using Morton Z-Order Middle-Out (MZMO) unit-cell phase control for directional wave redirection and off-axis dispersion.**

---

## What `ReflectGrid` Shows

`ReflectGrid` (`reflectgrid.html`) applies the **Morton Z-Order Middle-Out (MZMO)** phase-dispersion rule to **2D Reconfigurable Intelligent Surface (RIS) metasurface grids** ($16 \times 16$, $32 \times 32$, and $64 \times 64$ unit cells).

* **RIS Reflection & Coverage Zone:** Visualizes incident wavefronts striking the metasurface panel and reflecting at steering angle $\theta$ toward an authorized user terminal while dispersing off-axis reflections in MZMO mode.
* **Metasurface Unit-Cell Phases:** Shows per-cell reflection phase weights across the 2D lattice split around Z-midpoint $M = N / 2$ along dual middle-out chains ($\alpha \leftarrow M \rightarrow \beta$).
* **User Terminal vs. Off-Axis RX:** Contrasts an authorized receiver (which conjugates the MZMO phase mask to lock onto the reflected wavefront) against an unauthorized off-axis receiver, alongside a toggle to compare against a conventional anomalous RIS beam.