function out = agg_test_case_rev1(action, folder, v)
%AGG_TEST_CASE_REV1 A made-up workbook and tower file in Kansas, for the tests.
%   v = AGG_TEST_CASE_REV1("values", folder) writes towers.xlsx in folder
%   and returns the values of a workbook that names it. Change v, then
%   file = AGG_TEST_CASE_REV1("write", folder, v) writes the workbook
%   (w.xlsx; an existing one is replaced) and returns its path.
%   paths = AGG_TEST_CASE_REV1("paths") returns the code folders the tests
%   put on the path, or an empty list when matlab_single_entry isn't found
%   (set MATLAB_SINGLE_ENTRY, or put it next to this repository). The
%   fourth, matlab_single_entry's lib, holds radial_bound_rev2 for the zones.
%   No file in lib has the name of a file in the other folders.
%
%   Sites: K1 and K2 run, K9 doesn't. The search radius is 64 km.
%   Towers (ID: place, height, sector azimuth) and what is in range:
%     11: 38.6 N,  98.5 W, 20 m,   0   11.1 km north of K1       K1
%     12: 38.5 N,  98.3 W, 35 m, 120   17.4 km east of K1        K1
%     13: 40.0 N,  98.5 W, 25 m,   0   167 km north of K1        none
%     14: 38.3 N,  98.7 W, 25 m, 240   28 km southwest of K1     K1
%     15: 38.9 N,  98.1 W, 20 m,  90   56 km northeast of K1     K1
%     16: 39.0 N,  99.4 W, 35 m,   0   14 km from K2             K2
%   So K1 has 4 towers (IDs 11, 12, 14, 15, in file order) and K2 has 1.
%
%   DRAFT//PRE-DECISIONAL. Every value here is made up.

arguments
    action (1, 1) string {mustBeMember(action, ["values", "write", "paths"])}
    folder (1, 1) string = ""
    v struct = struct()
end
switch action
    case "paths"
        root = string(fileparts(fileparts(mfilename("fullpath"))));
        mse = string(getenv("MATLAB_SINGLE_ENTRY"));
        if mse == ""
            mse = fullfile(fileparts(root), "matlab_single_entry");
        end
        out = strings(1, 0);
        if isfolder(fullfile(mse, "p2p", "src"))
            out = [fullfile(mse, "ext", "FDR_itu_337", "src"), fullfile(mse, "p2p", "src"), fullfile(mse, "src"), ...
                fullfile(mse, "lib"), fullfile(root, "src"), fullfile(root, "tests"), root];
            census = fullfile(fileparts(mse), "census_2020_dataset", "data", "tiger2023");     % the US boundary, for handsets
            if isfolder(census)
                out(end + 1) = census;
            end
        end
    case "values"
        towers = [38.6 -98.5 20 0 11; 38.5 -98.3 35 120 12; 40.0 -98.5 25 0 13; 38.3 -98.7 25 240 14; 38.9 -98.1 20 90 15; 39.0 -99.4 35 0 16];
        writecell([{'Latitude', 'Longitude', 'Height_M', 'AZI', 'ID'}; num2cell(towers)], fullfile(folder, "towers.xlsx"), WriteMode="replacefile");
        out.Run = struct(tx_source="base_stations", base_station_file="towers.xlsx", bs_eirp_dbm_mhz=60, ...
            carrier_center_mhz=2000, carrier_bw_mhz=10, FreqMHz=2000, reliability=[10 50 90], tf_clutter=3, ...
            in_ratio=-6, mc_percentile=95, Noise_TempK=200, rx_gain_model="flat", rx_ant_gain_dbi=-3, mc_size=100, base_seed=7, ...
            sim_radius_km=64, min_binaray_spacing=1, margin=0, move_list_margin=1, Tpol=1, tf_opt=1, tf_full_binary_search=1, tf_full_turnoff=0);
        out.Locations = table(["K1"; "K2"; "K9"], [1; 1; 0], [38.5; 38.9; 39.3], [-98.5; -99.5; -99], [12; 10; NaN], ...
            [2001; 2001; 2001], ["c1"; "c1"; "c1"], [9; 9; NaN], ["EAST WEST"; "EAST WEST"; ""], VariableNames=["data_label1", "run", ...
            "latitude", "longitude", "rx_height_m", "rx_tuned_mhz", "selectivity_curve", "ant_diameter_m", "satellites"]);
        out.Satellites = table(["WEST"; "EAST"], [-130; -80], VariableNames=["sat_id", "sat_lon_deg"]);
        out.Selectivity = table(["c1"; "c1"], [1; 5], [3; 60], VariableNames=["curve_id", "offset_khz", "attenuation_db"]);
    case "write"
        out = fullfile(folder, "w.xlsx");
        if isfile(out)
            delete(out);
        end
        make_aggregate_template_rev1(out, v);
end
end
