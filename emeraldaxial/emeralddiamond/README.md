# EmeraldDiamond

**Method of Original Derivation — 4D Morton-Z Firing Angle & Point-of-Origin Statistical Engine**

EmeraldDiamond is a self-contained, single-file browser simulation and benchmarking engine designed to recover the true initiating firing angle ($\theta = \arctan(\beta_1)$) and point of origin ($y_0$) of a dynamic trajectory when early measurements suffer from heavy left-tail launch turbulence, ignition shock, or skewed burst sampling.

---

## Core Problem Addressed

Standard 2D Ordinary Least Squares (OLS) assigns equal leverage to every observation. When a system experiences large transient distortion near launch ($u \to 0$) before settling into a linear conservation regime on the back half ($u \to 1$), early outliers and dense burst sampling pull the flat 2D regression line away from the true initiating vector.

EmeraldDiamond resolves this by decoupling trajectory estimation from left-tail noise through four mechanisms:

1. **4D Morton Z-Order Angular Search (`encodeMorton4D`)**: Candidate firing angles and origin offsets are indexed along a deterministic 4D bit-interleaved space-filling spiral (`part1By3_8`), preserving multi-dimensional locality across angular step, radial aperture, normalized progress $u$, and harmonic phase.
2. **Logarithmic Containment Envelope (`logLimitK`)**: Search radii and trajectory tolerance bands expand logarithmically near the turbulent launch zone ($u = 0$) and tighten onto the linear spine along the stabilized back half ($u = 1$).
3. **Asymmetric Huber-Tunnel Loss & Inverse-Density De-Skewing (`evaluateMortonLogTunnelLoss`)**: Combines logarithmic stabilization weighting ($0.25 + 1.75 \cdot \frac{\ln(1 + k u)}{\ln(1 + k)}$) with inverse-probability de-skewing ($p_i^{-0.32}$) and a Huber residual envelope so early launch spikes cannot twist the firing angle.
4. **Adaptive Drift & Simulated Annealing (`adaptDrift`)**: Evaluates spiral proposals against a cooling temperature schedule and blends accepted states with an exponential drift estimator (`(est + obs) * 0.5`).

---

## Features & Architecture

### 1. Live Derivation Simulator (`Live Derivation Simulator` Tab)
- **Dataset Configuration**:
  - Generates deterministic synthetic trajectories (`mulberry32` PRNG) from $N = 200$ to $10,000$ rows featuring decaying exponential left-tail launch shock ($4.6 e^{-6.5u}(0.65 + 0.55\sin(28u))$) that stabilizes downstream onto $y = 1.45x - 0.50$ ($\theta = 55.41^\circ$).
  - Supports custom CSV file ingestion with automatic header detection and dynamic Predictor ($X$) / Target ($Y$) column mapping.
- **Sampling Regimes**:
  - **Left-Tail Skew**: Heavy sampling concentrated in the noisy launch zone ($w \propto e^{-5.2 \alpha u}$).
  - **Left-Tail Scarce**: Sparse launch observations with dense back-half sampling.
  - **Launch + Endstate Extremes**: Bimodal sampling at trajectory boundaries.
  - **Unbiased Uniform**: Control baseline.
- **4D Spiral & Envelope Controls**:
  - Adjust 4D Morton-Z spiral ray count ($N \in [8, 36]$), Swarmform spiral pitch (`2tangno4` phase offset), logarithmic envelope curvature ($k \in [1.0, 25.0]$), and firing-angle lock tolerance ($0.25^\circ$ to $5.00^\circ$).
- **Real-Time Visual Telemetry**:
  - **4D Morton-Z Angular Search Aperture**: Polar projection of accepted vs. rejected 4D spiral proposals ($\Delta\theta$ vs. $\Delta y_0$) inside logarithmic containment rings.
  - **Superimposed Trajectory Canvas**: Renders ground truth, flat 2D OLS, the 4D log-bounded tunnel sheath, origin firing vertex, and streamed samples simultaneously.
  - **Convergence Speed Chart & Telemetry Log**: Tracks firing-angle error ($\Delta\theta$) per sample batch, execution time in milliseconds, and origin error ($\Delta y_0$).

### 2. Multi-Scale Benchmark Sweep (`Results & Scale Benchmark` Tab)
- Executes an automated head-to-head Monte Carlo sweep across dataset scales $N \in \{250, 1000, 2500, 5000, 10000\}$ under left-tail skew.
- Compares samples required to reach firing-angle lock ($\Delta\theta \le \text{tolerance}$), sample savings percentage, cumulative compute time (ms), and final angular error between EmeraldDiamond 4D and Flat 2D OLS.

---

## Key Functions

| Function | Purpose |
| :--- | :--- |
| `encodeMorton4D(x, y, z, w)` | Interleaves four 8-bit coordinates into a 32-bit 4D Morton Z-order index via `part1By3_8`. |
| `buildSyntheticRows(numRows, seedOffset)` | Generates reproducible trajectory datasets with decaying left-tail launch turbulence. |
| `drawSkewedSampleFrom(pairs, xMin, xMax, cfg, localRng)` | Draws weighted samples according to the active skew regime and severity $\alpha$. |
| `evaluateMortonLogTunnelLoss(...)` | Computes the de-skewed, log-weighted Huber tunnel loss for candidate slope/intercept pairs. |
| `buildMortonParticles(cfg)` | Generates and Z-sorts candidate angular perturbations along the 4D Swarmform spiral. |
| `stepStream(cfg)` | Advances one streaming batch, updates 2D OLS and 4D Morton-Z estimates, and records convergence metrics. |
| `runMultiScaleSweep()` | Benchmarks 4D vs. 2D convergence speed and sample efficiency across five dataset scales. |

---

## Usage

No build tools, package managers, or external dependencies are required:

1. Open `emeralddiamond.html` directly in any modern web browser.
2. Select a synthetic scale or upload a two-column numeric `.csv` file.
3. Configure the sampling skew regime, batch size, and 4D Morton-Z spiral parameters, then click **Stream & Derive Angle** (or **Step Batch**).
4. Switch to the **Results & Scale Benchmark** tab and click **Run Multi-Scale Benchmark Sweep** to evaluate scaling behavior across $N = 250$ to $10,000$ rows.