
%% STEP 3: REAL NASA POWER SOLAR DATA
% Project: Graph-Signal-Based Analysis of Solar Variability
% Location: Shiv Nadar University, Dadri
% Period: 01 June 2024 - 30 June 2024
% Data source: NASA POWER Hourly API
% Solar parameter: ALLSKY_SFC_SW_DWN

clc;
clear;
close all;

%% 1. PROJECT FOLDERS

scriptFolder = fileparts(mfilename('fullpath'));
projectRoot = fileparts(scriptFolder);

dataFolder = fullfile(projectRoot, '04_Data');
rawFolder = fullfile(dataFolder, 'Raw_NASA');
processedFolder = fullfile(dataFolder, 'Processed');

resultsFolder = fullfile(scriptFolder, '02_Results');

if ~exist(rawFolder, 'dir')
    mkdir(rawFolder);
end

if ~exist(processedFolder, 'dir')
    mkdir(processedFolder);
end

if ~exist(resultsFolder, 'dir')
    mkdir(resultsFolder);
end

%% 2. LOCATION AND DATE

latitude = 28.52622;
longitude = 77.57449;

startDate = '20240601';
endDate = '20240630';

%% 3. SOLAR PLANT PARAMETERS

ratedCapacityMW = 50;
performanceRatio = 0.80;

%% 4. DOWNLOAD NASA POWER DATA

baseURL = ...
    'https://power.larc.nasa.gov/api/temporal/hourly/point';

url = sprintf([ ...
    '%s?parameters=ALLSKY_SFC_SW_DWN' ...
    '&community=RE' ...
    '&longitude=%.5f' ...
    '&latitude=%.5f' ...
    '&start=%s' ...
    '&end=%s' ...
    '&format=JSON' ...
    '&time-standard=LST'], ...
    baseURL, longitude, latitude, startDate, endDate);

options = weboptions('Timeout', 120);

fprintf('\nDownloading NASA POWER hourly data...\n');

response = webread(url, options);

%% 5. SAVE ORIGINAL NASA RESPONSE

rawJSONFile = fullfile(rawFolder, ...
    'NASA_POWER_SNU_June2024_raw.json');

fid = fopen(rawJSONFile, 'w');

if fid == -1
    error('Unable to create NASA raw JSON file.');
end

fwrite(fid, jsonencode(response), 'char');
fclose(fid);

%% 6. EXTRACT SOLAR IRRADIANCE

parameterName = 'ALLSKY_SFC_SW_DWN';

if ~isfield(response.properties.parameter, parameterName)
    error('NASA solar irradiance parameter not found.');
end

ghiData = response.properties.parameter.(parameterName);

originalKeys = fieldnames(ghiData);

% MATLAB may add an x prefix to JSON keys beginning with numbers.
% Remove that prefix for timestamp interpretation.

timeKeys = originalKeys;

for k = 1:numel(originalKeys)

    key = originalKeys{k};

    if numel(key) == 11 && ...
            key(1) == 'x' && ...
            all(isstrprop(key(2:end), 'digit'))

        timeKeys{k} = key(2:end);

    end
end

% Sort timestamps chronologically.

[timeKeys, sortIndex] = sort(timeKeys);

originalKeys = originalKeys(sortIndex);

numberOfHours = numel(timeKeys);

if numberOfHours ~= 720
    error('Expected 720 hourly records, but received %d.', ...
        numberOfHours);
end

% Convert timestamp strings into MATLAB datetime.

time = datetime(timeKeys, ...
    'InputFormat', 'yyyyMMddHH', ...
    'Format', 'dd-MMM-yyyy HH:mm');

% Extract irradiance in the same chronological order.

GHI_Wm2 = nan(numberOfHours, 1);

for k = 1:numberOfHours

    GHI_Wm2(k) = ghiData.(originalKeys{k});

end


%% 7. VERIFY NASA UNITS

units = response.parameters.(parameterName).units;

fprintf('\nNASA parameter: %s\n', parameterName);
fprintf('NASA reported units: %s\n', units);

normalizedUnits = lower(strrep(units, ' ', ''));

if ~ismember(normalizedUnits, {'wh/m^2', 'wh/m2'})
    error('Unexpected NASA irradiance units: %s', units);
end


%% 8. HANDLE MISSING VALUES

% NASA POWER missing data flag.

GHI_Wm2(GHI_Wm2 == -999) = NaN;

validMask = ~isnan(GHI_Wm2);

if any(~validMask)

    warning('%d missing irradiance records found.', ...
        sum(~validMask));

end

if ~any(validMask)
    error('No valid NASA irradiance observations available.');
end

%% 9. CALCULATE SOLAR PV GENERATION

% Assumption:
% PV output = Rated capacity x (GHI / 1000) x Performance ratio
%
% GHI is hourly average irradiance in W/m^2.
% Plant capacity = 50 MW.
% Performance ratio = 0.80.

pvPower = ratedCapacityMW .* ...
    (GHI_Wm2 ./ 1000) .* performanceRatio;

% Preserve missing observations.

pvPower(~validMask) = NaN;

% Prevent negative output.

pvPower(pvPower < 0) = 0;

%% 10. CREATE COMPLETE HOURLY DATASET

fullTable = table( ...
    time, GHI_Wm2, pvPower, ...
    'VariableNames', ...
    {'Time_LST', 'GHI_Wm2', 'PV_Power_MW'});

rawCSVFile = fullfile(rawFolder, ...
    'NASA_POWER_SNU_June2024_720hours.csv');

writetable(fullTable, rawCSVFile);

%% 11. EXCLUDE ZERO-GENERATION HOURS

% Only positive-generation hours are retained for
% subsequent solar power-flow simulations.

activeMask = validMask & pvPower > 0;

activeTable = fullTable(activeMask, :);

processedCSVFile = fullfile(processedFolder, ...
    'Solar_PV_SNU_June2024_active_hours.csv');

writetable(activeTable, processedCSVFile);


%% 12. SAVE VARIABLES FOR FUTURE MATLAB ANALYSIS

% Keep complete dataset variables separate from active-hour variables.

activeTime = activeTable.Time_LST;
activePVPower = activeTable.PV_Power_MW;
activeGHI = activeTable.GHI_Wm2;

save(fullfile(resultsFolder, ...
    'step3_real_solar_data_results.mat'), ...
    'activeTime', 'activePVPower', 'activeGHI', ...
    'ratedCapacityMW', 'performanceRatio', ...
    'latitude', 'longitude', 'units');



%% 13. VALIDATION SUMMARY

zeroGenerationHours = sum( ...
    validMask & fullTable.PV_Power_MW == 0);

activeGenerationHours = height(activeTable);

fprintf('\n');
fprintf('========================================\n');
fprintf('       STEP 3: DATA SUMMARY\n');
fprintf('========================================\n');

fprintf('Location: Shiv Nadar University, Dadri\n');

fprintf('Period: 01 June 2024 - 30 June 2024\n');

fprintf('Total hourly observations: %d\n', numberOfHours);

fprintf('Valid observations: %d\n', sum(validMask));

fprintf('Missing observations: %d\n', sum(~validMask));

fprintf('Positive solar generation hours: %d\n', ...
    activeGenerationHours);

fprintf('Zero-generation hours: %d\n', ...
    zeroGenerationHours);

fprintf('Maximum irradiance: %.2f Wh/m^2\n', ...
    max(fullTable.GHI_Wm2, [], 'omitnan'));

fprintf('Maximum PV generation: %.2f MW\n', ...
    max(fullTable.PV_Power_MW, [], 'omitnan'));

fprintf('Average PV generation during active hours: %.2f MW\n', ...
    mean(activeTable.PV_Power_MW, 'omitnan'));

fprintf('\nNASA units: %s\n', units);

fprintf('\nRaw JSON saved:\n%s\n', rawJSONFile);

fprintf('\nComplete hourly CSV saved:\n%s\n', rawCSVFile);

fprintf('\nActive solar CSV saved:\n%s\n', processedCSVFile);

fprintf('\nSTEP 3 COMPLETED SUCCESSFULLY.\n');

fprintf('========================================\n');
