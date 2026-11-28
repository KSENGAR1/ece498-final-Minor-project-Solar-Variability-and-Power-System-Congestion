
%% SOLAR GSP OPF PROJECT
% Step 1 - IEEE 14-Bus Baseline Power Flow

clc;
clear;
close all;

%% PROJECT FOLDERS
scriptFolder = fileparts(mfilename('fullpath'));
if isempty(scriptFolder)
    scriptFolder = pwd;
end

projectFolder = fileparts(scriptFolder);
resultsFolder = fullfile(scriptFolder, '02_Results');
figuresFolder = fullfile(projectFolder, '03_Figures');

if ~isfolder(resultsFolder), mkdir(resultsFolder); end
if ~isfolder(figuresFolder), mkdir(figuresFolder); end

%% LOAD IEEE 14-BUS SYSTEM
mpc = loadcase('case14');

%% RUN AC POWER FLOW
results = runpf(mpc);

if ~results.success
    error('Baseline AC power flow did not converge.');
end

%% EXTRACT BUS VOLTAGE MAGNITUDES
V = results.bus(:, 8);

disp('Bus Voltage Magnitudes:');
disp(V);

%% DISPLAY BASELINE SYSTEM RESULTS
totalGeneration = sum(results.gen(:, 2));
totalLoad = sum(results.bus(:, 3));
activeLosses = totalGeneration - totalLoad;

fprintf('\nBASELINE AC POWER FLOW RESULTS\n');
fprintf('Total generation: %.4f MW\n', totalGeneration);
fprintf('Total load: %.4f MW\n', totalLoad);
fprintf('Active power losses: %.4f MW\n', activeLosses);
fprintf('Minimum voltage: %.4f p.u.\n', min(V));
fprintf('Maximum voltage: %.4f p.u.\n', max(V));

%% PLOT IEEE 14-BUS VOLTAGE PROFILE
figure('Name', 'Step 1 - Baseline Voltage Profile');

plot(1:14, V, '-o', 'LineWidth', 1.5);

xlabel('Bus Number');
ylabel('Voltage Magnitude (p.u.)');
title('IEEE 14-Bus Baseline Voltage Profile');

grid on;

%% SAVE RESULTS
BusVoltageResults = table(results.bus(:, 1), V, ...
    'VariableNames', {'Bus', 'Voltage_pu'});

writetable(BusVoltageResults, ...
    fullfile(resultsFolder, 'step1_baseline_bus_voltages.csv'));

save(fullfile(resultsFolder, ...
    'step1_baseline_power_flow_results.mat'), ...
    'mpc', 'results', 'V', 'BusVoltageResults', ...
    'totalGeneration', 'totalLoad', 'activeLosses');

saveas(gcf, fullfile(figuresFolder, ...
    'Step1_IEEE14_Bus_Voltage_Profile.png'));

savefig(gcf, fullfile(figuresFolder, ...
    'Step1_IEEE14_Bus_Voltage_Profile.fig'));

fprintf('\nSTEP 1 COMPLETED SUCCESSFULLY.\n');
fprintf('Results saved in: %s\n', resultsFolder);
fprintf('Figures saved in: %s\n', figuresFolder);
