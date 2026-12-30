function mc_test_part1_rev1(rev, csd)
%MC_TEST_PART1_REV1 Write the files that Part 1 leaves in a Rev folder, with a made-up path loss.
%   MC_TEST_PART1_REV1(rev, cell_sim_data) writes, for each site that Part
%   0 has finished: free-space loss at 2000 MHz plus 25 dB, spread 30 dB
%   over the five reliabilities, clutter on urban and suburban towers, a
%   path loss cache of one chunk, Part 1's record, and its completion
%   marker. No terrain is read. mc_test_folder_rev1 uses it, and so does
%   the runner's test, in place of Part 1.
%
%   DRAFT//PRE-DECISIONAL. Every value here is made up.

arguments
    rev (1, 1) string {mustBeFolder}
    csd cell
end
rev = strip(rev, "right", filesep);
[~, leaf] = fileparts(rev);
sim = extractAfter(string(leaf), "Rev");
for label = string(csd(2:end, 1)).'
    at = @(x) fullfile(rev, label, x + ".mat");
    bs = load(at(label + "_sim_array_list_bs")).sim_array_list_bs;
    g = load(at(label + "_tx_geometry")).tx_geometry;
    for p = 1:size(g.dist_km, 2)
        x.pathloss = 20*log10(g.dist_km(:, p)) + 20*log10(2000) + 32.45 + 25 + [-15 -8 0 8 15];
        x.part1_digest = 'made up';
        y.clutter_loss = double(bs(:, 9) < 3).*[12 18 25 31 35];
        y.part1_digest = 'made up';
        save(at("ITM_pathloss_" + p + "_" + sim + "_" + label), "-struct", "x");
        cache = fullfile(rev, label, "pathloss_0123456789ab_rx_" + p);         % Part 1's cache, as one chunk
        mkdir(cache);
        pts = csd{string(csd(:, 1)) == label, string(csd(1, :)) == "base_protection_pts"};
        q = struct(key=bs(:, 1:3), loss_db=x.pathloss, rx=pts(p, :));
        save(fullfile(cache, "chunk_0123456789ab.mat"), "-struct", "q");
        save(at("P2108_clutter_loss_" + p + "_" + sim + "_" + label), "-struct", "y");
    end
    row = csd(string(csd(:, 1)) == label, :);
    for f = ["FreqMHz", "reliability", "confidence", "Tpol", "tf_clutter"]     % what Part 1 rev18 saves with its digest
        used.(f) = reshape(row{string(csd(1, :)) == f}, 1, []);
    end
    z.part1_inputs = struct(digest='made up', engine='made up', settings=used);
    save(at(label + "_ITM_" + sim + "_part1_inputs"), "-struct", "z");
    w.comp_list = 1;
    save(at(label + "_ITM_" + sim + "_dll_status"), "-struct", "w");
end
end
