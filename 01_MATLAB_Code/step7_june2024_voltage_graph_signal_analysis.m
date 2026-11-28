%% STEP 7: JUNE 2024 VOLTAGE GRAPH-SIGNAL ANALYSIS
% Project: Graph-Signal-Based Analysis of Solar Variability and Its Impact
%          on Power-System Congestion
% Network: IEEE 14-Bus (MATPOWER 8.1)
% Solar connection: Bus 14
% Solar dataset: NASA POWER, June 2024
%
% Uses the FINAL voltage-controlled Step 6 results:
%   - 50 MW PV rating, performance ratio = 0.80, unity power factor
%   - PV connected at Bus 14
%   - Voltage-control settings and Bus 1 shunt reactor are already
%     incorporated in the Step 6 results; Step 7 does not rerun power flow.
%
% Objectives:
% 1. Analyse solar-induced voltage deviations.
% 2. Identify the most affected buses.
% 3. Examine voltage deviation across solar-active hours.
% 4. Compare baseline and solar voltage-limit conditions.
% 5. Identify new, worsened, improved and unchanged voltage violations.

clc;
clear;
close all;

%% 1. LOAD FINAL STEP 6 RESULTS

scriptFolder = fileparts(mfilename('fullpath'));

if isempty(scriptFolder)
    scriptFolder = pwd;
end

resultFolder = fullfile(scriptFolder, '02_Results');

resultFile = fullfile(resultFolder, ...
    'step6_june2024_bus14_powerflow_results.mat');

if ~isfile(resultFile)
    error(['Step 6 results not found:\n%s\n' ...
        'Run the FINAL voltage-controlled Step 6 script first.'], ...
        resultFile);
end

S = load(resultFile);

requiredFields = { ...
    'baselineVoltage', ...
    'voltageMagnitude', ...
    'deltaVoltage', ...
    'pvPower', ...
    'time', ...
    'success', ...
    'busVmin', ...
    'busVmax'};

for k = 1:numel(requiredFields)
    if ~isfield(S, requiredFields{k})
        error('Required variable missing from Step 6 results: %s', ...
            requiredFields{k});
    end
end

baselineVoltage = S.baselineVoltage(:);
voltageMagnitude = S.voltageMagnitude;
deltaVoltage = S.deltaVoltage;
pvPower = S.pvPower(:);
time = S.time(:);
success = S.success(:);
busVmin = S.busVmin(:);
busVmax = S.busVmax(:);

[nBus, nHours] = size(voltageMagnitude);

%% 2. VALIDATE STEP 6 DATA

if nBus ~= 14
    error('Expected 14 buses, received %d.', nBus);
end

if nHours ~= 421
    error(['Expected 421 solar-active hours from the June 2024 ' ...
        'dataset, received %d. Check that the final Step 6 results ' ...
        'file is being used.'], nHours);
end

if numel(time) ~= nHours || numel(pvPower) ~= nHours
    error('Time and solar-generation dimensions do not match.');
end

if numel(baselineVoltage) ~= nBus || ...
        numel(busVmin) ~= nBus || numel(busVmax) ~= nBus
    error('Bus-voltage or voltage-limit dimensions do not match.');
end

if numel(success) ~= nHours || ~all(success)
    error('Some Step 6 AC power-flow simulations did not converge.');
end

if any(~isfinite(baselineVoltage)) || ...
        any(~isfinite(voltageMagnitude(:))) || ...
        any(~isfinite(deltaVoltage(:)))
    error('Voltage data contains NaN or Inf values.');
end

if any(~isfinite(pvPower)) || any(pvPower <= 0)
    error('Solar generation data is invalid for the active-hour analysis.');
end

if any(~isfinite(busVmin)) || any(~isfinite(busVmax)) || ...
        any(busVmin >= busVmax)
    error('Voltage-limit data is invalid.');
end

if isdatetime(time)
    if any(diff(time) <= seconds(0))
        error('Timestamps are not in chronological order.');
    end
else
    warning(['Step 6 time variable is not datetime. Chronological ' ...
        'ordering will not be checked using datetime arithmetic.']);
end

% Independently recalculate the voltage deviation matrix.
calculatedDeltaV = bsxfun(@minus, ...
    voltageMagnitude, baselineVoltage);

difference = max(abs(calculatedDeltaV(:) - deltaVoltage(:)));

if isempty(difference) || difference >= 1e-9
    error('Voltage-deviation validation failed. Maximum error: %.12g', ...
        difference);
end

fprintf('\n============================================\n');
fprintf(' STEP 7 DATA VALIDATION SUCCESSFUL\n');
fprintf('============================================\n');
fprintf('Number of buses: %d\n', nBus);
fprintf('Solar-active hours: %d\n', nHours);
fprintf('Voltage deviation verification error: %.12g\n', difference);

%% 3. CALCULATE BUS-WISE VOLTAGE STATISTICS

meanDeviation = mean(calculatedDeltaV, 2);
meanAbsoluteDeviation = mean(abs(calculatedDeltaV), 2);
maximumIncrease = max(calculatedDeltaV, [], 2);
maximumDecrease = min(calculatedDeltaV, [], 2);
maximumAbsoluteDeviation = max(abs(calculatedDeltaV), [], 2);

maximumDeviationPercent = ...
    (maximumAbsoluteDeviation ./ abs(baselineVoltage)) .* 100;

minimumObservedVoltage = min(voltageMagnitude, [], 2);
maximumObservedVoltage = max(voltageMagnitude, [], 2);

%% 4. COMPARE BASELINE AND SOLAR VOLTAGE-LIMIT CONDITIONS

tolerance = 1e-8;

% Baseline voltage-limit violations.
baselineLowerViolation = baselineVoltage < (busVmin - tolerance);
baselineUpperViolation = baselineVoltage > (busVmax + tolerance);
baselineViolation = baselineLowerViolation | baselineUpperViolation;

% Solar-hour voltage-limit violations.
solarLowerViolation = bsxfun(@lt, ...
    voltageMagnitude, busVmin - tolerance);
solarUpperViolation = bsxfun(@gt, ...
    voltageMagnitude, busVmax + tolerance);
solarViolation = solarLowerViolation | solarUpperViolation;

% Violation severity in p.u.; zero means voltage is within limits.
baselineSeverity = ...
    max(busVmin - baselineVoltage, 0) + ...
    max(baselineVoltage - busVmax, 0);

solarSeverity = ...
    max(bsxfun(@minus, busVmin, voltageMagnitude), 0) + ...
    max(bsxfun(@minus, voltageMagnitude, busVmax), 0);

% New: baseline was compliant, solar operation violates a limit.
newViolationMatrix = ...
    bsxfun(@le, baselineSeverity, tolerance) & solarViolation;

% Worsened: baseline was already violating and severity increases.
worsenedViolationMatrix = ...
    bsxfun(@gt, baselineSeverity, tolerance) & ...
    (solarSeverity > bsxfun(@plus, baselineSeverity, tolerance));

% Improved: baseline was violating and severity decreases.
improvedViolationMatrix = ...
    bsxfun(@gt, baselineSeverity, tolerance) & ...
    (solarSeverity < bsxfun(@minus, baselineSeverity, tolerance));

% Unchanged: baseline violation remains without significant change.
unchangedViolationMatrix = ...
    bsxfun(@gt, baselineSeverity, tolerance) & ...
    ~(worsenedViolationMatrix | improvedViolationMatrix);

%% 5. CALCULATE VIOLATION STATISTICS

newViolationHoursPerBus = sum(newViolationMatrix, 2);
worsenedViolationHoursPerBus = sum(worsenedViolationMatrix, 2);
improvedViolationHoursPerBus = sum(improvedViolationMatrix, 2);
unchangedViolationHoursPerBus = sum(unchangedViolationMatrix, 2);

totalNewViolationEvents = sum(newViolationMatrix(:));
totalWorsenedViolationEvents = sum(worsenedViolationMatrix(:));
totalImprovedViolationEvents = sum(improvedViolationMatrix(:));
totalUnchangedViolationEvents = sum(unchangedViolationMatrix(:));

hoursWithNewViolations = sum(any(newViolationMatrix, 1));
hoursWithWorsenedViolations = sum(any(worsenedViolationMatrix, 1));
hoursWithImprovedViolations = sum(any(improvedViolationMatrix, 1));

baselineViolationBuses = find(baselineViolation);
solarViolationHours = sum(any(solarViolation, 1));
totalSolarViolationEvents = sum(solarViolation(:));

%% 6. CREATE BUS-WISE VOLTAGE STATISTICS TABLE

Bus = (1:nBus)';

VoltageStatistics = table( ...
    Bus, ...
    baselineVoltage, ...
    busVmin, ...
    busVmax, ...
    meanDeviation, ...
    meanAbsoluteDeviation, ...
    maximumIncrease, ...
    maximumDecrease, ...
    maximumAbsoluteDeviation, ...
    maximumDeviationPercent, ...
    minimumObservedVoltage, ...
    maximumObservedVoltage, ...
    baselineViolation, ...
    newViolationHoursPerBus, ...
    worsenedViolationHoursPerBus, ...
    improvedViolationHoursPerBus, ...
    unchangedViolationHoursPerBus, ...
    'VariableNames', { ...
    'Bus', ...
    'BaselineVoltage_pu', ...
    'VoltageMinimumLimit_pu', ...
    'VoltageMaximumLimit_pu', ...
    'MeanDeviation_pu', ...
    'MeanAbsoluteDeviation_pu', ...
    'MaximumIncrease_pu', ...
    'MaximumDecrease_pu', ...
    'MaximumAbsoluteDeviation_pu', ...
    'MaximumDeviationPercent', ...
    'MinimumObservedVoltage_pu', ...
    'MaximumObservedVoltage_pu', ...
    'BaselineViolation', ...
    'NewViolationHours', ...
    'WorsenedViolationHours', ...
    'ImprovedViolationHours', ...
    'UnchangedViolationHours'});

fprintf('\nBUS-WISE VOLTAGE STATISTICS\n');
disp(VoltageStatistics);

%% 7. IDENTIFY THE MOST AFFECTED BUS

[largestDeviation, mostAffectedBus] = ...
    max(maximumAbsoluteDeviation);

fprintf('\nMOST AFFECTED BUS\n');
fprintf('Bus number: %d\n', mostAffectedBus);
fprintf('Maximum absolute voltage deviation: %.6f p.u.\n', ...
    largestDeviation);
fprintf('Mean absolute voltage deviation: %.6f p.u.\n', ...
    meanAbsoluteDeviation(mostAffectedBus));

%% 8. CREATE NEW AND WORSENED VIOLATION EVENT TABLE

[newBus, newHour] = find(newViolationMatrix);
[worsenedBus, worsenedHour] = find(worsenedViolationMatrix);

eventBus = [newBus; worsenedBus];
eventHour = [newHour; worsenedHour];

eventType = [ ...
    repmat("New violation", numel(newBus), 1); ...
    repmat("Worsened existing violation", numel(worsenedBus), 1)];

if isempty(eventBus)
    ViolationEvents = table( ...
        zeros(0,1), ...
        time([]), ...
        zeros(0,1), ...
        zeros(0,1), ...
        strings(0,1), ...
        'VariableNames', { ...
        'Bus', 'Time_LST', 'Voltage_pu', 'Limit_pu', 'EventType'});
else
    eventVoltage = voltageMagnitude( ...
        sub2ind(size(voltageMagnitude), eventBus, eventHour));

    eventLimit = zeros(numel(eventBus), 1);

    for k = 1:numel(eventBus)
        b = eventBus(k);
        h = eventHour(k);

        if voltageMagnitude(b,h) > busVmax(b)
            eventLimit(k) = busVmax(b);
        else
            eventLimit(k) = busVmin(b);
        end
    end

    ViolationEvents = table( ...
        eventBus, ...
        time(eventHour), ...
        eventVoltage, ...
        eventLimit, ...
        eventType, ...
        'VariableNames', { ...
        'Bus', 'Time_LST', 'Voltage_pu', 'Limit_pu', 'EventType'});
end

fprintf('\nNEW AND WORSENED VOLTAGE VIOLATION EVENTS\n');
if isempty(ViolationEvents)
    fprintf('No new or worsened voltage violations detected.\n');
else
    disp(ViolationEvents);
end

%% 9. NETWORK VOLTAGE DEVIATION

% Mean absolute voltage deviation across all buses for each hour.
meanNetworkDeviation = mean(abs(calculatedDeltaV), 1);

% Maximum absolute voltage deviation across all buses for each hour.
maximumNetworkDeviation = max(abs(calculatedDeltaV), [], 1);

[largestNetworkDeviation, maximumDeviationHour] = ...
    max(maximumNetworkDeviation);

fprintf('\nMAXIMUM NETWORK VOLTAGE DEVIATION\n');
if isdatetime(time)
    fprintf('Time: %s\n', char(string(time(maximumDeviationHour), ...
        'dd-MMM-yyyy HH:mm')));
else
    fprintf('Hour index: %d\n', maximumDeviationHour);
end
fprintf('Maximum deviation: %.6f p.u.\n', largestNetworkDeviation);

%% 10. PLOT VOLTAGE DEVIATION HEATMAP

figure('Name', 'June 2024 Voltage Deviation Heatmap');
imagesc(1:nHours, 1:nBus, calculatedDeltaV);
set(gca, 'YDir', 'normal');
colorbar;
xlabel('Solar-active hour index');
ylabel('Bus number');
title('Solar-Induced Voltage Deviation Across IEEE 14-Bus Network');
yticks(1:nBus);

tickPositions = unique(round(linspace(1, nHours, 8)));
xticks(tickPositions);

if isdatetime(time)
    xticklabels(string(time(tickPositions), 'dd-MMM HH:mm'));
end

xtickangle(30);
grid on;

%% 11. PLOT MAXIMUM ABSOLUTE VOLTAGE DEVIATION BY BUS

figure('Name', 'Maximum Voltage Deviation by Bus');
bar(Bus, maximumAbsoluteDeviation);
xlabel('Bus number');
ylabel('Maximum absolute voltage deviation (p.u.)');
title('Maximum Solar-Induced Voltage Deviation at Each Bus');
xticks(1:nBus);
grid on;

%% 12. PLOT MEAN VOLTAGE DEVIATION BY BUS

figure('Name', 'Mean Voltage Deviation by Bus');
bar(Bus, meanDeviation);
xlabel('Bus number');
ylabel('Mean voltage deviation (p.u.)');
title('Mean Solar-Induced Voltage Deviation at Each Bus');
xticks(1:nBus);
yline(0, 'k--');
grid on;

%% 13. PLOT SOLAR POWER VS NETWORK VOLTAGE DEVIATION

figure('Name', 'Solar Power vs Voltage Deviation');
scatter(pvPower, meanNetworkDeviation, 35, 'filled');
xlabel('Solar generation (MW)');
ylabel('Mean absolute network voltage deviation (p.u.)');
title('Solar Generation vs Network Voltage Deviation');
grid on;

%% 14. PLOT VOLTAGE VIOLATION COMPARISON

figure('Name', 'Voltage Violation Comparison');
bar(Bus, [ ...
    newViolationHoursPerBus, ...
    worsenedViolationHoursPerBus, ...
    improvedViolationHoursPerBus]);

xlabel('Bus number');
ylabel('Number of solar-active hours');
title('New, Worsened and Improved Voltage Violations');
legend( ...
    'New violations', ...
    'Worsened existing violations', ...
    'Improved existing violations', ...
    'Location', 'best');
xticks(1:nBus);
grid on;

%% 15. SAVE STEP 7 RESULTS

if ~exist(resultFolder, 'dir')
    mkdir(resultFolder);
end

resultMAT = fullfile(resultFolder, ...
    'step7_june2024_voltage_graph_signal_results.mat');

save(resultMAT, ...
    'VoltageStatistics', ...
    'ViolationEvents', ...
    'calculatedDeltaV', ...
    'meanNetworkDeviation', ...
    'maximumNetworkDeviation', ...
    'largestNetworkDeviation', ...
    'maximumDeviationHour', ...
    'mostAffectedBus', ...
    'largestDeviation', ...
    'baselineViolation', ...
    'baselineSeverity', ...
    'solarSeverity', ...
    'solarViolation', ...
    'newViolationMatrix', ...
    'worsenedViolationMatrix', ...
    'improvedViolationMatrix', ...
    'unchangedViolationMatrix', ...
    'newViolationHoursPerBus', ...
    'worsenedViolationHoursPerBus', ...
    'improvedViolationHoursPerBus', ...
    'unchangedViolationHoursPerBus', ...
    'totalNewViolationEvents', ...
    'totalWorsenedViolationEvents', ...
    'totalImprovedViolationEvents', ...
    'totalUnchangedViolationEvents', ...
    'totalSolarViolationEvents', ...
    'solarViolationHours', ...
    'hoursWithNewViolations', ...
    'hoursWithWorsenedViolations', ...
    'hoursWithImprovedViolations', ...
    'baselineViolationBuses', ...
    'time', ...
    'pvPower', ...
    'baselineVoltage', ...
    'voltageMagnitude', ...
    'busVmin', ...
    'busVmax');

writetable(VoltageStatistics, ...
    fullfile(resultFolder, ...
    'step7_june2024_bus_voltage_statistics.csv'));

writetable(ViolationEvents, ...
    fullfile(resultFolder, ...
    'step7_june2024_voltage_violation_events.csv'));

%% 16. DISPLAY FINAL SUMMARY

fprintf('\n============================================\n');
fprintf(' JUNE 2024 STEP 7 FINAL SUMMARY\n');
fprintf('============================================\n');

fprintf('Number of buses: %d\n', nBus);
fprintf('Solar-active hours: %d\n', nHours);

fprintf('\nBASELINE VOLTAGE CONDITIONS\n');
fprintf('Baseline buses outside voltage limits: %s\n', ...
    mat2str(baselineViolationBuses'));
fprintf('Number of baseline violating buses: %d\n', ...
    numel(baselineViolationBuses));

fprintf('\nSOLAR VOLTAGE CONDITIONS\n');
fprintf('Total solar voltage-violation events: %d\n', ...
    totalSolarViolationEvents);
fprintf('Hours with one or more voltage violations: %d\n', ...
    solarViolationHours);

fprintf('\nCOMPARISON WITH BASELINE\n');
fprintf('New violation events: %d\n', totalNewViolationEvents);
fprintf('Worsened existing violation events: %d\n', ...
    totalWorsenedViolationEvents);
fprintf('Improved existing violation events: %d\n', ...
    totalImprovedViolationEvents);
fprintf('Unchanged existing violation events: %d\n', ...
    totalUnchangedViolationEvents);

fprintf('Hours with new violations: %d\n', hoursWithNewViolations);
fprintf('Hours with worsened existing violations: %d\n', ...
    hoursWithWorsenedViolations);
fprintf('Hours with improved existing violations: %d\n', ...
    hoursWithImprovedViolations);

fprintf('\nSOLAR-CASE VOLTAGE RANGE\n');
fprintf('Minimum observed voltage: %.6f p.u.\n', ...
    min(voltageMagnitude(:)));
fprintf('Maximum observed voltage: %.6f p.u.\n', ...
    max(voltageMagnitude(:)));

fprintf('\nMOST AFFECTED BUS\n');
fprintf('Bus number: %d\n', mostAffectedBus);
fprintf('Maximum absolute voltage deviation: %.6f p.u.\n', ...
    largestDeviation);

fprintf('\nRESULT FILES\n');
fprintf('%s\n', resultMAT);
fprintf('%s\n', fullfile(resultFolder, ...
    'step7_june2024_bus_voltage_statistics.csv'));
fprintf('%s\n', fullfile(resultFolder, ...
    'step7_june2024_voltage_violation_events.csv'));

fprintf('\nSTEP 7 COMPLETED SUCCESSFULLY.\n');
fprintf('============================================\n');