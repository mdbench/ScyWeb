# VoidLattice — MZMO CMB & Cosmological Void Analysis

**2D spatial scalar-field analysis and human-in-the-loop anomaly-triage visualization using Morton Z-Order Middle-Out (MZMO) traversal over Cosmic Microwave Background (CMB) temperature fluctuations and cosmological voids.**

---

## What `VoidLattice` Does

`VoidLattice` (`voidlattice.html`) applies **Morton Z-Order Middle-Out (MZMO)** traversal to synthetic 2D CMB anisotropy maps ($\Delta T / T$) containing cold underdense voids, warm overdense filaments, and multi-frequency background fluctuations across $16 \times 16$, $32 \times 32$, and $64 \times 64$ quadtree tiles.

* **1. CMB & Cosmological Void Heat Map:** Renders the 2D scalar temperature grid as a false-color heat map so interior value shifts, cold void pockets, and filament gradients are immediately visible to the human eye—surfacing subtle intensity differences across regions rather than relying solely on outer contour shapes.
* **2. MZMO Middle-Out Z-Profile ($\alpha \leftarrow M \rightarrow \beta$):** Starts at the Morton Z-order midpoint $M = N / 2$ of the active tile and steps outward in both directions, pairing symmetric quadtree sub-blocks from the tile's Z-center out to its outer edges.
* **3. Void vs. Filament Contrast:** Compares middle-out core-to-rim temperature contrast against a flat row-major (top-left-to-bottom-right) scan across tile scales.

---

## Role in Anomaly Triage & Human-in-the-Loop Review

* **Visual Pattern & Difference Detection:** Presenting scalar field differences directly as a 2D heat map lets researchers spot recurring anomaly signatures, local dips, and gradient shifts visually without manually parsing raw tables of numbers first.
* **AI + Human Triage Workflow:** While middle-out Z-order traversal still visits $O(N)$ pixels in a tile (and does not bypass underlying field computation), pairing automated anomaly flagging across MZMO-indexed quadtree tiles with fast visual heat-map confirmation accelerates candidate review—allowing an AI layer to rank suspicious regions and a human researcher to visually inspect and verify them quickly alongside underlying statistical checks.