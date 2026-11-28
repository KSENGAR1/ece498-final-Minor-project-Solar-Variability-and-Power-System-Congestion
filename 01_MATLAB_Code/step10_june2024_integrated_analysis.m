
%% STEP 10: JUNE 2024 INTEGRATED PROJECT ANALYSIS
%
% Project: Graph-Signal-Based Analysis of Solar Variability
% Network: IEEE 14-Bus
% Solar connection: Bus 14
% Dataset: NASA POWER, June 2024
%
% Combines:
% Step 6: Final voltage-controlled hourly power-flow results
% Step 7: Voltage graph-signal analysis
% Step 8: Voltage Graph Fourier Transform
% Step 9: Branch power-flow analysis
%
% Edge-based GSP is excluded.
% No new power-flow simulations are performed.

clc;
clear;
close all;

%% 1. PROJECT PATH CONFIGURATION

scriptFolder = fileparts(mfilename('fullpath'));

if isempty(scriptFolder)
    scriptFolder = pwd;
end

projectFolder = fileparts(scriptFolder);

resultsFolder = fullfile(scriptFolder, '02_Results');

figuresFolder = fullfile(projectFolder, '03_Figures');

if ~isfolder(resultsFolder)
    error('Results folder not found: %s', resultsFolder);
end

if ~isfolder(figuresFolder)
    mkdir(figuresFolder);
end

%% 2. LOAD FINAL RESULTS FROM STEPS 6, 7, 8 AND 9

file6 = fullfile(resultsFolder, ...
    'step6_june2024_bus14_powerflow_results.mat');

file7 = fullfile(resultsFolder, ...
    'step7_june2024_voltage_graph_signal_results.mat');

file8 = fullfile(resultsFolder, ...
    'step8_june2024_voltage_graph_fourier_results.mat');

file9 = fullfile(resultsFolder, ...
    'step9_june2024_branch_power_flow_results.mat');

requiredFiles = {file6, file7, file8, file9};

for k = 1:numel(requiredFiles)

    if ~isfile(requiredFiles{k})
        error('Required result file missing: %s', ...
            requiredFiles{k});
    end

end

S6 = load(file6);
S7 = load(file7);
S8 = load(file8);
S9 = load(file9);

fprintf('\n============================================\n');
fprintf(' JUNE 2024 RESULTS LOADED SUCCESSFULLY\n');
fprintf('============================================\n');

%% 3. CHECK REQUIRED VARIABLES

requiredS6 = { ...
    'pvPower', 'time', 'baselinePLoss', 'activeLoss', ...
    'baselineVoltage', 'deltaVoltage', 'branchPF', ...
    'baselinePF', 'branchSmax', 'baselineBranchSmax', ...
    'success'};

requiredS7 = { ...
    'calculatedDeltaV', 'pvPower', 'time'};

requiredS8 = { ...
    'eigenvalues', 'energyPercentage', ...
    'meanSpectralEnergy', 'gftCoefficients', ...
    'graphSmoothness', 'U', 'L', 'deltaV', ...
    'pvPower', 'time'};

requiredS9 = { ...
    'deltaPF', 'deltaSmax', 'fromBus', ...
    'toBus', 'pvPower', 'time'};

for k = 1:numel(requiredS6)
    assert(isfield(S6, requiredS6{k}), ...
        'Missing Step 6 variable: %s', requiredS6{k});
end

for k = 1:numel(requiredS7)
    assert(isfield(S7, requiredS7{k}), ...
        'Missing Step 7 variable: %s', requiredS7{k});
end

for k = 1:numel(requiredS8)
    assert(isfield(S8, requiredS8{k}), ...
        'Missing Step 8 variable: %s', requiredS8{k});
end

for k = 1:numel(requiredS9)
    assert(isfield(S9, requiredS9{k}), ...
        'Missing Step 9 variable: %s', requiredS9{k});
end

%% 4. EXTRACT ELECTRICAL RESULTS

pvPower = S6.pvPower(:);
time = S6.time(:);

baselinePLoss = S6.baselinePLoss;
activeLoss = S6.activeLoss(:);

baselineVoltage = S6.baselineVoltage(:);
deltaV = S7.calculatedDeltaV;

deltaPF = S9.deltaPF;
deltaSmax = S9.deltaSmax;

fromBus = S9.fromBus(:);
toBus = S9.toBus(:);

nodeEigenvalues = S8.eigenvalues(:);
nodeEnergyPercentage = S8.energyPercentage(:);
nodeMeanSpectralEnergy = S8.meanSpectralEnergy(:);

gftCoefficients = S8.gftCoefficients;
graphSmoothness = S8.graphSmoothness(:);

U = S8.U;
L = S8.L;

%% 5. VALIDATE DIMENSIONS

[nBus, nHours] = size(deltaV);
[nBranch, branchHours] = size(deltaPF);

assert(nBus == 14, 'Expected 14 buses.');
assert(nBranch == 20, 'Expected 20 branches.');
assert(nHours == 421, 'Expected 421 solar-active observations.');

assert(branchHours == nHours, ...
    'Voltage and branch hourly dimensions do not match.');

assert(isequal(size(deltaSmax), [nBranch, nHours]), ...
    'Apparent branch-flow dimensions do not match.');

assert(numel(pvPower) == nHours, ...
    'Solar generation dimensions do not match.');

assert(numel(activeLoss) == nHours, ...
    'Active loss dimensions do not match.');

assert(numel(time) == nHours, ...
    'Time dimensions do not match.');

assert(numel(baselineVoltage) == nBus, ...
    'Baseline voltage dimensions do not match.');

assert(numel(fromBus) == nBranch && numel(toBus) == nBranch, ...
    'Branch connection dimensions do not match.');

assert(all(S6.success(:)), ...
    'Some Step 6 power-flow simulations failed.');

assert(isequal(size(U), [nBus, nBus]), ...
    'GFT eigenvector matrix dimensions are incorrect.');

assert(isequal(size(L), [nBus, nBus]), ...
    'Graph Laplacian dimensions are incorrect.');

assert(isequal(size(gftCoefficients), [nBus, nHours]), ...
    'GFT coefficient dimensions are incorrect.');

assert(numel(graphSmoothness) == nHours, ...
    'Graph smoothness dimensions do not match.');

%% 6. VALIDATE NUMERICAL DATA

assert(all(isfinite(pvPower)), ...
    'Invalid solar generation values.');

assert(all(isfinite(activeLoss)), ...
    'Invalid active loss values.');

assert(all(isfinite(deltaV(:))), ...
    'Invalid voltage deviations.');

assert(all(isfinite(deltaPF(:))), ...
    'Invalid active branch-flow changes.');

assert(all(isfinite(deltaSmax(:))), ...
    'Invalid apparent branch-flow changes.');

assert(all(isfinite(gftCoefficients(:))), ...
    'Invalid GFT coefficients.');

assert(all(isfinite(graphSmoothness)), ...
    'Invalid graph smoothness values.');

assert(isfinite(baselinePLoss) && baselinePLoss > 0, ...
    'Invalid baseline active losses.');

assert(all(pvPower > 0), ...
    'Solar-active dataset contains zero generation.');

assert(all(activeLoss >= 0), ...
    'Negative active loss values detected.');

%% 7. VALIDATE CONSISTENCY OF ALL FOUR STEPS

% Solar generation consistency

assert(max(abs(S7.pvPower(:) - pvPower)) < 1e-9, ...
    'Step 6 and Step 7 solar data do not match.');

assert(max(abs(S8.pvPower(:) - pvPower)) < 1e-9, ...
    'Step 6 and Step 8 solar data do not match.');

assert(max(abs(S9.pvPower(:) - pvPower)) < 1e-9, ...
    'Step 6 and Step 9 solar data do not match.');

% Timestamp consistency

assert(isequal(S7.time(:), time), ...
    'Step 6 and Step 7 timestamps do not match.');

assert(isequal(S8.time(:), time), ...
    'Step 6 and Step 8 timestamps do not match.');

assert(isequal(S9.time(:), time), ...
    'Step 6 and Step 9 timestamps do not match.');

% Voltage consistency

voltageCheck = max(abs( ...
    deltaV(:) - S6.deltaVoltage(:)));

assert(voltageCheck < 1e-9, ...
    'Step 6 and Step 7 voltage results do not match.');

% Active branch-flow consistency

expectedDeltaPF = bsxfun(@minus, ...
    S6.branchPF, S6.baselinePF);

branchCheck = max(abs( ...
    deltaPF(:) - expectedDeltaPF(:)));

assert(branchCheck < 1e-9, ...
    'Step 6 and Step 9 active branch-flow results do not match.');

% Apparent branch-flow consistency

expectedDeltaSmax = bsxfun(@minus, ...
    S6.branchSmax, S6.baselineBranchSmax);

apparentFlowCheck = max(abs( ...
    deltaSmax(:) - expectedDeltaSmax(:)));

assert(apparentFlowCheck < 1e-9, ...
    'Step 6 and Step 9 apparent flow results do not match.');

%% 8. VALIDATE STEP 8 GRAPH FOURIER TRANSFORM

calculatedGFT = U' * deltaV;

gftCheck = max(abs( ...
    calculatedGFT(:) - gftCoefficients(:)));

assert(gftCheck < 1e-9, ...
    'Step 8 GFT coefficients do not match Step 7 signals.');

% Independently calculate graph smoothness

calculatedSmoothness = zeros(nHours, 1);

for h = 1:nHours

    x = deltaV(:,h);

    calculatedSmoothness(h) = x' * L * x;

end

smoothnessCheck = max(abs( ...
    calculatedSmoothness - graphSmoothness));

assert(smoothnessCheck < 1e-9, ...
    'Step 8 graph smoothness validation failed.');

assert(abs(sum(nodeEnergyPercentage) - 100) < 1e-6, ...
    'Spectral energy does not sum to 100 percent.');

fprintf('\nALL DATA VALIDATION CHECKS PASSED.\n');

fprintf('Voltage consistency error: %.3e\n', voltageCheck);
fprintf('Active branch-flow consistency error: %.3e\n', branchCheck);
fprintf('Apparent-flow consistency error: %.3e\n', apparentFlowCheck);
fprintf('GFT consistency error: %.3e\n', gftCheck);
fprintf('Smoothness consistency error: %.3e\n', smoothnessCheck);

%% 9. ANALYSIS 1: VOLTAGE DEVIATION

meanAbsVoltageDeviation = mean(abs(deltaV), 1)';

maxVoltageDeviation = max(abs(deltaV), [], 1)';

meanBusDeviation = mean(abs(deltaV), 2);

maxBusDeviation = max(abs(deltaV), [], 2);

[overallMaxVoltageDeviation, linearIndex] = ...
    max(abs(deltaV(:)));

[mostAffectedBus, maximumDeviationHour] = ...
    ind2sub(size(deltaV), linearIndex);

fprintf('\n====================================\n');
fprintf(' VOLTAGE DEVIATION ANALYSIS\n');
fprintf('====================================\n');

fprintf('Most affected bus: %d\n', mostAffectedBus);

fprintf('Maximum voltage deviation: %.6f p.u.\n', ...
    overallMaxVoltageDeviation);

fprintf('Solar generation at that hour: %.4f MW\n', ...
    pvPower(maximumDeviationHour));

%% 10. ANALYSIS 2: BRANCH POWER-FLOW REDISTRIBUTION

totalFlowChange = sum(abs(deltaPF), 1)';

maxBranchFlowChange = max(abs(deltaPF), [], 1)';

maxApparentFlowChange = max(abs(deltaSmax), [], 1)';

meanNetworkFlowChange = mean(totalFlowChange);

maximumNetworkFlowChange = max(totalFlowChange);

[~, maximumFlowHour] = max(totalFlowChange);

fprintf('\n====================================\n');
fprintf(' BRANCH-FLOW ANALYSIS\n');
fprintf('====================================\n');

fprintf('Average flow redistribution indicator: %.4f MW\n', ...
    meanNetworkFlowChange);

fprintf('Maximum flow redistribution indicator: %.4f MW\n', ...
    maximumNetworkFlowChange);

fprintf('Solar generation at maximum redistribution: %.4f MW\n', ...
    pvPower(maximumFlowHour));

%% 11. ANALYSIS 3: ACTIVE POWER LOSSES

lossReduction = baselinePLoss - activeLoss;

lossReductionPercent = ...
    (lossReduction ./ baselinePLoss) * 100;

averageSolarLoss = mean(activeLoss);

averageLossReduction = mean(lossReduction);

averageLossReductionPercent = mean(lossReductionPercent);

[minimumSolarLoss, minimumLossHour] = min(activeLoss);

[maximumSolarLoss, maximumLossHour] = max(activeLoss);

fprintf('\n====================================\n');
fprintf(' ACTIVE POWER LOSS ANALYSIS\n');
fprintf('====================================\n');

fprintf('Baseline active losses: %.4f MW\n', baselinePLoss);

fprintf('Average solar-active losses: %.4f MW\n', ...
    averageSolarLoss);

fprintf('Average loss reduction: %.4f MW\n', ...
    averageLossReduction);

fprintf('Average loss reduction percentage: %.2f %%\n', ...
    averageLossReductionPercent);

fprintf('Minimum solar-active losses: %.4f MW\n', ...
    minimumSolarLoss);

fprintf('Maximum solar-active losses: %.4f MW\n', ...
    maximumSolarLoss);

%% 12. ANALYSIS 4: NODE-BASED GRAPH SPECTRAL ENERGY

[sortedNodeEnergy, nodeOrder] = ...
    sort(nodeEnergyPercentage, 'descend');

topNodeModes = nodeOrder(1:3);

topThreeNodeEnergy = sum(sortedNodeEnergy(1:3));

zeroModeMask = abs(nodeEigenvalues) < 1e-10;

zeroModeEnergy = sum(nodeEnergyPercentage(zeroModeMask));

NodeSpectralResults = table( ...
    (1:nBus)', ...
    nodeEigenvalues, ...
    nodeMeanSpectralEnergy, ...
    nodeEnergyPercentage, ...
    'VariableNames', { ...
    'GraphMode', ...
    'Eigenvalue', ...
    'MeanSpectralEnergy', ...
    'EnergyPercentage'});

fprintf('\n====================================\n');
fprintf(' NODE-BASED GRAPH SPECTRAL ANALYSIS\n');
fprintf('====================================\n');

fprintf('Three dominant graph modes: %s\n', ...
    mat2str(topNodeModes'));

fprintf('Combined energy of top three modes: %.4f %%\n', ...
    topThreeNodeEnergy);

fprintf('Zero-frequency mode energy: %.4f %%\n', ...
    zeroModeEnergy);

disp(NodeSpectralResults);

%% 13. ANALYSIS 5: BUS IMPACT RANKING

BusImpactResults = table( ...
    (1:nBus)', ...
    meanBusDeviation, ...
    maxBusDeviation, ...
    (maxBusDeviation ./ abs(baselineVoltage)) * 100, ...
    'VariableNames', { ...
    'Bus', ...
    'MeanAbsoluteDeviation_pu', ...
    'MaximumAbsoluteDeviation_pu', ...
    'MaximumDeviationPercent'});

BusImpactResults = sortrows( ...
    BusImpactResults, ...
    'MaximumAbsoluteDeviation_pu', ...
    'descend');

fprintf('\nBUS IMPACT RANKING\n');

disp(BusImpactResults);

%% 14. ANALYSIS 6: BRANCH IMPACT RANKING

meanActiveBranchChange = mean(abs(deltaPF), 2);

maxActiveBranchChange = max(abs(deltaPF), [], 2);

meanApparentBranchChange = mean(abs(deltaSmax), 2);

% CORRECTED:
% Maximum across all 421 hourly observations for each branch.

maxApparentBranchChange = max(abs(deltaSmax), [], 2);

BranchImpactResults = table( ...
    (1:nBranch)', ...
    fromBus, ...
    toBus, ...
    meanActiveBranchChange, ...
    maxActiveBranchChange, ...
    meanApparentBranchChange, ...
    maxApparentBranchChange, ...
    'VariableNames', { ...
    'Branch', ...
    'FromBus', ...
    'ToBus', ...
    'MeanAbsoluteActiveChange_MW', ...
    'MaximumAbsoluteActiveChange_MW', ...
    'MeanAbsoluteApparentChange_MVA', ...
    'MaximumAbsoluteApparentChange_MVA'});

BranchImpactResults = sortrows( ...
    BranchImpactResults, ...
    'MaximumAbsoluteActiveChange_MW', ...
    'descend');

fprintf('\nBRANCH IMPACT RANKING\n');

disp(BranchImpactResults);

%% 15. ANALYSIS 7: SOLAR CORRELATION

metricNames = { ...
    'MeanAbsoluteVoltageDeviation'; ...
    'TotalBranchFlowRedistribution'; ...
    'ActivePowerLoss'; ...
    'NodeGraphSmoothness'};

metricValues = [ ...
    meanAbsVoltageDeviation, ...
    totalFlowChange, ...
    activeLoss, ...
    graphSmoothness];

correlationValues = NaN(numel(metricNames), 1);

for k = 1:numel(metricNames)

    if std(pvPower) > 0 && std(metricValues(:,k)) > 0

        R = corrcoef(pvPower, metricValues(:,k));

        correlationValues(k) = R(1,2);

    end

end

CorrelationResults = table( ...
    metricNames, ...
    correlationValues, ...
    'VariableNames', { ...
    'Metric', ...
    'PearsonCorrelationWithSolar'});

fprintf('\n====================================\n');
fprintf(' SOLAR CORRELATION ANALYSIS\n');
fprintf('====================================\n');

disp(CorrelationResults);

%% 16. CREATE HOURLY INTEGRATED RESULTS TABLE

HourlyFinalResults = table( ...
    time, ...
    pvPower, ...
    meanAbsVoltageDeviation, ...
    maxVoltageDeviation, ...
    totalFlowChange, ...
    maxBranchFlowChange, ...
    maxApparentFlowChange, ...
    activeLoss, ...
    lossReduction, ...
    lossReductionPercent, ...
    graphSmoothness, ...
    'VariableNames', { ...
    'Time', ...
    'SolarPower_MW', ...
    'MeanAbsoluteVoltageDeviation_pu', ...
    'MaximumVoltageDeviation_pu', ...
    'TotalBranchFlowRedistribution_MW', ...
    'MaximumBranchActiveFlowChange_MW', ...
    'MaximumBranchApparentFlowChange_MVA', ...
    'ActivePowerLoss_MW', ...
    'LossReduction_MW', ...
    'LossReductionPercent', ...
    'NodeGraphSmoothness'});

%% 17. FIGURE 1: SOLAR VS VOLTAGE DEVIATION

fig1 = figure('Color','w', ...
    'Name','Solar vs Voltage Deviation');

scatter(pvPower, meanAbsVoltageDeviation, 35, 'filled');

xlabel('Solar generation (MW)');
ylabel('Mean absolute voltage deviation (p.u.)');

title('Solar Generation vs Network Voltage Deviation');

grid on;

%% 18. FIGURE 2: SOLAR VS BRANCH REDISTRIBUTION

fig2 = figure('Color','w', ...
    'Name','Solar vs Branch Redistribution');

scatter(pvPower, totalFlowChange, 35, 'filled');

xlabel('Solar generation (MW)');
ylabel('Sum of absolute branch-flow changes (MW)');

title('Solar Generation vs Branch-Flow Redistribution');

grid on;

%% 19. FIGURE 3: SOLAR VS ACTIVE POWER LOSSES

fig3 = figure('Color','w', ...
    'Name','Solar vs Active Losses');

scatter(pvPower, activeLoss, 35, 'filled');

hold on;

yline(baselinePLoss, 'r--', 'Baseline loss');

xlabel('Solar generation (MW)');
ylabel('Active power losses (MW)');

title('Solar Generation vs System Active Power Losses');

legend('Solar-active scenarios', 'Baseline loss', ...
    'Location', 'best');

grid on;

%% 20. FIGURE 4: NODE SPECTRAL ENERGY

fig4 = figure('Color','w', ...
    'Name','Node Spectral Energy');

bar(1:nBus, nodeEnergyPercentage);

xlabel('Graph Fourier mode');
ylabel('Spectral energy (%)');

title('Node-Based Graph Spectral Energy Distribution');

xticks(1:nBus);

grid on;

%% 21. FIGURE 5: BUS IMPACT RANKING

fig5 = figure('Color','w', ...
    'Name','Bus Impact Ranking');

bar(BusImpactResults.Bus, ...
    BusImpactResults.MaximumAbsoluteDeviation_pu);

xlabel('Bus number');
ylabel('Maximum absolute voltage deviation (p.u.)');

title('Bus Ranking by Maximum Voltage Deviation');

grid on;

%% 22. FIGURE 6: BRANCH IMPACT RANKING

fig6 = figure('Color','w', ...
    'Name','Branch Impact Ranking');

bar(BranchImpactResults.Branch, ...
    BranchImpactResults.MaximumAbsoluteActiveChange_MW);

xlabel('Branch number');
ylabel('Maximum absolute active-flow change (MW)');

title('Branch Ranking by Active Power-Flow Change');

grid on;

%% 23. SAVE FIGURES

figureHandles = {fig1, fig2, fig3, fig4, fig5, fig6};

figureNames = { ...
    'Step10_Solar_vs_Voltage_Deviation', ...
    'Step10_Solar_vs_Branch_Redistribution', ...
    'Step10_Solar_vs_Active_Losses', ...
    'Step10_Node_Spectral_Energy', ...
    'Step10_Bus_Impact_Ranking', ...
    'Step10_Branch_Impact_Ranking'};

for k = 1:numel(figureHandles)

    savefig(figureHandles{k}, ...
        fullfile(figuresFolder, [figureNames{k}, '.fig']));

    exportgraphics(figureHandles{k}, ...
        fullfile(figuresFolder, [figureNames{k}, '.png']), ...
        'Resolution', 300);

end

%% 24. SAVE INTEGRATED RESULTS

resultMAT = fullfile(resultsFolder, ...
    'step10_june2024_integrated_analysis_results.mat');

save(resultMAT, ...
    'HourlyFinalResults', ...
    'BusImpactResults', ...
    'BranchImpactResults', ...
    'CorrelationResults', ...
    'NodeSpectralResults', ...
    'meanAbsVoltageDeviation', ...
    'totalFlowChange', ...
    'activeLoss', ...
    'lossReduction', ...
    'lossReductionPercent', ...
    'topNodeModes', ...
    'topThreeNodeEnergy', ...
    'zeroModeEnergy', ...
    'mostAffectedBus', ...
    'overallMaxVoltageDeviation', ...
    'baselinePLoss', ...
    'averageSolarLoss', ...
    'averageLossReduction', ...
    'averageLossReductionPercent', ...
    'meanNetworkFlowChange', ...
    'maximumNetworkFlowChange', ...
    'voltageCheck', ...
    'branchCheck', ...
    'apparentFlowCheck', ...
    'gftCheck', ...
    'smoothnessCheck');

%% 25. SAVE CSV RESULTS

writetable(HourlyFinalResults, ...
    fullfile(resultsFolder, ...
    'step10_june2024_hourly_integrated_results.csv'));

writetable(BusImpactResults, ...
    fullfile(resultsFolder, ...
    'step10_june2024_bus_impact_ranking.csv'));

writetable(BranchImpactResults, ...
    fullfile(resultsFolder, ...
    'step10_june2024_branch_impact_ranking.csv'));

writetable(CorrelationResults, ...
    fullfile(resultsFolder, ...
    'step10_june2024_correlation_results.csv'));

writetable(NodeSpectralResults, ...
    fullfile(resultsFolder, ...
    'step10_june2024_node_spectral_results.csv'));

%% 26. FINAL SUMMARY

fprintf('\n============================================\n');
fprintf(' JUNE 2024 INTEGRATED ANALYSIS COMPLETED\n');
fprintf('============================================\n');

fprintf('Network: IEEE 14-bus\n');
fprintf('Solar connection bus: 14\n');
fprintf('Solar-active observations: %d\n', nHours);

fprintf('\nBASELINE AND SOLAR LOSSES\n');

fprintf('Baseline active losses: %.4f MW\n', baselinePLoss);
fprintf('Average solar-active losses: %.4f MW\n', averageSolarLoss);
fprintf('Average loss reduction: %.4f MW\n', averageLossReduction);
fprintf('Average loss reduction: %.2f %%\n', ...
    averageLossReductionPercent);

fprintf('\nVOLTAGE ANALYSIS\n');

fprintf('Most affected bus: %d\n', mostAffectedBus);
fprintf('Maximum voltage deviation: %.6f p.u.\n', ...
    overallMaxVoltageDeviation);

fprintf('\nGRAPH SPECTRAL ANALYSIS\n');

fprintf('Top three graph modes: %s\n', mat2str(topNodeModes'));
fprintf('Combined energy of top three modes: %.4f %%\n', ...
    topThreeNodeEnergy);
fprintf('Zero-frequency mode energy: %.4f %%\n', ...
    zeroModeEnergy);

fprintf('\nBRANCH-FLOW ANALYSIS\n');

fprintf('Average branch-flow redistribution: %.4f MW\n', ...
    meanNetworkFlowChange);

fprintf('Maximum branch-flow redistribution: %.4f MW\n', ...
    maximumNetworkFlowChange);

fprintf('\nVALIDATION ERRORS\n');

fprintf('Voltage consistency: %.3e\n', voltageCheck);
fprintf('Branch-flow consistency: %.3e\n', branchCheck);
fprintf('Apparent-flow consistency: %.3e\n', apparentFlowCheck);
fprintf('GFT consistency: %.3e\n', gftCheck);
fprintf('Smoothness consistency: %.3e\n', smoothnessCheck);

fprintf('\nRESULT FILES\n');

fprintf('%s\n', resultMAT);

fprintf('\nFive CSV files and six PNG/FIG figures generated.\n');

fprintf('\nNo edge-based GSP or new power-flow simulations performed.\n');

fprintf('\nSTEP 10 COMPLETED SUCCESSFULLY.\n');
fprintf('============================================\n');
