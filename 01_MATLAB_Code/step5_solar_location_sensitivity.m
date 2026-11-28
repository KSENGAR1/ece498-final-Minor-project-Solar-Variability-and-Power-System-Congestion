
clc;
clear;
close all;

define_constants;

%% 1. LOAD IEEE 14-BUS SYSTEM

mpc0 = loadcase('case14');
mpopt = mpoption('verbose',0,'out.all',0);

candidateBuses = [4 5 14];
testPower = 5;
nCandidates = length(candidateBuses);

%% 2. BASELINE POWER FLOW

base = runpf(mpc0,mpopt);

if ~base.success
    error('Baseline power flow did not converge.');
end

Vbase = base.bus(:,VM);

baseBranch = base.branch;

baseFromMVA = hypot(baseBranch(:,PF),baseBranch(:,QF));
baseToMVA = hypot(baseBranch(:,PT),baseBranch(:,QT));

baseBranchMVA = max(baseFromMVA,baseToMVA);

baseLossP = sum(baseBranch(:,PF)+baseBranch(:,PT));
baseLossQ = sum(baseBranch(:,QF)+baseBranch(:,QT));

fprintf('\nBASELINE POWER FLOW SUCCESSFUL\n');

%% 3. INITIALIZE RESULTS

nBus = size(mpc0.bus,1);
nBranch = size(mpc0.branch,1);

voltageResults = zeros(nBus,nCandidates);
branchResults = zeros(nBranch,nCandidates);

lossP = zeros(nCandidates,1);
lossQ = zeros(nCandidates,1);

localSensitivity = zeros(nCandidates,1);
maxVoltageChange = zeros(nCandidates,1);
maxBranchChange = zeros(nCandidates,1);

%% 4. TEST EACH SOLAR INJECTION LOCATION

for k = 1:nCandidates

    mpc = mpc0;
    solarBus = candidateBuses(k);

    % Create test solar generator
    solarGen = mpc.gen(1,:);

    solarGen(GEN_BUS) = solarBus;
    solarGen(PG) = testPower;
    solarGen(QG) = 0;
    solarGen(QMAX) = 0;
    solarGen(QMIN) = 0;
    solarGen(VG) = 1.0;
    solarGen(MBASE) = mpc.baseMVA;
    solarGen(GEN_STATUS) = 1;
    solarGen(PMAX) = testPower;
    solarGen(PMIN) = 0;

    mpc.gen = [mpc.gen;solarGen];

    if isfield(mpc,'gencost')
        mpc.gencost = [mpc.gencost;mpc.gencost(1,:)];
    end

    % Run AC power flow
    result = runpf(mpc,mpopt);

    if ~result.success
        error('Power flow failed at Bus %d.',solarBus);
    end

    % Store bus voltages
    voltageResults(:,k) = result.bus(:,VM);

    % Store voltage sensitivity
    deltaV = voltageResults(:,k)-Vbase;

    localSensitivity(k) = deltaV(solarBus)/testPower;

    maxVoltageChange(k) = max(abs(deltaV));

    % Calculate branch apparent power flows
    branch = result.branch;

    fromMVA = hypot(branch(:,PF),branch(:,QF));
    toMVA = hypot(branch(:,PT),branch(:,QT));

    branchResults(:,k) = max(fromMVA,toMVA);

    % Calculate branch-flow changes
    branchChange = branchResults(:,k)-baseBranchMVA;

    maxBranchChange(k) = max(abs(branchChange));

    % Calculate system losses
    lossP(k) = sum(branch(:,PF)+branch(:,PT));
    lossQ(k) = sum(branch(:,QF)+branch(:,QT));

    fprintf('Solar injection at Bus %d completed.\n',solarBus);

end

%% 5. BUILD COMPARISON TABLE

voltageChange = maxVoltageChange;
activeLossIncrease = lossP-baseLossP;
reactiveLossIncrease = lossQ-baseLossQ;

comparison = table( ...
    candidateBuses', ...
    localSensitivity, ...
    maxVoltageChange, ...
    activeLossIncrease, ...
    reactiveLossIncrease, ...
    maxBranchChange, ...
    'VariableNames',{ ...
    'SolarBus', ...
    'LocalVoltageSensitivity', ...
    'MaxVoltageChange', ...
    'ActiveLossChange_MW', ...
    'ReactiveLossChange_MVAr', ...
    'MaxBranchFlowChange_MVA'});

fprintf('\n============================================\n');
fprintf('COMPLETE SOLAR LOCATION COMPARISON\n');
fprintf('============================================\n');

disp(comparison);

%% 6. CALCULATE BASELINE AND NEW VOLTAGE LIMIT VIOLATIONS

Vmin = mpc0.bus(:,VMIN);
Vmax = mpc0.bus(:,VMAX);

baselineViolations = sum(Vbase<Vmin | Vbase>Vmax);

voltageViolations = zeros(nCandidates,1);

for k = 1:nCandidates
    V = voltageResults(:,k);
    voltageViolations(k) = sum(V<Vmin | V>Vmax);
end

violationTable = table( ...
    candidateBuses', ...
    voltageViolations, ...
    'VariableNames',{'SolarBus','VoltageLimitViolations'});

fprintf('\nBASELINE VOLTAGE LIMIT VIOLATIONS: %d\n', ...
    baselineViolations);

disp(violationTable);

%% 7. NORMALIZE METRICS FOR COMPARISON

% Higher voltage sensitivity means a stronger voltage response.
% It is a research-interest metric, NOT automatically a benefit.

normalize = @(x) (x-min(x))/(max(x)-min(x)+eps);

sensitivityScore = normalize(localSensitivity);

% Lower losses and lower branch-flow changes are preferred.
lossScore = 1-normalize(activeLossIncrease);
branchScore = 1-normalize(maxBranchChange);

% Lower voltage-limit violation count is preferred.
voltageScore = 1-normalize(voltageViolations);

% Give equal weight to the four criteria.
% Voltage sensitivity is reported separately and is not rewarded
% as a technical benefit in this selection score.
selectionScore = ...
    0.30*lossScore + ...
    0.30*branchScore + ...
    0.40*voltageScore;

% Penalize scenarios that increase voltage-limit violations
selectionScore(voltageViolations>baselineViolations) = ...
    selectionScore(voltageViolations>baselineViolations)-1;

%% 8. FINAL RANKING

ranking = table( ...
    candidateBuses', ...
    selectionScore, ...
    'VariableNames',{'SolarBus','SelectionScore'});

ranking = sortrows(ranking,'SelectionScore','descend');

fprintf('\n============================================\n');
fprintf('FINAL SOLAR BUS RANKING\n');
fprintf('============================================\n');

disp(ranking);

recommendedBus = ranking.SolarBus(1);

fprintf('\n============================================\n');
fprintf('RECOMMENDED SOLAR INTEGRATION BUS: %d\n', ...
    recommendedBus);
fprintf('============================================\n');

%% 9. PLOT VOLTAGE SENSITIVITY

figure;

bar(candidateBuses,localSensitivity);

xlabel('Solar Integration Bus');
ylabel('Local Voltage Sensitivity (p.u./MW)');
title('Voltage Sensitivity Comparison');

grid on;

%% 10. PLOT ACTIVE POWER LOSSES

figure;

bar(candidateBuses,lossP);

xlabel('Solar Integration Bus');
ylabel('Total Active Power Loss (MW)');
title('System Active Power Loss Comparison');

grid on;

%% 11. PLOT BRANCH FLOW CHANGES

figure;

plot(1:nBranch,branchResults(:,1)-baseBranchMVA,'-o');
hold on;

plot(1:nBranch,branchResults(:,2)-baseBranchMVA,'-s');

plot(1:nBranch,branchResults(:,3)-baseBranchMVA,'-^');

xlabel('Branch Number');
ylabel('Change in Apparent Power Flow (MVA)');
title('Branch Flow Change Comparison');

legend('Bus 4','Bus 5','Bus 14','Location','best');
grid on;

%% 12. SAVE RESULTS

writetable(comparison,'solar_bus_comparison.csv');
writetable(ranking,'solar_bus_ranking.csv');

fprintf('\nResults saved as:\n');
fprintf('solar_bus_comparison.csv\n');
fprintf('solar_bus_ranking.csv\n');

fprintf('\nCOMPLETE SOLAR LOCATION ANALYSIS FINISHED.\n');

fprintf(['NOTE: IEEE 14-bus branch thermal ratings are zero. ', ...
    'Branch-flow changes are comparative only, not thermal ', ...
    'congestion percentages.\n']);
