function [rev, csd] = part4_test_folder_rev1(folder, sites)
%PART4_TEST_FOLDER_REV1 A Rev folder that holds only what Part 4 reads, with Part 2 results written by hand.
%   [rev, cell_sim_data] = PART4_TEST_FOLDER_REV1(folder, sites) writes
%   <folder>/Rev5 and one folder for each site. sites is a struct array:
%     label     the site's data_label1
%     pts       its antennas, one row each: latitude, longitude, height
%     status    "protected", "no_zone_needed", "not_protected", "failed"
%               (Part 2 left an error file), or "none" (no result)
%     zone_km   Part 2's distance
%     off       the towers Part 2 turns off, one row each: latitude, longitude
%   The search radius is 64 km. cell_sim_data has the three columns that
%   Part 4 reads. So the expected people can be worked out by hand.
%
%   DRAFT//PRE-DECISIONAL. Every value here is made up.

arguments
    folder (1, 1) string
    sites (1, :) struct
end
rev = fullfile(folder, "Rev5");
csd = {'data_label1', 'base_protection_pts', 'sim_radius_km'};
for s = sites
    site_folder = fullfile(rev, s.label);
    if ~isfolder(site_folder)
        mkdir(site_folder);
    end
    csd(end + 1, :) = {char(s.label), s.pts, 64}; %#ok<AGROW> a few sites
    file = fullfile(site_folder, s.label + "_part2_result.mat");
    switch s.status
        case "none"
            continue
        case "failed"
            part2_error = 'made-up error';
            save(fullfile(site_folder, s.label + "_part2_error.mat"), "part2_error");
            continue
    end
    n = height(s.off);
    bs = [s.off, zeros(n, 2), (1:n).', zeros(n, 4)];           % Part 0's nine columns: latitude and longitude first, ID fifth
    part2_result = struct(site_label=s.label, status=s.status, zone_km=s.zone_km, off_id=(1:n).', turnoff_list_bs=bs, ...
        record=struct(key="made up " + s.label + " " + s.zone_km + " " + n));
    save(file, "part2_result");
end
end
