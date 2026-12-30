function ranges = mc_chunk_ranges_rev1(app, mc_size, num_chunks)
%MC_CHUNK_RANGES_REV1 Split the Monte Carlo iterations into 24 to 64 chunks.
%   ranges = MC_CHUNK_RANGES_REV1(app, mc_size) returns C-by-2: the first
%   and last iteration of each chunk. The count is the old rule
%   (dynamic_mc_chunks_rev1): one chunk for each 1,000 iterations, at least
%   24 and at most 64, and never more than mc_size. It depends on mc_size
%   alone, so every server builds the same chunks. The chunks differ by one
%   iteration at most.
%   ranges = MC_CHUNK_RANGES_REV1(app, mc_size, num_chunks) sets the count.
%   Results don't depend on it.
%
%   DRAFT//PRE-DECISIONAL.

arguments
    app %#ok<INUSA> app keeps the shared call signature
    mc_size (1, 1) double {mustBeInteger, mustBePositive}
    num_chunks (1, 1) double {mustBeInteger, mustBePositive} = min(64, max(24, ceil(mc_size/1000)))
end
num_chunks = min(num_chunks, mc_size);
edges = floor((0:num_chunks).'*mc_size/num_chunks);
ranges = [edges(1:end - 1) + 1, edges(2:end)];
end
