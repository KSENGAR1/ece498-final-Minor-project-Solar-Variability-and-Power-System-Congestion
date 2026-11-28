# Graph-Signal-Based Analysis of Solar Variability and Its Impact on Power-System Congestion Kshitij Sengar , Apoorv Kumar

## Project Overview

This project investigates the impact of variable solar photovoltaic (PV) generation on power-system operation, voltage stability, power-flow distribution and transmission congestion using Graph Signal Processing (GSP) and Optimal Power Flow (OPF).

The study uses the IEEE 14-bus test system and MATLAB/MATPOWER to analyse the relationship between solar generation variability and electrical network behaviour.

Graph Signal Processing techniques, particularly the Graph Fourier Transform (GFT), are used to examine electrical signals across the network. AC power-flow and OPF simulations are used to evaluate power-system performance under different solar integration scenarios.

## Objectives

- Model the IEEE 14-bus electrical power network.
- Represent the power system as a graph using adjacency and graph Laplacian matrices.
- Apply Graph Fourier Transform to analyse voltage magnitude, voltage angle, load and generation signals.
- Investigate the impact of hourly solar generation variability on power-system operation.
- Analyse transmission-line power-flow redistribution and congestion.
- Evaluate the role of AC Optimal Power Flow in congestion management.
- Examine conventional generator redispatch while maintaining network operating constraints.

## Tools and Technologies

| Tool | Application |
|---|---|
| MATLAB | Numerical computation and simulation |
| MATPOWER | AC power flow and optimal power flow |
| Graph Signal Processing | Electrical network signal analysis |
| Graph Fourier Transform | Graph-frequency-domain analysis |
| NASA POWER | Solar irradiance data |
| IEEE 14-Bus System | Power-system test network |

## Methodology

### 1. Power-System Modelling
The IEEE 14-bus test network is modelled in MATLAB using MATPOWER. The network topology, buses, generators, loads and transmission branches are defined for simulation.

### 2. Graph Signal Processing
The electrical network is represented using graph-based mathematical models. The adjacency matrix and graph Laplacian are constructed to study the spatial characteristics of electrical signals.

The Graph Fourier Transform is applied to analyse the graph-frequency characteristics of voltage, angle, load and generation signals.

### 3. Solar Variability Analysis
Hourly solar irradiance data for June 2024 is obtained from NASA POWER for the Shiv Nadar University/Dadri location.

The solar data is used to model variable PV generation and investigate its impact on network operating conditions.

### 4. Solar Integration and Congestion Analysis
Solar generation is investigated at different integration locations through separate simulation experiments:

- Bus 14: Graph-signal analysis, voltage response and branch-flow redistribution.
- Bus 4: Solar-associated transmission congestion analysis and OPF-based congestion mitigation.

The Bus 4 experiment evaluates 421 positive-solar observations, with a maximum modelled solar output of 39.18 MW.

### 5. Congestion Mitigation Using AC OPF
Thermal-unconstrained and constrained AC OPF scenarios are evaluated to identify new and worsened branch congestion and investigate its mitigation through conventional generator redispatch.

The original benchmark branch thermal ratings are retained for the congestion audit and constrained OPF.

## Key Results

The Bus 4 congestion experiment produced the following results:

| Parameter | Result |
|---|---:|
| Network | IEEE 14-bus |
| Solar integration bus | Bus 4 |
| Solar plant capacity | 50 MW |
| Maximum solar generation | 39.18 MW |
| Positive solar observations | 421 |
| Solar unmitigated overload events | 1,485 |
| New solar-associated overload events | 354 |
| Worsened overload events | 420 |
| Constrained overload events
