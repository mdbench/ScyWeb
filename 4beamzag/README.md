# 4BeamZag — Variable-Dimension MZMO Phased-Array & LPI Engine

**Planar phased-array beamforming simulation using Morton Z-Order Middle-Out (MZMO) dual-chain traversal across variable square aperture dimensions.**

---

## What `4BeamZag` Shows

`4BeamZag` (`4beamzag.html`) demonstrates how the **Morton Z-Order Middle-Out (MZMO)** traversal rule generalizes beyond fixed 64×64 pixel matrices to **variable 2D phased-array lattices** ($16 \times 16$, $32 \times 32$, and $64 \times 64$ elements) for directional wave steering and Low-Probability-of-Intercept (LPI) signaling.

* **Aperture Phase Matrix $\phi(x, y)$:** Displays the phase assigned to each element across a half-wavelength ($\lambda / 2$) planar grid, split from the Z-curve midpoint $M = N / 2$ along **Chain $\alpha$** ($M - 1 \rightarrow 0$) and **Chain $\beta$** ($M \rightarrow N - 1$) with odd-stride modular scattering.
* **Far-Field Radiation Pattern $(u, v)$ & Azimuth Cut:** Evaluates the 2D array factor across direction cosines $(u, v) \in [-1, 1]^2$ to compare:
  1. **Synchronized Receiver:** Applies the conjugate MZMO phase mask $-\phi_{\text{MZMO}}(x, y)$, collapsing the dispersed wavefront into a coherent directional mainlobe at the steered azimuth $(\theta_x)$ and elevation $(\theta_y)$ angles.
  2. **Unsynchronized Eavesdropper:** Lacks the MZMO trajectory key and sees the dispersed phase field flatten into a low-level isotropic noise floor without a sharp mainlobe peak.
  3. **Standard Unmodulated Array:** Uses pure linear phase steering without MZMO dispersion, showing conventional sidelobe structure.
* **Variable-Dimension Scaling:** Shows that MZMO is defined by the middle-out split of a $(2\log_2 W)$-bit Morton Z-curve for any $W \times W$ array ($N = W^2$), rather than being tied to a single fixed grid size.