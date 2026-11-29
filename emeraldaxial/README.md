# EmeraldAxial

**EmeraldAxial** is a deterministic, zero-dependency HTML5/JavaScript proof-of-concept simulator modeling a coaxial dual-laser waveguide architecture (`532 nm` hollow emerald-cyan sheath + `1064 nm` near-infrared core), `Swarmform` collision-free spiral sub-beam routing, and transition-interval `PEEK+AMP` reactive trajectory control.

---

## Overview

Long-range optical power delivery and high-energy laser propagation face three primary failure modes: thermal blooming and medium scattering, axial pointing drift under turbulence, and premature peak-intensity breakdown inside the transit channel. **EmeraldAxial** integrates three coupled control layers into a single 10 Hz discrete-time simulation loop to mitigate these losses:

1. **Coaxial Hollow-Sheath Waveguide (`532 nm`):** A hollow Laguerre-Gaussian outer ring encapsulates the inner transmission channel, shielding the core from thermal gradients and serving as a real-time refractive distortion probe.
2. **`Swarmform` Spiral Core Routing (`1064 nm` NIR):** Instead of firing a single monolithic beam, core energy is distributed across $N$ interleaved, non-intersecting logarithmic spiral trajectories (`2tangno4` phase indexing) bounded inside the inner sheath radius $R_{\text{core}}$, converging only near the target plane.
3. **Transition-Interval `PEEK+AMP` Loop (`adaptDrift`):** At discrete transition ticks (`t % pumpInterval == 0`), the system samples medium drift from the outer sheath, updates its adaptive velocity/drift estimator, re-centers the `Swarmform` coordinate matrix onto the waveguide axis, and injects staged pump energy without driving the channel into saturation.

---

## Mathematical & Control Model

At each 10 Hz tick ($\Delta t = 0.1\text{ s}$), the simulation updates the coupled optical and spatial state:

* **Perturbation & Sheath Shielding:** External atmospheric/thermal drift grows quadratically with normalized time ($t_{\text{norm}}^2$) plus deterministic LCG jitter, attenuated by the hollow sheath containment factor $(1 - 0.86 \cdot P_{\text{sheath}})$.
* **Axial Propagation Distance:** Forward distance advances each tick proportional to the configured propagation rate (up to $c = 299,792.458\text{ km/s}$) scaled by the active core energy ratio ($E_{\text{core}} / E_{\text{max}}$).
* **Swarmform Radial Containment & Separation:** Each sub-beam node $i \in \{0, \dots, N-1\}$ follows a deterministic golden-angle/spiral trajectory with radius $r_i(t) < R_{\text{core}}$. Containment holds on a tick if and only if all $N$ sub-beams remain strictly inside $R_{\text{core}}$, core energy remains positive, and minimum pairwise sub-beam separation exceeds the collision threshold.
* **Reactive Steering (`adaptDrift`):** On `PEEK+AMP` intervals, drift estimates update via midpoint damping (`(est + obs) * 0.5`) while `steerOffset` realigns the inner spiral matrix center to cancel accumulated waveguide bend (`axisErr -> 0.00 mm`). Between peeks, trajectory steering extrapolates forward using the adaptive drift state.

---

## Other Project

* This project expands on the Spaceship Flight methodology called [Emerald Ship](https://github.com/mdbench/mdbench/blob/main/projects/emeraldsurge/Screenshot%202026-11-27%202.26.02%20PM.png) available in [my personal repository](https://github.com/mdbench/mdbench). The goal of my [EmeraldSurge](https://github.com/mdbench/mdbench/tree/main/projects/emeraldsurge) project is to prove that transition states are extremely predictive. I noticed that the SwarmForm modeling of 2tangno4 could be used to make a theoretical laser that could go extremely long distances, proving the thesis of EmeraldSurge while also showcasing the design of [Emerald Ship](https://github.com/mdbench/mdbench/blob/main/projects/emeraldsurge/emeraldship.html) using the same properties.

---
