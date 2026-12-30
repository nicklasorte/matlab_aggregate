%INIT_UNION_STARTER_REV1 Run the aggregate and single entry from one Excel workbook, and join the two zones.
%   1. Put this file and your Excel workbook in one folder. Put the tower
%      file that the workbook names in the same folder.
%   2. Set the inputs below. As they are, it runs a small made-up example.
%   3. Press Run.
%
%   It downloads start_aggregate_rev1.m from GitHub, and that function
%   downloads the rest of the code and the terrain tiles, checks the workbook,
%   and runs both pipelines:
%      Aggregate      the boundary of the towers that turn off, so that the
%                     total of the towers stays under the limit
%      Single entry   the boundary of the places where one tower by itself is
%                     over the limit
%      Union          the two joined, for each receiver
%   The results are in this folder, and in the variable result:
%      runs\Rev<rev_number>\union\kml            KML files: one zone for each location, by name
%      runs\Rev<rev_number>\union\part4_phase1   the people and the PEA tables
%      runs\Rev<rev_number>                      the aggregate alone
%      runs\single_entry\Rev<rev_number>         single entry alone
%   The total time is printed at the end.
%
%   Your own workbook needs these inputs on the Run sheet: run_mode is both,
%   and tx_height_m, grid_spacing, and single_reliability aren't blank. For
%   handsets, set tx_source to ue_grid, and use another rev_number.
%
%   Needs MATLAB R2025b, Mapping Toolbox, and Statistics and Machine Learning
%   Toolbox. No GitHub account and no Git are needed.
%
%   DRAFT//PRE-DECISIONAL.

clear;
clc;
close all force;
format shortG
top_start_clock=datetime('now');
disp(strcat('Start Time:',string(top_start_clock)))
folder1=fileparts(mfilename('fullpath'));   %%%%%%%%The folder that holds this file
cd(folder1)
addpath(folder1)

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Inputs
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
excel_file='example.xlsx';   %%%%%%%%The Excel workbook with every study input, in this folder
rev_number=1;                %%%%%%%%The results go in runs\Rev<rev_number>. Use a new number for a new workbook. It also sets the random draws
union_reliability=50;        %%%%%%%%The ITM time percentage of the single-entry zones. It has to be in single_reliability of the workbook
check_only=false;            %%%%%%%%true: check the workbook, print the job, and stop
workers=0;                   %%%%%%%%Parallel workers. 0 for none. More than 0 needs Parallel Computing Toolbox
terrain_folder=fullfile(folder1,'terrain');   %%%%%%%%The terrain tiles are downloaded here

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Download the function
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
start_file=fullfile(folder1,'start_aggregate_rev1.m');
start_url='https://raw.githubusercontent.com/nicklasorte/matlab_aggregate/main/start_aggregate_rev1.m';
try
    websave([start_file '.txt'],start_url);   %%%%%%%%Under another name first, so that a failed download can't replace a good copy
    movefile([start_file '.txt'],start_file,'f');
    clear start_aggregate_rev1
    rehash
catch download_error
    if ~isfile(start_file)
        error('aggStart:Download','Can''t download %s: %s',start_url,download_error.message)
    end
    warning('aggStart:Offline','Can''t download the newest start_aggregate_rev1.m, so this uses the copy in this folder.')
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Now running the simulation
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
workbook=fullfile(folder1,excel_file);
if ~isfile(workbook) && strcmp(excel_file,'example.xlsx')
    workbook='';   %%%%%%%%The function makes the example
end
result=start_aggregate_rev1('workbook',workbook,'rev_number',rev_number,'folder',folder1,'terrain_folder',terrain_folder, ...
    'workers',workers,'check_only',check_only,'stop_after','part4','tf_union',true,'union_reliability',union_reliability);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Results and the total time
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
disp(result.summary)
if ~check_only
    disp(result.union.summary(:,{'phase','places','mitigation','encumbered_population','encumbered_fraction'}))
    disp(result.union.kml)
end
end_clock=datetime('now');
total_seconds=seconds(end_clock-top_start_clock);
disp(strcat('Stop Time:',string(end_clock)))
if total_seconds>3600
    disp(strcat('Total Hours:',num2str(total_seconds/3600)))
elseif total_seconds>60
    disp(strcat('Total Minutes:',num2str(total_seconds/60)))
else
    disp(strcat('Total Seconds:',num2str(total_seconds)))
end
disp('Done')
