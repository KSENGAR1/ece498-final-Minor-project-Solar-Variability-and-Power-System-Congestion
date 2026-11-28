
%% STEP 15: SOLAR VARIABILITY AND POWER-SYSTEM CONGESTION ANALYSIS
% Project: Graph-Signal-Based Analysis of Solar Variability and Its
% Impact on Power-System Congestion
%
% Network: IEEE 14-bus
% Solar location: Bus 4
% Solar plant capacity: 50 MW
%
% Scenarios:
% 1. Baseline constrained AC OPF without solar
% 2. Baseline thermal-unconstrained OPF
% 3. Hourly solar thermal-unconstrained OPF
% 4. Hourly solar constrained AC OPF
%
% Requires MATPOWER on the MATLAB path.

clc;
clear;
close all;
define_constants;

fprintf('\n====================================================\n');
fprintf(' STEP 15: SOLAR VARIABILITY AND CONGESTION ANALYSIS\n');
fprintf('====================================================\n');

%% 1. SELECT STEP 6 INPUT FILE

[inputFile,inputPath] = uigetfile('*.mat', ...
    'Select step6_june2024_bus14_powerflow_results.mat');

if isequal(inputFile,0)
    error('No input file selected.');
end

inputData = load(fullfile(inputPath,inputFile));

if ~isfield(inputData,'pvPower')
    error('Selected MAT file does not contain pvPower.');
end

pvPower = double(inputData.pvPower(:));

if isfield(inputData,'time')
    time = inputData.time(:);
else
    time = (1:numel(pvPower))';
    warning('time variable not found; observation numbers will be used.');
end

if numel(time) ~= numel(pvPower)
    error('time and pvPower have different lengths.');
end

% Keep positive, finite solar observations.
validIndex = isfinite(pvPower) & pvPower > 0;

pvPower = pvPower(validIndex);
time = time(validIndex);

nHours = numel(pvPower);

if nHours == 0
    error('No positive solar observations were found.');
end

fprintf('\nINPUT DATA\n');
fprintf('Positive solar observations: %d\n',nHours);
fprintf('Maximum solar output: %.3f MW\n',max(pvPower));
fprintf('Mean solar output: %.3f MW\n',mean(pvPower));

%% 2. CONFIGURATION

solarBus = 4;
solarCapacityMW = 50;
performanceRatio = 0.80; %#ok<NASGU>

% pvPower already contains the calculated solar output.
% Do not multiply it by the performance ratio again.

% Benchmark branch thermal ratings (MVA).
% These are study benchmark values, not verified physical ratings.

branchRatings = [
    120;65;36;65;50;65;45;55;32;45;
    18;32;32;32;32;32;32;12;12;12
];

% Numerical tolerance for overload classification.
overloadTolerancePct = 0.001;

%% 3. LOAD IEEE 14-BUS NETWORK

mpcBase = loadcase('case14');

nBranches = size(mpcBase.branch,1);

if nBranches ~= numel(branchRatings)
    error('Branch rating vector does not match case14.');
end

if solarBus < 1 || solarBus > size(mpcBase.bus,1)
    error('Invalid solar bus number.');
end

mpcBase.branch(:,RATE_A) = branchRatings;
mpcBase.branch(:,RATE_B) = branchRatings;
mpcBase.branch(:,RATE_C) = branchRatings;
mpcBase.branch(:,BR_STATUS) = 1;

mpopt = mpoption( ...
    'verbose',0, ...
    'out.all',0, ...
    'opf.flow_lim','S');

%% 4. OUTPUT FOLDERS

% Results are saved in 02_Results.
% Figures are saved separately in 03_Figures.

projectFolder = fileparts(inputPath);

outputFolder = fullfile(projectFolder, ...
    '02_Results','STEP15_FINAL_RESULTS');

figuresFolder = fullfile(projectFolder,'03_Figures');

if ~exist(outputFolder,'dir')
    mkdir(outputFolder);
end

if ~exist(figuresFolder,'dir')
    mkdir(figuresFolder);
end

fprintf('\nResults folder:\n%s\n',outputFolder);
fprintf('\nFigures folder:\n%s\n',figuresFolder);

%% 5. BRANCH IDENTIFICATION

fromBus = mpcBase.branch(:,F_BUS);
toBus = mpcBase.branch(:,T_BUS);

branchNames = strings(nBranches,1);

for k = 1:nBranches
    branchNames(k) = sprintf('%d-%d',fromBus(k),toBus(k));
end

%% 6. BASELINE CONSTRAINED AC OPF WITHOUT SOLAR

fprintf('\n---------------------------------------------\n');
fprintf('STAGE 1: BASELINE CONSTRAINED AC OPF\n');
fprintf('---------------------------------------------\n');

baselineResult = runopf(mpcBase,mpopt);

if ~baselineResult.success
    error('Baseline constrained AC OPF did not converge.');
end

baselineLoading = calculateBranchLoading( ...
    baselineResult,branchRatings);

baselineMaxLoading = max(baselineLoading,[],'omitnan');

baselineOverloadCount = sum( ...
    baselineLoading > 100+overloadTolerancePct,'omitnan');

baselineBranchLossMW = sum( ...
    baselineResult.branch(:,PF) + baselineResult.branch(:,PT));

fprintf('Baseline OPF converged.\n');
fprintf('Maximum branch loading: %.6f %%\n',baselineMaxLoading);
fprintf('Overloaded branches: %d\n',baselineOverloadCount);
fprintf('Branch active-power losses: %.6f MW\n',baselineBranchLossMW);

%% 7. BASELINE THERMAL-UNCONSTRAINED OPF

fprintf('\n---------------------------------------------\n');
fprintf('STAGE 2: BASELINE THERMAL-UNCONSTRAINED OPF\n');
fprintf('---------------------------------------------\n');

baselineUnmitigatedMpc = mpcBase;

% RATE_A = 0 disables thermal flow constraints in MATPOWER.
baselineUnmitigatedMpc.branch(:,RATE_A) = 0;
baselineUnmitigatedMpc.branch(:,RATE_B) = 0;
baselineUnmitigatedMpc.branch(:,RATE_C) = 0;

baselineUnmitigatedResult = runopf( ...
    baselineUnmitigatedMpc,mpopt);

if ~baselineUnmitigatedResult.success
    error('Baseline thermal-unconstrained OPF did not converge.');
end

baselineUnmitigatedLoading = calculateBranchLoading( ...
    baselineUnmitigatedResult,branchRatings);

baselineUnmitigatedOverload = ...
    baselineUnmitigatedLoading > 100+overloadTolerancePct;

fprintf('Baseline thermal-unconstrained OPF converged.\n');
fprintf('Maximum audited loading: %.6f %%\n', ...
    max(baselineUnmitigatedLoading,[],'omitnan'));

fprintf('Overloaded branches: %d\n', ...
    sum(baselineUnmitigatedOverload));

%% 8. PRE-ALLOCATE HOURLY RESULTS

baselineHourlyLoading = repmat( ...
    baselineUnmitigatedLoading',nHours,1);

solarUnmitigatedLoading = nan(nHours,nBranches);
solarConstrainedLoading = nan(nHours,nBranches);

solarUnmitigatedSuccess = false(nHours,1);
solarConstrainedSuccess = false(nHours,1);

solarUnmitigatedLossMW = nan(nHours,1);
solarConstrainedLossMW = nan(nHours,1);

solarUnmitigatedCost = nan(nHours,1);
solarConstrainedCost = nan(nHours,1);

%% 9. HOURLY SOLAR AC OPF SIMULATIONS

fprintf('\n---------------------------------------------\n');
fprintf('STAGE 3: HOURLY SOLAR AC OPF SIMULATIONS\n');
fprintf('---------------------------------------------\n');

for h = 1:nHours

    if mod(h,25)==0 || h==1 || h==nHours
        fprintf('Observation %d/%d | Solar output: %.3f MW\n', ...
            h,nHours,pvPower(h));
    end

    %% 9A. ADD SOLAR GENERATOR AT BUS 4

    solarMpc = mpcBase;

    solarGen = zeros(1,size(solarMpc.gen,2));

    solarGen(GEN_BUS) = solarBus;
    solarGen(PG) = pvPower(h);
    solarGen(QG) = 0;
    solarGen(QMAX) = 0;
    solarGen(QMIN) = 0;
    solarGen(VG) = 1.0;
    solarGen(MBASE) = solarMpc.baseMVA;
    solarGen(GEN_STATUS) = 1;
    solarGen(PMAX) = pvPower(h);
    solarGen(PMIN) = pvPower(h);

    solarMpc.gen = [solarMpc.gen;solarGen];

    % Add zero-cost polynomial cost row for the solar generator.
    if isfield(solarMpc,'gencost') && ...
            size(solarMpc.gencost,1)==size(solarMpc.gen,1)-1

        solarCostRow = solarMpc.gencost(end,:);
        solarCostRow(:) = 0;

        solarMpc.gencost = [solarMpc.gencost;solarCostRow];

    end

    %% 9B. SOLAR THERMAL-UNCONSTRAINED OPF

    solarUnmitigatedMpc = solarMpc;

    solarUnmitigatedMpc.branch(:,RATE_A) = 0;
    solarUnmitigatedMpc.branch(:,RATE_B) = 0;
    solarUnmitigatedMpc.branch(:,RATE_C) = 0;

    try

        resultUnmitigated = runopf( ...
            solarUnmitigatedMpc,mpopt);

        if resultUnmitigated.success

            solarUnmitigatedSuccess(h) = true;

            solarUnmitigatedLoading(h,:) = ...
                calculateBranchLoading( ...
                resultUnmitigated,branchRatings)';

            solarUnmitigatedLossMW(h) = sum( ...
                resultUnmitigated.branch(:,PF) + ...
                resultUnmitigated.branch(:,PT));

            solarUnmitigatedCost(h) = resultUnmitigated.f;

        end

    catch ME

        fprintf('Unmitigated OPF failed at observation %d: %s\n', ...
            h,ME.message);

    end

    %% 9C. SOLAR CONSTRAINED AC OPF

    % Original branch thermal ratings are retained.

    try

        resultConstrained = runopf(solarMpc,mpopt);

        if resultConstrained.success

            solarConstrainedSuccess(h) = true;

            solarConstrainedLoading(h,:) = ...
                calculateBranchLoading( ...
                resultConstrained,branchRatings)';

            solarConstrainedLossMW(h) = sum( ...
                resultConstrained.branch(:,PF) + ...
                resultConstrained.branch(:,PT));

            solarConstrainedCost(h) = resultConstrained.f;

        end

    catch ME

        fprintf('Constrained OPF failed at observation %d: %s\n', ...
            h,ME.message);

    end

end

%% 10. CONVERGENCE SUMMARY

fprintf('\n---------------------------------------------\n');
fprintf('OPF CONVERGENCE SUMMARY\n');
fprintf('---------------------------------------------\n');

fprintf('Solar unmitigated OPF: %d/%d successful\n', ...
    sum(solarUnmitigatedSuccess),nHours);

fprintf('Solar constrained OPF: %d/%d successful\n', ...
    sum(solarConstrainedSuccess),nHours);

if any(~solarUnmitigatedSuccess) || any(~solarConstrainedSuccess)
    warning('Some hourly OPF cases failed. Check MATLAB output.');
end

%% 11. OVERLOAD EVENT ANALYSIS

solarUnmitigatedOverloadMatrix = ...
    solarUnmitigatedLoading > 100+overloadTolerancePct;

solarConstrainedOverloadMatrix = ...
    solarConstrainedLoading > 100+overloadTolerancePct;

newOverloadMatrix = ...
    (baselineHourlyLoading <= 100+overloadTolerancePct) & ...
    (solarUnmitigatedLoading > 100+overloadTolerancePct);

worsenedOverloadMatrix = ...
    (baselineHourlyLoading > 100+overloadTolerancePct) & ...
    (solarUnmitigatedLoading > ...
    baselineHourlyLoading+overloadTolerancePct);

% Exclude failed OPF cases from event counts.
solarUnmitigatedOverloadMatrix(~solarUnmitigatedSuccess,:) = false;
solarConstrainedOverloadMatrix(~solarConstrainedSuccess,:) = false;
newOverloadMatrix(~solarUnmitigatedSuccess,:) = false;
worsenedOverloadMatrix(~solarUnmitigatedSuccess,:) = false;

totalUnmitigatedEvents = sum(solarUnmitigatedOverloadMatrix(:));
totalConstrainedEvents = sum(solarConstrainedOverloadMatrix(:));
totalNewEvents = sum(newOverloadMatrix(:));
totalWorsenedEvents = sum(worsenedOverloadMatrix(:));

fprintf('\n---------------------------------------------\n');
fprintf('CONGESTION RESULTS\n');
fprintf('---------------------------------------------\n');

fprintf('Baseline unmitigated overloaded branches: %d\n', ...
    sum(baselineUnmitigatedOverload));

fprintf('Solar unmitigated branch-hour overload events: %d\n', ...
    totalUnmitigatedEvents);

fprintf('New solar-associated overload events: %d\n', ...
    totalNewEvents);

fprintf('Worsened overload events: %d\n', ...
    totalWorsenedEvents);

fprintf('Solar constrained overload events: %d\n', ...
    totalConstrainedEvents);

%% 12. RESIDUAL OVERLOAD AUDIT

fprintf('\n---------------------------------------------\n');
fprintf('RESIDUAL CONSTRAINED OVERLOAD AUDIT\n');
fprintf('---------------------------------------------\n');

strictResidualMatrix = solarConstrainedLoading > 100;

toleranceResidualMatrix = ...
    solarConstrainedLoading > 100+overloadTolerancePct;

strictResidualMatrix(~solarConstrainedSuccess,:) = false;
toleranceResidualMatrix(~solarConstrainedSuccess,:) = false;

fprintf('Strictly above 100%%: %d events\n', ...
    sum(strictResidualMatrix(:)));

fprintf('Above 100%% + %.4f%% tolerance: %d events\n', ...
    overloadTolerancePct,sum(toleranceResidualMatrix(:)));

[rowIndex,branchIndex] = find(strictResidualMatrix);

if isempty(rowIndex)

    residualTable = table();
    fprintf('No strict residual overloads found.\n');

else

    residualLoading = solarConstrainedLoading( ...
        sub2ind(size(solarConstrainedLoading), ...
        rowIndex,branchIndex));

    residualTable = table( ...
        rowIndex,branchIndex,branchNames(branchIndex), ...
        branchRatings(branchIndex),residualLoading, ...
        residualLoading-100, ...
        'VariableNames',{ ...
        'Observation','BranchNumber','Branch', ...
        'RatingMVA','LoadingPercent','ExcessPercentagePoints'});

    disp(residualTable);

    writetable(residualTable,fullfile(outputFolder, ...
        'step15_residual_overload_audit.csv'));

end

maxConstrainedLoading = max( ...
    solarConstrainedLoading(:),[],'omitnan');

fprintf('Maximum precise constrained loading: %.10f %%\n', ...
    maxConstrainedLoading);

%% 13. PEAK SOLAR OBSERVATION AND CONSTRAINED OPF CHECKS

[peakSolarOutput,peakIndex] = max(pvPower);

fprintf('\n---------------------------------------------\n');
fprintf('PEAK SOLAR OBSERVATION\n');
fprintf('---------------------------------------------\n');

fprintf('Observation: %d\n',peakIndex);
fprintf('Solar output: %.3f MW\n',peakSolarOutput);

peakMpc = mpcBase;

peakGen = zeros(1,size(peakMpc.gen,2));

peakGen(GEN_BUS) = solarBus;
peakGen(PG) = peakSolarOutput;
peakGen(QG) = 0;
peakGen(QMAX) = 0;
peakGen(QMIN) = 0;
peakGen(VG) = 1.0;
peakGen(MBASE) = peakMpc.baseMVA;
peakGen(GEN_STATUS) = 1;
peakGen(PMAX) = peakSolarOutput;
peakGen(PMIN) = peakSolarOutput;

peakMpc.gen = [peakMpc.gen;peakGen];

if isfield(peakMpc,'gencost') && ...
        size(peakMpc.gencost,1)==size(peakMpc.gen,1)-1

    peakCostRow = peakMpc.gencost(end,:);
    peakCostRow(:) = 0;

    peakMpc.gencost = [peakMpc.gencost;peakCostRow];

end

peakConstrainedResult = runopf(peakMpc,mpopt);

if ~peakConstrainedResult.success
    error('Peak-hour constrained OPF did not converge.');
end

peakVoltage = peakConstrainedResult.bus(:,VM);

voltageMin = min(peakVoltage);
voltageMax = max(peakVoltage);

voltageCheck = ...
    all(peakVoltage >= peakConstrainedResult.bus(:,VMIN)-1e-5) && ...
    all(peakVoltage <= peakConstrainedResult.bus(:,VMAX)+1e-5);

genPCheck = ...
    all(peakConstrainedResult.gen(:,PG) >= ...
    peakConstrainedResult.gen(:,PMIN)-1e-5) && ...
    all(peakConstrainedResult.gen(:,PG) <= ...
    peakConstrainedResult.gen(:,PMAX)+1e-5);

genQCheck = ...
    all(peakConstrainedResult.gen(:,QG) >= ...
    peakConstrainedResult.gen(:,QMIN)-1e-5) && ...
    all(peakConstrainedResult.gen(:,QG) <= ...
    peakConstrainedResult.gen(:,QMAX)+1e-5);

fprintf('\nPEAK-HOUR LIMIT CHECKS\n');
fprintf('Minimum voltage: %.6f p.u.\n',voltageMin);
fprintf('Maximum voltage: %.6f p.u.\n',voltageMax);
fprintf('Voltage limits satisfied: %d\n',voltageCheck);
fprintf('Generator P limits satisfied: %d\n',genPCheck);
fprintf('Generator Q limits satisfied: %d\n',genQCheck);

%% 14. BRANCH-WISE RESULTS TABLE

meanBaselineLoading = mean( ...
    baselineHourlyLoading,1,'omitnan');

meanSolarUnmitigatedLoading = mean( ...
    solarUnmitigatedLoading,1,'omitnan');

meanSolarConstrainedLoading = mean( ...
    solarConstrainedLoading,1,'omitnan');

maxSolarUnmitigatedLoading = max( ...
    solarUnmitigatedLoading,[],1,'omitnan');

maxSolarConstrainedLoading = max( ...
    solarConstrainedLoading,[],1,'omitnan');

baselineOverloadHours = sum( ...
    baselineHourlyLoading > 100+overloadTolerancePct,1);

solarUnmitigatedOverloadHours = sum( ...
    solarUnmitigatedOverloadMatrix,1);

solarConstrainedOverloadHours = sum( ...
    solarConstrainedOverloadMatrix,1);

newOverloadHours = sum(newOverloadMatrix,1);
worsenedOverloadHours = sum(worsenedOverloadMatrix,1);

branchResults = table( ...
    (1:nBranches)',fromBus,toBus,branchRatings, ...
    meanBaselineLoading',meanSolarUnmitigatedLoading', ...
    maxSolarUnmitigatedLoading',baselineOverloadHours', ...
    solarUnmitigatedOverloadHours',newOverloadHours', ...
    worsenedOverloadHours',meanSolarConstrainedLoading', ...
    maxSolarConstrainedLoading',solarConstrainedOverloadHours', ...
    'VariableNames',{ ...
    'BranchNumber','FromBus','ToBus','RatingMVA', ...
    'MeanBaselineLoadingPercent','MeanSolarUnmitigatedLoadingPercent', ...
    'MaxSolarUnmitigatedLoadingPercent','BaselineOverloadHours', ...
    'SolarUnmitigatedOverloadHours','NewOverloadHours', ...
    'WorsenedOverloadHours','MeanSolarConstrainedLoadingPercent', ...
    'MaxSolarConstrainedLoadingPercent','SolarConstrainedOverloadHours'});

fprintf('\nBRANCH-WISE RESULTS\n');
disp(branchResults);

writetable(branchResults,fullfile(outputFolder, ...
    'step15_branch_wise_results.csv'));

%% 15. PEAK-HOUR BRANCH COMPARISON

peakBaseline = baselineUnmitigatedLoading;

peakSolarUnmitigated = ...
    solarUnmitigatedLoading(peakIndex,:)';

peakSolarConstrained = ...
    solarConstrainedLoading(peakIndex,:)';

peakBranchTable = table( ...
    (1:nBranches)',fromBus,toBus,branchRatings, ...
    peakBaseline,peakSolarUnmitigated,peakSolarConstrained, ...
    'VariableNames',{ ...
    'BranchNumber','FromBus','ToBus','RatingMVA', ...
    'BaselineLoadingPercent','SolarUnmitigatedLoadingPercent', ...
    'SolarConstrainedLoadingPercent'});

fprintf('\nPEAK-HOUR BRANCH COMPARISON\n');
disp(peakBranchTable);

writetable(peakBranchTable,fullfile(outputFolder, ...
    'step15_peak_hour_branch_comparison.csv'));

%% 16. HOURLY SUMMARY TABLE

hourlyResults = table( ...
    (1:nHours)',time,pvPower, ...
    max(baselineHourlyLoading,[],2), ...
    max(solarUnmitigatedLoading,[],2), ...
    max(solarConstrainedLoading,[],2), ...
    sum(solarUnmitigatedOverloadMatrix,2), ...
    sum(solarConstrainedOverloadMatrix,2), ...
    solarUnmitigatedSuccess,solarConstrainedSuccess, ...
    solarUnmitigatedLossMW,solarConstrainedLossMW, ...
    solarUnmitigatedCost,solarConstrainedCost, ...
    'VariableNames',{ ...
    'Observation','Time','SolarOutputMW', ...
    'BaselineMaxLoadingPercent','SolarUnmitigatedMaxLoadingPercent', ...
    'SolarConstrainedMaxLoadingPercent', ...
    'SolarUnmitigatedOverloadedBranches', ...
    'SolarConstrainedOverloadedBranches', ...
    'UnmitigatedOPFSuccess','ConstrainedOPFSuccess', ...
    'UnmitigatedBranchLossMW','ConstrainedBranchLossMW', ...
    'UnmitigatedOPFCost','ConstrainedOPFCost'});

writetable(hourlyResults,fullfile(outputFolder, ...
    'step15_hourly_results.csv'));

%% 17. FIGURE 1: HOURLY SOLAR GENERATION

figure('Name','Solar Output','Color','w');

plot(1:nHours,pvPower,'LineWidth',1.5);

xlabel('Solar Observation');
ylabel('Solar Generation (MW)');
title('Hourly Solar Generation');

grid on;

exportgraphics(gcf,fullfile(figuresFolder, ...
    'Step15_Figure1_Solar_Output.png'),'Resolution',300);

%% 18. FIGURE 2: MAXIMUM BRANCH LOADING

figure('Name','Maximum Branch Loading','Color','w');

plot(1:nHours,max(baselineHourlyLoading,[],2), ...
    'LineWidth',1.5);
hold on;

plot(1:nHours,max(solarUnmitigatedLoading,[],2), ...
    'LineWidth',1.5);

plot(1:nHours,max(solarConstrainedLoading,[],2), ...
    'LineWidth',1.5);

yline(100,'--k','Thermal Rating');

xlabel('Solar Observation');
ylabel('Maximum Branch Loading (%)');

title('Maximum Branch Loading Across Solar Observations');

legend('Baseline Unmitigated', ...
    'Solar Unmitigated', ...
    'Solar Constrained', ...
    'Location','best');

grid on;

exportgraphics(gcf,fullfile(figuresFolder, ...
    'Step15_Figure2_Maximum_Branch_Loading.png'),'Resolution',300);

%% 19. FIGURE 3: BRANCH LOADING AT PEAK SOLAR OUTPUT

figure('Name','Peak Solar Branch Loading','Color','w');

bar([peakBaseline,peakSolarUnmitigated,peakSolarConstrained]);
hold on;

yline(100,'--k','Thermal Rating');

xlabel('Branch Number');
ylabel('Branch Loading (%)');

title('Branch Loading at Peak Solar Output');

legend('Baseline Unmitigated', ...
    'Solar Unmitigated', ...
    'Solar Constrained', ...
    'Location','best');

grid on;

exportgraphics(gcf,fullfile(figuresFolder, ...
    'Step15_Figure3_Peak_Solar_Branch_Loading.png'),'Resolution',300);

%% 20. FIGURE 4: FINAL SOLAR CONGESTION

figure('Name','Step 15-Final Solar Congestion','Color','w');

totalEventsByScenario = [ ...
    totalUnmitigatedEvents,totalConstrainedEvents];

bar(totalEventsByScenario);

set(gca,'XTick',1:2, ...
    'XTickLabel',{'Solar Unmitigated','Solar Constrained'});

ylabel('Total Branch-Hour Overload Events');

title(sprintf( ...
    'Congestion Before and After Constrained OPF (Tolerance %.3f%%)', ...
    overloadTolerancePct));

grid on;

for k = 1:2
    text(k,totalEventsByScenario(k), ...
        sprintf(' %d',totalEventsByScenario(k)), ...
        'HorizontalAlignment','center', ...
        'VerticalAlignment','bottom');
end

% Save final figure with the exact requested filename.
exportgraphics(gcf,fullfile(figuresFolder, ...
    'Step 15-Final Solar Congestion.png'),'Resolution',300);

%% 21. SAVE FINAL MATLAB RESULTS

step15Results = struct();

step15Results.pvPower = pvPower;
step15Results.time = time;

step15Results.solarBus = solarBus;
step15Results.solarCapacityMW = solarCapacityMW;
step15Results.branchRatingsMVA = branchRatings;
step15Results.overloadTolerancePct = overloadTolerancePct;

step15Results.baselineResult = baselineResult;
step15Results.baselineUnmitigatedResult = baselineUnmitigatedResult;

step15Results.baselineLoading = baselineLoading;
step15Results.baselineUnmitigatedLoading = baselineUnmitigatedLoading;

step15Results.baselineHourlyLoading = baselineHourlyLoading;
step15Results.solarUnmitigatedLoading = solarUnmitigatedLoading;
step15Results.solarConstrainedLoading = solarConstrainedLoading;

step15Results.solarUnmitigatedSuccess = solarUnmitigatedSuccess;
step15Results.solarConstrainedSuccess = solarConstrainedSuccess;

step15Results.solarUnmitigatedOverloadMatrix = ...
    solarUnmitigatedOverloadMatrix;

step15Results.solarConstrainedOverloadMatrix = ...
    solarConstrainedOverloadMatrix;

step15Results.newOverloadMatrix = newOverloadMatrix;
step15Results.worsenedOverloadMatrix = worsenedOverloadMatrix;

step15Results.solarUnmitigatedLossMW = solarUnmitigatedLossMW;
step15Results.solarConstrainedLossMW = solarConstrainedLossMW;

step15Results.solarUnmitigatedCost = solarUnmitigatedCost;
step15Results.solarConstrainedCost = solarConstrainedCost;

step15Results.branchResults = branchResults;
step15Results.hourlyResults = hourlyResults;
step15Results.peakBranchTable = peakBranchTable;
step15Results.residualTable = residualTable;

step15Results.peakSolarOutputMW = peakSolarOutput;
step15Results.peakObservation = peakIndex;

step15Results.baselineBranchLossMW = baselineBranchLossMW;
step15Results.maxConstrainedLoadingPercent = maxConstrainedLoading;

step15Results.totalUnmitigatedEvents = totalUnmitigatedEvents;
step15Results.totalConstrainedEvents = totalConstrainedEvents;
step15Results.totalNewEvents = totalNewEvents;
step15Results.totalWorsenedEvents = totalWorsenedEvents;

save(fullfile(outputFolder,'step15_final_results.mat'), ...
    'step15Results','-v7.3');

%% 22. FINAL SUMMARY

fprintf('\n====================================================\n');
fprintf('FINAL SUMMARY\n');
fprintf('====================================================\n');

fprintf('Positive solar observations: %d\n',nHours);

fprintf('\nBASELINE CONSTRAINED OPF\n');
fprintf('Maximum loading: %.6f %%\n',baselineMaxLoading);
fprintf('Overloaded branches: %d\n',baselineOverloadCount);

fprintf('\nBASELINE THERMAL-UNCONSTRAINED OPF\n');
fprintf('Maximum audited loading: %.6f %%\n', ...
    max(baselineUnmitigatedLoading,[],'omitnan'));

fprintf('Overloaded branches: %d\n', ...
    sum(baselineUnmitigatedOverload));

fprintf('\nSOLAR THERMAL-UNCONSTRAINED OPF\n');
fprintf('Successful cases: %d/%d\n', ...
    sum(solarUnmitigatedSuccess),nHours);

fprintf('Overload events: %d\n',totalUnmitigatedEvents);
fprintf('New events: %d\n',totalNewEvents);
fprintf('Worsened events: %d\n',totalWorsenedEvents);

fprintf('\nSOLAR CONSTRAINED OPF\n');
fprintf('Successful cases: %d/%d\n', ...
    sum(solarConstrainedSuccess),nHours);

fprintf('Overload events above %.4f%% tolerance: %d\n', ...
    overloadTolerancePct,totalConstrainedEvents);

fprintf('Maximum loading: %.10f %%\n',maxConstrainedLoading);

fprintf('\nPeak solar generation: %.3f MW at observation %d\n', ...
    peakSolarOutput,peakIndex);

fprintf('\nResults saved in:\n%s\n',outputFolder);

fprintf('\nFigures saved in:\n%s\n',figuresFolder);

fprintf('\nFinal image: Step 15-Final Solar Congestion.png\n');

fprintf('\nSTEP 15 COMPLETED.\n');
fprintf('====================================================\n');

%% LOCAL FUNCTION: BRANCH LOADING USING ORIGINAL RATINGS

function loading = calculateBranchLoading(result,ratings)

    define_constants;

    apparentFrom = hypot( ...
        result.branch(:,PF),result.branch(:,QF));

    apparentTo = hypot( ...
        result.branch(:,PT),result.branch(:,QT));

    maximumApparentPower = max(apparentFrom,apparentTo);

    ratings = ratings(:);

    loading = maximumApparentPower ./ ratings * 100;

    loading(result.branch(:,BR_STATUS)==0) = NaN;

end
