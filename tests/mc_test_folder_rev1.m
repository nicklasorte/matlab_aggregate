function [rev, csd] = mc_test_folder_rev1(folder, name, opts)
%MC_TEST_FOLDER_REV1 A Rev folder that is ready for Part 2, with a made-up path loss in place of Part 1.
%   [rev, cell_sim_data] = MC_TEST_FOLDER_REV1(folder, name) writes 260
%   made-up towers around site K1 of agg_test_case_rev1 (and 5 around K2),
%   builds <folder>/<name>/ with the real builder and Part 0, then writes
%   the files Part 1 leaves (mc_test_part1_rev1): free-space loss plus
%   25 dB, spread 30 dB over the reliabilities, and clutter on urban and
%   suburban towers.
%   One set of draws, unless run changes mc_draw_sets.
%   Name-value options: run (a struct of Run values to change), points
%   (rows of latitude, longitude, height for K1), sites (the sites with run
%   = yes), array_mitigation (one for each row of Locations).
%
%   DRAFT//PRE-DECISIONAL. Every value here is made up.

arguments
    folder (1, 1) string
    name (1, 1) string
    opts.run (1, 1) struct = struct()
    opts.points (:, 3) double = zeros(0, 3)
    opts.sites (1, :) string = ["K1", "K2"]
    opts.array_mitigation (:, 1) string = strings(0, 1)
end
book_folder = fullfile(folder, "book_" + name);
if ~isfolder(book_folder)
    mkdir(book_folder);
end
v = agg_test_case_rev1("values", book_folder);
s = RandStream("mt19937ar", Seed=5);
n = 260;
r = 0.5*sqrt(rand(s, n, 1));                       % degrees: out to about 55 km
az = 2*pi*rand(s, n, 1);
h = [20; 25; 35];
t = [38.5 + r.*cos(az), -98.5 + 1.25*r.*sin(az), h(randi(s, 3, n, 1)), 120*randi(s, [0 2], n, 1), 100 + randperm(s, 900, n).'];
t = [t; 38.9 + 0.01*(1:5).', repmat(-99.9, 5, 1), repmat([25 0], 5, 1), (1:5).'];
writecell([{'Latitude', 'Longitude', 'Height_M', 'AZI', 'ID'}; num2cell(t)], fullfile(book_folder, "towers.xlsx"), WriteMode="replacefile");
v.Run.reliability = [1 10 50 90 99];
v.Run.move_list_margin = 1;
v.Run.bs_eirp_dbm_mhz = 30;
v.Run.mc_draw_sets = 1;
for f = string(fieldnames(opts.run)).'
    v.Run.(f) = opts.run.(f);
end
v.Locations.run = double(ismember(v.Locations.data_label1, opts.sites));
if ~isempty(opts.array_mitigation)
    v.Locations.array_mitigation = opts.array_mitigation;
end
if ~isempty(opts.points)
    v.Points = table(repmat("K1", height(opts.points), 1), opts.points(:, 1), opts.points(:, 2), opts.points(:, 3), ...
        VariableNames=["data_label1", "latitude", "longitude", "rx_height_m"]);
end
book = agg_test_case_rev1("write", book_folder, v);
rev = fullfile(folder, name);
built = init_aggregate_rev_folder_rev1(1, book, rev);
part0_sim_points_rev15(1, rev, built.cell_sim_data, built.towers);
csd = built.cell_sim_data;
mc_test_part1_rev1(rev, csd);
end
