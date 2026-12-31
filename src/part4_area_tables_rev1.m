function files = part4_area_tables_rev1(app, r, folder, tag)
%PART4_AREA_TABLES_REV1 The old code's Excel tables by PEA and urban area, for one set of zones.
%   files = PART4_AREA_TABLES_REV1(app, r, folder, tag) takes r, the tables
%   of s5_encumbrance_tables_rev1, writes five Excel files to folder, and
%   returns their names. The columns, their order, and the rows are those of
%   scrap_data_pop_geo_id_pea_ua_2023_rev10 and zone_pea_list_rev1:
%     PEA_2Col_<tag>.xlsx         every PEA: PEA_Name, PEA_Number,
%                                 PEA_Population, Encumbered, Unencumbered
%     PEA_<tag>.xlsx              every PEA: PEA_Name, PEA_Number,
%                                 PEA_Population, XOR_Percentage (one zone),
%                                 Overlap_Percentage (two or more),
%                                 Available_Percentage (none)
%     UrbanArea_2Col_<tag>.xlsx   every urban area: UA_Name, UA_Number,
%                                 UA_Population, Encumbered, Unencumbered
%     Zone_PEA_2Col_<tag>.xlsx    PEAs with a tract inside a zone: PEA_Name,
%                                 PEA_Number, Zone_Location (the zones)
%     FREE_<tag>.xlsx             Percentage_Unencumbered, all PEAs together
%   As in the old files, a "percentage" is a share from 0 to 1. An area with
%   no people gives a blank cell.
%
%   Built-in: writetable.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    r (1, 1) struct {must_have_fields_rev1(r, ["pea", "urban_area"])}
    folder (1, 1) string {mustBeFolder}
    tag (1, 1) string
end
files = ["PEA_2Col_"; "PEA_"; "UrbanArea_2Col_"; "Zone_PEA_2Col_"; "FREE_"] + tag + ".xlsx";
p = r.pea;
u = r.urban_area;
free = @(t) (t.population - t.encumbered_population)./t.population;
save_as = @(t, k) writetable(t, fullfile(folder, files(k)));
save_as(table(p.pea_name, p.pea_number, p.population, p.encumbered_population./p.population, free(p), ...
    VariableNames=["PEA_Name", "PEA_Number", "PEA_Population", "Encumbered", "Unencumbered"]), 1);
save_as(table(p.pea_name, p.pea_number, p.population, p.exclusive_population./p.population, p.overlap_population./p.population, free(p), ...
    VariableNames=["PEA_Name", "PEA_Number", "PEA_Population", "XOR_Percentage", "Overlap_Percentage", "Available_Percentage"]), 2);
save_as(table(u.ua_name, u.ua_number, u.population, u.encumbered_population./u.population, free(u), ...
    VariableNames=["UA_Name", "UA_Number", "UA_Population", "Encumbered", "Unencumbered"]), 3);
in = p.zone_ids ~= "";
save_as(table(p.pea_name(in), p.pea_number(in), replace(p.zone_ids(in), ";", ", "), ...
    VariableNames=["PEA_Name", "PEA_Number", "Zone_Location"]), 4);
save_as(table(sum(p.population - p.encumbered_population)/sum(p.population), VariableNames="Percentage_Unencumbered"), 5);
end
