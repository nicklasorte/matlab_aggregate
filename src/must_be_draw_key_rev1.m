function must_be_draw_key_rev1(key)
%MUST_BE_DRAW_KEY_REV1 Validator: key names one or more random streams.
%   MUST_BE_DRAW_KEY_REV1(key) checks that each element of key
%   (mc_draw_key_rev2) has a seed, 0 to 2^32 - 1, and a stream_base, a
%   multiple of 16 below 2^36. Another stream_base can share a stream with
%   another site.
%
%   For an arguments block. Errors: agg:DrawKey.
%
%   DRAFT//PRE-DECISIONAL.

if isempty(key) || ~all(isfield(key, ["seed", "stream_base"]))
    error("agg:DrawKey", "The key needs a seed and a stream_base: take it from mc_draw_key_rev2.");
end
for k = reshape(key, 1, [])
    s = k.seed;
    b = k.stream_base;
    if ~(isnumeric(s) && isscalar(s) && s >= 0 && s < 2^32 && s == round(s) && isnumeric(b) && isscalar(b) && b >= 0 && b < 2^36 && mod(b, 16) == 0)
        error("agg:DrawKey", "The seed or stream_base of the key is out of range: take the key from mc_draw_key_rev2.");
    end
end
end
