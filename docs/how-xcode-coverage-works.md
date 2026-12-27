# How Xcode and Swift test coverage works

This page explains where the coverage data that swift-coverage reads comes from, and what is (and
isn't) in it. You don't need any of this to use the tool, but it explains why the tool exists and why
its results look the way they do.

## The pipeline

When you run tests with coverage enabled, the same sequence happens whether you use `swift test` or
`xcodebuild test`:

1. **The compiler instruments your code.** With coverage on, `swiftc` adds counters to the compiled
   code, one per *region* (a span of source that runs as a unit) plus a map from each counter back to
   a source range.
2. **The tests run and write raw counts.** Each test process writes a `.profraw` file when it exits,
   holding the counter values from that run.
3. **The raw files are merged into a `.profdata` file.** `Coverage.profdata` is the merged result for
   the whole test run. It is a binary file, not meant to be read directly.
4. **A report is produced by combining the `.profdata` with the compiled binaries.** The binaries
   hold the region-to-source map. Without them the counts are just numbers. This is what `llvm-cov`
   does, and it is what Xcode's coverage UI does under the hood.

SwiftSyntax plays no part in this. It's used by swift-coverage afterwards, to read your *source*
(see [Where SwiftSyntax fits](#where-swiftsyntax-fits)).

## Where the files are

**`swift test`**: coverage lives under `.build/`. Run `swift test --show-codecov-path` to print the
path to the ready-made JSON export.

**`xcodebuild test`**: everything lives under the derived data folder. swift-coverage passes
`-derivedDataPath` explicitly (default `<package>/.build/swift-coverage-xcode`) so it can find the
files afterward. A real run looks like this:

```
<derivedDataPath>/
  Build/
    ProfileData/<UUID>/
      Coverage.profdata            # merged counts for the run
      <UUID>-<pid>.profraw         # raw counts, one per test process
    Products/ ...                  # the built .app / .framework / .xctest binaries
  Logs/Test/
    Test-<Scheme>-<date>.xcresult  # Xcode's result bundle (what the Report navigator shows)
```

With a default derived data location, Xcode puts the same layout under
`~/Library/Developer/Xcode/DerivedData/<Project>-<hash>/`.

## Two ways to read it

| Tool | Command | Granularity |
|---|---|---|
| `xccov` | `xcrun xccov view --report --json <xcresult>` | Per file and per function: a covered-lines percentage. |
| `llvm-cov` | `xcrun llvm-cov export -instr-profile=Coverage.profdata <binaries>` | Per source region, with line and column ranges and execution counts. |

`xccov` is what most CI dashboards and Xcode's UI use. It answers "how much of this function ran?",
which is too coarse to say *which* `case` in a `switch` never ran. swift-coverage therefore uses
`llvm-cov export`, passing every binary that could contain instrumented code (the app, frameworks
and test bundles). Passing only the test bundle misses code that runs inside an app-hosted test
target.

## What the export JSON contains

`llvm-cov export` writes JSON of type `llvm.coverage.json.export`. The parts that matter here:

- `data[0].files[]`: one entry per source file, with line `segments` and a `summary`.
- `data[0].functions[]`: one entry per instrumented function, with its `filenames` and its
  `regions`.
- Each **region** is an array:
  `[lineStart, columnStart, lineEnd, columnEnd, executionCount, fileID, expandedFileID, kind]`.

An `executionCount` of `0` means that region never ran. That one number is the signal swift-coverage
reads.

## Why there's no branch data

The same JSON has a `branches` array on each function, and for C, C++ and other languages it holds
true/false counts for each condition. In a real Swift export, **it is empty**:

```json
{ "name": "...", "branches": [], "mcdc_records": [], "regions": [[9, 45, 45, 6, 0, 0, 0, 0], ...] }
```

The Swift compiler emits regions but not branch regions, so a tool can't ask "was this condition
ever false?" from coverage data alone. That's the gap swift-coverage fills: it reads the source with
SwiftSyntax to find each decision (`if`/`else` body, `guard` failure, `switch` case, and so on),
then looks up the region that contains it and checks its count.

This is also why the matching is a heuristic. A decision has to be mapped onto whichever region the
compiler happened to emit for it, and `switch` cases in particular never line up exactly. See
[SEMANTICS.md](../SEMANTICS.md) for how confidence and evidence record this.

## Where SwiftSyntax fits

SwiftSyntax is a parsing library. It reads Swift source files into an in-memory syntax tree. It does
**not** produce coverage data, and it does not write report files of its own. swift-coverage walks
that tree to find decisions and their source ranges, then compares those ranges against the regions
above.

## Looking at the data yourself

```sh
# Where is the merged profile and the xcresult?
find <derivedDataPath> -name Coverage.profdata -o -name "*.xcresult"

# Function-level summary, as Xcode shows it
xcrun xccov view --report --json <path>.xcresult

# Region-level export, as swift-coverage reads it
xcrun llvm-cov export -instr-profile=<path>/Coverage.profdata <binary> > export.json

# swift-coverage keeps its own copy after an --scheme run
<derivedDataPath>/swift-coverage-export.json
```

You can also re-run the check on an existing export without re-running the tests:
`swift-coverage . --skip-tests --coverage-json <path>`.
