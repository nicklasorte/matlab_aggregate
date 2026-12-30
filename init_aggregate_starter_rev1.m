%INIT_AGGREGATE_STARTER_REV1 Run the aggregate interference pipeline from one Excel workbook.
%   1. Put this file and your Excel workbook in one folder. Put the tower
%      file that the workbook names in the same folder.
%   2. Set the inputs below. As they are, it runs a small made-up example.
%   3. Press Run.
%
%   It downloads start_aggregate_rev1.m from GitHub, and that function
%   downloads the rest of the code and the terrain tiles, checks the workbook,
%   and runs the pipeline. The results are in runs\Rev<rev_number> in this
%   folder, and in the variable result. The total time is printed at the end.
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
stop_after='part4';          %%%%%%%%'part4' the entire pipeline. To stop early: 'part2' after the zone distances, 'part3' after the mitigation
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
    'workers',workers,'check_only',check_only,'stop_after',stop_after);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%Results and the total time
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
disp(result.summary)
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
