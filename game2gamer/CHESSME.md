# MZMO-Chess: Middle-Out Morton Z-Order Containment Method

A deterministic, zero-tree-search, zero-neural-network chess move-selection method adapted from **Middle-Out Morton Z-Order (MZMO)** spatial containment.

---

## Core Idea

Instead of running deep alpha-beta trees, Monte Carlo rollouts, or learned neural networks, **MZMO-Chess** evaluates candidate legal moves on a 1-ply spatial field using a composite objective:

$$C(m) = \text{Mat}_{\text{SEE}}(m) + w_1 \Phi_{\text{CenterNet}}(m) + w_2 K_{\text{ring}}(m) + w_3 Z_{\text{cohesion}}(m)$$

---

## Four Evaluation Components

* **Static Exchange & Tactical Safety ($\text{Mat}_{\text{SEE}}$)**
  * Scores piece captures and pawn promotions while penalizing undefended drops, unfavorable exchanges into lower-value defenders, and moves that leave friendly non-pawn pieces hanging.
* **Middle-Out Core Containment ($\Phi_{\text{CenterNet}}$)**
  * Prioritizes occupying and controlling the central `4×4` core (`c3–f6`) early in the game to bisect opponent flanks, tapering as ply count advances ($w_1 = \max(25, 115 - 1.1 \cdot \text{ply})$) while encouraging early castling and penalizing rim knight/bishop placements.
* **King Ring & Escape-Square Sealing ($K_{\text{ring}}$)**
  * Treats the opponent king's surrounding 8 squares as a containment ring—rewarding checks, pinching off unattacked flight squares, and advancing pieces toward the enemy king ring.
* **Morton Z-Order Piece Cohesion ($Z_{\text{cohesion}}$)**
  * Maps each square $(x, y) \in [0, 7]^2$ to its 6-bit Morton Z-order index $Z(x, y) = \text{part1}(x) \mid (\text{part1}(y) \ll 1) \in [0, 63]$.
  * Rewards friendly pieces positioned within tight Morton Z-distance ($|Z - Z'| \le 6$) and mutually defended squares so formations couple across quadtree quadrants rather than operating as isolated targets.

---

## Simulation & Benchmark Harness ('chesstheory.html`)

* Implements legal chess move generation (including castling, pawn promotion, check/checkmate/stalemate detection, and move-limit material/containment adjudication).
* Runs 150-game batch benchmarks (50 games each against **Greedy Capture**, **Flank/Edge Bot**, and **Random Legal** opponents), single-game auto-play, and interactive human-vs-MZMO play with a toggleable 64-point Morton Z-curve overlay.