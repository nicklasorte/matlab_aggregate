function tests = test_pathloss_library_rev1
% The path loss library, with made-up sites and files. Needs matlab_single_entry (stable_hash_rev1).
tests = functiontests(localfunctions);
end

function setupOnce(t)
t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename("fullpath"))));
p = agg_test_case_rev1("paths");
t.assumeNotEmpty(p, "matlab_single_entry not found");
for f = p
    t.applyFixture(matlab.unittest.fixtures.PathFixture(f));
end
end

function setup(t)
t.TestData.folder = string(t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
t.TestData.library = fullfile(t.TestData.folder, "library");
end

function test_key_covers_what_sets_the_loss(t)
towers = [38 -98 25 60 1 1 0 0 2; 39 -99 35 60 2 1 0 0 3];
rx = [38.5 -98.5 30];
s = settings();
key = @(a, b, c) pathloss_library_key_rev1(1, a, b, c);
k = key(towers, rx, s);
t.verifyMatches(k, "^[0-9a-f]{16}$");
% Each of these changes the loss, so each has another key
moved = towers; moved(1, 1) = 38.0001;
t.verifyNotEqual(key(moved, rx, s), k);
t.verifyNotEqual(key(towers([2 1], :), rx, s), k);
t.verifyNotEqual(key(towers, [38.5 -98.5 139.6], s), k);
for c = {"FreqMHz", 2750; "reliability", 50; "confidence", 90; "Tpol", 0; "tf_clutter", 1}.'
    other = s;
    other.(c{1}) = c{2};
    t.verifyNotEqual(key(towers, rx, other), k, c{1});
end
% The power doesn't change the loss. The area code does only with tf_clutter 3
power = towers; power(:, 4) = 42.75;
t.verifyEqual(key(power, rx, s), k);
area = towers; area(1, 9) = 1;
t.verifyEqual(key(area, rx, s), k);
s.tf_clutter = 3;
t.verifyNotEqual(key(area, rx, s), key(towers, rx, s));
end

function test_key_stops_on_bad_inputs(t)
s = settings();
t.verifyError(@() pathloss_library_key_rev1(1, [38 -98], [38 -98 30], s), "agg:Library");
t.verifyError(@() pathloss_library_key_rev1(1, [38 -98 25], [38 NaN 30], s), "MATLAB:validators:mustBeFinite");
s.tf_clutter = 3;
t.verifyError(@() pathloss_library_key_rev1(1, [38 -98 25], [38 -98 30], s), "agg:Library");
t.verifyError(@() pathloss_library_key_rev1(1, [38 -98 25], [38 -98 30], rmfield(s, "Tpol")), ?MException);
end

function test_file_names(t)
[here, there] = pathloss_library_files_rev1("K1", "7", 2);
t.verifyEqual(here([1 4 7 8]), ["ITM_pathloss_1_7_K1.mat", "ITM_pathloss_2_7_K1.mat", "K1_ITM_7_part1_inputs.mat", "K1_ITM_7_dll_status.mat"]);
t.verifyEqual(there([1 6 7 8]), ["ITM_pathloss_1.mat", "P2108_clutter_loss_2.mat", "part1_inputs.mat", "dll_status.mat"]);
t.verifyError(@() pathloss_library_files_rev1("K1", "7", 0), "MATLAB:validators:mustBePositive");
end

function test_put_then_get_under_another_label_and_rev(t)
[rev1, csd1] = made_up_rev(t, 1, "K1_A", settings(), "digest1", true);
[rev2, csd2] = made_up_rev(t, 2, "K1_B", settings(), "", false);
r = copy(t, rev2, csd2, "get");
t.verifyEqual(r.status, "not in the library");
r = copy(t, rev1, csd1, "put");
t.verifyEqual(r.status, "added");
t.verifyEqual(copy(t, rev1, csd1, "put").status, "already done");
r = copy(t, rev2, csd2, "get");
t.verifyEqual(r.status, "reused");
a = load(fullfile(rev1, "K1_A", "ITM_pathloss_1_1_K1_A.mat"));
b = load(fullfile(rev2, "K1_B", "ITM_pathloss_1_2_K1_B.mat"));
t.verifyEqual(b, a);
t.verifyTrue(isfile(fullfile(rev2, "K1_B", "K1_B_ITM_2_dll_status.mat")));
t.verifyTrue(isfile(fullfile(rev2, "K1_B", "pathloss_abc_rx_1", "chunk_1.mat")));
t.verifyEqual(copy(t, rev2, csd2, "get").status, "already done");
t.verifyEmpty(dir(fullfile(t.TestData.folder, "**", "*.part")));
end

function test_another_frequency_is_not_reused(t)
[rev1, csd1] = made_up_rev(t, 1, "K1_A", settings(), "digest1", true);
copy(t, rev1, csd1, "put");
s = settings();
s.FreqMHz = 2750;
[rev2, csd2] = made_up_rev(t, 2, "K1_A", s, "", false);
t.verifyEqual(copy(t, rev2, csd2, "get").status, "not in the library");
end

function test_newer_code_replaces_the_shelf(t)
[rev1, csd1] = made_up_rev(t, 1, "K1_A", settings(), "old", true);
copy(t, rev1, csd1, "put");
[rev2, csd2] = made_up_rev(t, 2, "K1_A", settings(), "new", true);
r = copy(t, rev2, csd2, "put");
t.verifyEqual(r.status, "added");
x = load(fullfile(t.TestData.library, r.key, "part1_inputs.mat"));
t.verifyEqual(x.part1_inputs.digest, "new");
end

function test_unfinished_site_is_not_saved(t)
[rev1, csd1] = made_up_rev(t, 1, "K1_A", settings(), "", false);
t.verifyEqual(copy(t, rev1, csd1, "put").status, "no path loss");
t.verifyError(@() pathloss_library_copy_rev1(1, t.TestData.library, t.TestData.folder, csd1, "get"), "agg:Library");      % not a Rev folder
end

% ---- Helpers
function s = settings()
s = struct(FreqMHz=2695, reliability=[10; 50], confidence=50, Tpol=1, tf_clutter=0);
end

function r = copy(t, rev, csd, direction)
r = pathloss_library_copy_rev1(1, t.TestData.library, rev, csd, direction);
end

function [rev, csd] = made_up_rev(t, number, label, s, digest, tf_done)
% A Rev folder with one site of two towers. tf_done writes Part 1's files too
rev = fullfile(t.TestData.folder, "Rev" + number);
site = fullfile(rev, label);
mkdir(site);
rx = [38.5 -98.5 30];
csd = {'data_label1', 'FreqMHz', 'reliability', 'confidence', 'Tpol', 'tf_clutter', 'base_protection_pts'; ...
    char(label), s.FreqMHz, s.reliability, s.confidence, s.Tpol, s.tf_clutter, rx};
sim_array_list_bs = [38 -98 25 60 1 1 0 0 2; 39 -99 35 60 2 1 0 0 3];
save(fullfile(site, label + "_sim_array_list_bs.mat"), "sim_array_list_bs");
if tf_done
    here = fullfile(site, pathloss_library_files_rev1(label, string(number), 1));
    pathloss = [150 160; 170 180]; prop_mode = [1; 2]; clutter_loss = zeros(2); part1_digest = digest; comp_list = NaN;
    part1_inputs = struct(digest=digest, engine="matlab_itm", settings=s);
    save(here(1), "pathloss", "part1_digest"); save(here(2), "prop_mode", "part1_digest"); save(here(3), "clutter_loss", "part1_digest");
    save(here(4), "part1_inputs"); save(here(5), "comp_list");
    mkdir(fullfile(site, "pathloss_abc_rx_1"));
    key = sim_array_list_bs(:, 1:3);
    save(fullfile(site, "pathloss_abc_rx_1", "chunk_1.mat"), "key");
end
end
