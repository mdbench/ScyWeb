# Rind (`rind.html`)

An interactive, single-file browser simulator comparing **Rind**—a spatial-control manufacturing concept combining Morton-Z (`MZMO`) thickness tracking, `SwarmForm` zone rotation, and Bayesian-OLS drift correction (`ECC`)—against a **Generic Industry-Standard Condom** baseline (representative of widely accepted, ISO 4074-compliant commercial brands such as Durex, etc.).

## Overview

`rind.html` models hyperelastic membrane behavior and wall-thickness uniformity across three elastomer profiles:

- **Natural Rubber Latex** (`~45–50 μm` nominal target)
- **Synthetic Polyisoprene** (`~50–55 μm` nominal target)
- **Extruded Polyurethane** (`~30–40 μm` nominal target)

The UI uses a dark-mode orange theme, an inline SVG orange mark, live controls for strain, target thickness, and thermal/viscosity drift, plus **Auto-Stretch Cycle**, **Inject Thinning Spike**, and **Reset** actions.

## Modeled Benchmark (Screenshot Run)

Settings: **Natural Rubber Latex**, **48 μm** target thickness, **240%** tensile strain, **35%** thermal/viscosity drift.

| Metric | Rind (MZMO + ECC) | Generic Industry-Standard (e.g., Durex, etc.) | Delta |
| :--- | :--- | :--- | :--- |
| **Peak Local Thinning (Min Wall)** | **24.3 μm** | 19.8 μm | **+4.5 μm** (+22.7%) |
| **Wall Variance** | **±2.7 μm** | ±8.5 μm | **-68.2%** |
| **Peak Stress Concentration** | **10.2 MPa** | 12.5 MPa | **-18.4%** |
| **Burst Pressure Margin** | **2.57 kPa** | 1.98 kPa | **+0.59 kPa** (+29.8%) |
| **Predicted Rupture Strain** | **721%** | 629% | **+92 pts** (+14.6%) |

## Why Uniformity Matters for Thinness & Strength

In thin-film mechanics, reducing wall-thickness variance cuts stress concentrations where tears initiate. In the model, tighter spatial control lets a membrane target thinner average walls for equivalent strength or maintain higher burst-pressure and rupture-strain margins at the same thickness.

## Usage

Open `rind.html` directly in any modern browser—no build step, server, or external dependencies required.

## Disclaimer & Legal Framing

- **Simulation only:** All stress-strain curves (Mooney-Rivlin approximation), variance deltas, burst-pressure proxies, and rupture estimates are mathematical simulations, not physical lab measurements. Real-world qualification requires physical testing (such as air-burst and pinhole checks under ISO 4074).
- **Generic baseline:** References to "Durex, etc." serve only as brief context for widely accepted commercial baselines and do not represent lab test data from, or endorsement by, any specific manufacturer.