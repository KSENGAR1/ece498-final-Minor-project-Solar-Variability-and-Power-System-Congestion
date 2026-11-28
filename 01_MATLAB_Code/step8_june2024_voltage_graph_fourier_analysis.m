%% STEP 8: JUNE 2024 VOLTAGE GRAPH FOURIER TRANSFORM ANALYSIS
%
% Project: Graph-Signal-Based Analysis of Solar Variability
% Network: IEEE 14-Bus
% Solar connection: Bus 14
% Dataset: NASA POWER, June 2024
%
% Objectives:
% 1. Construct the IEEE 14-bus graph Laplacian.
% 2. Calculate eigenvalues and eigenvectors.
% 3. Apply Graph Fourier Transform to voltage deviations.
% 4. Analyse graph spectral energy distribution.
% 5. Calculate graph signal smoothness.
% 6. Validate Parseval's theorem and smoothness.
%
% Input: Final updated Step 7 results.
% No power-flow simulations are repeated.
%
% IMPORTANT:
% This version uses the final voltage-controlled Step 6 and Step 7
% results. All spectral results are recalculated.

clc;
clear;
close all;

%% 1. PROJECT PATHS

scriptFolder = fileparts(mfilename('fullpath'));

if isempty(scriptFolder)
    scriptFolder = pwd;
end

resultFolder = fullfile(scriptFolder, '02_Results');

if ~exist(resultFolder, 'dir')
    mkdir(resultFolder);
end

step7File = fullfile(resultFolder, ...
    'step7_june2024_voltage_graph_signal_results.mat');

if ~isfile(step7File)
    error('Final Step 7 result file not found: %s', step7File);
end

%% 2. LOAD STEP 7 RESULTS

S = load(step7File);

requiredFields = { ...
    'calculatedDeltaV', ...
    'pvPower', ...
    'time'};

for k = 1:numel(requiredFields)

    if ~isfield(S, requiredFields{k})

        error('Missing Step 7 variable: %s', ...
            requiredFields{k});

    end

end

deltaV = S.calculatedDeltaV;

pvPower = S.pvPower(:);

time = S.time(:);

[nBus, nHours] = size(deltaV);

%% 3. VALIDATE INPUT DATA

if nBus ~= 14
    error('Expected 14 buses, received %d.', nBus);
end

if nHours ~= 421
    error('Expected 421 solar-active hours, received %d.', nHours);
end

if numel(pvPower) ~= nHours || numel(time) ~= nHours
    error('Input dimensions do not match.');
end

if any(~isfinite(deltaV(:))) || ...
        any(~isfinite(pvPower)) || any(pvPower <= 0)

    error('Input data contains invalid values.');

end

if isdatetime(time)

    if any(diff(time) <= seconds(0))
        error('Timestamps are not in chronological order.');
    end

end

fprintf('\n========================================\n');
fprintf(' STEP 7 RESULTS LOADED SUCCESSFULLY\n');
fprintf('========================================\n');

fprintf('Number of buses: %d\n', nBus);

fprintf('Solar-active hours: %d\n', nHours);

fprintf('Maximum absolute voltage deviation: %.6f p.u.\n', ...
    max(abs(deltaV(:))));

%% 4. LOAD IEEE 14-BUS NETWORK

try

    mpc = loadcase('case14');

catch

    error(['MATPOWER case14 could not be loaded. ', ...
        'Check that MATPOWER is installed and added to MATLAB path.']);

end

if size(mpc.bus, 1) ~= nBus
    error('Network bus count does not match Step 7 results.');
end

% Confirm that bus ordering matches the voltage signal.

if ~isequal(mpc.bus(:,1), (1:nBus)')

    error(['Unexpected bus ordering in case14. ', ...
        'Check bus ordering before continuing.']);

end

%% 5. CONSTRUCT UNDIRECTED NETWORK ADJACENCY MATRIX

% MATPOWER branch columns:
% Column 1: From bus
% Column 2: To bus
% Column 11: Branch status

branchData = mpc.branch;

activeBranches = branchData(:,11) > 0;

fromBus = branchData(activeBranches,1);

toBus = branchData(activeBranches,2);

% Construct an unweighted adjacency matrix.

A = sparse(fromBus, toBus, 1, nBus, nBus);

% Make the graph undirected.

A = max(A, A');

% Remove self-connections.

A(1:nBus+1:end) = 0;

A = full(A);

numberOfEdges = nnz(triu(A));

%% 6. CONSTRUCT DEGREE MATRIX AND GRAPH LAPLACIAN

degreeVector = sum(A, 2);

D = diag(degreeVector);

L = D - A;

% Check graph connectivity.

graphComponents = conncomp(graph(A));

numberOfComponents = max(graphComponents);

if numberOfComponents ~= 1
    error('IEEE 14-bus graph is not connected.');
end

fprintf('\nGRAPH CONSTRUCTION COMPLETED\n');

fprintf('Number of nodes: %d\n', nBus);

fprintf('Number of edges: %d\n', numberOfEdges);

fprintf('Number of connected components: %d\n', ...
    numberOfComponents);

%% 7. EIGENVALUE DECOMPOSITION

% Symmetric graph Laplacian eigenvalue decomposition.

[U, Lambda] = eig(L);

[eigenvalues, order] = sort(diag(Lambda), 'ascend');

U = U(:,order);

% Remove very small numerical eigenvalues.

eigenvalues(abs(eigenvalues) < 1e-10) = 0;

% Check orthonormality of eigenvectors.

orthogonalityError = norm(U' * U - eye(nBus), 'fro');

% Check eigenvalue decomposition.

decompositionError = norm( ...
    L * U - U * diag(eigenvalues), 'fro');

zeroModeCount = sum(eigenvalues == 0);

fprintf('\nGRAPH SPECTRAL ANALYSIS\n');

fprintf('Number of graph modes: %d\n', nBus);

fprintf('Number of zero eigenvalues: %d\n', zeroModeCount);

fprintf('Smallest eigenvalue: %.12f\n', eigenvalues(1));

fprintf('Largest eigenvalue: %.6f\n', eigenvalues(end));

fprintf('Eigenvector orthogonality error: %.3e\n', ...
    orthogonalityError);

fprintf('Eigenvalue decomposition error: %.3e\n', ...
    decompositionError);

if zeroModeCount ~= 1
    error('Expected exactly one zero eigenvalue for the connected graph.');
end

if orthogonalityError > 1e-9
    error('Eigenvector orthogonality validation failed.');
end

if decompositionError > 1e-9
    error('Eigenvalue decomposition validation failed.');
end

%% 8. APPLY GRAPH FOURIER TRANSFORM

% Voltage deviation is the graph signal.
%
% X = U' * deltaV
%
% U: Graph Laplacian eigenvectors
% deltaV: Bus voltage deviations
% X: Graph Fourier coefficients

gftCoefficients = U' * deltaV;

if any(~isfinite(gftCoefficients(:)))
    error('Invalid Graph Fourier Transform coefficients.');
end

fprintf('\nGRAPH FOURIER TRANSFORM COMPLETED\n');

%% 9. CALCULATE SPECTRAL ENERGY

% Energy in each graph mode across all solar-active hours.

modeEnergy = sum(abs(gftCoefficients).^2, 2);

totalSignalEnergy = sum(deltaV(:).^2);

if totalSignalEnergy <= eps
    error('Total voltage deviation energy is zero.');
end

energyPercentage = ...
    (modeEnergy ./ totalSignalEnergy) .* 100;

cumulativeEnergyPercentage = cumsum(energyPercentage);

% Average energy in each mode per solar-active hour.

meanSpectralEnergy = modeEnergy ./ nHours;

% Spectral energy table.

Mode = (1:nBus)';

SpectralResults = table( ...
    Mode, ...
    eigenvalues, ...
    modeEnergy, ...
    meanSpectralEnergy, ...
    energyPercentage, ...
    cumulativeEnergyPercentage, ...
    'VariableNames', { ...
    'Mode', ...
    'Eigenvalue', ...
    'TotalSpectralEnergy', ...
    'MeanSpectralEnergy', ...
    'EnergyPercentage', ...
    'CumulativeEnergyPercentage'});

disp(' ');

disp('GRAPH SPECTRAL ENERGY DISTRIBUTION');

disp(SpectralResults);

%% 10. IDENTIFY DOMINANT GRAPH MODES

[sortedEnergy, sortedIndices] = sort( ...
    energyPercentage, 'descend');

topModeCount = min(5, nBus);

topModes = sortedIndices(1:topModeCount);

TopModes = table( ...
    topModes, ...
    eigenvalues(topModes), ...
    sortedEnergy(1:topModeCount), ...
    'VariableNames', { ...
    'GraphMode', ...
    'Eigenvalue', ...
    'EnergyPercentage'});

disp(' ');

disp('FIVE DOMINANT GRAPH MODES');

disp(TopModes);

%% 11. CALCULATE GRAPH SIGNAL SMOOTHNESS

% Graph smoothness:
%
% S(x) = x' * L * x
%
% This measures voltage differences across connected buses,
% weighted by the graph adjacency.

graphSmoothness = zeros(1, nHours);

spectralSmoothness = zeros(1, nHours);

for h = 1:nHours

    x = deltaV(:,h);

    graphSmoothness(h) = x' * L * x;

    spectralSmoothness(h) = ...
        sum(eigenvalues .* abs(gftCoefficients(:,h)).^2);

end

smoothnessError = max(abs( ...
    graphSmoothness - spectralSmoothness));

meanGraphSmoothness = mean(graphSmoothness);

maximumGraphSmoothness = max(graphSmoothness);

minimumGraphSmoothness = min(graphSmoothness);

fprintf('\nGRAPH SIGNAL SMOOTHNESS\n');

fprintf('Mean graph smoothness: %.10f\n', ...
    meanGraphSmoothness);

fprintf('Maximum graph smoothness: %.10f\n', ...
    maximumGraphSmoothness);

fprintf('Minimum graph smoothness: %.10f\n', ...
    minimumGraphSmoothness);

%% 12. VALIDATE PARSEVAL'S THEOREM

% For an orthonormal graph Fourier basis:
%
% ||x||^2 = ||U' * x||^2

signalEnergy = sum(deltaV.^2, 1);

transformedEnergy = sum(abs(gftCoefficients).^2, 1);

parsevalError = max(abs( ...
    signalEnergy - transformedEnergy));

fprintf('\nPARSEVAL VALIDATION\n');

fprintf('Maximum Parseval error: %.12e\n', ...
    parsevalError);

fprintf('Maximum smoothness validation error: %.12e\n', ...
    smoothnessError);

if parsevalError > 1e-9
    error('Parseval validation failed.');
end

if smoothnessError > 1e-9
    error('Graph smoothness validation failed.');
end

fprintf('All mathematical validations passed.\n');

%% 13. CALCULATE LOW-FREQUENCY AND HIGH-FREQUENCY ENERGY

% Use the median positive eigenvalue as a descriptive
% division between lower and higher graph frequencies.

positiveEigenvalues = eigenvalues(eigenvalues > 1e-10);

if isempty(positiveEigenvalues)
    error('No positive graph eigenvalues found.');
end

frequencyThreshold = median(positiveEigenvalues);

lowFrequencyModes = eigenvalues <= frequencyThreshold;

highFrequencyModes = eigenvalues > frequencyThreshold;

lowFrequencyEnergyPercentage = ...
    sum(energyPercentage(lowFrequencyModes));

highFrequencyEnergyPercentage = ...
    sum(energyPercentage(highFrequencyModes));

fprintf('\nLOW AND HIGH GRAPH-FREQUENCY ENERGY\n');

fprintf('Frequency threshold: %.6f\n', frequencyThreshold);

fprintf('Lower-frequency energy: %.4f %%\n', ...
    lowFrequencyEnergyPercentage);

fprintf('Higher-frequency energy: %.4f %%\n', ...
    highFrequencyEnergyPercentage);

%% 14. PLOT GRAPH SPECTRAL ENERGY

figure('Name', 'Graph Spectral Energy');

bar(1:nBus, energyPercentage);

xlabel('Graph Fourier mode');

ylabel('Spectral energy (%)');

title('Graph Spectral Energy of Solar-Induced Voltage Deviations');

xticks(1:nBus);

grid on;

%% 15. PLOT CUMULATIVE SPECTRAL ENERGY

figure('Name', 'Cumulative Graph Spectral Energy');

plot(1:nBus, cumulativeEnergyPercentage, ...
    '-o', 'LineWidth', 1.5);

xlabel('Graph Fourier mode');

ylabel('Cumulative spectral energy (%)');

title('Cumulative Graph Spectral Energy');

xticks(1:nBus);

ylim([0 105]);

grid on;

%% 16. PLOT GRAPH FOURIER COEFFICIENT HEATMAP

figure('Name', 'Graph Fourier Coefficient Heatmap');

imagesc(1:nHours, 1:nBus, gftCoefficients);

set(gca, 'YDir', 'normal');

colorbar;

xlabel('Solar-active hour index');

ylabel('Graph Fourier mode');

title('Graph Fourier Coefficients of Voltage Deviations');

yticks(1:nBus);

tickPositions = unique(round(linspace(1, nHours, 8)));

xticks(tickPositions);

if isdatetime(time)

    xticklabels(string(time(tickPositions), ...
        'dd-MMM HH:mm'));

end

xtickangle(30);

grid on;

%% 17. PLOT GRAPH SMOOTHNESS OVER TIME

figure('Name', 'Graph Signal Smoothness');

if isdatetime(time)

    plot(time, graphSmoothness, 'LineWidth', 1.3);

    xlabel('Date and time');

else

    plot(1:nHours, graphSmoothness, 'LineWidth', 1.3);

    xlabel('Solar-active hour index');

end

ylabel('Graph signal smoothness');

title('Graph Smoothness of Solar-Induced Voltage Deviations');

grid on;

%% 18. PLOT SOLAR GENERATION VS GRAPH SMOOTHNESS

figure('Name', 'Solar Power vs Graph Smoothness');

scatter(pvPower, graphSmoothness, 35, 'filled');

xlabel('Solar generation (MW)');

ylabel('Graph signal smoothness');

title('Solar Generation vs Voltage Graph Smoothness');

grid on;

%% 19. SAVE RESULTS

resultMAT = fullfile(resultFolder, ...
    'step8_june2024_voltage_graph_fourier_results.mat');

save(resultMAT, ...
    'A', ...
    'D', ...
    'L', ...
    'U', ...
    'eigenvalues', ...
    'zeroModeCount', ...
    'gftCoefficients', ...
    'modeEnergy', ...
    'totalSignalEnergy', ...
    'energyPercentage', ...
    'cumulativeEnergyPercentage', ...
    'meanSpectralEnergy', ...
    'graphSmoothness', ...
    'spectralSmoothness', ...
    'meanGraphSmoothness', ...
    'maximumGraphSmoothness', ...
    'minimumGraphSmoothness', ...
    'parsevalError', ...
    'smoothnessError', ...
    'orthogonalityError', ...
    'decompositionError', ...
    'SpectralResults', ...
    'TopModes', ...
    'topModes', ...
    'lowFrequencyEnergyPercentage', ...
    'highFrequencyEnergyPercentage', ...
    'frequencyThreshold', ...
    'deltaV', ...
    'pvPower', ...
    'time');

writetable(SpectralResults, ...
    fullfile(resultFolder, ...
    'step8_june2024_voltage_spectral_energy.csv'));

writetable(TopModes, ...
    fullfile(resultFolder, ...
    'step8_june2024_dominant_graph_modes.csv'));

%% 20. SAVE FIGURES

figureFiles = { ...
    'step8_graph_spectral_energy', ...
    'step8_cumulative_spectral_energy', ...
    'step8_gft_coefficient_heatmap', ...
    'step8_graph_signal_smoothness', ...
    'step8_solar_vs_graph_smoothness'};

for k = 1:numel(figureFiles)

    fig = figure(k);

    savefig(fig, fullfile(resultFolder, ...
        [figureFiles{k}, '.fig']));

    exportgraphics(fig, fullfile(resultFolder, ...
        [figureFiles{k}, '.png']), ...
        'Resolution', 300);

end

%% 21. FINAL SUMMARY

fprintf('\n');

fprintf('========================================\n');

fprintf(' JUNE 2024 STEP 8 FINAL SUMMARY\n');

fprintf('========================================\n');

fprintf('Network: IEEE 14-bus\n');

fprintf('Number of nodes: %d\n', nBus);

fprintf('Number of edges: %d\n', numberOfEdges);

fprintf('Solar-active observations: %d\n', nHours);

fprintf('Zero eigenvalue modes: %d\n', zeroModeCount);

fprintf('Total voltage signal energy: %.10f\n', ...
    totalSignalEnergy);

fprintf('Mean graph smoothness: %.10f\n', ...
    meanGraphSmoothness);

fprintf('Lower-frequency energy: %.4f %%\n', ...
    lowFrequencyEnergyPercentage);

fprintf('Higher-frequency energy: %.4f %%\n', ...
    highFrequencyEnergyPercentage);

fprintf('Parseval error: %.12e\n', parsevalError);

fprintf('Smoothness validation error: %.12e\n', ...
    smoothnessError);

fprintf('Orthogonality error: %.12e\n', ...
    orthogonalityError);

fprintf('Decomposition error: %.12e\n', ...
    decompositionError);

fprintf('\nFIVE DOMINANT GRAPH MODES\n');

disp(TopModes);

fprintf('\nRESULT FILES\n');

fprintf('%s\n', resultMAT);

fprintf('%s\n', fullfile(resultFolder, ...
    'step8_june2024_voltage_spectral_energy.csv'));

fprintf('%s\n', fullfile(resultFolder, ...
    'step8_june2024_dominant_graph_modes.csv'));

fprintf('\nSTEP 8 COMPLETED SUCCESSFULLY.\n');

fprintf('========================================\n');