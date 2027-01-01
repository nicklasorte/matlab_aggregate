function c = aggregate_input_columns_rev1()
%AGGREGATE_INPUT_COLUMNS_REV1 Every input in the aggregate workbook, in one list.
%   c = AGGREGATE_INPUT_COLUMNS_REV1() returns a table, one row per input:
%     sheet, name, type ("number", "list", "label", "text", "yesno",
%     "choice"), required, default (used for a blank optional cell; for a
%     choice, the position of the default word), min, max, unit, help,
%     choices (the words a choice takes, separated by spaces), if_blank
%   The reader (read_aggregate_workbook_rev1) and the template maker
%   (make_aggregate_template_rev1) both use it, so they can't drift apart.
%   Names match the neighborhood wrapper's where it has the same input.
%   Study values have no default: a blank cell there is an error.
%
%   DRAFT//PRE-DECISIONAL.

x = {
    % sheet        name                     type      req    default  min    max    unit       help
    "Run",         "run_mode",              "choice", false, 1,       NaN,   NaN,   "",        "What to run: aggregate (all transmitters together), single_entry (one tower at a time, or one handset with ue_grid), or both"
    "Run",         "tx_source",             "choice", true,  NaN,     NaN,   NaN,   "",        "Transmitters: towers from base_station_file, a grid of handsets, or handsets around each tower"
    "Run",         "base_station_file",     "text",   false, NaN,     NaN,   NaN,   "",        "Excel file of towers, in the same folder as this workbook"
    "Run",         "bs_eirp_dbm_mhz",       "number", false, NaN,     -50,   100,   "dBm/MHz", "EIRP density of one tower toward the receiver"
    "Run",         "ue_eirp_dbm",           "number", false, NaN,     -50,   60,    "dBm",     "EIRP of one handset, total power"
    "Run",         "ue_height_m",           "number", false, NaN,     0.5,   100,   "m",       "Handset height above ground"
    "Run",         "ue_grid_km",            "number", false, NaN,     0.1,   50,    "km",      "ue_grid: distance between handsets"
    "Run",         "ue_tf_full_turnoff",    "choice", false, 2,       NaN,   NaN,   "",        "ue_grid: in place of tf_full_turnoff. 1 turns off every handset inside each distance, 0 only the strongest ones"
    "Run",         "ue_sim_radius_km",      "number", false, 128,     1,     2048,  "km",      "ue_grid: in place of sim_radius_km. When the zone is more than 90% of it, run again with twice the radius"
    "Run",         "ue_mc_size",            "number", false, 1000,    10,    1e6,   "",        "ue_grid: in place of mc_size, the Monte Carlo iterations"
    "Run",         "ue_single_reliability", "list",   false, 50,      0.1,   99.9,  "%",       "Single entry with ue_grid: ITM time percentages, each with its own zone. The P.2108 clutter is at the same percentage, and 0 dB under 0.25 km. Keep the cell in Text format"
    "Run",         "ue_single_grid_km",     "number", false, 0.1,     0.05,  1,     "km",      "Single entry with ue_grid: distance between grid points, and from the site to the closest one. The zone is rounded up to a multiple of it"
    "Run",         "ue_single_radius_km",   "number", false, 8,       2,     128,   "km",      "Single entry with ue_grid: search radius"
    "Run",         "ue_per_sector",         "number", false, NaN,     1,     100,   "",        "ue_per_sector: handsets sending at once in each sector"
    "Run",         "ue_max_dist_km",        "number", false, NaN,     0.01,  50,    "km",      "ue_per_sector: farthest a handset sits from its tower"
    "Run",         "tx_height_m",           "number", false, NaN,     1,     500,   "m",       "Single entry: height of the tower at each grid point. With tf_clutter 3, 20 is urban, 25 suburban, and 35 rural"
    "Run",         "grid_spacing",          "number", false, NaN,     0.1,   50,    "km",      "Single entry: distance between grid points. Part 0 uses less when sim_radius_km is under 30 times this. A coarse grid makes zones too small: compare with 1 km"
    "Run",         "single_reliability",    "list",   false, NaN,     0.1,   99.9,  "%",       "Single entry: ITM time percentages, each with its own zone. A list (50 10 5) or a range (50:-1:1). Keep the cell in Text format"
    "Run",         "single_tf_clutter",     "choice", false, NaN,     NaN,   NaN,   "",        "Single entry with towers: its own tf_clutter. 0 none, 1 every tower, 3 by the tower's height"
    "Run",         "carrier_center_mhz",    "number", true,  NaN,     500,   20000, "MHz",     "Center frequency of one transmitter's carrier"
    "Run",         "carrier_bw_mhz",        "number", true,  NaN,     0.01,  1000,  "MHz",     "Occupied bandwidth of one transmitter's carrier"
    "Run",         "FreqMHz",               "number", true,  NaN,     500,   20000, "MHz",     "Frequency for path loss and clutter"
    "Run",         "Tpol",                  "choice", false, 2,       NaN,   NaN,   "",        "ITM polarization: 0 horizontal, 1 vertical"
    "Run",         "reliability",           "list",   true,  NaN,     0.1,   99.9,  "%",       "ITM time percentages that path loss is computed for"
    "Run",         "move_list_reliability", "list",   false, NaN,     0.1,   99.9,  "%",       "Turnoff list: path loss and clutter draws fall between the lowest and highest. 50 alone uses 50% every time. Each value must be on reliability"
    "Run",         "agg_check_reliability", "list",   false, NaN,     0.1,   99.9,  "%",       "Aggregate check: the same, for the check of the total"
    "Run",         "confidence",            "number", false, 50,      0.1,   99.9,  "%",       "ITM confidence"
    "Run",         "tf_clutter",            "choice", true,  NaN,     NaN,   NaN,   "",        "ITU-R P.2108 clutter for towers: 0 none, 1 every tower, 3 urban and suburban only. With ue_grid, every handset has it"
    "Run",         "in_ratio",              "number", true,  NaN,     -100,  50,    "dB",      "Protection criterion: aggregate I/N"
    "Run",         "mc_percentile",         "number", true,  NaN,     1,     100,   "%",       "Percentile of the aggregate that must meet in_ratio"
    "Run",         "second_in_ratio",       "number", false, NaN,     -50,   100,   "dB",      "Optional second criterion: aggregate I/N"
    "Run",         "second_mc_percentile",  "number", false, NaN,     1,     100,   "%",       "Percentile for the second criterion"
    "Run",         "Noise_TempK",           "number", true,  NaN,     1,     1e4,   "K",       "System noise temperature: antenna plus receiver"
    "Run",         "rx_gain_model",         "choice", false, 2,       NaN,   NaN,   "",        "flat uses rx_ant_gain_dbi in every direction; s580 aims the ITU pattern APEREC015V01 at each of the site's satellites and uses the higher gain at each azimuth"
    "Run",         "rx_ant_gain_dbi",       "number", false, NaN,     -50,   100,   "dBi",     "flat: receive gain toward the transmitters"
    "Run",         "pointing_method",       "choice", false, 1,       NaN,   NaN,   "",        "s580: how the dish azimuth and elevation are found. geometry needs Mapping Toolbox, satellite_toolbox needs Satellite Communications Toolbox"
    "Run",         "ant_efficiency",        "number", false, 0.7,     0.1,   1,     "",        "s580: aperture efficiency"
    "Run",         "X_POL_dB",              "number", false, 0,       0,     50,    "dB",      "Polarization loss; relaxes the limit"
    "Run",         "mc_size",               "number", true,  NaN,     10,    1e6,   "",        "Monte Carlo iterations"
    "Run",         "base_seed",             "number", true,  NaN,     0,     4294967295, "",   "Random number seed; the same seed repeats the run"
    "Run",         "draw_rev",              "number", false, NaN,     0,     1e9,   "",        "Rev number whose random draws to repeat, with the same base_seed and site labels"
    "Run",         "mc_draw_sets",          "number", false, 5,       1,     100,   "",        "Independent sets of draws. The search runs once with each, the zone is the largest result, and the range is reported"
    "Run",         "sim_radius_km",         "number", true,  NaN,     1,     2048,  "km",      "Transmitters farther than this from the site are left out; also the longest zone distance tried. When the zone is more than 90% of it, run again with twice the radius"
    "Run",         "min_binaray_spacing",   "number", true,  NaN,     0.1,   100,   "km",      "Smallest distance step in the search"
    "Run",         "margin",                "number", true,  NaN,     0,     20,    "dB",      "Added to the limit in the pass test; above 0 RELAXES protection"
    "Run",         "move_list_margin",      "number", true,  NaN,     0,     20,    "dB",      "Taken off the limit when the turnoff list is built; above 0 turns off MORE transmitters"
    "Run",         "tf_opt",                "choice", false, 2,       NaN,   NaN,   "",        "No effect in Part 2 today: with one pointing, the near-optimal order (1) and the simple one (0) are the same sort"
    "Run",         "tf_full_binary_search", "choice", false, 2,       NaN,   NaN,   "",        "No effect in Part 2 today: it always checks every antenna at the site"
    "Run",         "tf_full_turnoff",       "choice", false, 1,       NaN,   NaN,   "",        "1 turns off every tower inside each distance, 0 only the towers on the turnoff list. The aggregate is checked either way"
    "Run",         "mitigation_dB",         "list",   false, 0,       0,     200,   "dB",      "Part 3: the EIRP reductions to try. A list (0 10 20 30) or a range (0:10:30, 0:3:30). It must hold 0. With 0 alone, Part 3 is skipped. Keep the cell in Text format: Excel turns a typed 0:10:30 into a time"
    "Run",         "phase_revs",            "list",   false, NaN,     0,     1e9,   "",        "Part 4: numbers of other finished Rev folders, beside this one, whose sites join the count for each phase (last_phase on Locations). For example 21 22"
    "Run",         "example_sites",         "text",   false, NaN,     NaN,   NaN,   "",        "Sites, by data_label1 with spaces between, that get the example calculation: a table of the search, maps, and CDFs. Blank: none"
    "Locations",   "data_label1",           "label",  true,  NaN,     NaN,   NaN,   "",        "Site ID: letters, digits, - and _ only"
    "Locations",   "location_name",         "text",   false, NaN,     NaN,   NaN,   "",        "Site name for tables and KML"
    "Locations",   "site_id",               "label",  false, NaN,     NaN,   NaN,   "",        "Place; several receivers can share one"
    "Locations",   "service",               "text",   false, NaN,     NaN,   NaN,   "",        "Receiver service, a name for tables"
    "Locations",   "site_list",             "choice", false, NaN,     NaN,   NaN,   "",        "Which list the site is on"
    "Locations",   "agency",                "text",   false, NaN,     NaN,   NaN,   "",        "Agency that operates the site"
    "Locations",   "last_phase",            "number", false, NaN,     1,     99,    "",        "Last phase in which the receiver is protected. Part 4 counts the people for each phase: a receiver is in phase 1 up to this one"
    "Locations",   "run",                   "yesno",  true,  NaN,     0,     1,     "",        "yes runs this site"
    "Locations",   "array_mitigation",      "list",   false, NaN,     0,     200,   "dB",      "Part 3 at this site: the EIRP reductions to try, such as 0:10:30. 0 alone skips Part 3 there. Blank uses mitigation_dB on Run"
    "Locations",   "latitude",              "number", true,  NaN,     -90,   90,    "degrees", "WGS84, north positive"
    "Locations",   "longitude",             "number", true,  NaN,     -180,  180,   "degrees", "WGS84, east positive"
    "Locations",   "rx_height_m",           "number", false, NaN,     0.5,   3000,  "m",       "Receive antenna height above ground"
    "Locations",   "rx_tuned_mhz",          "number", false, NaN,     500,   20000, "MHz",     "Receiver tuned frequency"
    "Locations",   "selectivity_curve",     "label",  false, NaN,     NaN,   NaN,   "",        "curve_id on the Selectivity sheet"
    "Locations",   "ant_diameter_m",        "number", false, NaN,     0.3,   100,   "m",       "s580: dish diameter"
    "Locations",   "satellites",            "text",   false, NaN,     NaN,   NaN,   "",        "s580: sat_id of each satellite the site has a dish on, separated by spaces. The run uses the higher gain at each azimuth"
    "Locations",   "Noise_TempK",           "number", false, NaN,     1,     1e4,   "K",       "Overrides Run for this site"
    "Locations",   "rx_ant_gain_dbi",       "number", false, NaN,     -50,   100,   "dBi",     "Overrides Run for this site"
    "Locations",   "tx_height_m",           "number", false, NaN,     1,     500,   "m",       "Single entry: overrides Run for this site"
    "Locations",   "in_ratio",              "number", false, NaN,     -100,  50,    "dB",      "Overrides Run for this site"
    "Locations",   "mc_percentile",         "number", false, NaN,     1,     100,   "%",       "Overrides Run for this site"
    "Locations",   "notes",                 "text",   false, NaN,     NaN,   NaN,   "",        "Not used in the calculation"
    "Points",      "data_label1",           "label",  true,  NaN,     NaN,   NaN,   "",        "Site ID on Locations"
    "Points",      "latitude",              "number", true,  NaN,     -90,   90,    "degrees", "WGS84, one antenna per row"
    "Points",      "longitude",             "number", true,  NaN,     -180,  180,   "degrees", "WGS84"
    "Points",      "rx_height_m",           "number", false, NaN,     0.5,   3000,  "m",       "Antenna height above ground"
    "Points",      "sat_id",                "label",  false, NaN,     NaN,   NaN,   "",        "s580: the satellite this dish points at. Blank: the dish points at all of its site's satellites"
    "Satellites",  "sat_id",                "label",  true,  NaN,     NaN,   NaN,   "",        "Short name used on Locations"
    "Satellites",  "sat_name",              "text",   false, NaN,     NaN,   NaN,   "",        "Spacecraft"
    "Satellites",  "sat_lon_deg",           "number", true,  NaN,     -180,  180,   "degrees", "Geostationary longitude, east positive"
    "Satellites",  "source",                "text",   false, NaN,     NaN,   NaN,   "",        "Where the longitude comes from"
    "Selectivity", "curve_id",              "label",  true,  NaN,     NaN,   NaN,   "",        "Curve name; two or more rows per curve"
    "Selectivity", "offset_khz",            "number", true,  NaN,     1e-6,  1e6,   "kHz",     "Offset from the tuned frequency, one side"
    "Selectivity", "attenuation_db",        "number", true,  NaN,     1e-3,  300,   "dB",      "Attenuation at that offset"
    };
c = cell2table(x, VariableNames=["sheet", "name", "type", "required", "default", "min", "max", "unit", "help"]);
c.choices(:) = "";
c.choices(c.name == "run_mode") = "aggregate single_entry both";
c.choices(c.name == "tx_source") = "base_stations ue_grid ue_per_sector";
c.choices(c.name == "rx_gain_model") = "flat s580";
c.choices(c.name == "pointing_method") = "geometry satellite_toolbox";
c.choices(c.name == "site_list") = "permanent temporary";
c.choices(ismember(c.name, ["tf_clutter", "single_tf_clutter"])) = "0 1 3";
c.choices(ismember(c.name, ["Tpol", "tf_opt", "tf_full_binary_search", "tf_full_turnoff", "ue_tf_full_turnoff"])) = "0 1";
c.if_blank(:) = "";
run = c.sheet == "Run";
c.if_blank(run & ismember(c.name, ["base_station_file", "bs_eirp_dbm_mhz"])) = "allowed only when run_mode and tx_source don't use it. A value that they don't use changes nothing";
c.if_blank(run & startsWith(c.name, "ue_") & isnan(c.default)) = "allowed only when tx_source doesn't use it. A value that it doesn't use changes nothing";
c.if_blank(run & c.name == "rx_ant_gain_dbi") = "allowed only for s580";
c.if_blank(ismember(c.name, ["ant_diameter_m", "satellites"])) = "allowed for flat, or when run = no";
c.if_blank(c.sheet == "Points" & c.name == "sat_id") = "the dish points at all of its site's satellites";
c.if_blank(run & ismember(c.name, ["tx_height_m", "grid_spacing", "single_reliability"])) = "allowed only when run_mode is aggregate";
c.if_blank(run & startsWith(c.name, "second_")) = "no second criterion";
c.if_blank(run & c.name == "single_tf_clutter") = "the same as tf_clutter";
c.if_blank(run & ismember(c.name, ["move_list_reliability", "agg_check_reliability"])) = "the whole reliability list";
c.if_blank(run & c.name == "phase_revs") = "only the sites of this run";
c.if_blank(run & c.name == "draw_rev") = "this Rev folder's own number, so a new Rev gets new draws";
c.if_blank(c.sheet == "Locations" & ismember(c.name, ["Noise_TempK", "rx_ant_gain_dbi", "tx_height_m", "in_ratio", "mc_percentile"])) = "uses the Run value";
c.if_blank(~run & ismember(c.name, ["rx_height_m", "rx_tuned_mhz", "selectivity_curve"])) = "allowed only when run = no";
end
