
%% STEP 11: JUNE 2024 TRANSMISSION CONGESTION ASSESSMENT
%
% Project: Graph-Signal-Based Analysis of Solar Variability
% Network: IEEE 14-bus
% Solar connection: Bus 14
% Dataset: NASA POWER, June 2024
%
% Benchmark thermal ratings adopted from:
% Ananthula and Erukula (2025)
% Journal Européen des Systèmes Automatisés
% DOI: 10.18280/jesa.580220
%
% IMPORTANT:
% These are literature-based benchmark ratings.
% They are NOT verified physical equipment ratings.
% Native MATPOWER case14 RATE_A values are zero.
%
% This script uses final Step 6 results.
% No new power-flow simulations are performed.

clc;
clear;
close all;

%% 1. PROJECT FOLDERS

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

%% 2. LOAD FINAL STEP 6 RESULTS

inputFile = fullfile(resultsFolder, ...
    'step6_june2024_bus14_powerflow_results.mat');

if ~isfile(inputFile)
    error('Step 6 result file not found: %s', inputFile);
end

S = load(inputFile);

requiredFields = { ...
    'branchSmax', ...
    'baselineBranchSmax', ...
    'pvPower', ...
    'time', ...
    'success'};

for k = 1:numel(requiredFields)

    if ~isfield(S, requiredFields{k})

        error('Missing Step 6 variable: %s', ...
            requiredFields{k});

    end

end

branchSmax = S.branchSmax;

baselineBranchSmax = S.baselineBranchSmax(:);

pvPower = S.pvPower(:);

time = S.time(:);

success = S.success(:);

[nBranch, nHours] = size(branchSmax);

%% 3. VALIDATE INPUT DATA

assert(nBranch == 20, ...
    'Expected 20 branches.');

assert(nHours == 421, ...
    'Expected 421 solar-active observations.');

assert(numel(baselineBranchSmax) == nBranch, ...
    'Baseline branch dimensions incorrect.');

assert(numel(pvPower) == nHours, ...
    'Solar data dimensions incorrect.');

assert(numel(time) == nHours, ...
    'Time dimensions incorrect.');

assert(numel(success) == nHours, ...
    'Power-flow success dimensions incorrect.');

assert(all(success), ...
    'Some power-flow simulations failed.');

assert(all(isfinite(branchSmax(:))), ...
    'Invalid branch flow values.');

assert(all(isfinite(baselineBranchSmax)), ...
    'Invalid baseline branch flow values.');

assert(all(isfinite(pvPower)), ...
    'Invalid solar generation values.');

assert(all(branchSmax(:) >= 0) && ...
       all(baselineBranchSmax >= 0), ...
       'Apparent flow magnitudes cannot be negative.');

assert(all(pvPower > 0), ...
    'Zero solar generation found in active-hour data.');

%% 4. DEFINE LITERATURE-BASED THERMAL RATINGS

% Branch order follows MATPOWER IEEE 14-bus case14.

branch = (1:20)';

fromBus = [ ...
    1; 1; 2; 2; 2; 3; 4; 4; 4; 5; ...
    6; 6; 6; 7; 7; 9; 9; 10; 12; 13];

toBus = [ ...
    2; 5; 3; 4; 5; 4; 5; 7; 9; 6; ...
    11; 12; 13; 8; 9; 10; 14; 11; 13; 14];

thermalRating = [ ...
    120; 65; 36; 65; 50; ...
    65; 45; 55; 32; 45; ...
    18; 32; 32; 32; 32; ...
    32; 32; 12; 12; 12];

assert(all(thermalRating > 0), ...
    'Thermal ratings must be positive.');

%% 5. VERIFY BRANCH ORDER AGAINST MATPOWER CASE14

try

    define_constants;

    mpc = loadcase('case14');

catch ME

    error('Unable to load MATPOWER case14: %s', ME.message);

end

assert(size(mpc.branch,1) == nBranch, ...
    'MATPOWER branch count mismatch.');

assert(isequal(mpc.branch(:,F_BUS), fromBus), ...
    'From-bus order does not match MATPOWER case14.');

assert(isequal(mpc.branch(:,T_BUS), toBus), ...
    'To-bus order does not match MATPOWER case14.');

fprintf('\n============================================\n');
fprintf(' STEP 11 INPUT VALIDATION SUCCESSFUL\n');
fprintf('============================================\n');

fprintf('Network branches: %d\n', nBranch);

fprintf('Solar-active observations: %d\n', nHours);

fprintf('Maximum solar generation: %.2f MW\n', max(pvPower));

fprintf('\nAll 20 benchmark ratings mapped to case14 branch order.\n');

fprintf('Ratings are literature-based assumptions, not verified equipment limits.\n');

%% 6. CALCULATE BASELINE AND HOURLY BRANCH LOADING

baselineLoading = ...
    (baselineBranchSmax ./ thermalRating) * 100;

hourlyLoading = ...
    bsxfun(@rdivide, branchSmax, thermalRating) * 100;

% Overload definition: loading strictly greater than 100%.

baselineOverloaded = baselineLoading > 100;

hourlyOverloaded = hourlyLoading > 100;

%% 7. BASELINE CONGESTION SUMMARY

baselineOverloadBranches = find(baselineOverloaded);

fprintf('\n====================================\n');
fprintf(' BASELINE THERMAL LOADING\n');
fprintf('====================================\n');

fprintf('Baseline overloaded branches: %d\n', ...
    numel(baselineOverloadBranches));

if isempty(baselineOverloadBranches)

    fprintf('No baseline branch overloads detected.\n');

else

    for k = 1:numel(baselineOverloadBranches)

        b = baselineOverloadBranches(k);

        fprintf(['Branch %d (%d-%d): ', ...
            '%.2f MVA / %.2f MVA = %.2f %%\n'], ...
            b, fromBus(b), toBus(b), ...
            baselineBranchSmax(b), ...
            thermalRating(b), ...
            baselineLoading(b));

    end

end

%% 8. HOURLY OVERLOAD STATISTICS

overloadedHoursPerBranch = sum(hourlyOverloaded, 2);

overloadFrequency = ...
    (overloadedHoursPerBranch ./ nHours) * 100;

meanLoading = mean(hourlyLoading, 2);

maximumLoading = max(hourlyLoading, [], 2);

maximumFlow = max(branchSmax, [], 2);

minimumLoading = min(hourlyLoading, [], 2);

%% 9. CLASSIFY NEW, WORSENED AND IMPROVED OVERLOADS

% New overload:
% Baseline branch was not overloaded, but solar-hour loading
% exceeds 100%.

newOverloadMatrix = ...
    hourlyOverloaded & ~baselineOverloaded;

% Worsened overload:
% Baseline branch was overloaded and hourly loading is higher
% than its baseline loading while remaining above 100%.

worsenedOverloadMatrix = ...
    bsxfun(@gt, hourlyLoading, baselineLoading) & ...
    hourlyOverloaded & ...
    repmat(baselineOverloaded, 1, nHours);

% Improved overload:
% Baseline branch was overloaded and hourly loading is lower
% than its baseline loading.
% It may still remain above 100%.

improvedOverloadMatrix = ...
    bsxfun(@lt, hourlyLoading, baselineLoading) & ...
    repmat(baselineOverloaded, 1, nHours);

newOverloadHoursPerBranch = sum(newOverloadMatrix, 2);

worsenedOverloadHoursPerBranch = ...
    sum(worsenedOverloadMatrix, 2);

improvedHoursPerBranch = ...
    sum(improvedOverloadMatrix, 2);

%% 10. NETWORK-WIDE OVERLOAD EVENTS

totalOverloadEvents = sum(hourlyOverloaded(:));

hoursWithAtLeastOneOverload = ...
    sum(any(hourlyOverloaded, 1));

maximumOverloadedBranches = ...
    max(sum(hourlyOverloaded, 1));

newOverloadEvents = sum(newOverloadMatrix(:));

worsenedOverloadEvents = ...
    sum(worsenedOverloadMatrix(:));

improvedOverloadEvents = ...
    sum(improvedOverloadMatrix(:));

%% 11. BRANCH CONGESTION SUMMARY TABLE

CongestionTable = table( ...
    branch, ...
    fromBus, ...
    toBus, ...
    thermalRating, ...
    baselineBranchSmax, ...
    baselineLoading, ...
    meanLoading, ...
    maximumLoading, ...
    maximumFlow, ...
    overloadedHoursPerBranch, ...
    overloadFrequency, ...
    newOverloadHoursPerBranch, ...
    worsenedOverloadHoursPerBranch, ...
    improvedHoursPerBranch, ...
    'VariableNames', { ...
    'Branch', ...
    'FromBus', ...
    'ToBus', ...
    'ThermalRating_MVA', ...
    'BaselineFlow_MVA', ...
    'BaselineLoadingPercent', ...
    'MeanSolarLoadingPercent', ...
    'MaximumSolarLoadingPercent', ...
    'MaximumSolarFlow_MVA', ...
    'OverloadedHours', ...
    'OverloadFrequencyPercent', ...
    'NewOverloadHours', ...
    'WorsenedOverloadHours', ...
    'ImprovedHours'});

fprintf('\n====================================\n');
fprintf(' BRANCH-WISE CONGESTION RESULTS\n');
fprintf('====================================\n');

disp(CongestionTable);

%% 12. IDENTIFY TOP FIVE MOST LOADED BRANCHES

[~, idx] = sort(maximumLoading, 'descend');

topCount = min(5, nBranch);

TopCongestedBranches = CongestionTable(idx(1:topCount), :);

fprintf('\nTOP FIVE BRANCHES BY MAXIMUM LOADING\n');

disp(TopCongestedBranches);

%% 13. HOURLY CONGESTION TABLE

hourlyOverloadCount = sum(hourlyOverloaded, 1)';

hourlyNewOverloadCount = sum(newOverloadMatrix, 1)';

hourlyWorsenedOverloadCount = ...
    sum(worsenedOverloadMatrix, 1)';

maximumHourlyLoading = max(hourlyLoading, [], 1)';

HourlyCongestion = table( ...
    time, ...
    pvPower, ...
    hourlyOverloadCount, ...
    hourlyNewOverloadCount, ...
    hourlyWorsenedOverloadCount, ...
    maximumHourlyLoading, ...
    'VariableNames', { ...
    'Time', ...
    'SolarPower_MW', ...
    'OverloadedBranches', ...
    'NewOverloadedBranches', ...
    'WorsenedOverloadedBranches', ...
    'MaximumNetworkLoadingPercent'});

%% 14. FINAL CONGESTION SUMMARY

fprintf('\n============================================\n');
fprintf(' JUNE 2024 CONGESTION ASSESSMENT\n');
fprintf('============================================\n');

fprintf('Solar-active observations: %d\n', nHours);

fprintf('Baseline overloaded branches: %d\n', ...
    sum(baselineOverloaded));

fprintf('Solar branch-hour overload events: %d\n', ...
    totalOverloadEvents);

fprintf('Hours with at least one overload: %d / %d\n', ...
    hoursWithAtLeastOneOverload, nHours);

fprintf('New overload events: %d\n', ...
    newOverloadEvents);

fprintf('Worsened overload events: %d\n', ...
    worsenedOverloadEvents);

fprintf('Improved overload observations: %d\n', ...
    improvedOverloadEvents);

fprintf('Maximum overloaded branches in one hour: %d\n', ...
    maximumOverloadedBranches);

fprintf('Maximum branch loading: %.2f %%\n', ...
    max(maximumLoading));

fprintf('Mean network maximum loading: %.2f %%\n', ...
    mean(maximumHourlyLoading));

%% 15. FIGURE 1: BASELINE VS MAXIMUM SOLAR LOADING

fig1 = figure('Color','w', ...
    'Name','Baseline vs Maximum Solar Loading');

bar(branch, [baselineLoading, maximumLoading]);

hold on;

yline(100, 'r--', '100% thermal limit');

xlabel('Branch number');

ylabel('Branch loading (%)');

title('Baseline and Maximum Solar-Active Branch Loading');

legend('Baseline', 'Maximum solar-active', ...
    'Location','best');

xticks(1:20);

grid on;

%% 16. FIGURE 2: MAXIMUM BRANCH LOADING

fig2 = figure('Color','w', ...
    'Name','Maximum Branch Loading');

bar(branch, maximumLoading);

hold on;

yline(100, 'r--', 'Thermal limit');

xlabel('Branch number');

ylabel('Maximum branch loading (%)');

title('Maximum Branch Thermal Loading During Solar Hours');

xticks(1:20);

grid on;

%% 17. FIGURE 3: OVERLOAD HOURS

fig3 = figure('Color','w', ...
    'Name','Branch Overload Hours');

bar(branch, overloadedHoursPerBranch);

xlabel('Branch number');

ylabel('Number of solar-active overloaded hours');

title('Branch Overload Duration During June 2024');

xticks(1:20);

grid on;

%% 18. FIGURE 4: SOLAR VS MAXIMUM NETWORK LOADING

fig4 = figure('Color','w', ...
    'Name','Solar vs Maximum Network Loading');

scatter(pvPower, maximumHourlyLoading, 35, 'filled');

hold on;

yline(100, 'r--', 'Thermal limit');

xlabel('Solar generation (MW)');

ylabel('Maximum network branch loading (%)');

title('Solar Generation vs Maximum Network Loading');

grid on;

%% 19. SAVE NUMERICAL RESULTS

resultMAT = fullfile(resultsFolder, ...
    'step11_june2024_congestion_results.mat');

save(resultMAT, ...
    'CongestionTable', ...
    'HourlyCongestion', ...
    'TopCongestedBranches', ...
    'thermalRating', ...
    'baselineLoading', ...
    'hourlyLoading', ...
    'baselineOverloaded', ...
    'hourlyOverloaded', ...
    'newOverloadMatrix', ...
    'worsenedOverloadMatrix', ...
    'improvedOverloadMatrix', ...
    'totalOverloadEvents', ...
    'hoursWithAtLeastOneOverload', ...
    'maximumOverloadedBranches', ...
    'newOverloadEvents', ...
    'worsenedOverloadEvents', ...
    'improvedOverloadEvents', ...
    'time', ...
    'pvPower', ...
    'fromBus', ...
    'toBus');

writetable(CongestionTable, ...
    fullfile(resultsFolder, ...
    'step11_june2024_branch_congestion_summary.csv'));

writetable(HourlyCongestion, ...
    fullfile(resultsFolder, ...
    'step11_june2024_hourly_congestion_summary.csv'));

writetable(TopCongestedBranches, ...
    fullfile(resultsFolder, ...
    'step11_june2024_top5_congested_branches.csv'));

%% 20. SAVE FIGURES

figures = {fig1, fig2, fig3, fig4};

names = { ...
    'Step11_Baseline_vs_Maximum_Solar_Loading', ...
    'Step11_Maximum_Branch_Loading', ...
    'Step11_Branch_Overload_Hours', ...
    'Step11_Solar_vs_Maximum_Network_Loading'};

for k = 1:numel(figures)

    savefig(figures{k}, ...
        fullfile(figuresFolder, [names{k}, '.fig']));

    exportgraphics(figures{k}, ...
        fullfile(figuresFolder, [names{k}, '.png']), ...
        'Resolution', 300);

end

%% 21. FINAL OUTPUT

fprintf('\n============================================\n');
fprintf(' STEP 11 COMPLETED SUCCESSFULLY\n');
fprintf('============================================\n');

fprintf('\nRESULT FILES\n');

fprintf('%s\n', resultMAT);

fprintf('\nThree CSV files generated.\n');

fprintf('Four PNG figures and four FIG figures generated.\n');

fprintf('\nIMPORTANT METHODOLOGY NOTE:\n');

fprintf(['Congestion results use literature-based benchmark ', ...
    'thermal ratings, not verified physical equipment limits.\n']);

fprintf(['Overload results should therefore be interpreted as ', ...
    'benchmark-based congestion indicators.\n']);

fprintf('\nSTEP 11 CONGESTION ASSESSMENT COMPLETED.\n');

fprintf('============================================\n');
