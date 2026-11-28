
%% STEP 2 - GRAPH CONSTRUCTION
% Graph representation of the IEEE 14-bus power system
% Buses are nodes and transmission lines are edges.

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

%% NUMBER OF BUSES
N = size(mpc.bus, 1);

fprintf('Number of buses: %d\n', N);

%% CREATE ADJACENCY MATRIX
A = zeros(N, N);

for k = 1:size(mpc.branch, 1)

    from = mpc.branch(k, 1);
    to = mpc.branch(k, 2);

    A(from, to) = 1;
    A(to, from) = 1;

end

%% CREATE DEGREE MATRIX
D = diag(sum(A, 2));

%% CREATE GRAPH LAPLACIAN
L = D - A;

%% DISPLAY GRAPH MATRICES
disp('Adjacency Matrix A:');
disp(A);

disp('Degree Matrix D:');
disp(D);

disp('Graph Laplacian L:');
disp(L);

%% CREATE GRAPH
G = graph(A);

%% GRAPH PROPERTIES
row_sums = sum(L, 2);
num_edges = sum(A(:)) / 2;
degree_sequence = diag(D);
num_components = max(conncomp(G));

fprintf('\nGRAPH PROPERTIES\n');
fprintf('Number of nodes: %d\n', N);
fprintf('Number of edges: %d\n', num_edges);
fprintf('Connected components: %d\n', num_components);

disp('Laplacian row sums:');
disp(row_sums);

disp('Degree sequence:');
disp(degree_sequence);

%% PLOT IEEE 14-BUS GRAPH
figure('Name', 'Step 2 - IEEE 14-Bus Graph');

plot(G, 'NodeLabel', 1:N);

title('IEEE 14-Bus Power System Graph');
grid on;

%% SAVE GRAPH RESULTS
GraphProperties = table((1:N)', degree_sequence, ...
    'VariableNames', {'Bus', 'Degree'});

writetable(GraphProperties, ...
    fullfile(resultsFolder, 'step2_graph_properties.csv'));

save(fullfile(resultsFolder, ...
    'step2_graph_construction_results.mat'), ...
    'A', 'D', 'L', 'G', 'N', 'num_edges', ...
    'degree_sequence', 'num_components', ...
    'GraphProperties', 'row_sums');

saveas(gcf, fullfile(figuresFolder, ...
    'Step2_IEEE14_Bus_Graph.png'));

savefig(gcf, fullfile(figuresFolder, ...
    'Step2_IEEE14_Bus_Graph.fig'));

fprintf('\nSTEP 2 COMPLETED SUCCESSFULLY.\n');
fprintf('Results saved in: %s\n', resultsFolder);
fprintf('Figures saved in: %s\n', figuresFolder);
