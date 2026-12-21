# Hyde & hydethis (`hyde.html`, `hydethis.html`)

Standalone, zero-dependency browser simulators for functionally graded 3D-printed clothing and live G-code fabrication under the **Hyde** blood-orange/crimson branding family. Both tools are powered by the **MZMO** (Morton-Z spatial ordering), **SwarmForm** (zone rotation), and **ECC** (Bayesian-OLS drift correction) control stack.

## Modules

- **`hyde.html` — Arbitrary-Blend 3D-Printed Clothing Simulator:** Auto-normalizes any percentage blend of **TPU 85A**, **TPE-Silk / Bio-Fiber**, **PA12 Nylon**, and **Conductive / Micro-Vent Polymer** across **Auxetic Re-Entrant**, **Gyroid Knit**, and **Interlocking Chainmail** lattices. Compares spatially graded `MZMO + ECC` prints against flat, uniform nozzle mixes on estimated wears, flex cycles, interlayer bond safety, breathability, and abrasion resistance.
- **`hydethis.html` — One-Piece Romper 3D Printer Simulator:** Models bottom-up fabrication of a one-piece romper—dual shorts legs with active dual-nozzle sweeps, inseam merge, cinched waistband, contoured bodice, and shoulder straps—with live telemetry (`Layer Height`, `Zone Mode`, `Flow Ratio`, `Est. Mass`), a Matrix code veil toggle, and a streaming G-code log.

## Spatial Control Architecture

- **MZMO:** Maps each coordinate cell to local polymer ratios and flow multipliers so stiff edges and flexible joints transition smoothly.
- **SwarmForm:** Rotates thermal and extrusion zones across the build chamber to prevent localized overheating or seam cliffs.
- **ECC:** Applies drift compensation against nozzle/bed variance so thin hinges and waistbands hold bond integrity.

## Lifespan & Fabrication Notes

- **Wear expectations:** Flat-blended prints typically fatigue earlier at flex hinges and polymer boundaries, whereas spatially graded `MZMO + ECC` tapers stiff PA12 toward high-abrasion edges and keeps high-flex elastomers or interlocking geometry at joints.
- **Scaling to full pant legs:** Extending the leg spans past the shorts zone into full-length pant legs is possible in toolpath generation, though real-world builds must account for Z-height limits, tall-tube wobble, inseam overhang arches, and optional breakaway bridges.

## Usage

Open `hyde.html` or `hydethis.html` directly in any modern browser. No server, build step, or external dependencies required.