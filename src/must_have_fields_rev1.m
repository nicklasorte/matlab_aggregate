function must_have_fields_rev1(s, names)
%MUST_HAVE_FIELDS_REV1 Argument check: a struct has every field that the function reads.
%   MUST_HAVE_FIELDS_REV1(s, names) stops when s isn't a struct, or doesn't
%   have a field of names. The error lists the missing ones. Use it in an
%   arguments block: S (1, 1) struct {must_have_fields_rev1(S, ["id", "dist_km"])}.
%   Other fields are allowed.
%
%   Error: agg:Input. Built-in: isfield.
%
%   DRAFT//PRE-DECISIONAL.
if ~isstruct(s)
    error("agg:Input", "Value must be a struct. It is a %s.", class(s));
end
lost = names(~isfield(s, names));
if ~isempty(lost)
    error("agg:Input", "The struct has no field %s.", strjoin(lost, ", "));
end
end
