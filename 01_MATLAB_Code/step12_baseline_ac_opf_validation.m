
%% STEP 12: BASELINE AC OPF WITH VOLTAGE-CONTROLLED NETWORK
% Project: Graph-Signal-Based Analysis of Solar Variability
% Network: IEEE 14-Bus
% Software: MATLAB + MATPOWER 8.1
%
% Network configuration is aligned with the final Step 6 case:
%   Bus 1 shunt reactor = 15 MVAr
%   Bus 1 generator VG = 1.040 p.u.
%   Bus 6 generator VG = 1.055 p.u.
%   Bus 8 generator VG = 1.055 p.u.
%
% This is a baseline AC OPF without solar generation.
% Branch ratings are literature-based benchmark assumptions.

clc;
clear;
close all;

define_constants;

%% 1. PROJECT FOLDERS

scriptFolder = fileparts(mfilename('fullpath'));

if isempty(scriptFolder)
    error('Save this script inside 01_MATLAB_Code first.');
end

projectFolder = fileparts(scriptFolder);

resultsFolder = fullfile(scriptFolder, '02_Results');

if ~isfolder(resultsFolder)
    mkdir(resultsFolder);
end

%% 2. LOAD IEEE 14-BUS NETWORK

mpc = loadcase('case14');

assert(size(mpc.bus, 1) == 14, ...
    'Expected IEEE 14-bus network.');

assert(size(mpc.branch, 1) == 20, ...
    'Expected 20 branches.');

%% 3. APPLY THE SAME NETWORK CONFIGURATION AS STEP 6

% Generator voltage setpoints used in the controlled Step 6 case.
controlBuses = [1 6 8];
controlledVG = [1.040 1.055 1.055];

for k = 1:numel(controlBuses)

    genRows = find( ...
        mpc.gen(:, GEN_BUS) == controlBuses(k) & ...
        mpc.gen(:, GEN_STATUS) > 0);

    if isempty(genRows)
        error('No online generator found at Bus %d.', ...
            controlBuses(k));
    end

    mpc.gen(genRows, VG) = controlledVG(k);

end

% Add a 15 MVAr shunt reactor at Bus 1.
% In MATPOWER, negative BS represents reactive power absorption
% by a reactor at 1.0 p.u. voltage.

reactorBus = 1;
reactorRatingMVAr = 15;

busRow = find(mpc.bus(:, BUS_I) == reactorBus, 1);

if isempty(busRow)
    error('Reactor bus not found.');
end

mpc.bus(busRow, BS) = ...
    mpc.bus(busRow, BS) - reactorRatingMVAr;

fprintf('\nNETWORK CONTROL CONFIGURATION\n');

fprintf('Bus 1 shunt reactor: %.2f MVAr\n', ...
    reactorRatingMVAr);

for k = 1:numel(controlBuses)
    fprintf('Bus %d generator VG: %.4f p.u.\n', ...
        controlBuses(k), controlledVG(k));
end

%% 4. APPLY LITERATURE-BASED BRANCH THERMAL RATINGS

thermalRating = [
    120; 65; 36; 65; 50;
    65; 45; 55; 32; 45;
    18; 32; 32; 32; 32;
    32; 32; 12; 12; 12
];

assert(numel(thermalRating) == 20, ...
    'Incorrect thermal rating dimensions.');

assert(all(thermalRating > 0), ...
    'Thermal ratings must be positive.');

mpc.branch(:, RATE_A) = thermalRating;

%% 5. CONFIGURE AC OPF

mpopt = mpoption( ...
    'model', 'AC', ...
    'opf.flow_lim', 'S', ...
    'verbose', 1, ...
    'out.all', 0);

%% 6. RUN BASELINE AC OPF

fprintf('\n========================================\n');
fprintf('RUNNING BASELINE AC OPF\n');
fprintf('========================================\n');

results = runopf(mpc, mpopt);

if ~results.success
    error(['Baseline AC OPF did not converge. ', ...
           'Check MATPOWER output before proceeding.']);
end

fprintf('\nBASELINE AC OPF CONVERGED SUCCESSFULLY.\n');

%% 7. GENERATION COST AND POWER BALANCE

totalGeneration = sum(results.gen(:, PG));

totalLoad = sum(results.bus(:, PD));

activeLosses = totalGeneration - totalLoad;

generationCost = results.f;

powerBalanceError = ...
    totalGeneration - totalLoad - activeLosses;

fprintf('\nBASELINE AC OPF RESULTS\n');

fprintf('Total load: %.4f MW\n', totalLoad);

fprintf('Total generation: %.4f MW\n', totalGeneration);

fprintf('Active power losses: %.4f MW\n', activeLosses);

fprintf('Generation cost: %.4f cost units/hour\n', ...
    generationCost);

fprintf('Power balance error: %.10f MW\n', ...
    powerBalanceError);

%% 8. GENERATOR DISPATCH AUDIT

GeneratorDispatch = table( ...
    results.gen(:, GEN_BUS), ...
    results.gen(:, PG), ...
    results.gen(:, QG), ...
    results.gen(:, PMIN), ...
    results.gen(:, PMAX), ...
    results.gen(:, QMIN), ...
    results.gen(:, QMAX), ...
    results.gen(:, VG), ...
    'VariableNames', { ...
    'Bus', ...
    'ActivePower_MW', ...
    'ReactivePower_MVAr', ...
    'MinimumPower_MW', ...
    'MaximumPower_MW', ...
    'MinimumReactivePower_MVAr', ...
    'MaximumReactivePower_MVAr', ...
    'VoltageSetpoint_pu'});

disp('GENERATOR DISPATCH AFTER AC OPF');

disp(GeneratorDispatch);

%% 9. BUS VOLTAGE AUDIT

voltageTolerance = 1e-6;

voltageViolation = ...
    results.bus(:, VM) < results.bus(:, VMIN) - voltageTolerance | ...
    results.bus(:, VM) > results.bus(:, VMAX) + voltageTolerance;

BusVoltages = table( ...
    results.bus(:, BUS_I), ...
    results.bus(:, VM), ...
    results.bus(:, VA), ...
    results.bus(:, VMIN), ...
    results.bus(:, VMAX), ...
    voltageViolation, ...
    'VariableNames', { ...
    'Bus', ...
    'Voltage_pu', ...
    'Angle_Deg', ...
    'MinimumVoltage_pu', ...
    'MaximumVoltage_pu', ...
    'VoltageViolation'});

disp('BUS VOLTAGES AFTER AC OPF');

disp(BusVoltages);

minimumVoltage = min(results.bus(:, VM));
maximumVoltage = max(results.bus(:, VM));

numberVoltageViolations = sum(voltageViolation);

%% 10. BRANCH LOADING AT BOTH ENDS

Sfrom = hypot( ...
    results.branch(:, PF), ...
    results.branch(:, QF));

Sto = hypot( ...
    results.branch(:, PT), ...
    results.branch(:, QT));

maximumApparentFlow = max(Sfrom, Sto);

branchLoading = ...
    (maximumApparentFlow ./ thermalRating) * 100;

overloaded = branchLoading > 100 + 1e-6;

BranchResults = table( ...
    (1:20)', ...
    results.branch(:, F_BUS), ...
    results.branch(:, T_BUS), ...
    thermalRating, ...
    Sfrom, ...
    Sto, ...
    maximumApparentFlow, ...
    branchLoading, ...
    overloaded, ...
    'VariableNames', { ...
    'Branch', ...
    'FromBus', ...
    'ToBus', ...
    'Rating_MVA', ...
    'FromEndFlow_MVA', ...
    'ToEndFlow_MVA', ...
    'MaximumFlow_MVA', ...
    'LoadingPercent', ...
    'Overloaded'});

disp('BRANCH LOADING AFTER BASELINE AC OPF');

disp(BranchResults);

%% 11. REACTIVE POWER AND REACTOR AUDIT

reactorBusRow = find( ...
    results.bus(:, BUS_I) == reactorBus, 1);

reactorShuntBS = results.bus(reactorBusRow, BS);

reactorVoltage = results.bus(reactorBusRow, VM);

reactorReactiveAbsorption = ...
    reactorRatingMVAr * reactorVoltage^2;

fprintf('\nSHUNT REACTOR AUDIT\n');

fprintf('Reactor bus: %d\n', reactorBus);

fprintf('Reactor rating at 1.0 p.u.: %.2f MVAr\n', ...
    reactorRatingMVAr);

fprintf('Reactor BS value: %.2f MVAr\n', ...
    reactorShuntBS);

fprintf('Reactor bus voltage: %.6f p.u.\n', ...
    reactorVoltage);

fprintf('Approximate reactor absorption at operating voltage: %.4f MVAr\n', ...
    reactorReactiveAbsorption);

%% 12. CONGESTION SUMMARY

numberOverloadedBranches = sum(overloaded);

maximumBranchLoading = max(branchLoading);

fprintf('\n========================================\n');
fprintf('BASELINE AC OPF CONGESTION SUMMARY\n');
fprintf('========================================\n');

fprintf('Overloaded branches: %d\n', ...
    numberOverloadedBranches);

fprintf('Maximum branch loading: %.2f %%\n', ...
    maximumBranchLoading);

fprintf('Branches within thermal limits: %d\n', ...
    sum(~overloaded));

fprintf('Voltage violations: %d\n', ...
    numberVoltageViolations);

%% 13. VALIDATION CHECKS

if any(~isfinite(results.bus(:, VM)))
    error('Non-finite bus voltage detected.');
end

if any(~isfinite(results.gen(:, PG))) || ...
   any(~isfinite(results.gen(:, QG)))
    error('Invalid generator dispatch detected.');
end

if any(~isfinite(branchLoading))
    error('Invalid branch loading detected.');
end

if abs(powerBalanceError) > 1e-5
    error('Power balance validation failed.');
end

if numberVoltageViolations > 0
    warning('Voltage-limit violations remain in the OPF solution.');
end

if numberOverloadedBranches > 0
    warning('One or more branches exceed their thermal ratings.');
end

fprintf('\nSTEP 12 VALIDATION COMPLETED.\n');

%% 14. SAVE RESULTS

resultFile = fullfile(resultsFolder, ...
    'step12_baseline_ac_opf_results.mat');

save(resultFile, ...
    'results', ...
    'GeneratorDispatch', ...
    'BusVoltages', ...
    'BranchResults', ...
    'generationCost', ...
    'activeLosses', ...
    'totalGeneration', ...
    'totalLoad', ...
    'powerBalanceError', ...
    'thermalRating', ...
    'controlBuses', ...
    'controlledVG', ...
    'reactorBus', ...
    'reactorRatingMVAr', ...
    'reactorReactiveAbsorption', ...
    'minimumVoltage', ...
    'maximumVoltage', ...
    'numberVoltageViolations', ...
    'numberOverloadedBranches', ...
    'maximumBranchLoading');

writetable(GeneratorDispatch, ...
    fullfile(resultsFolder, ...
    'step12_baseline_opf_generator_dispatch.csv'));

writetable(BusVoltages, ...
    fullfile(resultsFolder, ...
    'step12_baseline_opf_bus_voltages.csv'));

writetable(BranchResults, ...
    fullfile(resultsFolder, ...
    'step12_baseline_opf_branch_loading.csv'));

fprintf('\nRESULTS SAVED:\n%s\n', resultFile);

fprintf('\nSTEP 12 COMPLETED.\n');
fprintf('========================================\n');
