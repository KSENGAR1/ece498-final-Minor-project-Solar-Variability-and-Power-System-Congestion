
%% STEP 4: GRAPH FOURIER TRANSFORM AND GRAPH SIGNAL ANALYSIS
% Project: Graph-Signal-Based Analysis of Solar Variability
% Test System: IEEE 14-Bus
% Graph: Undirected, unweighted network
% Graph Signal: Baseline bus voltage magnitudes

clc;
clear;
close all;

%% 1. PROJECT DIRECTORY
scriptFolder = fileparts(mfilename('fullpath'));

if isempty(scriptFolder)
    scriptFolder = pwd;
end

projectDir = fileparts(scriptFolder);

resultsDir = fullfile(scriptFolder, '02_Results');
figuresDir = fullfile(projectDir, '03_Figures');

if ~isfolder(resultsDir)
    mkdir(resultsDir);
end

if ~isfolder(figuresDir)
    mkdir(figuresDir);
end

%% 2. LOAD IEEE 14-BUS SYSTEM
mpc = loadcase('case14');

results = runpf(mpc);

if ~results.success
    error('Baseline power flow did not converge.');
end

N = size(mpc.bus, 1);

fprintf('Number of buses: %d\n', N);

%% 3. CONSTRUCT ADJACENCY MATRIX
A = zeros(N, N);

for k = 1:size(mpc.branch, 1)

    from = mpc.branch(k, 1);
    to = mpc.branch(k, 2);

    A(from, to) = 1;
    A(to, from) = 1;

end

%% 4. DEGREE MATRIX AND GRAPH LAPLACIAN
D = diag(sum(A, 2));

L = D - A;

fprintf('\nGraph Laplacian:\n');
disp(L);

%% 5. EIGENVALUE DECOMPOSITION
[U, E] = eig(L);

eigenvalues = diag(E);

[eigenvalues, index] = sort(eigenvalues);

U = U(:, index);

Lambda = diag(eigenvalues);

fprintf('\nGraph Laplacian Eigenvalues:\n');
disp(eigenvalues);

%% 6. DEFINE GRAPH SIGNAL: BUS VOLTAGE MAGNITUDES
busNumbers = results.bus(:, 1);

voltageSignal = results.bus(:, 8);

x = voltageSignal;

fprintf('\nBaseline Bus Voltage Magnitudes:\n');

disp(table(busNumbers, x, ...
    'VariableNames', {'Bus', 'Voltage_pu'}));

%% 7. CALCULATE GRAPH FOURIER TRANSFORM
% GFT = U' * x

gftCoefficients = U' * x;

fprintf('\nGraph Fourier Transform Coefficients:\n');

disp(gftCoefficients);

%% 8. CALCULATE GRAPH SPECTRAL ENERGY
spectralEnergy = abs(gftCoefficients).^2;

totalEnergy = sum(spectralEnergy);

fprintf('\nTotal Graph Spectral Energy: %.8f\n', ...
    totalEnergy);

%% 9. PLOT GRAPH LAPLACIAN EIGENVALUES
figure(1);

stem(1:N, eigenvalues, 'filled', 'LineWidth', 1.3);

xlabel('Eigenvalue Index');
ylabel('Eigenvalue');
title('Eigenvalues of IEEE 14-Bus Graph Laplacian');

grid on;

saveas(gcf, fullfile(figuresDir, ...
    'Step4_Graph_Laplacian_Eigenvalues.png'));

savefig(gcf, fullfile(figuresDir, ...
    'Step4_Graph_Laplacian_Eigenvalues.fig'));

%% 10. PLOT BASELINE VOLTAGE GRAPH SIGNAL
figure(2);

plot(busNumbers, x, '-o', 'LineWidth', 1.5, ...
    'MarkerSize', 6);

xlabel('Bus Number');
ylabel('Voltage Magnitude (p.u.)');
title('Baseline Voltage Graph Signal - IEEE 14 Bus');

grid on;
xticks(busNumbers);

saveas(gcf, fullfile(figuresDir, ...
    'Step4_Baseline_Voltage_Graph_Signal.png'));

savefig(gcf, fullfile(figuresDir, ...
    'Step4_Baseline_Voltage_Graph_Signal.fig'));

%% 11. PLOT GRAPH FOURIER TRANSFORM COEFFICIENTS
figure(3);

stem(1:N, gftCoefficients, 'filled', 'LineWidth', 1.3);

xlabel('Graph Frequency Index');
ylabel('GFT Coefficient');
title('Graph Fourier Transform of Bus Voltage Signal');

grid on;

saveas(gcf, fullfile(figuresDir, ...
    'Step4_GFT_Voltage_Coefficients.png'));

savefig(gcf, fullfile(figuresDir, ...
    'Step4_GFT_Voltage_Coefficients.fig'));

%% 12. PLOT GRAPH SPECTRAL ENERGY
figure(4);

stem(1:N, spectralEnergy, 'filled', 'LineWidth', 1.3);

xlabel('Graph Frequency Index');
ylabel('Spectral Energy');
title('Graph Spectral Energy Distribution');

grid on;

saveas(gcf, fullfile(figuresDir, ...
    'Step4_Graph_Spectral_Energy.png'));

savefig(gcf, fullfile(figuresDir, ...
    'Step4_Graph_Spectral_Energy.fig'));

%% 13. SAVE RESULTS
gftResults = table((1:N)', eigenvalues, ...
    gftCoefficients, spectralEnergy, ...
    'VariableNames', {'Frequency_Index', 'Eigenvalue', ...
    'GFT_Coefficient', 'Spectral_Energy'});

writetable(gftResults, fullfile(resultsDir, ...
    'Step4_GFT_Results.csv'));

save(fullfile(resultsDir, ...
    'step4_graph_fourier_workspace.mat'), ...
    'mpc', 'results', 'A', 'D', 'L', 'U', 'Lambda', ...
    'eigenvalues', 'busNumbers', 'voltageSignal', 'x', ...
    'gftCoefficients', 'spectralEnergy', 'totalEnergy', ...
    'gftResults');

%% 14. COMPLETION MESSAGE
fprintf('\n====================================\n');
fprintf('STEP 4 COMPLETED SUCCESSFULLY\n');
fprintf('====================================\n');

fprintf('Graph nodes: %d\n', N);
fprintf('Graph edges: %d\n', nnz(A) / 2);
fprintf('Total spectral energy: %.8f\n', totalEnergy);

disp('GFT results saved in 02_Results.');
disp('Four graphs saved in 03_Figures.');
