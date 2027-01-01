# matlab_aggregate

DRAFT//PRE-DECISIONAL

MATLAB code that finds how far from a receiver the transmitters of a network
have to turn off, or lower their power, so that their **aggregate** interference
stays under the receiver's limit. One Excel workbook holds every input, and one
file, `run_aggregate_rev1.m`, runs every part.

| Part | What it does |
|---|---|
| 0 | Reads the workbook, and finds the towers (or handsets) around each receiver |
| 1 | Path loss (ITM with terrain) and clutter (ITU-R P.2108) for every path |
| 2 | Monte Carlo: which transmitters turn off, and the zone distance, by binary search |
| 3 | Mitigation: which towers turn off and which only lower their power |
| 4 | The people inside each zone, by census tract, urban area, and PEA |

## Quick start

1. Download [`init_aggregate_starter_rev1.m`](init_aggregate_starter_rev1.m) into an
   empty folder.
1. Open it in MATLAB, and press **Run**.

The script downloads the code and the terrain, runs a made-up example through every
part, and prints the total time. No GitHub account is needed. To run your own
workbook, put it in the same folder, and set `excel_file` and `rev_number` at the top
of the script.

To also run single entry and join the two zones, use
[`init_union_starter_rev1.m`](init_union_starter_rev1.m) in the same way. See
[Join the two zones](#join-the-two-zones).

The rest of this page is for setting up the code yourself.

## Before you start

- MATLAB R2025b with Mapping Toolbox and Statistics and Machine Learning Toolbox.
  Parallel Computing Toolbox is optional.
- [matlab_single_entry](https://github.com/nicklasorte/matlab_single_entry), at the
  commit in `config/dependencies_rev1.csv`, with its submodules:

  ```bash
  git clone --recurse-submodules https://github.com/nicklasorte/matlab_single_entry
  ```

- A folder for the ITM terrain tiles. Missing tiles are downloaded there.

## Run the example

```matlab
addpath("src", "examples")
setenv("MATLAB_SINGLE_ENTRY", "/path/to/matlab_single_entry")
setenv("MATLAB_ITM_TERRAIN_DIR", "/path/to/terrain")
book = make_example_workbook_rev1("example_run");
result = run_aggregate_rev1("workbook", book, "rev_folder", "example_run/Rev1", ...
    "check_only", false, "stop_after", "part3");
```

The job is made up: two receivers and 400 towers in Kansas. By default,
`check_only` is true, and the run only checks the workbook and prints the job.

## Make your own workbook

`make_aggregate_template_rev1("my_inputs.xlsx")` writes a blank workbook. Its
`README` sheet explains every input. The main sheets are the following:

- `Locations`: one row for each receiver. `array_mitigation` holds the EIRP
  reductions that Part 3 tries there, such as `0:10:30`. 0 alone skips Part 3.
- `Run`: one value in each row, for every receiver.
- `Selectivity`: the receivers' selectivity curves, for the FDR.

Put the tower file beside the workbook. It has the columns `Latitude`,
`Longitude`, `Height_M`, `AZI`, and `ID`.

### Time percentages

`reliability` lists the ITM time percentages that path loss is computed for. By default,
the random draws use the whole list. Two optional inputs narrow the draws:

- `move_list_reliability`: for the list of towers that turn off
- `agg_check_reliability`: for the check of the total

To use 50% every time, set both to `50`. Each value has to be on `reliability`.

### Path loss that runs can share

Path loss is the longest step. Set `pathloss_library` in `run_aggregate_rev1` to a folder,
and runs with the same towers, receivers, and path loss settings compute it once. A run
with another protection level, tower power, or set of draws then copies the finished
files. Part 1 checks each copy against its own inputs and code, and computes it again if
anything differs.

## Single entry

`run_mode` on the `Run` sheet is `aggregate` by default. `single_entry` finds
where one transmitter by itself exceeds the limit, and `both` runs the two.
Single entry needs `tx_height_m`, `grid_spacing`, and `single_reliability`. Its
results are in `single_entry/Rev<number>`, beside the aggregate's Rev folder. A
coarse grid makes the zones too small, so compare with a 1 km grid.

Single entry uses the same `tf_clutter` as the aggregate. To give it another setting, use
`single_tf_clutter`.

## Join the two zones

With `run_mode` `both` and `stop_after` `part4`, the last step joins the two zones of
each receiver. The aggregate part is the boundary of the transmitters that turn off.
The results are in the `union` folder of the Rev folder, for each protection phase and
mitigation:

- `kml/`: one zone for each location, with its name
- `phase<p>_<mitigation>_zones_by_area.xlsx`: the zones over each PEA, urban area, and
  census tract, and the zones over several of them. A zone counts when it overlaps
  the boundary of the area
- PNG maps of the zones over the most PEAs

`union_reliability` picks the time percentage of the single-entry zones, 50 by default.
At 50%, a new transmitter just outside a zone can still exceed the limit alone for part
of the time.

## Repeat a run

The random draws depend on the seed, the number of the Rev folder, and the site
label. Anyone who runs the same workbook in a folder with the same Rev number
gets the same result. Several computers can work in one Rev folder.

## Test

```matlab
runtests("tests")
```

Tests that need `matlab_single_entry` or the census data are filtered when it
isn't there. On macOS, run a few test files at a time: MATLAB can hang after many
parallel pools.

## Limits

- Path losses are drawn independently for each path. Losses that rise and fall
  together can put the aggregate higher.
- One pointing for each receiver. There is no rotating antenna yet.
- The EIRP of a transmitter is one value, not a distribution.
