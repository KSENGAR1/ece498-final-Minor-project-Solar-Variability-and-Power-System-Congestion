%% STEP 14: INTEGRATED POWER-SYSTEM PERFORMANCE COMPARISON
%
% Project: Graph-Signal-Based Analysis of Solar Variability
% Network: IEEE 14-bus
% Solar location: Bus 14
% Solar data: NASA POWER, June 2024
%
% Four operating scenarios:
% 1. Baseline AC Power Flow
% 2. Baseline AC OPF
% 3. Solar AC Power Flow
% 4. Solar AC OPF
%
% Uses updated results from Steps 6, 12 and 13.
% All cases are intended to include the 15 MVAr Bus 1 shunt reactor.
%
% NOTE:
% This script does not run new PF or OPF simulations.
% Updated graph-signal results from Steps 7-10 are not included
% until those steps have been rerun using the latest Step 6 results.

clc;
clear;
close all;

%% 1. PROJECT FOLDERS

scriptFolder = fileparts(mfilename('fullpath'));

if isempty(scriptFolder)
    error('Save this script inside 01_MATLAB_Code.');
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

fprintf('\n============================================\n');
fprintf('STEP 14: INTEGRATED PERFORMANCE COMPARISON\n');
fprintf('============================================\n');

%% 2. LOAD PREVIOUS STEP RESULTS

file6 = fullfile(resultsFolder, ...
    'step6_june2024_bus14_powerflow_results.mat');

file12 = fullfile(resultsFolder, ...
    'step12_baseline_ac_opf_results.mat');

file13 = fullfile(resultsFolder, ...
    'step13_june2024_solar_ac_opf_results.mat');

requiredFiles = {file6, file12, file13};

for k = 1:numel(requiredFiles)

    if ~isfile(requiredFiles{k})
        error('Required result file not found: %s', ...
            requiredFiles{k});
    end

end

S6 = load(file6);
S12 = load(file12);
S13 = load(file13);

fprintf('\nAll three result files loaded successfully.\n');

%% 3. VALIDATE INPUT DATA

required6 = {'pvPower','time','success','voltageMagnitude', ...
    'branchSmax','baselineVoltage','baselineBranchSmax', ...
    'baselinePLoss','activeLoss','fromBus','toBus'};

for k = 1:numel(required6)

    if ~isfield(S6, required6{k})
        error('Step 6 file missing variable: %s', required6{k});
    end

end

required12 = {'activeLosses','generationCost','BusVoltages', ...
    'BranchResults','thermalRating'};

for k = 1:numel(required12)

    if ~isfield(S12, required12{k})
        error('Step 12 file missing variable: %s', required12{k});
    end

end

required13 = {'opfSuccess','pvPower','time','opfLoss', ...
    'opfCost','opfVoltage','opfBranchLoading','thermalRating'};

for k = 1:numel(required13)

    if ~isfield(S13, required13{k})
        error('Step 13 file missing variable: %s', required13{k});
    end

end

nHours = numel(S6.pvPower);

nBuses = size(S6.voltageMagnitude, 1);

nBranches = size(S6.branchSmax, 1);

assert(nHours == 421, ...
    'Expected 421 solar-active observations.');

assert(nBuses == 14, ...
    'Expected 14 network buses.');

assert(nBranches == 20, ...
    'Expected 20 network branches.');

assert(all(S6.success(:)), ...
    'Some Step 6 power-flow simulations failed.');

assert(all(S13.opfSuccess(:)), ...
    'Some Step 13 OPF simulations failed.');

assert(isequal(size(S6.voltageMagnitude), ...
    [nBuses nHours]), ...
    'Step 6 voltage dimensions are incorrect.');

assert(isequal(size(S6.branchSmax), ...
    [nBranches nHours]), ...
    'Step 6 branch-flow dimensions are incorrect.');

assert(isequal(size(S13.opfVoltage), ...
    [nBuses nHours]), ...
    'Step 13 voltage dimensions are incorrect.');

assert(isequal(size(S13.opfBranchLoading), ...
    [nBranches nHours]), ...
    'Step 13 branch-loading dimensions are incorrect.');

assert(max(abs(S6.pvPower(:) - S13.pvPower(:))) < 1e-9, ...
    'Solar generation does not match.');

assert(isequal(S6.time(:), S13.time(:)), ...
    'Solar timestamps do not match.');

thermalRating = S12.thermalRating(:);

assert(numel(thermalRating) == nBranches, ...
    'Thermal rating dimensions are incorrect.');

assert(all(thermalRating > 0), ...
    'Invalid thermal ratings.');

assert(max(abs(thermalRating - S13.thermalRating(:))) < 1e-9, ...
    'Thermal ratings differ between Steps 12 and 13.');

assert(all(isfinite(S13.opfLoss)) && ...
       all(isfinite(S13.opfCost)), ...
    'Invalid Step 13 OPF results.');

assert(all(isfinite(S6.activeLoss)), ...
    'Invalid Step 6 power-flow losses.');

fprintf('\nDATA VALIDATION: PASSED\n');

fprintf('Network buses: %d\n', nBuses);

fprintf('Network branches: %d\n', nBranches);

fprintf('Solar-active observations: %d\n', nHours);

%% 4. BASELINE AC POWER FLOW

totalSystemLoad = 259;

baselinePFLoss = S6.baselinePLoss;

baselinePFGeneration = ...
    totalSystemLoad + baselinePFLoss;

baselinePFVoltage = S6.baselineVoltage(:);

baselinePFBranchLoading = ...
    100 * S6.baselineBranchSmax(:) ./ thermalRating;

baselinePFMaxLoading = max(baselinePFBranchLoading);

baselinePFOverloaded = ...
    baselinePFBranchLoading > 100 + 1e-6;

%% 5. BASELINE AC OPF

baselineOPFLoss = S12.activeLosses;

baselineOPFCost = S12.generationCost;

baselineOPFGeneration = ...
    totalSystemLoad + baselineOPFLoss;

baselineOPFVoltage = ...
    S12.BusVoltages.Voltage_pu(:);

baselineOPFBranchLoading = ...
    S12.BranchResults.LoadingPercent(:);

baselineOPFMaxLoading = max(baselineOPFBranchLoading);

baselineOPFOverloaded = ...
    baselineOPFBranchLoading > 100 + 1e-6;

%% 6. SOLAR AC POWER FLOW

solarPV = S6.pvPower(:);

solarPFLoss = S6.activeLoss(:);

solarPFVoltage = S6.voltageMagnitude;

solarPFBranchLoading = ...
    100 * S6.branchSmax ./ thermalRating;

solarPFHourlyMaxLoading = ...
    max(solarPFBranchLoading, [], 1)';

solarPFOverloadMatrix = ...
    solarPFBranchLoading > 100 + 1e-6;

solarPFOverloadedHours = ...
    sum(any(solarPFOverloadMatrix, 1));

solarPFOverloadEvents = ...
    sum(solarPFOverloadMatrix(:));

solarPFConventionalGeneration = ...
    totalSystemLoad + solarPFLoss - solarPV;

%% 7. SOLAR AC OPF

solarOPFLoss = S13.opfLoss(:);

solarOPFCost = S13.opfCost(:);

solarOPFVoltage = S13.opfVoltage;

solarOPFBranchLoading = S13.opfBranchLoading;

solarOPFHourlyMaxLoading = ...
    max(solarOPFBranchLoading, [], 1)';

solarOPFOverloadMatrix = ...
    solarOPFBranchLoading > 100 + 1e-6;

solarOPFOverloadedHours = ...
    sum(any(solarOPFOverloadMatrix, 1));

solarOPFOverloadEvents = ...
    sum(solarOPFOverloadMatrix(:));

solarOPFConventionalGeneration = ...
    totalSystemLoad + solarOPFLoss - solarPV;

%% 8. VOLTAGE STATISTICS

voltageMin = [
    min(baselinePFVoltage)
    min(baselineOPFVoltage)
    min(solarPFVoltage(:))
    min(solarOPFVoltage(:))
];

voltageMax = [
    max(baselinePFVoltage)
    max(baselineOPFVoltage)
    max(solarPFVoltage(:))
    max(solarOPFVoltage(:))
];

voltageViolationCount = [
    sum(baselinePFVoltage < 0.94 | baselinePFVoltage > 1.06)
    sum(baselineOPFVoltage < 0.94 | baselineOPFVoltage > 1.06)
    sum(solarPFVoltage(:) < 0.94 | solarPFVoltage(:) > 1.06)
    sum(solarOPFVoltage(:) < 0.94 | solarOPFVoltage(:) > 1.06)
];

%% 9. FOUR-CASE PERFORMANCE COMPARISON

caseNames = {
    'Baseline AC PF'
    'Baseline AC OPF'
    'Solar AC PF'
    'Solar AC OPF'
};

meanLoss = [
    baselinePFLoss
    baselineOPFLoss
    mean(solarPFLoss)
    mean(solarOPFLoss)
];

meanGenerationCost = [
    NaN
    baselineOPFCost
    NaN
    mean(solarOPFCost)
];

meanConventionalGeneration = [
    baselinePFGeneration
    baselineOPFGeneration
    mean(solarPFConventionalGeneration)
    mean(solarOPFConventionalGeneration)
];

meanSolarGeneration = [
    0
    0
    mean(solarPV)
    mean(solarPV)
];

meanMaximumBranchLoading = [
    baselinePFMaxLoading
    baselineOPFMaxLoading
    mean(solarPFHourlyMaxLoading)
    mean(solarOPFHourlyMaxLoading)
];

overallMaximumBranchLoading = [
    baselinePFMaxLoading
    baselineOPFMaxLoading
    max(solarPFBranchLoading(:))
    max(solarOPFBranchLoading(:))
];

overloadedHours = [
    NaN
    NaN
    solarPFOverloadedHours
    solarOPFOverloadedHours
];

overloadEvents = [
    sum(baselinePFOverloaded)
    sum(baselineOPFOverloaded)
    solarPFOverloadEvents
    solarOPFOverloadEvents
];

ComparisonResults = table( ...
    caseNames, ...
    meanLoss, ...
    meanGenerationCost, ...
    meanConventionalGeneration, ...
    meanSolarGeneration, ...
    voltageMin, ...
    voltageMax, ...
    voltageViolationCount, ...
    meanMaximumBranchLoading, ...
    overallMaximumBranchLoading, ...
    overloadedHours, ...
    overloadEvents, ...
    'VariableNames', { ...
    'OperatingCase', ...
    'MeanActiveLoss_MW', ...
    'MeanGenerationCost', ...
    'MeanConventionalGeneration_MW', ...
    'MeanSolarGeneration_MW', ...
    'MinimumVoltage_pu', ...
    'MaximumVoltage_pu', ...
    'VoltageViolationCount', ...
    'MeanOrStaticMaximumBranchLoading_Percent', ...
    'OverallMaximumBranchLoading_Percent', ...
    'HoursWithOverload', ...
    'BranchOverloadEvents'});

fprintf('\n============================================\n');

fprintf('FOUR-CASE PERFORMANCE COMPARISON\n');

fprintf('============================================\n');

disp(ComparisonResults);

%% 10. LOSS REDUCTION ANALYSIS

solarPFLossReductionPercent = ...
    100 * (baselinePFLoss - mean(solarPFLoss)) / ...
    baselinePFLoss;

baselineOPFImprovementPercent = ...
    100 * (baselinePFLoss - baselineOPFLoss) / ...
    baselinePFLoss;

solarOPFImprovementVsSolarPF = ...
    100 * (mean(solarPFLoss) - mean(solarOPFLoss)) / ...
    mean(solarPFLoss);

solarOPFImprovementVsBaselineOPF = ...
    100 * (baselineOPFLoss - mean(solarOPFLoss)) / ...
    baselineOPFLoss;

solarOPFCostReductionPercent = ...
    100 * (baselineOPFCost - mean(solarOPFCost)) / ...
    baselineOPFCost;

fprintf('\n============================================\n');

fprintf('LOSS AND COST REDUCTION ANALYSIS\n');

fprintf('============================================\n');

fprintf('Solar PF vs baseline PF: %.2f %%\n', ...
    solarPFLossReductionPercent);

fprintf('Baseline OPF vs baseline PF: %.2f %%\n', ...
    baselineOPFImprovementPercent);

fprintf('Solar OPF vs solar PF: %.2f %%\n', ...
    solarOPFImprovementVsSolarPF);

fprintf('Solar OPF vs baseline OPF: %.2f %%\n', ...
    solarOPFImprovementVsBaselineOPF);

fprintf('Solar OPF generation-cost reduction: %.2f %%\n', ...
    solarOPFCostReductionPercent);

%% 11. BRANCH-BY-BRANCH COMPARISON

BranchComparison = table( ...
    (1:nBranches)', ...
    S6.fromBus(:), ...
    S6.toBus(:), ...
    thermalRating, ...
    baselinePFBranchLoading, ...
    baselineOPFBranchLoading, ...
    mean(solarPFBranchLoading, 2), ...
    max(solarPFBranchLoading, [], 2), ...
    mean(solarOPFBranchLoading, 2), ...
    max(solarOPFBranchLoading, [], 2), ...
    sum(solarPFOverloadMatrix, 2), ...
    sum(solarOPFOverloadMatrix, 2), ...
    'VariableNames', { ...
    'Branch', ...
    'FromBus', ...
    'ToBus', ...
    'ThermalRating_MVA', ...
    'BaselinePF_LoadingPercent', ...
    'BaselineOPF_LoadingPercent', ...
    'MeanSolarPF_LoadingPercent', ...
    'MaximumSolarPF_LoadingPercent', ...
    'MeanSolarOPF_LoadingPercent', ...
    'MaximumSolarOPF_LoadingPercent', ...
    'SolarPF_OverloadedHours', ...
    'SolarOPF_OverloadedHours'});

fprintf('\n============================================\n');

fprintf('BRANCH-BY-BRANCH COMPARISON\n');

fprintf('============================================\n');

disp(BranchComparison);

%% 12. METHODOLOGY NOTE

fprintf('\n============================================\n');

fprintf('METHODOLOGY COMPARABILITY NOTE\n');

fprintf('============================================\n');

fprintf(['Step 6, Step 12 and Step 13 are intended to use ', ...
    'the 15 MVAr Bus 1 shunt reactor.\n']);

fprintf(['Step 6 uses controlled AC power flow, while ', ...
    'Steps 12 and 13 use AC OPF.\n']);

fprintf(['The four scenarios compare power-flow and OPF ', ...
    'performance under the specified network conditions.\n']);

fprintf(['Updated graph-signal results are not included here. ', ...
    'Rerun Steps 7-10 using the latest Step 6 results.\n']);

%% 13. SAVE COMPARISON TABLES AND RESULTS

comparisonCSV = fullfile(resultsFolder, ...
    'step14_june2024_four_case_comparison.csv');

branchCSV = fullfile(resultsFolder, ...
    'step14_june2024_branch_comparison.csv');

resultFile = fullfile(resultsFolder, ...
    'step14_june2024_integrated_comparison_results.mat');

writetable(ComparisonResults, comparisonCSV);

writetable(BranchComparison, branchCSV);

save(resultFile, ...
    'ComparisonResults', ...
    'BranchComparison', ...
    'solarPFLossReductionPercent', ...
    'baselineOPFImprovementPercent', ...
    'solarOPFImprovementVsSolarPF', ...
    'solarOPFImprovementVsBaselineOPF', ...
    'solarOPFCostReductionPercent', ...
    'solarPFOverloadMatrix', ...
    'solarOPFOverloadMatrix', ...
    'voltageMin', ...
    'voltageMax', ...
    'voltageViolationCount', ...
    'meanLoss', ...
    'meanGenerationCost', ...
    'meanConventionalGeneration', ...
    'meanSolarGeneration', ...
    'thermalRating', ...
    'caseNames');

%% 14. FIGURE 1: ACTIVE POWER LOSSES

fig1 = figure('Name', ...
    'Step 14 - Active Power Loss Comparison', ...
    'Color', 'w');

bar(meanLoss);

set(gca, 'XTick', 1:4, ...
    'XTickLabel', caseNames);

xtickangle(20);

ylabel('Active Power Loss (MW)');

title('Active Power Loss Under Four Operating Conditions');

grid on;

%% 15. FIGURE 2: BRANCH LOADING

fig2 = figure('Name', ...
    'Step 14 - Maximum Branch Loading', ...
    'Color', 'w');

branchLoadingData = [
    baselinePFBranchLoading, ...
    baselineOPFBranchLoading, ...
    max(solarPFBranchLoading, [], 2), ...
    max(solarOPFBranchLoading, [], 2)
];

bar(branchLoadingData);

hold on;

yline(100, '--r', 'Thermal Limit');

hold off;

xlabel('Branch Number');

ylabel('Maximum Branch Loading (%)');

title('Maximum Branch Loading Under Four Operating Conditions');

legend('Baseline PF', 'Baseline OPF', ...
    'Solar PF', 'Solar OPF', ...
    'Location', 'best');

xticks(1:nBranches);

grid on;

%% 16. FIGURE 3: VOLTAGE RANGE

fig3 = figure('Name', ...
    'Step 14 - Voltage Range', ...
    'Color', 'w');

voltageData = [voltageMin voltageMax];

bar(voltageData);

set(gca, 'XTick', 1:4, ...
    'XTickLabel', caseNames);

xtickangle(20);

ylabel('Voltage (p.u.)');

title('Minimum and Maximum Bus Voltage');

legend('Minimum Voltage', 'Maximum Voltage', ...
    'Location', 'best');

grid on;

%% 17. FIGURE 4: SOLAR PF VS SOLAR OPF LOSSES

fig4 = figure('Name', ...
    'Step 14 - Solar PF vs OPF Losses', ...
    'Color', 'w');

plot(1:nHours, solarPFLoss, 'LineWidth', 1.2);

hold on;

plot(1:nHours, solarOPFLoss, 'LineWidth', 1.2);

hold off;

xlabel('Solar-Active Hour Index');

ylabel('Active Power Loss (MW)');

title('Solar Power Flow vs Solar AC OPF Losses');

legend('Solar AC PF', 'Solar AC OPF', ...
    'Location', 'best');

grid on;

%% 18. SAVE FIGURES

figureHandles = {fig1, fig2, fig3, fig4};

figureNames = {
    'step14_four_case_active_power_losses'
    'step14_four_case_branch_loading'
    'step14_four_case_voltage_range'
    'step14_solar_pf_vs_opf_losses'
};

for k = 1:numel(figureHandles)

    savefig(figureHandles{k}, ...
        fullfile(figuresFolder, ...
        [figureNames{k}, '.fig']));

    exportgraphics(figureHandles{k}, ...
        fullfile(figuresFolder, ...
        [figureNames{k}, '.png']), ...
        'Resolution', 300);

end

%% 19. FINAL SUMMARY

fprintf('\n============================================\n');

fprintf('STEP 14 INTEGRATED COMPARISON COMPLETED\n');

fprintf('============================================\n');

fprintf('Four operating scenarios compared.\n');

fprintf('Solar observations analysed: %d\n', nHours);

fprintf('Baseline PF active losses: %.4f MW\n', ...
    baselinePFLoss);

fprintf('Baseline OPF active losses: %.4f MW\n', ...
    baselineOPFLoss);

fprintf('Average solar PF losses: %.4f MW\n', ...
    mean(solarPFLoss));

fprintf('Average solar OPF losses: %.4f MW\n', ...
    mean(solarOPFLoss));

fprintf('Solar PF overloaded hours: %d\n', ...
    solarPFOverloadedHours);

fprintf('Solar OPF overloaded hours: %d\n', ...
    solarOPFOverloadedHours);

fprintf('Solar OPF loss reduction vs baseline OPF: %.2f %%\n', ...
    solarOPFImprovementVsBaselineOPF);

fprintf('Solar OPF cost reduction vs baseline OPF: %.2f %%\n', ...
    solarOPFCostReductionPercent);

fprintf('\nRESULT FILE:\n%s\n', resultFile);

fprintf('\nCSV FILES:\n');

fprintf('%s\n', comparisonCSV);

fprintf('%s\n', branchCSV);

fprintf('\nFour PNG figures and four FIG figures generated.\n');

fprintf('\nSTEP 14 COMPLETED.\n');

fprintf('============================================\n');