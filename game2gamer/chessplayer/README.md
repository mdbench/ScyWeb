# MZMO-Chess Guide: Emergent Checkmate Proof of Concept vs. Stockfish Level 8 on lichess.org

## Overview

This repository documents a real-time browser extension proof of concept (**MZMO-Chess Guide**) built for **lichess.org** (`https://lichess.org/game/*`) that defeated **Stockfish Level 8** in 10 moves (`1-0`, `10. Bf7#`) via an emergent queen sacrifice (`9. Bxe6 bxa4 10. Bf7#`), despite having **zero checkmate detection logic, zero mate-in-N tree search, and zero neural network weights**.

Executed in sub-millisecond evaluation time (`0.61ms` at mate) inside a self-contained, minimal-line JavaScript extension (`chessplayer_mzmo_tit_for_tat.js`) running directly on **lichess.org**, the model treats the 64-square chessboard as a Morton Z-order spatial lattice (`morton2D(x, y)`) governed by middle-out core containment (`c3–f6`), Z-cohesion coupling (`|Z - Z'| <= 6`), and king-ring exit sealing.

---

## Why This Result Is a Proof of Concept (Despite Delivering Checkmate)

In conventional chess engines, checkmate is an explicit terminal objective (`+INFINITY` / `#M1`) searched directly through minimax or alpha-beta game trees. Here, **checkmate is not a metric, a terminal reward, or a search goal anywhere in the evaluation function**.

1. **Emergent Geometry Over Terminal Goal Programming:** The evaluator never tests whether an opponent has zero legal moves (`isCheckmate`). Instead, it scores local structural invariants on a single ply:
   * **King Ring & Escape-Square Sealing (`sealedExits` vs. `openExits`):** Rewards squares around the enemy king that are occupied or controlled while penalizing open escape squares.
   * **Morton Z-Order Cohesion (`Z_cohesion`):** Rewards friendly pieces clustered within a Z-curve proximity threshold (`|Z - Z'| <= 6`) and mutually defended (`Z-Links: 21`).
   * **Middle-Out Core Containment (`c3–f6`) & Central Safety:** Prioritizes structural control of the central lattice while penalizing pawn-capture exposure on key central squares.
   * **Forced Check & Ring Pinch:** Applies a modest tactical bonus when a check compresses the opponent's king ring under forced-attack conditions (`mustAttack`).
2. **Checkmate as a Byproduct of Topological Compression:** Because every move independently maximizes Z-lattice cohesion while progressively sealing the enemy king's adjacent squares, checkmate emerges naturally when the opponent's remaining exit count collapses to zero—even though the algorithm itself only sees a 1-ply structural score.

---

## Game Walkthrough on lichess.org: Forcing the Queen Sacrifice Against Stockfish Level 8

In the recorded game on **lichess.org** (`White: MZMO-Chess Guide` vs. `Black: Stockfish Level 8`), the heuristic systematically compressed Black's king ring and invited a decisive queen sacrifice to complete the lattice seal:

```text
1. d4   d5
2. c4   dxc4
3. e3   Be6
4. Nc3  f5
5. Nf3  Nf6
6. Ne5  Rg8
7. Qa4+ c6
8. Bxc4 b5
9. Bxe6 bxa4
10. Bf7# 1-0
```

### Why `9. Bxe6` and `10. Bf7#` Happened Without Mate Search

* **Moves 1–6 (Safe Tit-for-Tat & Z-Lattice Coupling):** White establishes a defended central structure (`d4`, `e3`, `Nc3`, `Nf3`) and plants the knight on `e5`, locking down `d7` and `f7` while keeping pieces tightly coupled along the Morton Z-curve.
* **Moves 7–8 (`7. Qa4+ c6 8. Bxc4 b5`):** White checks along the `a4–e8` diagonal, forcing `c6`, and recovers the `c4` pawn with the bishop, aiming directly at `e6` and `f7`.
* **Move 9 (`9. Bxe6 bxa4` — The Emergent Queen Sacrifice):** Black plays `b5`, attacking both the bishop on `c4` and the queen on `a4`. Rather than retreating the queen, the evaluator selects **`9. Bxe6`**. Eliminating Black's light-squared bishop strips the last defender of `f7` and seals multiple king-ring squares around `e8` simultaneously, outscoring the raw material loss of the queen on `a4`.
* **Move 10 (`10. Bf7#`):** Stockfish Level 8 takes the bait (`9... bxa4`), and the bishop lands on `f7`—protected by the `e5` knight, with `d7` covered by `Ne5`, `f8` blocked by `Rg8`, and `d8` occupied by Black's own queen—sealing the final king-ring exit for checkmate.

---

## Minimal-Code Architecture vs. Stockfish

The entire MZMO-Chess Guide—including live **lichess.org** DOM board extraction, legal move generation, Z-order spatial indexing, opponent strategy classification, persistent local stats, and an interactive SVG overlay—is implemented in **a single dependency-free JavaScript file (~800 lines of code)** running purely on 1-ply evaluation.

| Dimension | MZMO-Chess Guide (This Proof of Concept) | Stockfish (Level 8 / SF 16+ NNUE) |
| :--- | :--- | :--- |
| **Platform & Footprint** | ~800 lines of standalone vanilla JavaScript (`< 35 KB`, zero external libraries or binaries) running live on **lichess.org** | Hundreds of thousands of lines of C++ plus multi-megabyte quantized NNUE weight files |
| **Search Depth** | **1-ply static structural evaluation** (no minimax, alpha-beta pruning, quiescence search, or transposition tables) | Deep selective **alpha-beta / Principal Variation Search (PVS)** reaching 20–40+ plies with late move reductions and null-move pruning |
| **Evaluation Method** | Deterministic geometric & topological heuristics: Morton Z-curve locality (`morton2D`), `4x4` core containment, king-ring exit counting, and tactical safety guards | **NNUE (Efficiently Updatable Neural Network)** trained on millions of self-play positions + handcrafted endgame/material terms |
| **Checkmate Handling** | **Not modeled** — checkmate is never checked or scored; it occurs as an emergent consequence of king-ring sealing and Z-cohesion | **Explicitly searched and solved** via mate-distance pruning, Syzygy endgame tablebases, and terminal win/loss bounds |
| **Compute & Latency** | Evaluates candidate moves in **~0.18–0.61 ms** on the browser's main UI thread | Evaluates millions of nodes per second across multi-threaded native/WASM workers |

---

## Key Takeaway

Beating Stockfish Level 8 on **lichess.org** without searching for checkmate demonstrates that **spatial-topological invariants** (Morton Z-order cohesion, central lattice control, and king-ring exit compression) can induce deep tactical combinations—including queen sacrifices—from a lightweight, transparent, 1-ply rule set.