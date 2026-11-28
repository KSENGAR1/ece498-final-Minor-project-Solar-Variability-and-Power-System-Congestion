
%% STEP 13: JUNE 2024 HOURLY SOLAR AC OPTIMAL POWER FLOW
%
% Network: IEEE 14-bus
% Solar connection: Bus 14
% Solar data: NASA POWER, June 2024
% Solar observations: 421 active hours
%
% Solar is modelled as a fixed-output generator at unity power factor.
% Conventional generators are optimised using MATPOWER AC OPF.
%
% Thermal ratings:
% Ananthula and Erukula (2025)
% DOI: 10.18280/jesa.580220
%
% No solar curtailment is permitted.
% No edge-based GSP is performed.

clc;
clear;
close all;

define_constants;

%% 1. PROJECT FOLDERS

scriptFolder = fileparts(mfilename('fullpath'));

if isempty(scriptFolder)
    error('Save this script inside 01_MATLAB_Code before running.');
end

projectFolder = fileparts(scriptFolder);

resultsFolder = fullfile(scriptFolder, '02_Results');

figuresFolder = fullfile(projectFolder, '03_Figures');

if ~isfolder(resultsFolder)
    error('Results folder not found.');
end

if ~isfolder(figuresFolder)
    mkdir(figuresFolder);
end

%% 2. LOAD STEP 6 SOLAR RESULTS

step6File = fullfile(resultsFolder, ...
    'step6_june2024_bus14_powerflow_results.mat');

if ~isfile(step6File)
    error('Step 6 result file not found.');
end

S6 = load(step6File);

requiredFields = { ...
    'pvPower', 'time', 'success', 'activeLoss'};

for k = 1:numel(requiredFields)

    if ~isfield(S6, requiredFields{k})
        error('Missing Step 6 variable: %s', ...
            requiredFields{k});
    end

end

pvPower = S6.pvPower(:);
time = S6.time(:);
successPF = S6.success(:);
normalPFLoss = S6.activeLoss(:);

nHours = numel(pvPower);

assert(nHours == 421, ...
    'Expected 421 solar-active observations.');

assert(numel(time) == nHours, ...
    'Timestamp dimensions do not match.');

assert(numel(successPF) == nHours && all(successPF), ...
    'Step 6 contains failed power-flow simulations.');

assert(numel(normalPFLoss) == nHours, ...
    'Normal power-flow loss dimensions do not match.');

assert(all(isfinite(pvPower)) && all(pvPower > 0), ...
    'Invalid solar generation data.');

assert(max(pvPower) <= 50 + 1e-8, ...
    'Solar output exceeds the installed 50 MW capacity.');

fprintf('\nNASA SOLAR DATA LOADED\n');
fprintf('Solar-active observations: %d\n', nHours);
fprintf('Maximum solar output: %.4f MW\n', max(pvPower));
fprintf('Average solar output: %.4f MW\n', mean(pvPower));

%% 3. LOAD ORIGINAL IEEE 14-BUS CASE

mpcBase = loadcase('case14');

nConventionalGenerators = size(mpcBase.gen, 1);

assert(size(mpcBase.bus, 1) == 14, ...
    'Expected IEEE 14-bus network.');

assert(size(mpcBase.branch, 1) == 20, ...
    'Expected 20 branches.');

assert(nConventionalGenerators == 5, ...
    'Expected five conventional generators.');

%% 4. APPLY LITERATURE-SOURCED BRANCH RATINGS

thermalRating = [ ...
    120; 65; 36; 65; 50; ...
    65; 45; 55; 32; 45; ...
    18; 32; 32; 32; 32; ...
    32; 32; 12; 12; 12];

fromBus = [ ...
    1; 1; 2; 2; 2; 3; 4; 4; 4; 5; ...
    6; 6; 6; 7; 7; 9; 9; 10; 12; 13];

toBus = [ ...
    2; 5; 3; 4; 5; 4; 5; 7; 9; 6; ...
    11; 12; 13; 8; 9; 10; 14; 11; 13; 14];

assert(numel(thermalRating) == 20, ...
    'Incorrect thermal rating dimensions.');

assert(isequal(mpcBase.branch(:,F_BUS), fromBus), ...
    'From-bus branch order mismatch.');

assert(isequal(mpcBase.branch(:,T_BUS), toBus), ...
    'To-bus branch order mismatch.');

% Apply ratings consistently with Step 12.

mpcBase.branch(:,RATE_A) = thermalRating;
mpcBase.branch(:,RATE_B) = thermalRating;
mpcBase.branch(:,RATE_C) = thermalRating;

%% 5. ADD FIXED SOLAR GENERATOR AT BUS 14

solarBus = 14;

assert(~any(mpcBase.gen(:,GEN_BUS) == solarBus), ...
    'Bus 14 already has a generator in the original case.');

solarGen = zeros(1, size(mpcBase.gen, 2));

solarGen(GEN_BUS) = solarBus;
solarGen(PG) = 0;
solarGen(QG) = 0;

% Unity power factor: fixed zero reactive injection.

solarGen(QMAX) = 0;
solarGen(QMIN) = 0;

solarGen(VG) = 1.0;
solarGen(MBASE) = mpcBase.baseMVA;
solarGen(GEN_STATUS) = 1;

% Fixed solar output limits are updated every hour.

solarGen(PMAX) = 0;
solarGen(PMIN) = 0;

mpcBase.gen = [mpcBase.gen; solarGen];

% Zero-cost polynomial cost for the fixed solar generator.
% Solar output is fixed and cannot be curtailed.

solarCost = [2 0 0 3 0 0 0];

mpcBase.gencost = [mpcBase.gencost; solarCost];

assert(size(mpcBase.gencost,1) == size(mpcBase.gen,1), ...
    'Generator cost rows do not match generator rows.');

solarGenIndex = size(mpcBase.gen, 1);

%% 6. CONFIGURE MATPOWER AC OPF

mpopt = mpoption( ...
    'model', 'AC', ...
    'opf.flow_lim', 'S', ...
    'verbose', 0, ...
    'out.all', 0);

fprintf('\nAC OPF CONFIGURATION COMPLETED.\n');

fprintf('Solar bus: %d\n', solarBus);
fprintf('Solar generator index: %d\n', solarGenIndex);
fprintf('Solar reactive power: 0 MVAr (unity power factor)\n');
fprintf('Thermal limits: literature-sourced ratings\n');
fprintf('Solar curtailment: Not permitted\n');

%% 7. PREALLOCATE RESULTS

opfSuccess = false(nHours, 1);

opfCost = NaN(nHours, 1);

opfLoss = NaN(nHours, 1);

opfGeneration = NaN(nHours, 1);

opfConventionalGeneration = NaN(nHours, 1);

opfSolarGeneration = NaN(nHours, 1);

opfMaxLoading = NaN(nHours, 1);

opfOverloadedBranches = NaN(nHours, 1);

opfVoltageMin = NaN(nHours, 1);

opfVoltageMax = NaN(nHours, 1);

opfBranchLoading = NaN(20, nHours);

opfGeneratorDispatch = NaN(nConventionalGenerators, nHours);

opfVoltage = NaN(14, nHours);

opfBranchFlow = NaN(20, nHours);

opfSolarReactivePower = NaN(nHours, 1);

opfErrorMessage = strings(nHours, 1);

%% 8. RUN HOURLY AC OPF

fprintf('\n========================================\n');
fprintf('STARTING JUNE 2024 HOURLY SOLAR AC OPF\n');
fprintf('========================================\n');

for h = 1:nHours

    mpcHour = mpcBase;

    % Fix solar output to the actual NASA-derived value.

    mpcHour.gen(solarGenIndex, PG) = pvPower(h);

    mpcHour.gen(solarGenIndex, PMIN) = pvPower(h);

    mpcHour.gen(solarGenIndex, PMAX) = pvPower(h);

    % Explicitly fix reactive injection at zero.

    mpcHour.gen(solarGenIndex, QG) = 0;

    mpcHour.gen(solarGenIndex, QMIN) = 0;

    mpcHour.gen(solarGenIndex, QMAX) = 0;

    try

        result = runopf(mpcHour, mpopt);

        if result.success

            opfSuccess(h) = true;

            % Generation cost.

            opfCost(h) = result.f;

            % Total generation includes solar.

            opfGeneration(h) = sum(result.gen(:, PG));

            opfConventionalGeneration(h) = ...
                sum(result.gen(1:nConventionalGenerators, PG));

            opfSolarGeneration(h) = ...
                result.gen(solarGenIndex, PG);

            opfSolarReactivePower(h) = ...
                result.gen(solarGenIndex, QG);

            % Active power losses.

            totalLoad = sum(result.bus(:, PD));

            opfLoss(h) = opfGeneration(h) - totalLoad;

            % Conventional generator dispatch.

            opfGeneratorDispatch(:, h) = ...
                result.gen(1:nConventionalGenerators, PG);

            % Bus voltage.

            opfVoltage(:, h) = result.bus(:, VM);

            opfVoltageMin(h) = min(result.bus(:, VM));

            opfVoltageMax(h) = max(result.bus(:, VM));

            % Apparent power at both branch ends.

            Sfrom = hypot( ...
                result.branch(:, PF), ...
                result.branch(:, QF));

            Sto = hypot( ...
                result.branch(:, PT), ...
                result.branch(:, QT));

            maxApparentFlow = max(Sfrom, Sto);

            loading = ...
                (maxApparentFlow ./ thermalRating) * 100;

            opfBranchFlow(:, h) = maxApparentFlow;

            opfBranchLoading(:, h) = loading;

            opfMaxLoading(h) = max(loading);

            opfOverloadedBranches(h) = ...
                sum(loading > 100 + 1e-6);

        else

            opfErrorMessage(h) = ...
                "MATPOWER reported unsuccessful OPF.";

        end

    catch ME

        opfErrorMessage(h) = string(ME.message);

    end

    % Save progress every 25 hours.

    if mod(h, 25) == 0 || h == nHours

        fprintf('Completed %d / %d hours. Successful: %d\n', ...
            h, nHours, sum(opfSuccess));

        save(fullfile(resultsFolder, ...
            'step13_solar_opf_progress.mat'), ...
            'opfSuccess', 'opfCost', 'opfLoss', ...
            'opfGeneratorDispatch', 'opfVoltage', ...
            'opfBranchLoading', 'opfBranchFlow', ...
            'opfMaxLoading', 'opfOverloadedBranches', ...
            'opfErrorMessage', 'opfSolarReactivePower', ...
            'pvPower', 'time');

    end

end

%% 9. CHECK CONVERGENCE

successfulHours = sum(opfSuccess);

failedHours = nHours - successfulHours;

fprintf('\nHOURLY OPF CONVERGENCE SUMMARY\n');

fprintf('Total hours: %d\n', nHours);

fprintf('Successful OPF cases: %d\n', successfulHours);

fprintf('Failed OPF cases: %d\n', failedHours);

if failedHours > 0

    fprintf('\nFAILED HOURS AND ERROR MESSAGES\n');

    failedIndices = find(~opfSuccess);

    for k = 1:numel(failedIndices)

        h = failedIndices(k);

        fprintf('Hour %d, %s: %s\n', ...
            h, string(time(h)), opfErrorMessage(h));

    end

end

if successfulHours == 0
    error('No hourly AC OPF cases converged.');
end

%% 10. CHECK SOLAR GENERATOR CONDITIONS

valid = opfSuccess;

solarOutputError = max(abs( ...
    opfSolarGeneration(valid) - pvPower(valid)));

solarReactiveError = max(abs( ...
    opfSolarReactivePower(valid)));

assert(solarOutputError < 1e-6, ...
    'Solar output does not match the prescribed hourly generation.');

assert(solarReactiveError < 1e-6, ...
    'Solar reactive power is not zero.');

fprintf('\nSOLAR GENERATOR VALIDATION\n');

fprintf('Maximum solar output error: %.3e MW\n', ...
    solarOutputError);

fprintf('Maximum solar reactive power: %.6f MVAr\n', ...
    solarReactiveError);

%% 11. VALIDATE VOLTAGE AND GENERATOR LIMITS

voltageLower = repmat(mpcBase.bus(:,VMIN), 1, nHours);

voltageUpper = repmat(mpcBase.bus(:,VMAX), 1, nHours);

voltageLowViolation = ...
    opfVoltage(:,valid) < voltageLower(:,valid) - 1e-5;

voltageHighViolation = ...
    opfVoltage(:,valid) > voltageUpper(:,valid) + 1e-5;

voltageViolationCount = ...
    sum(voltageLowViolation(:) | voltageHighViolation(:));

assert(voltageViolationCount == 0, ...
    'Voltage limit violations detected in OPF results.');

generatorMinimum = ...
    mpcBase.gen(1:nConventionalGenerators,PMIN);

generatorMaximum = ...
    mpcBase.gen(1:nConventionalGenerators,PMAX);

dispatchValid = opfGeneratorDispatch(:,valid);

generatorViolation = ...
    bsxfun(@lt, dispatchValid, generatorMinimum - 1e-5) | ...
    bsxfun(@gt, dispatchValid, generatorMaximum + 1e-5);

generatorViolationCount = sum(generatorViolation(:));

assert(generatorViolationCount == 0, ...
    'Conventional generator active power limit violation detected.');

fprintf('\nVOLTAGE AND GENERATOR VALIDATION PASSED.\n');

fprintf('Voltage violations: %d\n', voltageViolationCount);

fprintf('Conventional generator active power violations: %d\n', ...
    generatorViolationCount);

%% 12. CALCULATE SUMMARY STATISTICS

averageOPFCost = mean(opfCost(valid));

averageOPFLoss = mean(opfLoss(valid));

averageConventionalGeneration = ...
    mean(opfConventionalGeneration(valid));

averageSolarGeneration = ...
    mean(opfSolarGeneration(valid));

averageMaximumLoading = ...
    mean(opfMaxLoading(valid));

maximumObservedLoading = ...
    max(opfMaxLoading(valid));

totalOverloadHours = ...
    sum(opfOverloadedBranches(valid) > 0);

averageOverloadedBranches = ...
    mean(opfOverloadedBranches(valid));

averageNormalPFLoss = mean(normalPFLoss(valid));

averageLossReduction = ...
    averageNormalPFLoss - averageOPFLoss;

averageLossReductionPercent = ...
    (averageLossReduction / averageNormalPFLoss) * 100;

%% 13. BUILD HOURLY RESULTS TABLE

HourlyOPFResults = table( ...
    time, ...
    pvPower, ...
    opfSuccess, ...
    opfCost, ...
    opfLoss, ...
    opfConventionalGeneration, ...
    opfSolarGeneration, ...
    opfMaxLoading, ...
    opfOverloadedBranches, ...
    opfVoltageMin, ...
    opfVoltageMax, ...
    normalPFLoss, ...
    'VariableNames', { ...
    'Time', ...
    'SolarPower_MW', ...
    'OPFSuccess', ...
    'GenerationCost', ...
    'ActiveLoss_MW', ...
    'ConventionalGeneration_MW', ...
    'SolarGeneration_MW', ...
    'MaximumBranchLoadingPercent', ...
    'OverloadedBranches', ...
    'MinimumVoltage_pu', ...
    'MaximumVoltage_pu', ...
    'NormalPFLoss_MW'});

%% 14. BUILD AVERAGE GENERATOR DISPATCH TABLE

averageDispatch = mean(opfGeneratorDispatch(:,valid), 2);

generatorBus = ...
    mpcBase.gen(1:nConventionalGenerators, GEN_BUS);

GeneratorDispatchResults = table( ...
    generatorBus, ...
    averageDispatch, ...
    'VariableNames', { ...
    'GeneratorBus', ...
    'AverageActiveGeneration_MW'});

%% 15. BUILD BRANCH LOADING SUMMARY

meanBranchLoading = mean(opfBranchLoading(:,valid), 2);

maximumBranchLoading = max(opfBranchLoading(:,valid), [], 2);

overloadedHoursPerBranch = ...
    sum(opfBranchLoading(:,valid) > 100 + 1e-6, 2);

BranchOPFResults = table( ...
    (1:20)', ...
    fromBus, ...
    toBus, ...
    thermalRating, ...
    meanBranchLoading, ...
    maximumBranchLoading, ...
    overloadedHoursPerBranch, ...
    'VariableNames', { ...
    'Branch', ...
    'FromBus', ...
    'ToBus', ...
    'ThermalRating_MVA', ...
    'MeanLoadingPercent', ...
    'MaximumLoadingPercent', ...
    'OverloadedHours'});

%% 16. DISPLAY FINAL RESULTS

fprintf('\n============================================\n');
fprintf('JUNE 2024 SOLAR AC OPF SUMMARY\n');
fprintf('============================================\n');

fprintf('Successful OPF hours: %d / %d\n', ...
    successfulHours, nHours);

fprintf('Average solar generation: %.4f MW\n', ...
    averageSolarGeneration);

fprintf('Average conventional generation: %.4f MW\n', ...
    averageConventionalGeneration);

fprintf('Average generation cost: %.4f cost units/hour\n', ...
    averageOPFCost);

fprintf('Average active power losses: %.4f MW\n', ...
    averageOPFLoss);

fprintf('Average normal PF losses: %.4f MW\n', ...
    averageNormalPFLoss);

fprintf('Average loss reduction: %.4f MW\n', ...
    averageLossReduction);

fprintf('Average loss reduction percentage: %.2f %%\n', ...
    averageLossReductionPercent);

fprintf('Average maximum branch loading: %.2f %%\n', ...
    averageMaximumLoading);

fprintf('Maximum observed branch loading: %.2f %%\n', ...
    maximumObservedLoading);

fprintf('Hours with at least one overloaded branch: %d\n', ...
    totalOverloadHours);

fprintf('Average number of overloaded branches: %.4f\n', ...
    averageOverloadedBranches);

fprintf('Minimum observed bus voltage: %.6f p.u.\n', ...
    min(opfVoltage(:,valid),[],'all'));

fprintf('Maximum observed bus voltage: %.6f p.u.\n', ...
    max(opfVoltage(:,valid),[],'all'));

disp('AVERAGE CONVENTIONAL GENERATOR DISPATCH');

disp(GeneratorDispatchResults);

disp('BRANCH LOADING AFTER HOURLY AC OPF');

disp(BranchOPFResults);

%% 17. FIGURE 1: SOLAR POWER VS OPF COST

fig1 = figure('Color', 'w');

scatter(pvPower(valid), opfCost(valid), 35, 'filled');

xlabel('Solar generation (MW)');

ylabel('Optimal generation cost (cost units/hour)');

title('Solar Generation vs Optimal Generation Cost');

grid on;

%% 18. FIGURE 2: SOLAR POWER VS OPF LOSSES

fig2 = figure('Color', 'w');

scatter(pvPower(valid), opfLoss(valid), 35, 'filled');

xlabel('Solar generation (MW)');

ylabel('Active power losses (MW)');

title('Solar Generation vs Active Power Losses After OPF');

grid on;

%% 19. FIGURE 3: OPF BRANCH LOADING

fig3 = figure('Color', 'w');

bar(1:20, maximumBranchLoading);

hold on;

yline(100, 'r--', 'Thermal limit');

xlabel('Branch number');

ylabel('Maximum branch loading (%)');

title('Maximum Branch Loading During Solar AC OPF');

xticks(1:20);

grid on;

%% 20. FIGURE 4: NORMAL PF VS OPF LOSSES

fig4 = figure('Color', 'w');

bar([averageNormalPFLoss, averageOPFLoss]);

set(gca, 'XTickLabel', ...
    {'Normal AC Power Flow', 'Solar AC OPF'});

ylabel('Average active power losses (MW)');

title('Normal Power Flow vs Solar AC OPF Losses');

grid on;

%% 21. SAVE FIGURES

figureHandles = {fig1, fig2, fig3, fig4};

figureNames = { ...
    'Step13_Solar_vs_OPF_Cost', ...
    'Step13_Solar_vs_OPF_Losses', ...
    'Step13_OPF_Branch_Loading', ...
    'Step13_NormalPF_vs_OPF_Losses'};

for k = 1:numel(figureHandles)

    savefig(figureHandles{k}, ...
        fullfile(figuresFolder, ...
        [figureNames{k}, '.fig']));

    exportgraphics(figureHandles{k}, ...
        fullfile(figuresFolder, ...
        [figureNames{k}, '.png']), ...
        'Resolution', 300);

end

%% 22. SAVE FINAL RESULTS

resultFile = fullfile(resultsFolder, ...
    'step13_june2024_solar_ac_opf_results.mat');

save(resultFile, ...
    'HourlyOPFResults', ...
    'GeneratorDispatchResults', ...
    'BranchOPFResults', ...
    'opfSuccess', ...
    'opfCost', ...
    'opfLoss', ...
    'opfGeneration', ...
    'opfConventionalGeneration', ...
    'opfSolarGeneration', ...
    'opfGeneratorDispatch', ...
    'opfVoltage', ...
    'opfBranchLoading', ...
    'opfBranchFlow', ...
    'opfMaxLoading', ...
    'opfOverloadedBranches', ...
    'opfErrorMessage', ...
    'opfSolarReactivePower', ...
    'thermalRating', ...
    'pvPower', ...
    'time', ...
    'averageOPFCost', ...
    'averageOPFLoss', ...
    'averageNormalPFLoss', ...
    'averageLossReduction', ...
    'averageLossReductionPercent', ...
    'voltageViolationCount', ...
    'generatorViolationCount', ...
    'solarOutputError', ...
    'solarReactiveError');

writetable(HourlyOPFResults, ...
    fullfile(resultsFolder, ...
    'step13_june2024_hourly_solar_opf_results.csv'));

writetable(GeneratorDispatchResults, ...
    fullfile(resultsFolder, ...
    'step13_june2024_average_generator_dispatch.csv'));

writetable(BranchOPFResults, ...
    fullfile(resultsFolder, ...
    'step13_june2024_opf_branch_loading.csv'));

%% 23. FINAL SUMMARY

fprintf('\n============================================\n');
fprintf('STEP 13 SOLAR AC OPF COMPLETED\n');
fprintf('============================================\n');

fprintf('Successful OPF cases: %d / %d\n', ...
    successfulHours, nHours);

fprintf('Average solar generation: %.4f MW\n', ...
    averageSolarGeneration);

fprintf('Average conventional generation: %.4f MW\n', ...
    averageConventionalGeneration);

fprintf('Average OPF generation cost: %.4f\n', ...
    averageOPFCost);

fprintf('Average OPF active losses: %.4f MW\n', ...
    averageOPFLoss);

fprintf('Average loss reduction vs normal PF: %.2f %%\n', ...
    averageLossReductionPercent);

fprintf('Maximum observed branch loading: %.2f %%\n', ...
    maximumObservedLoading);

fprintf('Hours with overloaded branches: %d\n', ...
    totalOverloadHours);

fprintf('\nRESULT FILE:\n');

fprintf('%s\n', resultFile);

fprintf('\nThree CSV files generated.\n');

fprintf('Four PNG figures and four FIG figures generated.\n');

fprintf('\nSTEP 13 COMPLETED.\n');

fprintf('============================================\n');
