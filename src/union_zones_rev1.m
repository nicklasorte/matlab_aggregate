function out = union_zones_rev1(app, rev_folder, single_folder, receivers, reliability, opts)
%UNION_ZONES_REV1 The coordination zones: the union of the aggregate and single entry, as KML files and PEA impact.
%   out = UNION_ZONES_REV1(app, rev_folder, single_folder, receivers,
%       reliability) takes the finished aggregate Rev folder (through Part 2,
%   or Part 3 for the mitigation) and the finished single-entry Rev folder of
%   the same receivers. Both can be several folders. receivers is the
%   Locations sheet of the workbook, and reliability is the ITM time
%   percentage of the single-entry zones.
%
%   The aggregate part of each zone is the boundary of the transmitters that
%   turn off, and not the circle of the zone distance. The
%   single-entry part is the boundary of the grid points over the limit.
%   Both are convex.
%
%   Files in <first rev_folder>/union:
%     kml/phase<p>_<mitigation>.kml   one zone for each location, with its
%                                     name (location_zones_rev1)
%     phase<p>_<mitigation>_zones_by_area.xlsx   the zones over each PEA, urban
%                                     area, and census tract, by the boundary of
%                                     the area, and maps of the zones over the
%                                     most PEAs (zone_area_workbook_rev1)
%     part4_phase<p>                  the people and the PEA, urban area, and
%                                     tract tables of each mitigation, by the
%                                     centers of the tracts, as Part 4
%                                     writes them (part4_population_rev1)
%     phases_summary.xlsx             the people inside, for each phase and
%                                     mitigation
%   With last_phase blank for every receiver, there is one phase. The
%   mitigation names are Part 4's: part2_turnoff is no mitigation.
%
%   Output struct: folder, zones (merge_zones_rev1), summary
%   (part4_phases_rev1), phase, kml (the files), and areas
%   (a struct for each workbook: phase, mitigation, file, summary, and maps).
%
%   Name-value options: census, tf_recalc, and tf_maps, as in
%   part4_population_rev1, and area_census, the census option of
%   zone_area_workbook_rev1.
%
%   Errors: agg:Merge, and Part 4's.
%   Library: part4_phases_rev1, location_zones_rev1, aggregate_zone_kml_rev1,
%   zone_area_workbook_rev1.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app
    rev_folder (1, :) string {mustBeFolder}
    single_folder (1, :) string {mustBeFolder}
    receivers table {must_have_columns_rev1(receivers, ["data_label1", "site_id", "last_phase"])}
    reliability (1, 1) double {mustBePositive, mustBeLessThan(reliability, 100)}
    opts.census struct = struct([])
    opts.area_census struct = struct([])
    opts.tf_recalc (1, 1) logical = false
    opts.tf_maps (1, 1) logical = true
end
if all(isnan(receivers.last_phase))
    receivers.last_phase(:) = 1;
end
label = string(receivers.data_label1);
site = string(receivers.site_id);
blank = ismissing(site) | strip(site) == "";
receivers.site_id = site;
receivers.site_id(blank) = label(blank);
folder = fullfile(rev_folder(1), "union");
p4 = part4_phases_rev1(app, rev_folder, {}, receivers, folder, census=opts.census, tf_recalc=opts.tf_recalc, tf_maps=opts.tf_maps, ...
    single_entry=single_folder, single_reliability=reliability, tf_circle=false);

kml = fullfile(folder, "kml");
if ~isfolder(kml)
    mkdir(kml);
end
files = strings(0, 1);
areas = struct(phase={}, mitigation={}, file={}, summary={}, maps={});
c = opts.area_census;
if isempty(c)
    c = p4_load_census_rev1();
end
c = p7_boundaries_rev1(c, true);                   % once, for every workbook
for p = p4.phase
    z = p4.merged(ismember(p4.merged.data_label1, label(receivers.last_phase >= p.number)), :);
    for m = unique(p.part4.summary.mitigation, "stable").'
        rows = z(z.mitigation == m & z.shape == "hull", :);
        if isempty(rows)                           % only sites with no finished result
            continue
        end
        by_place = location_zones_rev1(app, rows, receivers);
        file = aggregate_zone_kml_rev1(app, by_place, fullfile(kml, "phase" + p.number + "_" + m + ".kml"));
        if file ~= ""
            files(end + 1, 1) = file; %#ok<AGROW> a few files
        end
        book = fullfile(folder, "phase" + p.number + "_" + m + "_zones_by_area.xlsx");
        q = zone_area_workbook_rev1(app, by_place, book, census=c, tf_maps=opts.tf_maps, ...
            about=sprintf("Protection phase %d, mitigation: %s. Single entry is at %g%% of the time.", p.number, replace(m, "part2_turnoff", "none"), reliability));
        areas(end + 1) = struct(phase=p.number, mitigation=m, file=book, summary=q.summary, maps=q.maps); %#ok<AGROW>
        fprintf("%s\n", book);
    end
end
out = struct(folder=folder, zones=p4.merged, summary=p4.summary, phase=p4.phase, kml=files, areas=areas);
end
