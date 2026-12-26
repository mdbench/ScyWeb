# ChessAttack: Training Practical Chess Ability Through Attack Chess

## Overview

**Attack Chess** (as implemented in **ChessAttack**) is a training methodology designed to sharpen a practitioner's tactical vision, defensive resilience, and calculation discipline under realistic pressure. Rather than relying solely on passive puzzle solving or memorized opening trees, Attack Chess trains players by pitting them against—and auditing their moves alongside—two complementary evaluators:

* **Stockfish Level 8 (SF-8):** Represents ruthless, concrete tactical calculation and material optimization.
* **MZMO (Morton-Z Order):** Represents structural geometry, spatial connectivity, and defensive concealment.

By running simulations, playing live games as White or Black, and inspecting the **MZMO Audit** telemetry after every match, players learn not just *what* the best move is, but *why* an attack succeeds or collapses when material and structure collide.

## Why Train With Attack Chess?

### 1. Sharpening Concrete Calculation vs. Positional Intuition
Traditional chess training often separates tactics ("find the fork") from strategy ("improve your bishop"). Attack Chess bridges that gap by forcing practitioners to navigate **high-tension imbalances**—such as the *Kasparov's Immortal (1999)*, *Immortal Game (1851)*, and *Opera Game Finale (1858)* presets—where every move carries immediate mating or material consequences.

### 2. Building Defensive Resilience Under Deficit
Many players panic when down material and resign prematurely. In Attack Chess, the **MZMO Defender** demonstrates how maintaining spatial links and rejecting tactical deficiencies can neutralize a massive material advantage (even surviving and checkmating from a `-7` deficit against SF-8). Training from the defending side teaches practitioners to:
* Spot hidden counterplay and back-rank geometry.
* Refuse greedy, position-weakening captures.
* Create practical problems that exploit an opponent's horizon effect.

### 3. Understanding Your Behavioral Profile (The MZMO Audit)
After each game, the **MZMO Audit** classifies your decision-making using concrete metrics:
* **MZMO Adherence (`%`):** Measures how closely your moves align with optimal spatial-lattice preservation.
* **Hiding Index (`%`):** Measures how effectively your moves remain concealed within the lattice structure rather than exposing obvious tactical targets.
* **Exact / Aligned / Divergent Breakdown:** Pinpoints the exact ply where you either preserved structure, stayed aligned with the lattice, or broke structure for a direct tactical strike.

This turns every completed game into an actionable diagnostic report rather than just a win/loss tally.

## Core Training Modes

| Mode | Purpose | Training Benefit |
| :--- | :--- | :--- |
| **Trainer** | Structured progression (unlocks Stockfish levels 1–8 after completing 5 Trainer games) | Builds foundational pattern recognition and confidence against scaling difficulty. |
| **Play White / Play Black** | Live practice against SF-8, Classic MZMO, or Hybrid (`MZMO + SF-8`) | Develops real-time decision-making from both attacking and defending perspectives. |
| **Simulation** | Automated engine-vs-engine matches using classic presets or custom board setups | Lets players visually study how spatial concealment (`MZMO`) interacts with brute-force calculation (`SF-8`). |
| **Grandmaster Hybrid** | Combines SF-8 tactical overrides with MZMO defensive screening | Models balanced grandmaster play: defending solidly until a decisive strike appears. |

## Recommended Training Workflow

1. **Set Up or Pick a Preset:** Start with a classic tactical preset (e.g., *Kasparov's Immortal (1999)*, *Immortal Game (1851)*, or *Opera Game Finale (1858)*) or recreate a critical position from your own games using **Board Setup**.
2. **Play Both Sides:** Practice converting the attack as White, then flip the board and try to survive or counterattack as Black.
3. **Review the Live Board Telemetry:** Pay attention to `Z-Order Links`, `Opp King Exits`, and `Material Edge` throughout the match. Notice how shrinking the opponent's king exits often outweighs material count.
4. **Run the MZMO Audit:** Compare your moves against the engine's top MZMO candidates and inspect any **Predictable** or **Divergent** flags in the Move Log.
5. **Export & Track Progress:** Use **Export JSON** and the built-in **IndexedDB History** to archive your games, audit trends over time, and revisit positions where your hiding index dropped.

## Key Takeaways for Practitioners

* **Material isn't everything:** A `+7` advantage means nothing if king safety (`Opp King Exits`) and back-rank geometry are neglected.
* **Hybrid thinking wins:** Purely passive play gets crushed by concrete calculation, while purely greedy play walks into mating nets. The strongest practical play balances structural concealment with decisive tactical overrides.
* **Deliberate review beats volume:** Auditing 10 high-tension plies with full behavioral telemetry builds more transferable skill than blitzing through dozens of unreviewed games.