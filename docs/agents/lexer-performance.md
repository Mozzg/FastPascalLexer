# Lexer performance

Read before any edit of `Source/uPasLexer.pas`, `Source/uPasLexerTypes.pas`
or `Source/uPasExceptions.pas` (linked right before the lexer, so it shifts
the lexer's code). Raw tokenization speed is the main design goal of the
lexer; the rules below are mandatory for it, above all for its hot path
(`NextToken*` and the `*Handler` methods).

## Measure every hot-path change

Measure every change of the lexer hot path with `Benchmark\bench-compare.cmd` (below)
and put into the report its `MedianOfMedianMsBefore`,
`MedianOfMedianMsAfter`, `DiffPercent` and `LayoutKey[...]` lines. **If
`MedianMs` gets more than 2 % worse (`Verdict: SLOWER`), stop and ask the
user** whether to keep the change: give both values and the layout lines, and
do not decide on your own, also when the layout may explain the difference.

A speed change must not change the tokens: run `PasDump\lexer-compare.cmd` too and
expect `Result: SAME` (`pas-dump.md`).

## Rules

- **No allocations on the hot path.** `NextToken` and all `*Handler` methods
  must not allocate strings, objects, or dynamic arrays. Token text is produced
  lazily by `TokenString` (a `SetString` off `FStartPtr`). Never cache an
  intermediate `string` per token.
- **Dispatch via lookup tables, not chained comparisons.** Character dispatch
  uses `FRunHandlers: array[#0..#127] of TRunProcedure`; keyword lookup uses the
  class-level prefix tree `FPrefixTreeRoot` plus `FCharHashTable` for O(1)
  character hashing. Add to the tables, do not replace them with `case`
  over characters inside the hot loop.
- **Pointer arithmetic over index math.** Keep `PChar` cursors (`FStartPtr +
  index`) and `Cardinal`/`Integer` indices; avoid `AnsiChar`/`Char` conversions
  in inner loops.
- **Use `Move`, `CompareMem`, `FillChar`, `SetLength` sizing once.** Copying
  lexer state copies only the leading fixed-size part with a single `Move` and
  then deep-copies the two dynamic arrays (see `TPasLexerState.CopyFrom`).
- **Pack records that are copied by raw pointer** (`TPasLexerState` is
  `packed` for this reason).
- **Initialize shared read-only data once.** Class constructors
  (`ClassCreate`/`ClassDestroy`) build the hash table and prefix tree; guard
  with `Assigned` checks.
- **Use `inline` sparingly and only where it wins**, and gate it so it can be
  turned off for debugging: `{$IFDEF RELEASE} inline;{$ENDIF}`.
- **Prefer sets and `in` tests** for token classification, and constants for
  message strings instead of building them per call.
- **Do not add indirection that a benchmark would notice** — no interfaces,
  virtual calls, or RTTI in the lexing loop.
- **No nested routine may touch a local of a hot loop.** A local that a
  nested routine reads or writes cannot live in a register in its parent: in
  a scanner loop this cost ~28 %. Pass values as parameters or inline the
  code.
- **Code layout moves the speed.** The speed of the hot routines depends on
  their offset within a 64-byte block. `uPasLexer` has `{$CODEALIGN 16}`
  (16 is the largest value Delphi 11 accepts, 32 and 64 give E1030): with it
  the layout alone moves `MedianMs` by ~2–2.5 % instead of up to 8 % on Win32
  (Win64 aligns routines to 16 bytes anyway). Everything linked before the
  lexer shifts it. The lexer does not depend on the parser, so it is linked
  right after `uPasLexerTypes` and `uPasExceptions`, before the parser units,
  and parser edits do not move it; keep it so: the lexer units and
  `uPasExceptions` (only `EPasBaseException` and the messages) must not use
  parser units. New fields or public methods of the lexer classes
  shift all routines too (RTTI and VMT come first in the unit's code). New
  fields of `TPasLexerState` go after the hot fields.
- **Keep the 64-bit build in mind.** Both Win32 and Win64 are built and
  tested; use `NativeInt`/`NativeUInt` for pointer-sized values and never
  cast pointers to `Integer`/`Cardinal`.
- **Keep memory manager in mind.** TestApp links FastMM5
  (`Source/ThirdParty/FastMM5/FastMM5.pas`); performance measurements and
  allocations are done with `THighResolutionStopwatch` /
  `TMeasureThread` (`uPasLexerPerformance.pas`). Keep the lexer itself
  allocation-free so these measurements stay meaningful.

## Comparing two variants: `Benchmark\bench-compare.cmd`

`Benchmark\bench-compare.cmd` (logic in `Benchmark\bench-compare.ps1`) does
the whole comparison; run it in the
background, the builds and 16 benchmark runs take minutes:

1. Builds the "before" variant from a commit (`-Base`, default `HEAD`) in
   `%TEMP%\LexerBenchmarkCompare` (cached per commit and platform), or takes
   `-BeforeExe`.
2. Builds the working tree with `build.cmd Benchmark/LexerBenchmark.dproj
   Release <Platform> map` (or takes `-AfterExe`) and copies the executable
   and the map file away, so later builds do not replace them.
3. Runs both variants `-Rounds` times (default 8), alternating, over
   `-File` (default `UnitTests\TestData\VirtualTrees.pas`), and compares the
   medians of their `MedianMs` values.
4. Compares the offsets modulo 64 of the routines of `uPasLexer` in both map
   files.

Other parameters: `-Platform Win32|Win64` (compare numbers in `Win32`),
`-WorkDir <folder>`. An `-BeforeExe` / `-AfterExe` executable needs
`LexerBenchmark.map` from the same build next to it.

From Git Bash, a parameter value with a space (`-File "C:\Program Files
(x86)\..."`) breaks `./Benchmark/bench-compare.cmd`: the repository path has a space
too, and cmd.exe strips the wrong quotes before the script starts ("'C:\GitHub'
is not recognized"). Call the PowerShell script directly then:
`powershell -NoProfile -ExecutionPolicy Bypass -File Benchmark/bench-compare.ps1 -File "C:\Program Files (x86)\..."`.
Values without spaces, and calls from PowerShell, work with
`Benchmark\bench-compare.cmd`.

Output, one `Key: Value` line each, ending with `Result: OK`:

- `RoundMedianMs[N]`: both `MedianMs` values of a round.
- `TokensBefore` / `TokensAfter`: a difference means the variants tokenize
  the file differently (also printed as a warning).
- `MedianOfMedianMsBefore` / `MedianOfMedianMsAfter`, `DiffPercent` (positive
  is slower); `MedianOfMinMs*` for a second view.
- `LexerCodeBytes`: code size of `uPasLexer` before and after.
- `LayoutKey[<routine>]`: offset modulo 64 of `NextToken`,
  `GetIdentifierKindWithTree`, `IdentifierHandler`, `SpaceHandler` and
  `CRHandler`, `moved` when it changed. If any moved, up to ~2.5 % of the
  difference can come from the layout alone (`LayoutNote`): say so in the
  report. The same layout built twice reproduces within ~0.2 %.
- `LayoutHotMoved` / `LayoutHotRoutines`: other hot-path routines
  (`NextToken*`, `*Handler`, `SkipToIdentifierEnd`) that moved;
  `LayoutColdMoved`: count of moved cold routines; `LayoutNewRoutines` /
  `LayoutRemovedRoutines`.
- `Verdict`: `OK`, or `SLOWER` above 2 %.
- `Warning:` lines: a tracked `*.res` file rewritten by the build (restore it
  unless the task is about resources), different token counts.

Exit codes: 0 compared (read `Verdict`), 1 invalid parameter or missing file,
2 build failed (the log path is printed), 3 benchmark failed, 4 unexpected
error.

## The benchmark itself

`Benchmark\LexerBenchmark.dproj` is a console benchmark (FastMM5 linked, like
TestApp). Each pass is `SetData` + `while NextToken do` over the whole text,
without `TokenString`. A validation pass checks that the text is tokenized
without errors, then warm-up passes and measured passes run at high process
priority with power throttling disabled, and every measured pass must yield
the same token count. The warm-up lasts until both a minimum pass count and a
minimum duration are reached: an idle CPU needs up to ~10 ms to reach its full
clock, and passes started earlier are up to ~2 times slower.

- Noise: back-to-back runs usually differ by 0.5–1 % (up to 2–3 % on a busy
  machine), single passes by up to ±10-15 %, and series taken at different
  times differ by up to ~4 % because of other load on the machine. This is
  why variants are compared only within one alternating series of 8 rounds.
- Run by hand: `build.cmd Benchmark/LexerBenchmark.dproj Release Win32 map`,
  then `Exe\LexerBenchmark.exe` (defaults: warm-up of at least 10 passes and
  at least 200 ms, then 500 measured passes over
  `UnitTests\TestData\VirtualTrees.pas`, about 3 s). Switches (`-` or `/`,
  value as the next parameter or after `:`): `-file <path>`,
  `-iterations <n>`, `-warmup <n>` (minimum warm-up passes),
  `-warmuptime <ms>` (minimum warm-up duration), `-trace` (also print every
  measured pass in run order), `-help`.
- Output: one `Key: Value` line each (`Build`, `Priority`, `PowerThrottling`,
  `File`, `FileSizeBytes`, `Characters`, `Tokens`, `WarmupPasses`,
  `WarmupMs`, `Iterations`, `MinMs`, `MedianMs`, `MeanMs`, `MaxMs`,
  `MedianMBPerSecond`, `MedianMTokensPerSecond`; with `-trace` also
  `PassMs[N]` for every measured pass), ending with `Result: OK`.
- Exit codes: 0 success, 1 input file not found, 2 invalid parameter,
  3 lexer error (exception, unbalanced counters or a changed token count),
  4 unexpected error. On failure the error goes to stderr and stdout ends with
  `Result: FAILED (exit code N)`.
- Started in a console window of its own (from the IDE or Explorer), the
  benchmark waits for Enter before exiting so the output stays readable. It
  does not wait when started from a command prompt or with redirected input
  or output, so automated runs never block.
- The map file belongs to the last build with `map`; a later build without it
  leaves it stale (`bench-compare.cmd` refuses a map written more than 2
  minutes apart from its executable).
- The numbers are lower than TestApp's "Start time test", which also calls
  `TokenString` for every token. Compare only runs of the same build variant
  on the same machine.
