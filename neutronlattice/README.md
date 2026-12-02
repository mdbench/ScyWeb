# NeutronLattice — MZMO Nuclear Fission & Neutronics Monte Carlo Acceleration

**2D reactor fuel-assembly Monte Carlo transport simulation using Morton Z-Order Middle-Out (MZMO) stratified source seeding and fission-density heat-map tallying.**

---

## What `NeutronLattice` Shows

`NeutronLattice` (`neutronlattice.html`) applies **Morton Z-Order Middle-Out (MZMO)** spatial indexing to a 2D reactor core lattice across $16 \times 16$, $32 \times 32$, and $64 \times 64$ tally meshes.

* **1. Monte Carlo Neutron Tracks:** Simulates random-walk neutron scattering, control-rod absorption, leakage, and U-235 fission multiplication across symmetric, flux-tilted, and center-enriched core loadings.
* **2. Fission Density Heat Map:** Displays accumulated cell-level fission counts as a live heat map so operators and researchers can spot interior power shifts or quadrant flux tilt visually at a glance.
* **3. $k_{\text{eff}}$ Convergence & Variance:** Compares generation-to-generation effective multiplication factor ($k_{\text{eff}}$) scatter when neutron source sites are seeded outward from Z-midpoint $M = N / 2$ ($\alpha \leftarrow M \rightarrow \beta$) versus unstratified independent random sampling.