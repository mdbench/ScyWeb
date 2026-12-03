# MZMO-Go: Pure Algorithmic Containment Method

A deterministic, zero-search, zero-neural-network Go move-selection method adapted from **Middle-Out Morton Z-Order (MZMO)** space-filling traversal.

---

## Core Idea

Rather than searching a game tree or running Monte Carlo rollouts, **MZMO-Go** treats every opponent stone cluster as a spatial chain radiating outward and evaluates candidate intersections in $O(N^2)$ time using a composite scalar field:

$$M(x, y) = w_1 \Phi_{\text{Tengen}}(x, y) + w_2 L_{\text{seal}}(x, y) + w_3 Z_{\text{bridge}}(x, y) + w_4 E_{\text{eye}}(x, y)$$

---

## Four Evaluation Components

* **Middle-Out Tengen Expansion ($\Phi_{\text{Tengen}}$)**
  * Scores intersections inversely to their Euclidean distance from the board center ($\text{Tengen}$), weighted by a move-dependent opening factor ($w_1 = \max(4, 24 - 0.28t)$) that tapers toward the endgame.
  * Rewards 3rd- and 4th-line star-point resonance and penalizes 1st-line edge crawls unless tactical capture or rescue applies, establishing central influence before ceding edge pockets.
* **Dual-Chain Liberty Sealing ($L_{\text{seal}}$)**
  * Precomputes connected stone groups and liberty counts across the Goban.
  * Rewards immediate captures, reduces opponent groups from 2–3 liberties into *Atari* (1 liberty), rescues friendly groups in *Atari* or low liberty, and penalizes self-Atari or redundant solid clumping.
* **Morton Z-Order Diagonal Coupling ($Z_{\text{bridge}}$)**
  * Maps 2D coordinates $(x, y)$ through bit interleaving to their Morton Z-order index $Z(x, y) = \text{part1}(x) \mid (\text{part1}(y) \ll 1)$.
  * Rewards diagonal (*kosumi*) and one-space jumps where $|Z(x, y) - Z(x', y')| \le 5$ and orthogonal contact pressure where $|Z - Z'| \le 5$, building spatially coupled structures across quadtree quadrants without over-consolidating liberties.
* **True-Eye Preservation ($E_{\text{eye}}$)**
  * Filters out intersections surrounded orthogonally by friendly stones with $\le 1$ enemy diagonal in the interior (or $0$ on edges/corners) so the algorithm does not fill its own true eyes.

---

## Simulation & Benchmark Harness (`gotheory.html`)

* Enforces full Go rules (liberties, captures, suicide prohibition, simple Ko) and **Tromp-Taylor area scoring** with a `6.5` komi across `9×9`, `13×13`, and `19×19` boards.
* Runs 150-game batch benchmarks (50 games each against **Territorial Bot**, **Greedy Capture Bot**, and **Random Legal Bot**), single-game auto-play, and interactive human-vs-MZMO play with a toggleable Morton Z-order curve overlay.

## How an AI Loses Without You There—and Why a Human Does Too

When an algorithm encoded with your spatial rules plays on its own, it isn't playing a guessing game or simulating thousands of noisy futures—it is executing a **structural containment policy** from move one. An AI opponent (especially one built around conventional pattern matching, greedy local captures, or rollout-heavy tree search) can lose to that deterministic rule set even when you aren't at the keyboard for a few clear reasons:

* **The AI fights local battles while losing the topological frame:** Many bots and heuristic AIs optimize locally—chasing a loose stone, trading on a wing, or spending tempo reacting to immediate threats. A middle-out Morton Z-order policy takes the center and star-point geometry early, coupling stones across Z-quadrants so opponent groups get partitioned into smaller, disconnected pockets before they can form two independent eyes.
* **Rollout and heuristic blind spots under rapid containment:** A rollout engine or narrow-horizon AI evaluates positions through sampled continuations or learned local shapes. When two coupled chains pinch liberties from multiple angles at once, positions that look "flexible" or "alive" on paper can collapse into tight liberty races or unrecoverable enclosures.
* **Zero drift or fatigue:** Because the algorithm runs the exact same objective function on every board state without tilt, over-concentration, or impatience, it never hands back a free tempo just to "simplify" a messy fight.

**Then again—so would a human.**

A human player faces the exact same structural trap, often even more sharply:

* **The human habit of building from edges/corners inward:** Most humans naturally think in territory—claiming corners, sliding along sides, and carving bases. Against a middle-out containment field, building inward against an already-established central web forces human groups to fight *uphill* from enclosed or half-surrounded positions.
* **Cognitive load across coupled chains:** Humans are great at reading a single local fight or ladder, but tracking liberty counts, diagonal *kosumi*/*hane* links, and Z-quadrant connectivity across multiple groups simultaneously is exhausting. One missed liberty or one greedy capture on a non-critical stone can leave a fatal gap in the human's own shape.
* **Emotional commitment ("sunk-cost stones"):** Humans hate admitting a stone or group is already dead or over-concentrated; they pour extra moves trying to rescue weak stones while the containment net closes around the rest of the board.

*(Of course, in real Go, an engine with deep tactical reading, whole-board global evaluation, and endgame precision—or a strong human who refuses early contact and reduces liberties cleanly—can still punish overly rigid heuristics if a single rule overvalues center influence or under-reads a tactical squeeze. That's why testing rule weights in simulation against different opponents is so revealing.)*