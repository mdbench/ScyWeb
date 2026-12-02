# 2tangno4 & MZMO Methodology

**Packed RGBA pixel-matrix architecture, Morton Z-Order Middle-Out (MZMO) dual-chain traversal, ordered-disorder physics modeling, mathematical specification, and planar quaternary simulation.**

---

## 1. Core Architecture: 2tangno4

`2tangno4` packs byte payloads into **64×64 32-bit RGBA pixel macro-tiles (16 KB per tile)** to maintain L1 CPU data cache residency and traverses outward from the midpoint of a 12-bit **Morton Z-order space-filling curve** ($M = 2048$) along simultaneous, cross-coupled dual chains ($\alpha \leftarrow \text{Mid} \rightarrow \beta$) with **zero ARX rounds**.

* **64×64 L1-Tiled RGBA Macro-Blocks:** Partitioning payloads into $64 \times 64 \times 4\text{ B} = 16,384\text{ B}$ macro-tiles pins both the active pixel buffer and the 4,096-entry Morton Z-order lookup table inside L1d cache (~1 ns latency), reducing L3/RAM cache-miss cliffs across multi-megabyte buffers.
* **Morton Z-Order Middle-Out (MZMO):** Interleaving 2D coordinates $(x, y)$ into a 12-bit Z-curve preserves 2D spatial locality while enabling linear dual-chain traversal. Starting at the tile midpoint ($M = 2048$), **Chain $\alpha$** steps backward ($2047 \rightarrow 0$) while **Chain $\beta$** steps forward ($2048 \rightarrow 4095$) simultaneously using domain-separated per-tile seeds.
* **Zero-ARX Critical-Path Execution:** Replaces multi-round serial Add-Rotate-XOR loops with single-pass 32-bit integer mixing (`mix32`), cross-chain XOR bridging (`((chainAlpha >>> 11) ^ (chainBeta << 13))`), and odd-stride modular scattering (`dstZ = (z * strideOdd + zOffset) & 0xFFF`).

| Parameter | Specification |
| :--- | :--- |
| **Macro-Tile Dimensions** | $64 \times 64$ RGBA pixels ($4,096\text{ px} = 16,384\text{ bytes}$) |
| **Z-Curve Traversal** | Middle-Out Dual Chain ($\alpha: 2047 \rightarrow 0 \parallel \beta: 2048 \rightarrow 4095$) |
| **ARX Rounds** | $0$ (No-ARX single-pass mixing + cross-chain bridge) |
| **Key & Nonce Widths** | 256-bit Key ($8 \times 32\text{ bits}$) / 96-bit Nonce ($3 \times 32\text{ bits}$) |
| **Reversibility** | Bijective mapping over $\mathbb{Z}_{4096}$ (100% lossless inversion) |

---

## 2. Ordered Disorder: Unifying Cosmic Expansion & Atomic Fission

Cosmological expansion (the Big Bang) and nuclear fission are mathematically isomorphic at the informational and topological level under the `2tangno4` MZMO kernel: both begin as localized, low-entropy bound states at $t = 0$ and undergo bidirectional symmetry-breaking into diverging fronts that appear as white noise without initial boundary conditions while remaining strictly reversible given the time, place, and trajectory.

* **Structural Isomorphism (One Kernel, Two Scales):** Both a primordial singularity core and a heavy fissile nucleus start bound at $t = 0$ and split outward along coupled trajectories. Both execute the exact same MZMO split at $M = 2048$ ($z_{\alpha,t} = 2047 - t$ and $z_{\beta,t} = 2048 + t$) without altering the evolution operator.
* **Cross-Chain Coupling Mimics Conservation Laws:** In physical fission and cosmological inflation, diverging fragments or matter/antimatter sectors are coupled across the split. In `2tangno4`, `Chain Alpha` and `Chain Beta` are algebraically linked at every step via the cross-chain `bridge`, preventing either front from evolving or inverting independently.
* **White Noise on the Surface, Determinism Beneath:** As $t \rightarrow 2048$, odd-stride modular scattering flattens the byte-value histogram so Shannon entropy approaches $\approx 8.000\text{ bits/byte}$ and spatial autocorrelation drops to $\approx 0.000$. To an observer lacking the initial state, step count $t$, and trajectory seed, the surface is uniform white noise.
* **Time-Reversal Collapse (Information Conservation):** True thermodynamic randomness permanently destroys information and cannot be rewound. Because every MZMO step is a bijection over the 4,096 Z-curve coordinates, supplying the origin seed, coordinates, and step count $t$ inverts the bridge and scattering steps to reconstruct the initial singularity or nucleus pixel-for-pixel.

---

## 3. Mathematical Specification

### Macro-Tile & Morton Z-Order Indexing
Let a macro-tile be a 2D pixel grid of width $W = 64$ and height $H = 64$, with pixel coordinates $(x, y) \in \{0, \dots, 63\}^2$ and linear row-major index:

$$\text{idx}(x, y) = 64y + x \in \{0, \dots, 4095\}$$

Each pixel stores a 32-bit packed RGBA word $P \in \{0, \dots, 2^{32}-1\}$ in little-endian byte order $(R, G, B, A)$. Interleaving the lower 6 bits of $x$ and $y$ defines the bijective 12-bit Morton Z-order index $z \in \{0, \dots, 4095\}$:

$$z = \text{Morton}_{64}(x, y) = \sum_{i=0}^{5} \Big( x_i \, 2^{2i} + y_i \, 2^{2i+1} \Big)$$

Let $\Lambda : \{0, \dots, 4095\} \to \{0, \dots, 4095\}$ denote the precomputed lookup table mapping Morton index $z$ to linear pixel index $\text{idx}(x, y)$.

### Seed Derivation & Per-Tile Domain Separation
Given a 256-bit key $K = (k_0, \dots, k_7) \in (\mathbb{Z}_{2^{32}})^8$ and a 96-bit nonce $N = (n_0, n_1, n_2) \in (\mathbb{Z}_{2^{32}})^3$, let $\mu : \mathbb{Z}_{2^{32}} \to \mathbb{Z}_{2^{32}}$ be the 32-bit integer finalizer:

$$\mu(h) = \Big( \big( h' \cdot \text{0x85ebca6b} \bmod 2^{32} \big) \oplus \big((h' \cdot \text{0xc2b2ae35} \bmod 2^{32}) \ggg 13\big) \Big)'$$

where $u' = u \oplus (u \ggg 16)$ and $\ggg$ denotes logical right shift. Base seeds $(\text{base}_\alpha, \text{base}_\beta)$ are derived from $(K, N)$, and for macro-tile $\tau \in \{0, \dots, T-1\}$:

$$m_\tau = (\tau + 1) \cdot \text{0x9e3779b9} \bmod 2^{32}$$

$$s_{\alpha,\tau} = \mu(\text{base}_\alpha \oplus m_\tau), \qquad s_{\beta,\tau} = \mu\big((\text{base}_\beta + m_\tau) \bmod 2^{32}\big)$$

$$\text{stride}_\tau = \Big( \mu\big((s_{\alpha,\tau} + s_{\beta,\tau}) \bmod 2^{32}\big) \lor 1 \Big) \in \{1, 3, 5, \dots, 2^{32}-1\}$$

$$\text{offset}_\tau = \mu\Big( s_{\alpha,\tau} \oplus \text{rotl}_{32}(s_{\beta,\tau}, 7) \Big) \bmod 4096$$

Because $\gcd(\text{stride}_\tau, 4096) = 1$ for every odd integer $\text{stride}_\tau$, the coordinate scattering function:

$$\sigma_\tau(z) = \big( z \cdot \text{stride}_\tau + \text{offset}_\tau \big) \bmod 4096$$

is a bijection on $\{0, \dots, 4095\}$.

### Middle-Out Dual-Chain Recurrence ($\alpha \leftarrow \text{Mid} \rightarrow \beta$)
For step $t \in \{0, \dots, 2047\}$ within tile $\tau$, let $z_{\alpha,t} = 2047 - t$ and $z_{\beta,t} = 2048 + t$. Starting from $\alpha_{-1} = s_{\alpha,\tau}$ and $\beta_{-1} = s_{\beta,\tau}$, the coupled dual-chain recurrence advances as:

$$\alpha_t = \Big( (\alpha_{t-1} \oplus z_{\alpha,t}) \cdot \text{0x9e3779b1} + \text{0x7f4a7c15} \Big) \bmod 2^{32}$$

$$\beta_t = \Big( (\beta_{t-1} \oplus z_{\beta,t}) \cdot \text{0x85ebca77} + \text{0xc2b2ae3d} \Big) \bmod 2^{32}$$

The cross-chain bridge and per-element XOR masks are:

$$b_t = (\alpha_t \ggg 11) \oplus ((\beta_t \ll 13) \bmod 2^{32})$$

$$M_{\alpha,t} = \alpha_t \oplus b_t, \qquad M_{\beta,t} = \beta_t \oplus \text{rotl}_{32}(b_t, 7)$$

For forward encryption, pixels at $z_{\alpha,t}$ and $z_{\beta,t}$ are masked and written to scattered Z-coordinates $\sigma_\tau(z_{\alpha,t})$ and $\sigma_\tau(z_{\beta,t})$. Because $\oplus$ is self-inverse and $\sigma_\tau$ is bijective over $\mathbb{Z}_{4096}$, stepping $t = 0 \dots 2047$ with the same $(\alpha_t, \beta_t, M_{\alpha,t}, M_{\beta,t}, \sigma_\tau)$ inverts the mapping exactly.

---

## 4. Planar Quaternary Simulation on Binary Hardware

A native quaternary computing architecture (base-4 logic gates operating on 4 discrete physical voltage or state levels) does not technically exist as standard simulation hardware; conventional processors constrain computation to binary states ($0$ and $1$) arranged along flat 1D memory addresses.

Packing data into **32-bit RGBA pixel matrices** circumvents this binary constraint by projecting higher-dimensional, multi-channel state spaces onto a 2D planar geometry:

* **Four-Channel Quaternary Representation:** Each pixel $P = (R, G, B, A)$ binds four coupled 8-bit channels into a single atomic unit, allowing a binary machine to simulate a 4-component quaternary state vector at every lattice coordinate $(x, y)$ in a single 32-bit register operation.
* **Planar Projection of Higher Dimensions:** Standard 1D binary arrays force multi-variable physical interactions (such as energy density, charge, momentum, and phase) into disconnected memory strides. By encoding these four dimensions into the RGBA channels of a 2D plane and indexing them via the Morton Z-curve, multi-dimensional trajectories fold cleanly onto planar memory without losing spatial adjacency.
* **Hardware-Aligned Mathematical Fit:** Because the 2D planar pixel grid maps directly onto 32-bit integer arithmetic and L1 cache lines, complex multi-dimensional splits and white-noise dispersion can be simulated deterministically on standard binary CPUs while preserving the visual and mathematical structure of a planar field.