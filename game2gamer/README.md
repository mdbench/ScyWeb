# MZMO Dual-Chain Containment

A single-file, zero-dependency spatial strategy and cryptographic pattern-containment game built around **Middle-Out Morton Z-Order (MZMO)** space-filling curve traversal.

---

## Core Objective

**Contain and seal two hidden dual-chain traversals inside a `16×16` lattice before either chain escapes to the outer perimeter.**

At the start of every match, your password and a private, cryptographically generated AI secret are combined and hashed with `SHA-256`. That digest deterministically seeds two independent chains (**Chain A** and **Chain B**) inside the **Unknown `4×4` Center Core** (coordinates `6..9` on both axes). Once spawned, both chains step outward turn-by-turn across the **240 outer intermediate squares** using an 8-neighbor middle-out Morton Z-order heuristic.

* **You Win** when both Chain A and Chain B are completely boxed in with zero valid orthogonal or diagonal steps remaining inside the lattice.
* **You Lose** if either chain reaches any outer boundary cell (row `0`, row `15`, column `0`, or column `15`) before being sealed.

---

## Key Mechanics

### 1. Dual-Seed Cryptographic Initialization
* Enter any passphrase in **Your Password** and click **Hash & New Match**.
* The game generates a 128-bit random secret for the AI (`crypto.getRandomValues`) that is never displayed or shared.
* Both secrets are concatenated and hashed via `SubtleCrypto` (`SHA-256`) to derive two distinct starting coordinates inside the `4×4` center core, preventing predictable spawn memorization.

### 2. Cooperative Pattern Building (2 Blocks per Turn)
* You and the **AI Pattern Collaborator** work together against the expanding dual chains.
* On your turn, click any **2 open outer squares** (outside the `4×4` center core) to place persistent cyan blocks.
* The AI evaluates your placement across six spatial motifs—**orthogonal wall continuity**, **diagonal Z-corner interlock**, **inner-core perimeter choke**, **bilateral/rotational symmetry**, **Morton Z-index locality**, and **cross-player structural synergy**—awarding pattern points and placing **2 complementary purple blocks** of its own.
* After both players place their blocks, Chain A and Chain B each advance one step along their highest-priority unblocked middle-out Morton Z-order neighbor.

### 3. Fog-of-War & Blind Chain Peeking
* **Hidden Trajectories:** Both chains remain invisible on the main board until a placed block directly intercepts a chain head (within `1.45` grid units) or seals a chain completely, at which point the intercepted segments illuminate on the lattice.
* **Peek Chains Only:** Toggling **Peek Chains Only** switches the canvas to a blank void showing *only* the raw polylines of Chain A and Chain B—stripping away grid lines, coordinates, blocks, and the center core boundary so you can inspect chain geometry without reverse-mapping exact Morton Z-order indices.

### 4. Post-Match Diagnostic Reveal
* When a match ends, the board displays a **`You Win`** or **`You Lost`** overlay, uncovers the `4×4` center core, and reveals the full paths of both chains.
* On a loss, the match log reports the exact spawn coordinate, core exit node, breached outer boundary (`top`, `bottom`, `left`, or `right`), Morton Z-index (`@Z`), and corridor gap that allowed the escape.

---
