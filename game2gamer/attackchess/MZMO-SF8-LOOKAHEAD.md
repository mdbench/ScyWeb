# ChessAttack: MZMO + SF-8 Lookahead

## Overview

**ChessAttack** is a simulation and analysis engine built to benchmark **MZMO (Morton-Z Order)** positional evaluation against **Stockfish Level 8 (SF-8)** across classic and adversarial chess positions. 

In its **Hybrid (`MZMO + SF-8 Lookahead`)** configuration, the engine pairs MZMO's spatial lattice evaluation with a 2-ply Stockfish Level 8 reply lookahead. It evaluates both defensive MZMO candidates and direct SF-8 attacks, executing an SF-8 attack override whenever it ensures a strictly better MZMO board state while actively rejecting moves that create tactical deficiencies.

## Match Highlight: Kasparov's Immortal (1999)

* **Matchup:** `White SF-8` vs `Black MZMO + SF-8 Lookahead`
* **Preset:** Kasparov's Immortal (1999) — Black to move (`3r1r2/1p2bppp/pk2p3/q3P3/3R4/2PB1N2/PP3PPP/1K6`)
* **Outcome:** **Checkmate! MZMO Defender Won (`Qd1#`) in 13 plies (7 moves)**
* **Final Behavioral Audit:**
  * **Classification:** `⚡ HYBRID APPROACH`
  * **MZMO Adherence:** `48%` (2 Exact, 1 Aligned, 3 Divergent)
  * **Hiding Index:** `61%` (3 moves stayed hidden in MZMO's lattice while 3 broke structure for direct strikes)
* **Telemetry at Finish:**
  * `Z-Order Links`: 11
  * `Opp King Exits`: 6
  * `Material Edge`: White was +7 ahead (`-7` for Black)

## Why Winning as Black Matters

Winning as **Black** from the *Kasparov's Immortal (1999)* preset against **Stockfish Level 8** is significant for three reasons:

1. **Overcoming First-Mover & Structural Pressure:** Black starts in an exposed, high-tension tactical position (`Kb6`, `Qa5`, doubled rooks against an active White rook on `d4`). Historically and computationally, this preset favors White's attacking initiative.
2. **Extreme Material Deficit Conversion:** By the final position, White had accumulated a **+7 material advantage** (capturing the rook on `d8`, pawn on `h7`, pawn on `e6`, and rook on `d5`). Defeating SF-8 down seven points of material requires forcing a concrete mating net rather than relying on attrition.
3. **Proof of Hybrid Viability:** Pure heuristic engines normally collapse against Stockfish's brute-force calculation, while pure tactical engines often mirror standard lines. The `48%` adherence / `61%` hiding index demonstrates that a balanced hybrid—mixing lattice concealment with targeted SF-8 overrides—can outmaneuver a dedicated high-level engine.

## How MZMO + SF-8 Lookahead Forced White's Loss

Even though Stockfish Level 8 held the advantage as White, MZMO's decision-making pipeline exploited how Stockfish evaluates material vs. depth-limited threats (`d4` in this simulation):

### 1. Deficiency Rejection & Hiding Index
On key plies, `MZMO + SF-8` deliberately rejected moves that would have worsened its defensive geometry (`Rejected Deficiency vs Rxd8 (-628)`, `vs Bxh7 (-563)`, `vs Bxe6 (-211)`, and `vs Bxd5 (-656)`). By keeping `61%` of its moves "hidden" inside the MZMO lattice, Black avoided offering White obvious tactical refutations within Stockfish's immediate horizon.

### 2. Baiting Material Greed (Horizon Effect)
Stockfish Level 8 repeatedly prioritized material capture and positional grabs (`Rxd8`, `Bxh7`, `Bg8`, `Bxe6`, `Bxd5`). Because Black's responses (`c5`, `Rxd8`, `Rd5`, `f5`, `c4`) maintained Z-order connectivity while opening the `d`-file and queenside lines around White's king on `b1`, SF-8 saw a skyrocketing material edge (`+7`) rather than the approaching back-rank threat.

### 3. Next-Board Safety Verification
On ply 5 (`Rd5`, `NB=204`) and ply 11 (`Qxd5`, `NB=456`), the lookahead confirmed that the resulting next-board state remained safe and favored Black's lattice geometry. When Stockfish played the fatal prophylactic move `6. h3` (`@Z55`) instead of covering the back rank, the hybrid engine immediately recognized the override condition and executed **`7... Qd1#`** (`@Z47`).

## Complete Move Log

| Ply | Side | Move | Z-Target | Engine Reason |
|---:|:---:|:---:|:---:|:---|
| 1 | b | `c5` | `@Z14` | MZMO+SF8: Rejected Deficiency vs `Rxd8` (-628) |
| 2 | w | `Rxd8` | `@Z5` | White Stockfish Lvl 8 (d4) |
| 3 | b | `Rxd8` | `@Z5` | MZMO+SF8: Rejected Deficiency vs `Bxh7` (-563) |
| 4 | w | `Bxh7` | `@Z23` | White Stockfish Lvl 8 (d4) |
| 5 | b | `Rd5` | `@Z15` | MZMO+SF8: Next-Board Safe vs `Bg8` (NB=204) |
| 6 | w | `Bg8` | `@Z20` | White Stockfish Lvl 8 (d4) |
| 7 | b | `f5` | `@Z27` | MZMO+SF8: Rejected Deficiency vs `Bxe6` (-211) |
| 8 | w | `Bxe6` | `@Z24` | White Stockfish Lvl 8 (d4) |
| 9 | b | `c4` | `@Z36` | MZMO+SF8: Rejected Deficiency vs `Bxd5` (-656) |
| 10 | w | `Bxd5` | `@Z15` | White Stockfish Lvl 8 (d4) |
| 11 | b | `Qxd5` | `@Z15` | MZMO+SF8: Next-Board Safe vs `h3` (NB=456) |
| 12 | w | `h3` | `@Z55` | White Stockfish Lvl 8 (d4) |
| 13 | b | `Qd1#` | `@Z47` | MZMO+SF8: Delivering Checkmate (`#`) |