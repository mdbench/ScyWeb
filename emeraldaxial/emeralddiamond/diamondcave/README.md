# DiamondCave

**Spatio-Temporal 4D Morton-Z Cyber Attack Attribution & Multi-Hop Relay Backtracking**

DiamondCave is a deterministic spatial-temporal attribution engine and log-analysis toolkit designed to recover the true command-and-control (C2) origin of coordinated network attacks when traffic is routed through multi-hop proxy relays and obscured by spoofing or low-volume forensic leaks.

---

## Core Problem Addressed

In multi-hop relay campaigns (such as traffic staged through compromised nodes across North, Central, and South America before hitting target infrastructure), naive spatial averaging or flat 2D centroid estimation pulls the inferred origin toward the dense proxy cloud rather than the upstream source.

DiamondCave addresses this by combining:

1. **4D Morton Z-Order Indexing (`encode_morton_4d` / `encodeMorton4D`)**: Interleaves four 8-bit quantized dimensions—latitude, longitude, normalized timeline progress (`u`), and signature/TTP phase—into a 32-bit Morton Z-order key (`part1By3_8`) to preserve multi-dimensional locality during candidate search.
2. **Logarithmic Temporal & Aperture Decay (`log_limit_k`)**: Weights earlier/anchor telemetry via a logarithmic curve (`0.35 + 1.65 * ln(1 + k * (1 - u)) / ln(1 + k)`) while contracting search aperture over time and confirmed forensic anchors.
3. **Upstream RTT & Signature Affinity Backtracking**: Uses observed hop-to-target distance, round-trip latency (`rtt_ms`), and TTP/signature similarity (`ttp_similarity`) alongside confirmed source anchors to score candidate coordinates and backtrack upstream.
4. **Drift Stabilization & Annealing (`adapt_drift`)**: Blends candidate updates with an exponential drift estimator (`(est + obs) * 0.5`) and Metropolis-style acceptance so sparse confirmed anchors anchor convergence without oscillating wildly.

---

## Included Components

* **`diamondcave.html`**: Interactive browser simulation and global coordinate map (`EmeraldDiamond GeoTrace`) featuring campaign topologies, live streaming telemetry, 4D Morton-Z backtrack rays, 2D centroid vs. 4D origin comparison, km error convergence chart, event log, and dark/light theme toggle.
* **`diamondcave_log_analyzer.py`**: Zero-dependency Python CLI tool that parses **IPFire**, **pfSense**, and **OpenWrt** firewall/system logs (plain text or `.gz`), scores events for spoofed relay hops vs. confirmed C2/leak indicators, runs the 4D Morton-Z origin estimator, and prints or exports a JSON attribution report.
* **`diamondcave_offline_analyzer.html`**: Self-contained, offline single-file HTML/CSS/JS web app where users can upload or paste IPFire, pfSense, or OpenWrt logs locally in the browser (with zero network calls) to inspect parsed events, filter by source/hop type, and compute the 4D Morton-Z origin estimate.

---

## Quick Start

### Browser Simulation (`diamondcave.html`)
Open `diamondcave.html` directly in a web browser, select a campaign topology and parameters in the left panel, and click **Stream Attack Telemetry** or **Step Wave**.

### Offline HTML Log Uploader (`log_analyzer.html`)
Open `log_analyzer.html` in any browser, select your firewall format (`auto`, `ipfire`, `pfsense`, `openwrt`) or optional C2/leak markers, upload a log file (or paste raw log lines), and run **Analyze Logs**.
- There is a test file called ipfire_log.txt that you can use to see ingest format. 