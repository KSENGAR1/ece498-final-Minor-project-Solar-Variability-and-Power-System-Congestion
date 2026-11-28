%% STEP 6: VOLTAGE-CONTROLLED SOLAR POWER-FLOW SIMULATION
% Network: IEEE 14-Bus
% Software: MATLAB + MATPOWER
% Solar connection: Bus 14
% Solar data: NASA POWER, June 2024
% Analysis: AC Power Flow
%
% Voltage control:
% Bus 1: 1.040 p.u.
% Bus 6: 1.055 p.u.
% Bus 8: 1.055 p.u.
%
% Shunt reactor:
% Bus 1: 15 MVAr at 1.0 p.u.
%
% Solar inverter: Unity power factor (Q = 0 MVAr)

clc;
clear;
close all;

%% 1. LOAD MATPOWER AND IEEE 14-BUS NETWORK

define_constants;

scriptFolder = fileparts(mfilename('fullpath'));
projectRoot = fileparts(scriptFolder);

if isempty(scriptFolder)
    scriptFolder = pwd;
    projectRoot = fileparts(scriptFolder);
end

mpc0 = loadcase('case14');

nBus = size(mpc0.bus, 1);
nBranch = size(mpc0.branch, 1);
nGenOriginal = size(mpc0.gen, 1);

if nBus ~= 14 || nBranch ~= 20
    error('Unexpected network dimensions. Expected IEEE 14-bus case.');
end

% Preserve original voltage limits and branch ratings.
busVmin = mpc0.bus(:, VMIN);
busVmax = mpc0.bus(:, VMAX);
branchRateA = mpc0.branch(:, RATE_A);

fromBus = mpc0.branch(:, F_BUS);
toBus = mpc0.branch(:, T_BUS);

%% 2. APPLY GENERATOR VOLTAGE SETPOINTS

controlBuses = [1 6 8];
controlledVG = [1.040 1.055 1.055];

for k = 1:numel(controlBuses)

    genRow = find(mpc0.gen(:, GEN_BUS) == controlBuses(k), 1);

    if isempty(genRow)
        error('Generator not found at Bus %d.', controlBuses(k));
    end

    mpc0.gen(genRow, VG) = controlledVG(k);

end

fprintf('\nGENERATOR VOLTAGE SETPOINTS\n');

for k = 1:numel(controlBuses)
    fprintf('Bus %d: %.4f p.u.\n', ...
        controlBuses(k), controlledVG(k));
end

%% 3. ADD 15 MVAR SHUNT REACTOR AT BUS 1

reactorBus = 1;
reactorSizeMVAr = 15;

reactorRow = find(mpc0.bus(:, BUS_I) == reactorBus, 1);

if isempty(reactorRow)
    error('Shunt reactor connection bus not found.');
end

% Negative BS represents reactive power absorption.
% Reactor rating is specified at 1.0 p.u.
mpc0.bus(reactorRow, BS) = ...
    mpc0.bus(reactorRow, BS) - reactorSizeMVAr;

fprintf('\nSHUNT REACTOR CONFIGURATION\n');
fprintf('Connection bus: %d\n', reactorBus);
fprintf('Reactor rating: %.2f MVAr at 1.0 p.u.\n', ...
    reactorSizeMVAr);

%% 4. POWER-FLOW SETTINGS

% Enforce generator reactive-power limits.
mpopt = mpoption( ...
    'verbose', 0, ...
    'out.all', 0, ...
    'pf.enforce_q_lims', 1);

fprintf('\nIEEE 14-BUS NETWORK LOADED\n');
fprintf('Buses: %d\n', nBus);
fprintf('Branches: %d\n', nBranch);

%% 5. LOAD VERIFIED NASA POWER DATA

step3File = fullfile(scriptFolder, '02_Results', ...
    'step3_real_solar_data_results.mat');

rawCSVFile = fullfile(projectRoot, '04_Data', ...
    'Raw_NASA', 'NASA_POWER_SNU_June2024_720hours.csv');

if ~isfile(step3File)
    error('Step 3 MAT file not found: %s', step3File);
end

if ~isfile(rawCSVFile)
    error('NASA POWER CSV file not found: %s', rawCSVFile);
end

S = load(step3File);

requiredFields = { ...
    'activeTime', ...
    'activePVPower', ...
    'activeGHI', ...
    'ratedCapacityMW', ...
    'performanceRatio'};

for k = 1:numel(requiredFields)

    if ~isfield(S, requiredFields{k})
        error('Missing Step 3 variable: %s', requiredFields{k});
    end

end

time = S.activeTime(:);
pvPower = S.activePVPower(:);
irradiance = S.activeGHI(:);

ratedPower = S.ratedCapacityMW;
performanceRatio = S.performanceRatio;

rawTable = readtable(rawCSVFile);

if height(rawTable) ~= 720
    error('Expected 720 original NASA observations.');
end

rawTime = rawTable.Time_LST;

if ~isdatetime(rawTime)
    rawTime = datetime(string(rawTime), ...
        'InputFormat', 'dd-MMM-yyyy HH:mm');
end

rawIrradiance = rawTable.GHI_Wm2;
rawPVPower = rawTable.PV_Power_MW;

nHours = numel(pvPower);

if nHours ~= 421
    error('Expected 421 active solar hours. Received %d.', nHours);
end

if numel(time) ~= nHours || numel(irradiance) ~= nHours
    error('Solar data dimensions do not match.');
end

if any(~isfinite(pvPower)) || any(pvPower <= 0)
    error('Invalid solar generation values.');
end

if any(diff(time) <= seconds(0))
    error('Solar timestamps are not chronological.');
end

fprintf('\nNASA POWER DATA VALIDATED\n');
fprintf('Original observations: %d\n', numel(rawTime));
fprintf('Active solar hours: %d\n', nHours);
fprintf('Zero-generation hours: %d\n', sum(rawPVPower == 0));
fprintf('Solar capacity: %.2f MW\n', ratedPower);
fprintf('Performance ratio: %.2f\n', performanceRatio);

%% 6. VALIDATE SOLAR GENERATION

expectedPV = ratedPower .* ...
    (irradiance ./ 1000) .* performanceRatio;

expectedPV = min(expectedPV, ratedPower);

if max(abs(expectedPV - pvPower)) > 1e-8
    error('Solar PV conversion validation failed.');
end

fprintf('\nSolar generation conversion verified.\n');
fprintf('Maximum solar output: %.2f MW\n', max(pvPower));

%% 7. SELECT SOLAR CONNECTION BUS

solarBus = 14;

fprintf('\nSolar generator connected at Bus %d.\n', solarBus);

%% 8. RUN CONTROLLED BASELINE POWER FLOW

baseline = runpf(mpc0, mpopt);

if ~baseline.success
    error('Controlled baseline power flow failed.');
end

baselineVoltage = baseline.bus(:, VM);
baselineAngle = baseline.bus(:, VA);

baselinePF = baseline.branch(:, PF);
baselineQF = baseline.branch(:, QF);

baselinePT = baseline.branch(:, PT);
baselineQT = baseline.branch(:, QT);

baselinePLoss = sum(baselinePF + baselinePT);

baselineQAbsorption = sum(baselineQF + baselineQT);

baselineBranchSmax = max( ...
    sqrt(baselinePF.^2 + baselineQF.^2), ...
    sqrt(baselinePT.^2 + baselineQT.^2));

fprintf('\nCONTROLLED BASELINE POWER FLOW SUCCESSFUL\n');
fprintf('Active losses: %.4f MW\n', baselinePLoss);

%% 9. PREPARE SOLAR GENERATOR

solarGen = mpc0.gen(1, :);

solarGen(GEN_BUS) = solarBus;
solarGen(PG) = 0;
solarGen(QG) = 0;

% Unity power factor.
solarGen(QMAX) = 0;
solarGen(QMIN) = 0;

solarGen(VG) = 1.0;
solarGen(MBASE) = mpc0.baseMVA;

solarGen(GEN_STATUS) = 1;
solarGen(PMAX) = ratedPower;
solarGen(PMIN) = 0;

%% 10. ALLOCATE RESULT MATRICES

voltageMagnitude = nan(nBus, nHours);
voltageAngle = nan(nBus, nHours);

branchPF = nan(nBranch, nHours);
branchQF = nan(nBranch, nHours);

branchPT = nan(nBranch, nHours);
branchQT = nan(nBranch, nHours);

activeLoss = nan(nHours, 1);
netReactiveAbsorption = nan(nHours, 1);

success = false(nHours, 1);
voltageViolations = nan(nHours, 1);

% Store generator reactive power for every hour.
nGenTotal = nGenOriginal + 1;

generatorQ = nan(nGenTotal, nHours);
generatorPG = nan(nGenTotal, nHours);

generatorBus = [mpc0.gen(:, GEN_BUS); solarBus];
generatorQmin = [mpc0.gen(:, QMIN); 0];
generatorQmax = [mpc0.gen(:, QMAX); 0];

solarReactivePower = nan(nHours, 1);

%% 11. RUN 421 HOURLY SOLAR POWER FLOWS

fprintf('\nSTARTING HOURLY SIMULATIONS\n');

for h = 1:nHours

    % Start from the controlled network, including the reactor.
    mpcHour = mpc0;

    % Set hourly solar generation.
    solarGen(PG) = pvPower(h);

    % Add solar generator at Bus 14.
    mpcHour.gen = [mpcHour.gen; solarGen];

    % Add corresponding generator cost row if available.
    if isfield(mpcHour, 'gencost')

        if size(mpcHour.gencost, 1) ~= nGenOriginal
            error('Generator cost rows do not match generator rows.');
        end

        mpcHour.gencost = [mpcHour.gencost; ...
            mpcHour.gencost(1, :)];

    end

    % Run AC power flow.
    results = runpf(mpcHour, mpopt);

    success(h) = logical(results.success);

    if success(h)

        voltageMagnitude(:, h) = results.bus(:, VM);
        voltageAngle(:, h) = results.bus(:, VA);

        branchPF(:, h) = results.branch(:, PF);
        branchQF(:, h) = results.branch(:, QF);

        branchPT(:, h) = results.branch(:, PT);
        branchQT(:, h) = results.branch(:, QT);

        activeLoss(h) = sum( ...
            results.branch(:, PF) + results.branch(:, PT));

        netReactiveAbsorption(h) = sum( ...
            results.branch(:, QF) + results.branch(:, QT));

        voltageViolations(h) = sum( ...
            results.bus(:, VM) < busVmin | ...
            results.bus(:, VM) > busVmax);

        generatorQ(:, h) = results.gen(:, QG);
        generatorPG(:, h) = results.gen(:, PG);

        solarReactivePower(h) = results.gen(end, QG);

    end

    if mod(h, 25) == 0 || h == nHours
        fprintf('Completed %d / %d hours.\n', h, nHours);
    end

end

%% 12. VALIDATE SIMULATION RESULTS

if ~all(success)
    error('Some hourly AC power flows failed. Check convergence.');
end

if any(~isfinite(voltageMagnitude(:))) || ...
   any(~isfinite(activeLoss))
    error('Invalid power-flow results detected.');
end

fprintf('\nAll %d power flows converged.\n', nHours);

%% 13. CALCULATE VOLTAGE AND LOSS RESULTS

deltaVoltage = voltageMagnitude - baselineVoltage;

deltaActiveLoss = activeLoss - baselinePLoss;

deltaReactiveAbsorption = ...
    netReactiveAbsorption - baselineQAbsorption;

branchSmax = max( ...
    sqrt(branchPF.^2 + branchQF.^2), ...
    sqrt(branchPT.^2 + branchQT.^2));

deltaBranchSmax = branchSmax - baselineBranchSmax;

deltaPF = branchPF - baselinePF;

minimumVoltage = min(voltageMagnitude, [], 1)';
maximumVoltage = max(voltageMagnitude, [], 1)';

totalVoltageViolations = sum(voltageViolations);

hoursWithViolations = sum(voltageViolations > 0);

maxVoltage = max(voltageMagnitude(:));
minVoltage = min(voltageMagnitude(:));

%% 14. BUS-WISE VOLTAGE AUDIT

minimumObservedVoltage = min(voltageMagnitude, [], 2);
maximumObservedVoltage = max(voltageMagnitude, [], 2);
meanVoltage = mean(voltageMagnitude, 2);

violationHours = sum( ...
    voltageMagnitude < busVmin | ...
    voltageMagnitude > busVmax, 2);

busVoltageAudit = table( ...
    mpc0.bus(:, BUS_I), ...
    busVmin, ...
    busVmax, ...
    minimumObservedVoltage, ...
    maximumObservedVoltage, ...
    meanVoltage, ...
    violationHours, ...
    'VariableNames', { ...
    'Bus', ...
    'Vmin', ...
    'Vmax', ...
    'MinimumObservedVoltage', ...
    'MaximumObservedVoltage', ...
    'MeanVoltage', ...
    'ViolationHours'});

%% 15. GENERATOR REACTIVE POWER AUDIT

generatorMinimumQ = min(generatorQ, [], 2);
generatorMaximumQ = max(generatorQ, [], 2);

generatorQAudit = table( ...
    generatorBus, ...
    generatorQmin, ...
    generatorQmax, ...
    generatorMinimumQ, ...
    generatorMaximumQ, ...
    'VariableNames', { ...
    'GeneratorBus', ...
    'Qmin', ...
    'Qmax', ...
    'MinimumObservedQ', ...
    'MaximumObservedQ'});

%% 16. SOLAR REACTIVE POWER VALIDATION

maximumAbsoluteSolarQ = max(abs(solarReactivePower));

solarNonzeroQHours = sum(abs(solarReactivePower) > 1e-8);

%% 17. CREATE HOURLY SUMMARY

hourlyResults = table( ...
    time(:), ...
    irradiance(:), ...
    pvPower(:), ...
    success(:), ...
    activeLoss(:), ...
    netReactiveAbsorption(:), ...
    minimumVoltage, ...
    maximumVoltage, ...
    voltageViolations(:), ...
    solarReactivePower(:), ...
    'VariableNames', { ...
    'Time_LST', ...
    'HourlyIrradiation_Whm2', ...
    'PV_Power_MW', ...
    'Converged', ...
    'ActiveLoss_MW', ...
    'NetReactiveAbsorption_MVAr', ...
    'MinimumVoltage_pu', ...
    'MaximumVoltage_pu', ...
    'VoltageViolationCount', ...
    'SolarReactivePower_MVAr'});

%% 18. SAVE RESULTS

resultFolder = fullfile(scriptFolder, '02_Results');

if ~exist(resultFolder, 'dir')
    mkdir(resultFolder);
end

% Preserve compatibility with the existing Step 7 script.
resultFile = fullfile(resultFolder, ...
    'step6_june2024_bus14_powerflow_results.mat');

summaryFile = fullfile(resultFolder, ...
    'step6_voltage_controlled_june2024_hourly_summary.csv');

busAuditFile = fullfile(resultFolder, ...
    'step6_voltage_controlled_bus_voltage_audit.csv');

generatorAuditFile = fullfile(resultFolder, ...
    'step6_voltage_controlled_generator_Q_audit.csv');

save(resultFile, ...
    'rawTime', 'rawIrradiance', 'rawPVPower', ...
    'time', 'irradiance', 'pvPower', ...
    'baselineVoltage', 'baselineAngle', ...
    'baselinePF', 'baselineQF', ...
    'baselinePT', 'baselineQT', ...
    'baselinePLoss', 'baselineQAbsorption', ...
    'baselineBranchSmax', ...
    'busVmin', 'busVmax', 'branchRateA', ...
    'fromBus', 'toBus', ...
    'voltageMagnitude', 'voltageAngle', ...
    'branchPF', 'branchQF', 'branchPT', 'branchQT', ...
    'branchSmax', 'deltaBranchSmax', 'deltaPF', ...
    'activeLoss', 'netReactiveAbsorption', ...
    'deltaVoltage', 'deltaActiveLoss', ...
    'deltaReactiveAbsorption', ...
    'voltageViolations', 'success', ...
    'hourlyResults', ...
    'busVoltageAudit', 'generatorQAudit', ...
    'generatorQ', 'generatorPG', ...
    'generatorBus', 'generatorQmin', 'generatorQmax', ...
    'solarReactivePower', ...
    'solarBus', 'ratedPower', 'performanceRatio', ...
    'controlBuses', 'controlledVG', ...
    'reactorBus', 'reactorSizeMVAr');

writetable(hourlyResults, summaryFile);
writetable(busVoltageAudit, busAuditFile);
writetable(generatorQAudit, generatorAuditFile);

%% 19. DISPLAY VOLTAGE CONTROL AUDIT

fprintf('\n========================================\n');
fprintf('VOLTAGE CONTROL AUDIT');
fprintf('\n========================================\n');

fprintf('Minimum voltage: %.6f p.u.\n', minVoltage);
fprintf('Maximum voltage: %.6f p.u.\n', maxVoltage);

fprintf('Hours with voltage violations: %d / %d\n', ...
    hoursWithViolations, nHours);

fprintf('Total bus-hour violations: %d\n', ...
    totalVoltageViolations);

fprintf('Maximum violations in one hour: %d\n', ...
    max(voltageViolations));

disp(busVoltageAudit);

%% 20. DISPLAY GENERATOR REACTIVE POWER AUDIT

fprintf('\n========================================\n');
fprintf('GENERATOR REACTIVE POWER AUDIT');
fprintf('\n========================================\n');

disp(generatorQAudit);

fprintf('\nMaximum absolute solar Q: %.10f MVAr\n', ...
    maximumAbsoluteSolarQ);

fprintf('Hours with nonzero solar Q: %d\n', ...
    solarNonzeroQHours);

%% 21. FINAL SUMMARY

fprintf('\n========================================\n');
fprintf('STEP 6: FINAL CONTROLLED RESULTS');
fprintf('\n========================================\n');

fprintf('Network: IEEE 14-bus\n');
fprintf('Solar connection: Bus %d\n', solarBus);
fprintf('Solar capacity: %.2f MW\n', ratedPower);
fprintf('Reactor: %.2f MVAr at Bus %d\n', ...
    reactorSizeMVAr, reactorBus);

fprintf('Active solar hours: %d\n', nHours);
fprintf('Successful simulations: %d / %d\n', ...
    sum(success), nHours);

fprintf('Failed simulations: %d\n', sum(~success));

fprintf('\nBASELINE CONTROLLED CASE\n');
fprintf('Active losses: %.4f MW\n', baselinePLoss);

fprintf('\nSOLAR CONTROLLED CASE\n');
fprintf('Average active losses: %.4f MW\n', mean(activeLoss));

fprintf('Average active loss change: %.4f MW\n', ...
    mean(deltaActiveLoss));

fprintf('Average loss reduction: %.2f %%\n', ...
    (baselinePLoss - mean(activeLoss)) / baselinePLoss * 100);

fprintf('Minimum voltage: %.6f p.u.\n', minVoltage);
fprintf('Maximum voltage: %.6f p.u.\n', maxVoltage);

fprintf('Total bus-hour voltage violations: %d\n', ...
    totalVoltageViolations);

fprintf('Maximum absolute solar Q: %.10f MVAr\n', ...
    maximumAbsoluteSolarQ);

%% 22. VOLTAGE COMPLIANCE STATUS

if totalVoltageViolations == 0

    fprintf('\nVOLTAGE CONTROL VALIDATION: PASSED\n');
    fprintf('All bus voltages remained within original limits.\n');

else

    fprintf('\nWARNING: VOLTAGE VIOLATIONS REMAIN.\n');
    fprintf('The current reactor and voltage settings are not yet compliant.\n');

end

if maximumAbsoluteSolarQ > 1e-8
    fprintf('\nWARNING: Solar generator Q is not zero.\n');
else
    fprintf('\nSolar unity power factor verified.\n');
end

%% 23. FILES SAVED

fprintf('\nFILES SAVED:\n');
fprintf('%s\n', resultFile);
fprintf('%s\n', summaryFile);
fprintf('%s\n', busAuditFile);
fprintf('%s\n', generatorAuditFile);

fprintf('\nSTEP 6 SIMULATION COMPLETED.\n');
fprintf('========================================\n');