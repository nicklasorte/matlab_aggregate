function book = make_example_workbook_rev1(folder, run_mode)
%MAKE_EXAMPLE_WORKBOOK_REV1 A small made-up job in Kansas, ready for run_aggregate_rev1.
%   book = MAKE_EXAMPLE_WORKBOOK_REV1(folder) writes two files to folder:
%     example.xlsx   the input workbook, with two receivers, A and B
%     towers.xlsx    400 made-up towers within about 60 km of them
%   run_mode is "aggregate" (the default) or "both", which also runs single
%   entry on a 2 km grid, so that the two zones can be joined.
%   It returns the path of the workbook. A has reductions to try in Part 3,
%   and B has none. Every value here is made up.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    folder (1, 1) string
    run_mode (1, 1) string {mustBeMember(run_mode, ["aggregate", "both"])} = "aggregate"
end
if ~isfolder(folder)
    mkdir(folder);
end
s = RandStream("mt19937ar", Seed=1);
n = 400;
r = 0.55*sqrt(rand(s, n, 1));
az = 2*pi*rand(s, n, 1);
h = [20; 25; 35];                                  % urban, suburban, and rural
t = [38.6 + r.*cos(az), -98.4 + 1.25*r.*sin(az), h(randi(s, 3, n, 1)), 120*randi(s, [0 2], n, 1), (1:n).'];
writecell([{'Latitude', 'Longitude', 'Height_M', 'AZI', 'ID'}; num2cell(t)], fullfile(folder, "towers.xlsx"), WriteMode="replacefile");

v.Run = struct(tx_source="base_stations", base_station_file="towers.xlsx", bs_eirp_dbm_mhz=40, ...
    carrier_center_mhz=2000, carrier_bw_mhz=10, FreqMHz=2000, reliability=[1:10, 15:5:90, 91:99], tf_clutter=3, ...
    in_ratio=-6, mc_percentile=95, Noise_TempK=200, rx_gain_model="flat", rx_ant_gain_dbi=-3, mc_size=100, base_seed=1, ...
    sim_radius_km=64, min_binaray_spacing=1, margin=0, move_list_margin=1, example_sites="A");
if run_mode == "both"
    v.Run.run_mode = "both";
    v.Run.tx_height_m = 35;
    v.Run.grid_spacing = 2;
    v.Run.single_reliability = 50;
end
v.Locations = table(["A"; "B"], ["yes"; "yes"], ["0:10:30"; "0"], [38.5; 38.7], [-98.5; -98.2], [12; 10], [2001; 2001], ["c1"; "c1"], ...
    VariableNames=["data_label1", "run", "array_mitigation", "latitude", "longitude", "rx_height_m", "rx_tuned_mhz", "selectivity_curve"]);
v.Selectivity = table(["c1"; "c1"], [500; 2000], [3; 60], VariableNames=["curve_id", "offset_khz", "attenuation_db"]);
book = fullfile(folder, "example.xlsx");
if isfile(book)
    delete(book);
end
make_aggregate_template_rev1(book, v);
end
