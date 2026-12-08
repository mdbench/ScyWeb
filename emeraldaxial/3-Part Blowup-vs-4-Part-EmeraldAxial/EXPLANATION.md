# EXPLANATION.md

## Why Use EmeraldAxial Instead of Static Blowup Models

`EmeraldAxial` is built around coupled radial-angular trajectory evolution and a 4-part state structure rather than static coordinate blowups on a fixed algebraic locus. When a system evolves step by step or carries a fourth coupled variable ($\kappa_4 > 0$), static blowup charts leave unresolved projection discrepancy—making `EmeraldAxial` the stronger choice for dynamic and multi-channel systems.

## Key Reasons to Choose EmeraldAxial

* **Exact on 4-part coupled systems ($\kappa_4 > 0$):** Standard blowup substitutions (such as $y = tx$ or $t = z/r$) operate on 3-part algebraic coordinates and project out fourth-channel coupling. When $\kappa_4 > 0$, that projection produces deterministic torsion oscillations ("jitter") off the idealized curve, whereas `EmeraldAxial` tracks the coupled variables directly.
* **Reduces cleanly at $\kappa_4 = 0$:** When the fourth coupling channel is turned off ($\kappa_4 = 0$), `EmeraldAxial`'s monomial parameterization reduces directly to the 3-part algebraic limit ($r = u^2, z = u^3$), so you do not give up baseline algebraic agreement when no extra coupling is present.
* **Tracks progression rather than freezing at a locus:** Blowup charts resolve singular points on static varieties, whereas `EmeraldAxial` follows forward and inward/outward trajectories across progression parameters and step updates.
* **Deterministic gating and bounded step updates:** Stepwise contraction and residual-gated updates keep trajectory behavior structured without relying on statistical noise models.

## When to Pick Each

| Use Case | Recommended Approach |
| :--- | :--- |
| **Evolving trajectories with 4th-channel coupling ($\kappa_4 > 0$)** | `EmeraldAxial` |
| **Stepwise progression & trajectory tracking** | `EmeraldAxial` |
| **Static, uncoupled 3-part algebraic loci ($\kappa_4 = 0$)** | Either (`EmeraldAxial` reduces to the 3-part limit; static blowups address fixed loci) |