function result = start_aggregate_rev1(varargin)
%START_AGGREGATE_REV1 Download the code and run the aggregate interference pipeline, from this one file.
%   Put this file in an empty folder, open it in MATLAB, and press Run. It:
%     1. Checks the MATLAB release and the toolboxes.
%     2. Downloads the code from GitHub into <folder>/code. No account is
%        needed. The next run uses the copy that is there.
%     3. Makes a small made-up example, or takes your workbook.
%     4. Runs run_aggregate_rev1: the towers around each receiver, path loss
%        (ITM with terrain, and ITU-R P.2108 clutter), and the Monte Carlo
%        that finds the turnoff list and the zone distance. The terrain
%        tiles that it needs are downloaded into <folder>/terrain.
%   The results are in <folder>/runs/Rev<rev_number>, and in result. With
%   tf_union, it also runs single entry, and the joined zones are in
%   runs/Rev<rev_number>/union.
%
%   Your own workbook. After the first run, make a blank one with
%     make_aggregate_template_rev1("my_inputs.xlsx")
%   Fill it in, put your tower file beside it, and set workbook below. The
%   README sheet explains every input. Use a new rev_number for a new
%   workbook.
%
%   Change the values under "Settings", or give name-value pairs:
%     start_aggregate_rev1("workbook", "my_inputs.xlsx", "rev_number", 2)
%
%   Needs MATLAB R2025b, Mapping Toolbox, and Statistics and Machine Learning
%   Toolbox. With workers above 0, it also needs Parallel Computing Toolbox.
%   Git doesn't have to be installed.
%
%   Errors: aggStart:Matlab, aggStart:Settings, aggStart:Download, and the
%   pipeline's own errors.
%
%   Built-ins: gitclone, gitrepo, fetch, merge, createBranch, switchBranch,
%   webread.
%
%   DRAFT//PRE-DECISIONAL.

% ---- Settings --------------------------------------------------------------
s.workbook       = "";        % your input workbook (.xlsx). "" runs the made-up example
s.rev_number     = 1;         % the run's number. It also sets the random draws: the same number repeats a run
s.folder         = "";        % where everything goes. "" is this file's folder
s.terrain_folder = "";        % ITM terrain tiles. "" is <folder>/terrain
s.workers        = 0;         % parallel workers. 0 for none. The results are the same
s.check_only     = false;     % true: check the workbook, print the job, and stop
s.stop_after     = "part2";   % "part2" zone distances, "part3" mitigation too, "part4" population too
s.tf_union       = false;     % true: also run single entry, and join the two zones: KML files and PEA tables. The workbook needs run_mode "both", and stop_after has to be "part4"
s.union_reliability = 50;     % the ITM time percentage of the single-entry zones in the union
s.version        = "main";    % "main" is the newest code. A commit repeats an older run
% ----------------------------------------------------------------------------

s = take_settings(s, varargin);
check_matlab(s);

% The code
code = fullfile(s.folder, "code");
aggregate = fullfile(code, "matlab_aggregate");
shared = fullfile(code, "matlab_single_entry");
used = get_repo("https://github.com/nicklasorte/matlab_aggregate", aggregate, s.version);
[url, ref] = pinned(fullfile(aggregate, "config", "dependencies_rev1.csv"), "matlab_single_entry");
get_repo(url, shared, ref);
addpath(aggregate, fullfile(aggregate, "src"), fullfile(aggregate, "examples"));
rehash
fprintf("Code: matlab_aggregate %s, matlab_single_entry %s\n", extractBefore(used, 8), extractBefore(ref, 8));

% The job
if ~isfolder(s.terrain_folder)
    mkdir(s.terrain_folder);
end
if s.workbook == ""
    mode = ["example", "aggregate"];
    if s.tf_union
        mode = ["example_union", "both"];
    end
    s.workbook = fullfile(s.folder, mode(1), "example.xlsx");
    if ~isfile(s.workbook)                         % a new copy would count as another workbook
        s.workbook = make_example_workbook_rev1(fullfile(s.folder, mode(1)), mode(2));
    end
    fprintf("No workbook is set, so this runs the made-up example: %s\n", s.workbook);
end
result = run_aggregate_rev1("workbook", s.workbook, "rev_folder", fullfile(s.folder, "runs", "Rev" + s.rev_number), ...
    "terrain_folder", s.terrain_folder, "matlab_single_entry", shared, "workers", s.workers, ...
    "terrain_download", true, "check_only", s.check_only, "stop_after", s.stop_after, "tf_union", s.tf_union, "union_reliability", s.union_reliability);
end

% ------------------------------------------------------------------------
function s = take_settings(s, args)
% The settings s with the name-value pairs of the call in place
if mod(numel(args), 2) ~= 0
    error("aggStart:Settings", "Settings come as name-value pairs.");
end
for k = 1:2:numel(args)
    name = string(args{k});
    if ~isfield(s, name)
        error("aggStart:Settings", "Unknown setting: %s. The settings are %s.", name, strjoin(string(fieldnames(s)), ", "));
    end
    s.(name) = args{k + 1};
end
for name = ["workbook", "folder", "terrain_folder", "stop_after", "version"]
    s.(name) = string(s.(name));
end
if ~(isnumeric(s.rev_number) && isscalar(s.rev_number) && s.rev_number >= 0 && s.rev_number == round(s.rev_number))
    error("aggStart:Settings", "rev_number must be a whole number, 0 or more.");
end
if ~(isnumeric(s.workers) && isscalar(s.workers) && s.workers >= 0 && s.workers == round(s.workers))
    error("aggStart:Settings", "workers must be a whole number, 0 or more.");
end
if ~matches(s.version, "main" | regexpPattern("[0-9a-f]{7,40}"))
    error("aggStart:Settings", "version must be ""main"" or a commit, 7 or more characters.");
end
if s.folder == ""
    s.folder = string(fileparts(mfilename("fullpath")));
end
s.folder = whole_path(s.folder);
if s.terrain_folder == ""
    s.terrain_folder = fullfile(s.folder, "terrain");
end
s.terrain_folder = whole_path(s.terrain_folder);
if s.workbook ~= ""
    s.workbook = whole_path(s.workbook);
    if ~isfile(s.workbook)
        error("aggStart:Settings", "No workbook at %s.", s.workbook);
    end
end
end

function p = whole_path(p)
% A relative path starts at the current folder
if ~java.io.File(char(p)).isAbsolute()
    p = fullfile(pwd, p);
end
p = string(p);
end

function check_matlab(s)
% Stop when the MATLAB release or a toolbox is missing
if isMATLABReleaseOlderThan("R2025b")
    error("aggStart:Matlab", "This needs MATLAB R2025b or later. This is %s.", version("-release"));
end
need = ["Mapping Toolbox", "MAP_Toolbox"; "Statistics and Machine Learning Toolbox", "Statistics_Toolbox"];
if s.workers > 0
    need = [need; "Parallel Computing Toolbox", "Distrib_Computing_Toolbox"];
end
have = string({ver().Name});
lost = need(~ismember(need(:, 1), have) | ~arrayfun(@(k) license("test", need(k, 2)), (1:size(need, 1)).'), 1);
if ~isempty(lost)
    error("aggStart:Matlab", "Missing or not licensed: %s.", strjoin(lost, ", "));
end
end

function commit = get_repo(url, folder, ref)
% A copy of a repository at a commit, or at the newest code ("main"). A copy
% that is already at its commit needs no network
git = fullfile(folder, ".git");
if ~isfolder(git) && ~isfile(git)                   % a file in a repository inside another
    if isfolder(folder) && numel(dir(folder)) > 2
        error("aggStart:Download", "%s has files but isn't a download of %s. Move it, and run again.", folder, url);
    end
    fprintf("Downloading %s\n", url);
    for t = 1:3
        try
            gitclone(url, folder, RecurseSubmodules=true);
            break
        catch e
            if isfolder(folder)
                rmdir(folder, "s");
            end
            if t == 3
                error("aggStart:Download", "Couldn't download %s: %s. Check the network, and that it allows github.com.", url, e.message);
            end
            pause(2*t);
        end
    end
end
r = gitrepo(folder);
if ref ~= "main" && startsWith(string(r.LastCommit.ID), ref)
    commit = string(r.LastCommit.ID);
    return
end
if ~isempty(r.ModifiedFiles)
    error("aggStart:Download", "%s has changes of its own, so it can't be updated. Move that folder, and run again.", folder);
end
try
    fetch(r);
catch e
    if ref == "main"
        warning("aggStart:Offline", "Can't reach %s, so this uses the copy that is here: %s", url, e.message);
        commit = string(r.LastCommit.ID);
        return
    end
    error("aggStart:Download", "Can't reach %s to get commit %s: %s", url, ref, e.message);
end
try
    if ref == "main"
        if string(r.CurrentBranch.Name) ~= "main"
            switchBranch(r, "main");
        end
        merge(r, "origin/main");
    else
        name = "pin_" + ref;
        try
            createBranch(r, name, StartPoint=ref);
        catch                                      % made by an earlier run
        end
        switchBranch(r, name);
        try
            match_submodules(url, folder, string(r.LastCommit.ID));
        catch e
            switchBranch(r, "main");                  % else the next run would take this copy as finished
            rethrow(e);
        end
    end
catch e
    error("aggStart:Download", "Couldn't move %s to %s: %s. Delete that folder, and run again.", folder, ref, e.message);
end
commit = string(gitrepo(folder).LastCommit.ID);
if ref ~= "main" && ~startsWith(commit, ref)
    error("aggStart:Download", "%s is at %s, not %s.", folder, extractBefore(commit, 8), ref);
end
end

function match_submodules(url, folder, commit)
% Moves the repositories inside a repository to the commits that it names.
% gitclone gets them at the newest code. R2025b has no function that moves
% them, and GitRepository doesn't list them, so GitHub's public API gives the commits
file = fullfile(folder, ".gitmodules");
if ~isfile(file)
    return
end
part = regexp(fileread(file), "path\s*=\s*(\S+)\s+url\s*=\s*(\S+)", "tokens");
for k = 1:numel(part)
    api = replace(erase(url, ".git" + lineBoundary("end")), "https://github.com/", "https://api.github.com/repos/") + "/contents/" + part{k}{1} + "?ref=" + commit;
    sub = webread(api);
    if ~isfield(sub, "sha") || ~matches(string(sub.sha), regexpPattern("[0-9a-f]{40}"))
        error("aggStart:Download", "GitHub didn't give the commit of %s.", part{k}{1});
    end
    get_repo(string(part{k}{2}), fullfile(folder, part{k}{1}), string(sub.sha));
end
end

function [url, ref] = pinned(file, name)
% A repository's address and commit in config/dependencies_rev1.csv
part = regexp(readlines(file, EmptyLineRule="skip"), "^" + name + ",([^,]+),([0-9a-f]{7,40}),", "tokens", "once");
part = part(~cellfun(@isempty, part));             % the last column can hold commas
if ~isscalar(part)
    error("aggStart:Download", "%s doesn't list %s once.", file, name);
end
url = part{1}(1);
ref = part{1}(2);
end
