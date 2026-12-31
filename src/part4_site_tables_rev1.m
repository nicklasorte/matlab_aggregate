function files = part4_site_tables_rev1(app, T, folder, tag)
%PART4_SITE_TABLES_REV1 The old code's Excel tables of distance and population, one row for each site.
%   files = PART4_SITE_TABLES_REV1(app, T, folder, tag) takes T, the table
%   of aggregate_zone_table_rev1 with each zone's population, writes eight
%   Excel files to folder, and returns their names. They have the layout of
%   scrap_data_pop_geo_id_pea_ua_2023_rev10: a set named convex (the hulls)
%   and a set named concave (the azimuth zones), each with
%     <set>_Coordination_All_Pop_<tag>.xlsx         the people in each zone
%     <set>_All_Miti_Coordination_Dist_<tag>.xlsx   each zone's distance, km
%     <set>_Coordination_Distances__Pop_<tag>.xlsx  two rows for each site:
%                                   the distances, then the people
%     <set>_Base_Coordination_Dist_Pop_<tag>.xlsx   the distance and people
%                                   of the first zone, Part 2's circle
%   The first column is the site. The columns after it are the zones: Part
%   2's circle, the towers on Part 2's turnoff list, then Part 3's tiers.
%   The old files have made-up headers (Var1 and so on) there. These name
%   the zone. A blank cell means that the site has no such zone, and a
%   blank row that it isn't protected or has no result (zones.csv says
%   which).
%
%   Built-in: writetable.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    T table {must_have_columns_rev1(T, ["data_label1", "mitigation", "mitigation_db", "shape", "in_total", "distance_km", "population"])}
    folder (1, 1) string {mustBeFolder}
    tag (1, 1) string
end
sites = unique(T.data_label1, "stable");
T = T(T.in_total, :);
order = unique(T(:, ["mitigation", "mitigation_db"]), "stable");
tiers = order(~ismember(order.mitigation, ["part2_distance", "part2_turnoff"]), :);
tiers = sortrows(tiers, "mitigation_db", "descend");               % off (Inf), 30dB, 20dB: sites can have other lists
zones = ["part2_distance"; "part2_turnoff"; tiers.mitigation].';
n = numel(sites);
files = strings(0, 1);
for set = ["convex", "concave"; "hull", "azimuth"]
    [km, people] = deal(NaN(n, numel(zones)));
    in = T.shape == set(2) | T.shape == "circle";
    [~, i] = ismember(T.data_label1(in), sites);
    [~, j] = ismember(T.mitigation(in), zones);
    k = sub2ind(size(km), i, j);
    km(k) = T.distance_km(in);
    people(k) = T.population(in);
    both = reshape(permute(cat(3, km, people), [3 1 2]), 2*n, []);     % distances, then people, site by site
    save_as(array2table(people, VariableNames=zones), "_Coordination_All_Pop_", sites);
    save_as(array2table(km, VariableNames=zones), "_All_Miti_Coordination_Dist_", sites);
    save_as([table(repmat(["distance_km"; "population"], n, 1), VariableNames="value"), array2table(both, VariableNames=zones)], ...
        "_Coordination_Distances__Pop_", repelem(sites, 2, 1));
    save_as(table(km(:, 1), people(:, 1), VariableNames=["distance_km", "population"]), "_Base_Coordination_Dist_Pop_", sites);
end

    function save_as(t, name, site)
        % Write one table with its site column, and keep its name
        files(end + 1, 1) = set(1) + name + tag + ".xlsx";
        writetable([table(site, VariableNames="site"), t], fullfile(folder, files(end)));
    end
end
