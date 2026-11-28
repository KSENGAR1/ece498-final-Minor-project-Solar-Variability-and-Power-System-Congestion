%% STEP 9: JUNE 2024 BRANCH POWER-FLOW ANALYSIS
%
% Project: Graph-Signal-Based Analysis of Solar Variability
% Network: IEEE 14-Bus
% Solar connection: Bus 14
% Dataset: NASA POWER, June 2024
%
% INPUT:
% Final voltage-controlled Step 6 results.
%
% OBJECTIVES:
% 1. Analyse active power-flow changes across all branches.
% 2. Analyse changes in apparent branch-flow magnitude.
% 3. Identify the five most affected branches.
% 4. Analyse network flow redistribution against solar generation.
% 5. Calculate solar-flow correlation.
%
% IMPORTANT:
% Branch-flow redistribution does not automatically establish
% thermal congestion.
%
% No new power-flow simulations are performed.

clc;
clear;
close all;

%% 1. PROJECT FOLDER CONFIGURATION

scriptFolder = fileparts(mfilename('fullpath'));

if isempty(scriptFolder)
    scriptFolder = pwd;
end

resultsFolder = fullfile(scriptFolder, '02_Results');

projectFolder = fileparts(scriptFolder);

figuresFolder = fullfile(projectFolder, '03_Figures');

if ~isfolder(resultsFolder)
    error('Results folder not found: %s', resultsFolder);
end

if ~isfolder(figuresFolder)
    mkdir(figuresFolder);
end

%% 2. LOAD FINAL STEP 6 RESULTS

resultFile = fullfile(resultsFolder, ...
    'step6_june2024_bus14_powerflow_results.mat');

if ~isfile(resultFile)
    error('Final Step 6 result file not found: %s', resultFile);
end

data = load(resultFile);

requiredVariables = { ...
    'branchPF', ...
    'baselinePF', ...
    'branchSmax', ...
    'baselineBranchSmax', ...
    'pvPower', ...
    'success', ...
    'time'};

for k = 1:numel(requiredVariables)

    if ~isfield(data, requiredVariables{k})

        error('Required variable missing from Step 6: %s', ...
            requiredVariables{k});

    end

end

branchPF = data.branchPF;

baselinePF = data.baselinePF(:);

branchSmax = data.branchSmax;

baselineBranchSmax = data.baselineBranchSmax(:);

pvPower = data.pvPower(:);

success = data.success(:);

time = data.time(:);

%% 3. VALIDATE INPUT DATA

[nBranch, nHours] = size(branchPF);

if nBranch ~= 20
    error('Expected 20 IEEE 14-bus branches, found %d.', nBranch);
end

if nHours ~= 421
    error('Expected 421 solar-active observations, found %d.', nHours);
end

if size(branchSmax, 1) ~= nBranch || ...
   size(branchSmax, 2) ~= nHours

    error('Apparent branch-flow matrix dimensions do not match.');

end

if numel(baselinePF) ~= nBranch || ...
   numel(baselineBranchSmax) ~= nBranch

    error('Baseline branch-flow dimensions are incorrect.');

end

if numel(pvPower) ~= nHours || ...
   numel(success) ~= nHours || ...
   numel(time) ~= nHours

    error('Hourly simulation dimensions do not match.');

end

if ~all(success)
    error('Some Step 6 power-flow simulations failed.');
end

if any(~isfinite(branchPF(:))) || ...
   any(~isfinite(branchSmax(:))) || ...
   any(~isfinite(baselinePF)) || ...
   any(~isfinite(baselineBranchSmax)) || ...
   any(~isfinite(pvPower))

    error('Invalid or non-finite numerical input values detected.');

end

if any(branchSmax(:) < 0) || ...
   any(baselineBranchSmax < 0)

    error('Apparent power-flow magnitudes cannot be negative.');

end

if any(pvPower <= 0)
    error('Solar-active dataset contains zero or negative generation.');
end

% Check timestamp ordering without applying isfinite to datetime.

if isdatetime(time)

    if any(isnat(time))
        error('Timestamp data contains NaT values.');
    end

    if any(diff(time) <= seconds(0))
        error('Timestamps are not in chronological order.');
    end

else

    if any(~isfinite(time))
        error('Time data contains invalid numerical values.');
    end

    if any(diff(time) <= 0)
        error('Time values are not in chronological order.');
    end

end

fprintf('\n============================================\n');
fprintf(' STEP 6 INPUT DATA VALIDATED SUCCESSFULLY\n');
fprintf('============================================\n');

fprintf('Network branches: %d\n', nBranch);

fprintf('Solar-active simulations: %d\n', nHours);

fprintf('Maximum solar generation: %.2f MW\n', max(pvPower));

%% 4. LOAD IEEE 14-BUS NETWORK INFORMATION

try

    define_constants;

    mpc = loadcase('case14');

catch ME

    error(['Unable to load MATPOWER case14. ', ...
        'Check that MATPOWER is installed and on the MATLAB path. ', ...
        'Original error: %s'], ME.message);

end

if size(mpc.branch, 1) ~= nBranch
    error('Branch count does not match the IEEE 14-bus network.');
end

fromBus = mpc.branch(:, F_BUS);

toBus = mpc.branch(:, T_BUS);

branchRateA = mpc.branch(:, RATE_A);

% Verify branch ratings if they were saved in Step 6.

if isfield(data, 'branchRateA')

    if any(abs(branchRateA - data.branchRateA(:)) > 1e-8)

        error('Branch ratings differ between Step 6 and case14.');

    end

end

%% 5. CALCULATE BRANCH-FLOW CHANGES

% Active power-flow change at the from end.
%
% Positive: increased from-end active flow.
% Negative: decreased from-end active flow.
%
% Original MATPOWER branch orientation is retained.

deltaPF = bsxfun(@minus, branchPF, baselinePF);

% Difference in maximum apparent power-flow magnitude.
%
% This is a magnitude change, not a signed directional flow.

deltaSmax = bsxfun(@minus, ...
    branchSmax, baselineBranchSmax);

% Absolute changes.

absDeltaPF = abs(deltaPF);

absDeltaSmax = abs(deltaSmax);

%% 6. CALCULATE BRANCH-WISE STATISTICS

% Active power-flow statistics.

meanDeltaPF = mean(deltaPF, 2);

meanAbsDeltaPF = mean(absDeltaPF, 2);

maxAbsDeltaPF = max(absDeltaPF, [], 2);

% Apparent power-flow statistics.

meanDeltaSmax = mean(deltaSmax, 2);

meanAbsDeltaSmax = mean(absDeltaSmax, 2);

maxAbsDeltaSmax = max(absDeltaSmax, [], 2);

% Solar-operation apparent flow magnitudes.

meanBranchSmax = mean(branchSmax, 2);

maxBranchSmax = max(branchSmax, [], 2);

%% 7. CREATE BRANCH RESULTS TABLE

Branch = (1:nBranch)';

branchResults = table( ...
    Branch, ...
    fromBus, ...
    toBus, ...
    branchRateA, ...
    meanDeltaPF, ...
    meanAbsDeltaPF, ...
    maxAbsDeltaPF, ...
    meanDeltaSmax, ...
    meanAbsDeltaSmax, ...
    maxAbsDeltaSmax, ...
    meanBranchSmax, ...
    maxBranchSmax, ...
    'VariableNames', { ...
    'Branch', ...
    'FromBus', ...
    'ToBus', ...
    'RateA_MVA', ...
    'MeanDeltaPF_MW', ...
    'MeanAbsDeltaPF_MW', ...
    'MaxAbsDeltaPF_MW', ...
    'MeanDeltaSmax_MVA', ...
    'MeanAbsDeltaSmax_MVA', ...
    'MaxAbsDeltaSmax_MVA', ...
    'MeanSmax_MVA', ...
    'MaxSmax_MVA'});

fprintf('\nCOMPLETE BRANCH-WISE RESULTS\n');

disp(branchResults);

%% 8. IDENTIFY FIVE MOST AFFECTED BRANCHES

[~, idxPF] = sort(maxAbsDeltaPF, 'descend');

[~, idxS] = sort(maxAbsDeltaSmax, 'descend');

topCount = min(5, nBranch);

topBranchesPF = branchResults(idxPF(1:topCount), ...
    {'Branch', 'FromBus', 'ToBus', 'MaxAbsDeltaPF_MW'});

topBranchesSmax = branchResults(idxS(1:topCount), ...
    {'Branch', 'FromBus', 'ToBus', 'MaxAbsDeltaSmax_MVA'});

fprintf('\nTOP FIVE BRANCHES: ACTIVE POWER-FLOW CHANGE\n');

disp(topBranchesPF);

fprintf('\nTOP FIVE BRANCHES: APPARENT FLOW MAGNITUDE CHANGE\n');

disp(topBranchesSmax);

%% 9. NETWORK FLOW REDISTRIBUTION INDICATOR

% Sum of absolute active-flow changes across all branches
% for each solar-active hour.
%
% This is a redistribution indicator.
% It is NOT total physical power transmitted through the network.

totalFlowChange = sum(absDeltaPF, 1)';

meanNetworkFlowChange = mean(totalFlowChange);

maximumNetworkFlowChange = max(totalFlowChange);

minimumNetworkFlowChange = min(totalFlowChange);

%% 10. SOLAR GENERATION VS FLOW CORRELATION

if std(pvPower) > 0 && std(totalFlowChange) > 0

    correlationMatrix = corrcoef(pvPower, totalFlowChange);

    solarFlowCorrelation = correlationMatrix(1,2);

else

    solarFlowCorrelation = NaN;

end

%% 11. DISPLAY NUMERICAL SUMMARY

fprintf('\n============================================\n');
fprintf(' JUNE 2024 STEP 9: BRANCH POWER-FLOW ANALYSIS\n');
fprintf('============================================\n');

fprintf('Network: IEEE 14-bus\n');

fprintf('Branches analysed: %d\n', nBranch);

fprintf('Solar-active observations: %d\n', nHours);

fprintf('Average network flow redistribution indicator: %.4f MW\n', ...
    meanNetworkFlowChange);

fprintf('Maximum network flow redistribution indicator: %.4f MW\n', ...
    maximumNetworkFlowChange);

fprintf('Minimum network flow redistribution indicator: %.4f MW\n', ...
    minimumNetworkFlowChange);

fprintf('Solar-flow correlation: %.6f\n', ...
    solarFlowCorrelation);

%% 12. FIGURE 1: MAXIMUM ACTIVE POWER-FLOW CHANGE

fig1 = figure( ...
    'Name', 'June 2024 Maximum Active Power Flow Change', ...
    'Color', 'w');

bar(Branch, maxAbsDeltaPF);

xlabel('Branch number');

ylabel('Maximum absolute active power-flow change (MW)');

title('Maximum Solar-Induced Active Power-Flow Change');

xticks(1:nBranch);

grid on;

%% 13. FIGURE 2: MAXIMUM APPARENT FLOW CHANGE

fig2 = figure( ...
    'Name', 'June 2024 Maximum Apparent Flow Change', ...
    'Color', 'w');

bar(Branch, maxAbsDeltaSmax);

xlabel('Branch number');

ylabel('Maximum absolute change in apparent flow magnitude (MVA)');

title('Maximum Solar-Induced Apparent Flow Magnitude Change');

xticks(1:nBranch);

grid on;

%% 14. FIGURE 3: SOLAR VS NETWORK FLOW REDISTRIBUTION

fig3 = figure( ...
    'Name', 'June 2024 Solar vs Network Flow Redistribution', ...
    'Color', 'w');

scatter(pvPower, totalFlowChange, 40, 'filled');

xlabel('Solar generation (MW)');

ylabel('Sum of absolute branch active-flow changes (MW)');

title('Solar Generation vs Network Branch-Flow Redistribution');

grid on;

%% 15. FIGURE 4: MEAN ACTIVE POWER-FLOW CHANGE

fig4 = figure( ...
    'Name', 'June 2024 Mean Active Power Flow Change', ...
    'Color', 'w');

bar(Branch, meanDeltaPF);

xlabel('Branch number');

ylabel('Mean active power-flow change (MW)');

title('Mean Active Power-Flow Change Across Network Branches');

xticks(1:nBranch);

yline(0, 'k--');

grid on;

%% 16. FIGURE 5: MEAN APPARENT FLOW MAGNITUDE CHANGE

fig5 = figure( ...
    'Name', 'June 2024 Mean Apparent Flow Change', ...
    'Color', 'w');

bar(Branch, meanDeltaSmax);

xlabel('Branch number');

ylabel('Mean change in apparent flow magnitude (MVA)');

title('Mean Solar-Induced Apparent Flow Magnitude Change');

xticks(1:nBranch);

yline(0, 'k--');

grid on;

%% 17. SAVE NUMERICAL RESULTS

resultMAT = fullfile(resultsFolder, ...
    'step9_june2024_branch_power_flow_results.mat');

save(resultMAT, ...
    'deltaPF', ...
    'deltaSmax', ...
    'absDeltaPF', ...
    'absDeltaSmax', ...
    'meanDeltaPF', ...
    'meanAbsDeltaPF', ...
    'maxAbsDeltaPF', ...
    'meanDeltaSmax', ...
    'meanAbsDeltaSmax', ...
    'maxAbsDeltaSmax', ...
    'meanBranchSmax', ...
    'maxBranchSmax', ...
    'branchResults', ...
    'topBranchesPF', ...
    'topBranchesSmax', ...
    'totalFlowChange', ...
    'meanNetworkFlowChange', ...
    'maximumNetworkFlowChange', ...
    'minimumNetworkFlowChange', ...
    'solarFlowCorrelation', ...
    'pvPower', ...
    'time', ...
    'fromBus', ...
    'toBus', ...
    'branchRateA');

%% 18. SAVE CSV RESULTS

writetable(branchResults, ...
    fullfile(resultsFolder, ...
    'step9_june2024_branch_results.csv'));

writetable(topBranchesPF, ...
    fullfile(resultsFolder, ...
    'step9_june2024_top5_active_flow_branches.csv'));

writetable(topBranchesSmax, ...
    fullfile(resultsFolder, ...
    'step9_june2024_top5_apparent_flow_branches.csv'));

%% 19. SAVE FIGURES

figureFiles = { ...
    'Step9_June2024_Maximum_Active_Power_Flow_Change', ...
    'Step9_June2024_Maximum_Apparent_Flow_Change', ...
    'Step9_June2024_Solar_vs_Network_Flow_Redistribution', ...
    'Step9_June2024_Mean_Active_Power_Flow_Change', ...
    'Step9_June2024_Mean_Apparent_Flow_Change'};

figureHandles = [fig1, fig2, fig3, fig4, fig5];

for k = 1:numel(figureFiles)

    savefig(figureHandles(k), ...
        fullfile(figuresFolder, [figureFiles{k}, '.fig']));

    exportgraphics(figureHandles(k), ...
        fullfile(figuresFolder, [figureFiles{k}, '.png']), ...
        'Resolution', 300);

end

%% 20. CHECK NATIVE IEEE 14-BUS THERMAL RATINGS

fprintf('\nNATIVE IEEE 14-BUS BRANCH RATING CHECK\n');

if all(branchRateA == 0)

    fprintf('All 20 RATE_A values are zero.\n');

    fprintf(['Native thermal loading percentages cannot ', ...
        'be calculated from these ratings.\n']);

    fprintf(['No physical branch overload or congestion ', ...
        'claim can be made from RATE_A.\n']);

else

    fprintf('Some native branch ratings are available.\n');

    fprintf(['Their suitability and completeness must be ', ...
        'checked before calculating thermal loading.\n']);

end

%% 21. FINAL SUMMARY

fprintf('\n============================================\n');

fprintf(' JUNE 2024 STEP 9 FINAL SUMMARY\n');

fprintf('============================================\n');

fprintf('Network: IEEE 14-bus\n');

fprintf('Branches analysed: %d\n', nBranch);

fprintf('Solar-active observations: %d\n', nHours);

fprintf('Average flow redistribution indicator: %.4f MW\n', ...
    meanNetworkFlowChange);

fprintf('Maximum flow redistribution indicator: %.4f MW\n', ...
    maximumNetworkFlowChange);

fprintf('Solar-flow correlation: %.6f\n', ...
    solarFlowCorrelation);

fprintf('\nTOP FIVE ACTIVE FLOW BRANCHES\n');

disp(topBranchesPF);

fprintf('\nTOP FIVE APPARENT FLOW BRANCHES\n');

disp(topBranchesSmax);

fprintf('\nRESULT FILES\n');

fprintf('%s\n', resultMAT);

fprintf('%s\n', fullfile(resultsFolder, ...
    'step9_june2024_branch_results.csv'));

fprintf('%s\n', fullfile(resultsFolder, ...
    'step9_june2024_top5_active_flow_branches.csv'));

fprintf('%s\n', fullfile(resultsFolder, ...
    'step9_june2024_top5_apparent_flow_branches.csv'));

fprintf('\nFive PNG figures and five FIG files generated.\n');

fprintf('\nBranch-flow changes indicate redistribution, ');
fprintf('not necessarily transmission congestion.\n');

fprintf('\nSTEP 9 COMPLETED SUCCESSFULLY.\n');

fprintf('============================================\n');