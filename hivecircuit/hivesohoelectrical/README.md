# HiveSOHO Electrical (`hivesohoelectrical.html`)

An interactive hardware and power-quality simulation comparing **HiveSOHO Electrical**—a building-level **middle-out Morton Z-order (`MZMO`) dual-chain power reconstitution and neutral-loop gated distribution grid**—against a conventional residential radial breaker panel.

---

## Why Clean Power at the Building Instead of the Utility Source?

Cleaning dirty power centrally at the utility generation or substation level runs into a fundamental **scalability and last-mile distortion problem**:

1. **Grid Scale & Distance:** Utility lines span miles of transformers, switching substations, and shared neighborhood feeders. Even if power leaves a substation clean, neighboring industrial motors, inverters, switching power supplies, and grid reclosers inject harmonics, sags, and transients before power reaches a home or small office (`SOHO`).
2. **Building-Level Point-of-Entry Conditioning:** Splitting and reconstituting incoming power right where it enters the building isolates sensitive indoor electronics from upstream utility distortion while keeping conditioning hardware sized to a single structure rather than an entire regional grid.

---

## How HiveSOHO Electrical Works

* **Incoming Split & Middle-Out MZMO Conditioning:** Incoming utility power splits into two paths entering a central **middle-out Morton Z-order (`morton2D(x, y)`) + spiral reconstitution hub**, scrubbing harmonic distortion, switching hash, and voltage sags before dispatching power outward from the center of the building grid (`M#0..M#15 @Z#`).
* **Dual-Chain Traversal (`Chain A` Out / `Chain B` Return):**
  * **Chain A** delivers conditioned, clean sine-wave energy outward to active outlets.
  * **Chain B** carries the verified neutral return loop back into the entry reconstitution stage so energy cycles cleanly through the same conditioning process.
* **Idle Jump-Skip Routing (`Chain A → Chain B`):** When **SwarmForm `1.0 s` polling** detects that nothing is plugged into an outlet, Chain A automatically **jump-skips** directly to Chain B near the core rather than leaving unused sockets energized.
* **Modular Branch Fault Rerouting:** If a circuit segment fries or trips, healthy active loads jump-skip across neighboring chains with ampacity protection instead of dropping every downstream outlet on the branch.

---

## Why Low THD Matters More Than Net Transmission Efficiency

On paper, a standard radial copper circuit achieves **~98.6% net transmission efficiency** because it passes utility power straight through mechanical breakers with minimal conversion loss. HiveSOHO incurs a modest **~2.4%–4.2% conversion and switching overhead** (`~95.8%–96.2%` net efficiency) to run its entry reconstitution and dual-chain switching stages.

Under high incoming Total Harmonic Distortion (e.g., **`32%` THD**), looking only at transmission efficiency misses where the real cost lands:

| Metric | Standard Radial Circuit | HiveSOHO Dual-Chain Grid | Real-World Impact |
| :--- | :--- | :--- | :--- |
| **Output THD (Waveform Quality)** | `~34.5%` (unfiltered pass-through + droop) | `~4.8%–8.6%` (reconstituted sine) | **Product-level protection:** Low THD prevents excess heat, capacitor/transformer stress, audio/RF noise, logic resets, and early failure in sensitive electronics. |
| **Net Transmission Efficiency** | `~98.6%` | `~95.8%–96.2%` | **System-level trade-off:** A `2.4%` conversion overhead is small (`~12 W` on a `500 W` SOHO workstation) compared to replacing damaged electronics or suffering downtime. |
| **Unplugged / Hazard Socket State** | Always live at `120 V` | De-energized (`0 V`) until loop verified | Eliminates idle live sockets and blocks accidental shock/arc events. |

**Key Takeaway:** High THD imposes costs at the **product and equipment level** (overheating power supplies, shortened component lifespan, data glitches, and early replacements). Paying a few percent in building-level conversion efficiency to scrub THD down below `5%–9%` protects high-value electronics far more than squeezing an extra `2.4%` out of raw copper pass-through.

---

## Automatic Cutoff & Neutral-Loop Safety Gating

Unlike conventional outlets that sit continuously energized at `120 V` whether anything is plugged in or not, HiveSOHO enforces a **Chain B neutral-loop handshake** before closing power to any socket:

1. **Default Off & Automatic Idle Cutoff:** Every outlet remains disconnected until a valid load is detected. When an appliance is unplugged or turned off, the outlet cuts power automatically and engages a `Chain A → Chain B` jump-skip.
2. **1.0-Second SwarmForm Loop & Contact Verification:** Every `1.0 s`, a low-energy diagnostic check verifies that a complete return path exists on Chain B with valid contact impedance.
3. **Protection Against Wet Outlets & Foreign Objects (e.g., Paperclips):**
   * **Wet / Damp Socket:** Moisture creates leakage/ground-fault signatures rather than a clean Chain B return loop, keeping the socket locked off.
   * **Paperclip / Insufficient Contact:** Inserting a metal object into a slot fails mechanical contact-impedance and closed-loop checks, preventing energization and avoiding shock or arc hazards that occur immediately on standard always-live outlets.

---

## Simulation Controls (`hivesohoelectrical.html`)

* **Incoming Utility Waveform Distortion (`THD`):** Adjusts incoming distortion (`5%`–`60%`) to observe harmonics, switching hash, and voltage sags on the dual oscilloscopes.
* **MZMO Reconstitution & Spiral Coupling:** Controls waveform cleaning strength (`20%`–`100%`) and displays the corresponding conversion loss trade-off.
* **Plug / Unplug Appliance:** Toggles outlet loads and demonstrates automatic Chain B loop verification and idle `Chain A → Chain B` jump-skipping.
* **Test Paperclip / Wet Outlet:** Injects moisture and foreign-object faults into idle outlets, showing HiveSOHO locking them off (`0` hazards energized) while the standard panel remains live at `120 V`.
* **Fry Branch (Test Jump-Skip):** Trips a radial branch (`B1`–`B4`) to compare HiveSOHO jump-skip rerouting against full downstream branch outages on a standard panel.

---

## Disclaimer

`hivesohoelectrical.html` is a conceptual systems and control-logic simulation. Any physical residential or SOHO implementation must follow National Electrical Code (`NEC`) requirements, UL-listed low-voltage sensing isolation, zero-crossing solid-state/interlocked switching, and dedicated GFCI/AFCI overcurrent protection.