function key = mc_draw_key_rev2(app, base_seed, draw_rev, site_label, draw_set)
%MC_DRAW_KEY_REV2 The random stream of each site, from the seed, the Rev number, and the site label.
%   key = MC_DRAW_KEY_REV2(app, base_seed, draw_rev, site_label) returns a
%   1-by-S struct array, one per site label, with
%     site_label, base_seed, draw_rev, draw_set, rule
%     text         what is hashed: the rule, base_seed, draw_rev, label, and
%                  for set 2 and up the set number
%     seed         0 to 2^32-1, from the first 8 hex digits of the hash
%     stream_base  a multiple of 16, from the last 8. mc_draw_uniform_rev2
%                  adds 4*(step - 1) + variable, 1 to 12
%   key = MC_DRAW_KEY_REV2(app, base_seed, draw_rev, site_label, draw_set)
%   returns the independent sets of draws in draw_set (whole numbers from
%   1), one row per set. Set 1, the default, hashes what it did before
%   there were sets, so its draws are the same as then.
%   The same inputs give the same draws on any computer. Nothing
%   else sets a draw: not the clock, the folder, the server, the number of
%   workers or chunks, or parallel_flag.
%   draw_rev is the Rev number, so a new Rev number gets new draws (
%   2026-12-28). To repeat an older Rev's draws, pass its number.
%
%   Errors: agg:DrawKey (two sites or sets get one stream, or an input that
%   isn't a whole number).
%
%   Library: stable_hash_rev1 (matlab_single_entry). mc_iter_seed_rev1 was
%   considered: it makes a 32-bit seed for each iteration, and about 10
%   pairs of 300,000 would match.
%
%   Rev2 checks its inputs and gives the same results as
%   mc_draw_key_rev1. Rev1 takes Inf and an empty site
%   label.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    base_seed (1, 1) double {mustBeFinite, mustBeLessThanOrEqual(base_seed, 9007199254740992)}    % flintmax: a larger one isn't exact
    draw_rev (1, 1) double {mustBeFinite, mustBeLessThanOrEqual(draw_rev, 9007199254740992)}
    site_label (1, :) string {mustBeNonempty, mustBeNonzeroLengthText, mustBeNonmissing}
    draw_set (1, :) double {mustBeNonempty, mustBeFinite} = 1
end
x = [base_seed, draw_rev];
if ~all(x >= 0 & x == round(x))
    error("agg:DrawKey", "base_seed (%g) and draw_rev (%g) must be whole numbers, 0 or more.", base_seed, draw_rev);
elseif ~all(draw_set >= 1 & draw_set == round(draw_set))
    error("agg:DrawKey", "The set of draws must be a whole number, 1 or more.");
end
rule = "agg-draws-1";
for k = numel(site_label):-1:1
    for m = numel(draw_set):-1:1
        parts = {char(rule), base_seed, draw_rev, char(site_label(k))};
        text = sprintf("%s|%.0f|%.0f|%s", rule, base_seed, draw_rev, site_label(k));
        if draw_set(m) > 1                         % set 1 keeps the draws of earlier runs
            parts{end + 1} = draw_set(m); %#ok<AGROW> one more part
            text = text + "|set " + draw_set(m);
        end
        % RANDOM: this hash sets the seed and the stream. Don't change parts or their order: saved draws depend on them
        h = stable_hash_rev1(parts);
        key(m, k) = struct(site_label=site_label(k), base_seed=base_seed, draw_rev=draw_rev, draw_set=draw_set(m), rule=rule, ...
            text=text, seed=hex2dec(h(1:8)), stream_base=16*hex2dec(h(9:16)));
    end
end
[~, first] = unique([[key.seed].', [key.stream_base].'], "rows");
if numel(first) < numel(key)
    twin = setdiff(1:numel(key), first);
    error("agg:DrawKey", "Two sites or sets have the same random stream: %s. Site labels must differ.", strjoin([key(twin).text], ", "));
end
end
