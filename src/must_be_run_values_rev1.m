function must_be_run_values_rev1(R, need)
%MUST_BE_RUN_VALUES_REV1 Validator: R has the named run values, each of them usable.
%   MUST_BE_RUN_VALUES_REV1(R, need) checks the fields of R
%   (mc_site_tables_rev1) that need lists:
%     mc_size           whole number, 1 or more
%     percentile        0 to 100 (percent), as many as limit_dbm
%     limit_dbm         finite (dBm), one for each criterion
%     margin, move_list_margin   one finite number (dB)
%     tf_full_turnoff   0 or 1
%
%   For an arguments block. Errors: agg:RunValues.
%
%   DRAFT//PRE-DECISIONAL.

lost = need(~isfield(R, need));
if ~isempty(lost)
    error("agg:RunValues", "The run values have no %s.", strjoin(lost, ", "));
end
for name = need
    x = R.(name);
    ok = (isnumeric(x) || islogical(x)) && isreal(x) && ~isempty(x) && all(isfinite(x), "all");
    if ok
        switch name
            case "mc_size"
                ok = isscalar(x) && x >= 1 && x == round(x);
            case "percentile"
                ok = all(x >= 0 & x <= 100) && numel(x) == numel(R.limit_dbm);
            case "limit_dbm"
                ok = isvector(x);
            case "tf_full_turnoff"
                ok = isscalar(x) && ismember(x, [0 1]);
            otherwise
                ok = isscalar(x);
        end
    end
    if ~ok
        error("agg:RunValues", "%s can't be used: %s.", name, strjoin(compose("%g", double(x(:))), " "));
    end
end
end
