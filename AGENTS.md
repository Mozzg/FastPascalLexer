# AGENTS.md

Guidelines for AI agents and contributors working in this repository.

This project is a high-performance Pascal tokenizer/lexer and parser for the
Delphi 11 Alexandria compiler. The main deliverable is `TPasLexer` in
`Source/uPasLexer.pas`, a lexer whose single most important design goal is raw
tokenization speed. Every change must respect that goal.

Repository layout:

- `Source/` — all units of all projects (the project folders hold no `.pas`
  files, see "Source folder" in section 2):
  - `uPasLexer.pas`, `uPasLexerTypes.pas` — the lexer `TPasLexer`, token kinds
    and the keyword table.
  - `uPasParser.pas`, `uPasParserGrammar.pas`, `uPasParserTypes.pas` — the
    parser (see section 3).
  - `uPasExceptions.pas` — the base exception class `EPasBaseException` and
    the messages of the lexer and parser exceptions. The exception classes
    live in their units: `EPasLexerException` in `uPasLexer`,
    `EPasParserException` in `uPasParserTypes`, `EPasGrammarParserException`
    in `uPasParserGrammar`.
  - `uPasParserSettings.pas` — a stub for future parser settings; not used yet.
  - `uPasLexerPerformance.pas` — measurement tools (`THighResolutionStopwatch`,
    `TMeasureThread`) used by TestApp; not part of the lexer.
  - `TestuPasLexer.pas`, `TestuPasLexerAdditional.pas`, `TestuPasParser.pas`,
    `TestuCodeStyleProfile.pas` — the DUnit tests (section 4).
  - `uLexerBenchmark.pas`, `uLexerBenchmarkConsts.pas` — the console benchmark.
  - `uCodeStyle*.pas` — the code style feature of the IDE plugin, with the
    code style profile (`uCodeStyleProfile*.pas`: settings of the rules, not
    used by the check yet); `uWizard*.pas`, `uBaseFeature.pas`,
    `uFeatureCollection.pas` — the copy of the DICE framework it runs on (see
    `IDEPlugin/README.md`).
  - `Forms/` — the forms and frames (`.pas` with `.dfm`): `uMainTest` of
    TestApp, `ufmWizardSettings` and `ufrBaseSettings` of the IDE plugin,
    `ufmCodeStyleProfile` (the profile dialog) of the code style feature.
  - `ThirdParty/FastMM5/` — the FastMM5 memory manager, a git submodule
    (`pleriche/FastMM5`, pinned commit) used by TestApp.
- `TestApp/` — VCL GUI test/benchmark application (`TestApp.dpr`).
- `UnitTests/` — DUnit test project (`PasLexerTests.dpr`) and `TestData/`.
- `Benchmark/` — console benchmark of the lexer speed (`LexerBenchmark.dpr`,
  see section 5).
- `IDEPlugin/` — test IDE plugin (DLL expert) `CodeStyleExpert.dpr` that checks
  the code style of the compiled units with the parser; its feature is later
  moved to the DICE plugin (see `IDEPlugin/README.md`).
- `build.cmd`, `test.cmd` — build and test scripts (see section 5).
- `PascalLexerGroup.groupproj` — the group project (TestApp, PasLexerTests,
  LexerBenchmark, CodeStyleExpert), the repository entry point.

Fresh clone setup:

1. Fetch the FastMM5 submodule (TestApp does not compile without it; the unit
   tests do): `git submodule update --init`, or clone with
   `--recurse-submodules`.
2. The benchmarks (`LexerBenchmark` and TestApp's "Start time test") read
   `UnitTests/TestData/VirtualTrees.pas` (VirtualTreeView 5.3.0, ~1.4 MB,
   MPL 1.1 / LGPL), which is not stored in the repository. Download it into
   `UnitTests/TestData/`:
   `https://raw.githubusercontent.com/JAM-Software/Virtual-TreeView/V5.3.0/Source/VirtualTrees.pas`.
   Without the file everything else works; the benchmarks only report that
   the file is missing.

---

## 1. Code style

The company-wide Delphi code style is not stored in this repository. It is
the user rule `~/.claude/rules/delphi-code-style.md` on the developer's
machine; Claude Code loads it when it reads or edits a `.pas`, `.dpr` or
`.dpk` file. Section 2 adds project-specific details and exceptions; where
they differ from the company code style, section 2 takes precedence.

---

## 2. Project-specific rules

The rules below add project-specific details and exceptions to the company
code style (section 1); where they differ from it, they take precedence.

### Exceptions to the company code style

- **DUnit test names.** Test units are named `Test<UnitName>` (e.g.
  `TestuPasLexer`) and test classes `Test<ClassName>` (e.g. `TestTPasLexer`),
  following the DUnit wizard convention instead of the `u`/`T` prefix rules.
- **TestApp has no main application class.** TestApp is an internal test
  stand; its state may live in the form (`TfmMainTest`).
- **Parameter prefix `A`** is mandatory for every parameter, except when a
  method overrides or mirrors an RTL/VCL signature: `Sender` in event
  handlers, `Msg`/`Args` as in `Exception.CreateFmt`, `Value` in
  IDE-generated property setters.
- **Comment language.** Comments may be written in English or Russian.
  Identifiers stay English.

### Additional rules

- **Source folder.** All units of all projects (`.pas`, and `.dfm` of forms)
  live in `Source/`, the forms and frames in `Source/Forms/`; a project folder
  (`TestApp/`, `UnitTests/`, `Benchmark/`, `IDEPlugin/`) holds only the
  project files (`.dpr`, `.dproj`, `.res`, scripts, docs), never a `.pas` file.
  A new unit goes to `Source/` and is referenced as `..\Source\<unit>.pas`
  (`..\Source\Forms\<unit>.pas` for a form) in the `.dpr` and the `.dproj`.
  Exceptions: `Source/ThirdParty/` and the test input in `UnitTests/TestData/`.
- **Unit headers.** The prefix comment blocks of the lexer/parser units
  document the class, author, license and version; preserve this header
  format for new units.
- **Line endings.** CRLF for all source files.
- **Line length.** In new and modified code a line must not exceed 160
  characters (a hard limit). Do not rewrap existing long lines the task does
  not touch.
- **No inline variables.** Inline `var` declarations inside a block and
  `for var` loops are forbidden; declare all locals at the start of the
  method.
- **Language features on the lexer hot path.** Generics and anonymous methods
  are allowed in general, but not on the lexer hot path (`NextToken*` and the
  `*Handler` methods): no anonymous methods there (they allocate and are
  called through an interface) and no generic collections — only the existing
  `TArray<>` fields of `TPasLexerState`.
- **No saved code style profiles exist yet.** No profile has been saved with an
  earlier version of the catalog (`uCodeStyleProfileCatalog.pas`), neither in
  the IDE settings nor as a file. Rules and options may be renamed, split,
  merged or removed, and an option may change its kind, without migrating old
  XML settings, without tests for old profiles, and without mentioning such
  profiles as a limitation in reports.

### Files not to change

- `Source/ThirdParty/` — third-party code (git submodule). Do not edit it;
  move the submodule to another upstream commit only when asked.
- `UnitTests/TestData/` — test input. The files intentionally contain unusual
  or non-standard code; do not fix or reformat them. Adding new test data
  files is fine.
- `*.dproj`, `*.groupproj` — edit only surgically (unit list, options); never
  reformat or regenerate them. When adding or removing a unit, change the
  `.dpr` `uses` clause and the `.dproj` `DCCReference` list together. Do not
  edit `*.res` files. A build may rewrite the tracked `*.res` files (version
  info); unless the task is about resources, restore them with
  `git checkout -- <file>.res` after building.
- IDE local state — `*.local`, `*.identcache`, `__history/`, `__recovery/`:
  do not create, modify or delete.
- License texts — `LICENSE` and the header comment blocks of units (author,
  license, version): do not change or remove.

---

## 3. Lexer and parser

### Lexer contract

Read `README.md` before changing lexer behavior: it explains that whitespace
and comment tokens are emitted by design and that `SetData` already produces
the first token. In addition:

- **The lexer does not own its input.** `SetData(var ADataString: string)`
  stores a raw pointer into the caller's string. The string must stay alive
  and unmodified until lexing is finished.
- **End of input is the terminating `#0`** of the Delphi string (`#0` is
  dispatched to `NullHandler`, which yields `tkEOF`); a `#0` inside the text
  also ends tokenization.
- **Compiler directives.** `{$` ends only at `}` and `(*$` only at `*)`;
  quotes inside are not taken into account, as in Delphi
  (`(*$HPPEMIT '{}'*)` is one directive). A directive is one
  `tkCompilerDirective` token even when it spans several lines: its line
  breaks are counted in `CompilerDirectiveLineBreakCount` /
  `CompilerDirectiveLineStartPos`, and `NextToken` gives the next token its
  real line and line start.
- **Conditional directives.** `IfDirectiveStateArray` holds an `idsIf` entry
  for every open conditional directive block (never replaced), followed by
  one `idsElseIf` / `idsElse` entry for every branch met so far.
  `IfDirectiveSavedCountersArray` runs parallel; only its entries at the
  `idsIf` indexes are used (bracket counters at the start of the block and at
  the end of its first branch), and every other branch must end with the
  counters of the first one. `Counters.ConditionalDirectiveBlockCount` is the
  count of the open blocks. A token is in the first branch of every block
  when all entries are `idsIf`; `NextTokenNoDirectiveBranching` relies on
  that. On a `tkCompilerDirective` token `CompilerDirectiveToken` is the kind
  of the directive name from the keyword table (`tkIfDefDirective`, `tkElse`,
  `tkIdentifier` for `{$R+}`); `TPasParser` takes the directive kind from it
  and keeps its own stack of the open blocks, it does not read the state
  arrays. A repeated `{$ELSE}` is valid
  (Delphi compiles it), `{$ELSEIF}` after `{$ELSE}` raises "Unexpected ELSE"
  (E2029 in Delphi). With `IgnoreCompilerDirectiveChecks` a directive that
  matches no open block is skipped.
- **Numbers.** `_` is the digit separator of Delphi 11 (decimal, real, hex
  `$FF_FF`, character codes `#1_0`); a binary number `%1010_0101` is one
  `tkInteger`. A number followed by `.` and an ASCII letter or `_` ends before
  the point (`1.ToString` is number, point, identifier); any other character
  after the point keeps a real (`1.`). `&17` is `tkSymbol` + `tkNumber`: the
  decimal 17, Delphi has no octal literals.
- **Asm blocks** are tokenized like other code. `IsAsmBlock` is set by `asm`
  (not by `&asm`) and cleared by `end`, except an `end` right after `@` (BASM
  labels like `@@END`). Inside an asm block `"` starts a BASM string
  (`tkString` up to the next `"`, no escapes); elsewhere `"` is `tkSymbol`.
- **Check Delphi's own behavior with dcc32** before changing a lexing rule:
  write a tiny `program` in the scratchpad and compile it with
  `dcc32 -Q -NSSystem Probe.dpr` after `rsvars.bat`. The Delphi 11 sources
  (`C:\Program Files (x86)\Embarcadero\Studio\22.0\source`, about 2100 `.pas`
  files) are the regression corpus: lexing all of them gives no lexer error
  except Indy10 `IdStackWindows.pas` (a real missing `)` in a dead branch,
  lines 1591 and 1604).

### Parser

`TPasParser` (`uPasParser.pas`) loads a file or a string (`ParseFile`,
`ParseString`), feeds it to its own `TPasLexer` and builds a tree of grammar
nodes derived from `TBaseLexemeNode` (`uPasParserGrammar.pas`). Shared types
live in `uPasParserTypes.pas`. The parser exists to check the code style of
files, so it keeps the layout of the source:

- **Two token lists.** `SourceTokenItem` holds every token of the source,
  `ParsedStateItem` only the tokens of the parsed code: compiler directives
  are dropped, and of every conditional directive block only the first branch
  is kept (no defines are evaluated). Both carry layout fields computed from
  the text (`CurrentLine`, `Column`, `VisualColumn` with tabs expanded to
  `TabWidth`, `SpaceBefore`, `SpaceAfter`, `IsFirstOnLine`, `IsLastOnLine`,
  `SourceTokenIndex`) and the conditional context
  (`ConditionalDirectiveLevel`, `CompilerDirectiveKind`, `IsInParsedBranch`,
  `ParsedStateIndex`, -1 for a token not parsed);
  `LineItem` describes the lines (`Indent`, `VisualIndent`, `FirstTokenIndex`
  and `LastTokenIndex` in the source tokens). A line that holds only removed
  tokens and comments is dropped from `ParsedStateItem`: its comments exist
  only in `SourceTokenItem`.
- **Node ranges.** A node covers the parsed states from its first to its last
  significant token. Tokens not covered by its children are its own tokens
  (`GetOwnTokenIndexes`, `FindOwnToken`; `TPasParser.TokenNode` maps every
  parsed state to its node, built on the first call). Nodes recognized after
  their first part (binary expressions, ranges) are created with
  `CreateWrapping`.
- **Comments of nodes.** `TPasParser.GetCommentsAbove`, `GetTrailingComment`
  and `GetRoutineHeaderComments` return comments as source token indexes,
  also from the lines dropped from the parsed states.
- **Recursive descent.** All nodes of a tree share one `TLexemeCursor` over
  the significant parsed tokens; a node parses itself in
  `InternalParseItself` and leaves the cursor at the first token after itself.
  The shared parsing helpers (`ParseExpression`, `ParseType`,
  `ParseStatement`, `ParseDeclarations`...) are protected methods of
  `TBaseLexemeNode`.
- **Errors.** A syntax error raises `EPasGrammarParserException` inside the
  parser; `ParseString`/`ParseFile` catch it (and lexer errors), return False
  and report it in `ErrorItem`, `RootLexeme` is then nil.
- **Asm statements are not parsed:** `TAsmStatementLexemeNode` skips the
  tokens up to the first `end` that does not follow `@`.
- **Known limits.** Mutually exclusive blocks
  (`{$IFDEF MSWINDOWS}...{$ENDIF}{$IFDEF POSIX}...{$ENDIF}`) are both parsed
  under the first-branch rule and can give syntax errors; `{$I}` include
  files are not expanded. Of the 1613 units of the Delphi 11 RTL, VCL, FMX,
  data, SOAP, XML and DUnit sources 1567 parse; the others fail for these
  reasons, for .NET-only (CLR) code or for invalid code in dead branches.

### Performance rules

Raw tokenization speed is the main design goal. The rules below are mandatory
for the lexer (`uPasLexer.pas`, `uPasLexerTypes.pas`), above all for its hot
path. The parser may allocate (it creates tree nodes) and use virtual methods,
but must avoid needless work.

**Measure every change of the lexer hot path** with the console benchmark
(section 5, "Measuring lexer speed"): run it before and after the change and
put both `MedianMs` values into your report. **If `MedianMs` gets more than
2 % worse, stop and ask the user** whether to keep the change: give both
values and the result of the code layout check, and do not decide on your
own, also when the layout may explain the difference.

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

---

## 4. Tests

- Every change of lexer behavior and every bug fix comes with a test.
- Tests on code fragments go into `Source/TestuPasLexerAdditional.pas` and
  use its helpers (`GetTokens`, `GetSignificantTokens`, `CheckTokensEqual`,
  `CheckTokenEquals`). Tests that read files from `UnitTests/TestData/` go
  into `Source/TestuPasLexer.pas`.
- Parser tests (fragments and files) go into `Source/TestuPasParser.pas`
  and use its helpers (`MakeUnit`, `MakeStatements`, `CheckParsed`,
  `CheckParseError`, `FindNode`, `CountNodes`, `CheckBinary`). Every change of
  the grammar comes with a test; `TestRepositorySources` parses the sources
  of this repository (`Source`, `Source\Forms` and the project folders, not
  recursively), so new code here must stay parsable.
- Tests of the code style profile and of the consistency of its catalog go
  into `Source/TestuCodeStyleProfile.pas`; every change of the catalog
  (`uCodeStyleProfileCatalog.pas`) must keep them passing.
- Test methods are named `Test<WhatIsChecked>` (e.g.
  `TestNumbersExponentAndHex`) and declared in the `published` section.
- Build test data paths relative to the executable, as the existing tests do:
  `ExtractFilePath(ParamStr(0)) + '..\UnitTests\TestData\<file>'`.
- Do not delete or weaken existing tests without the user's consent. The
  number of tests must not drop unless tests were removed on purpose.
- `TestuPasLexerAdditional.pas` exercises most handlers and the prefix-tree
  keyword path; run the full suite after every change (`test.cmd`, section 5),
  on Win32 and, for low-level changes, on Win64 too.
- The test project also compiles `uPasParserSettings.pas` and
  `uPasLexerPerformance.pas` so that their compilation is checked; they have
  no tests. It also compiles `uCodeStyleConsts.pas`,
  `uCodeStyleProfileCatalog.pas` and `uCodeStyleProfile.pas` for
  `TestuCodeStyleProfile`.

---

## 5. Building and running

### Scripts (preferred)

Two scripts in the repository root load the Delphi environment and call
MSBuild. They work from cmd, PowerShell (`.\test.cmd`) and Git Bash
(`./test.cmd`), and the current directory does not matter.

- `test.cmd [Platform]` — builds `UnitTests\PasLexerTests.dproj` in the
  `Console` configuration and runs the tests. `Platform` is `Win32`
  (default) or `Win64`.
- `build.cmd [Project] [Config] [Platform] [map]` — builds one project.
  `Project` is a path relative to the repository root, with `\` or `/`
  separators (default `PascalLexerGroup.groupproj`); `Config` is `Debug`
  (default), `Release` or `Console` (tests only); `Platform` is `Win32`
  (default) or `Win64`. Example: `build.cmd TestApp/TestApp.dproj Debug Win64`.
  The optional fourth parameter `map` also writes a detailed map file (`.map`)
  next to the executable in `Exe\` (MSBuild property `DCC_MapFile=3`, the
  `.dproj` stays unchanged); it is used to check the code layout of the
  benchmark (section 5, "Measuring lexer speed"). Any other value of the
  fourth parameter is an error.
- Exit code 0 means success. On another machine set `DELPHI_RSVARS` (path to
  `rsvars.bat` of Delphi 11) and `MSBUILD_EXE` (path to `MSBuild.exe`).

**Agents run the tests only through `test.cmd` (or a `Console` build).** The
`Debug` and `Release` configurations of `PasLexerTests` build the DUnit GUI
runner: running that executable opens a window and blocks the session. Those
configurations are for interactive use in the IDE.

### Test result

- Success: `test.cmd` exits with code 0 and the output ends with
  `OK: N tests`.
- Failure: a nonzero exit code — either the build failed (`test.cmd` prints
  "the build failed") or the runner halted with exit code Errors + Failures;
  the output lists each error and failure after `There was N failure` /
  `There were N errors`.
- Test data is located relative to the executable, so `PasLexerTests.exe` must
  stay in `Exe\`; the current directory does not matter.

### Measuring lexer speed

`Benchmark\LexerBenchmark.dproj` is a console benchmark (FastMM5 linked, like
TestApp). Each pass is `SetData` + `while NextToken do` over the whole text,
without `TokenString`. A validation pass checks that the text is tokenized
without errors, then warm-up passes and measured passes run at high process
priority with power throttling disabled, and every measured pass must yield
the same token count. The warm-up lasts until both a minimum pass count and a
minimum duration are reached: an idle CPU needs up to ~10 ms to reach its full
clock, and passes started earlier are up to ~2 times slower.

- Build in `Release Win32` — the variant to compare numbers in — with a map
  file for the layout check:
  `build.cmd Benchmark/LexerBenchmark.dproj Release Win32 map`.
- Run `Exe\LexerBenchmark.exe` (defaults: warm-up of at least 10 passes and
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
  `WarmupPasses` and `WarmupMs` are the actual warm-up.
- Compare `MedianMs` (lower is better). Back-to-back runs usually differ by
  0.5–1 % (up to 2–3 % on a busy machine), single passes by up to ±10-15 %,
  and series taken at different times differ by up to ~4 % because of other
  load on the machine. Compare variants only within one series: **run each
  variant 8 times**, alternating them (every round starts with the other
  variant than the previous one), and compare the medians of the 8 `MedianMs`
  values of each variant. A slowdown of more than 2 % needs the user's
  decision (section 3, "Measure every change of the lexer hot path").
- **Check the code layout** (see "Code layout moves the speed" in section 3):
  build both variants with the `map` parameter of `build.cmd` and compare the
  offsets modulo 64 of `NextToken`, `GetIdentifierKindWithTree`,
  `IdentifierHandler`, `SpaceHandler` and `CRHandler` (lines like
  `0001:000E9330 uPasLexer.TPasLexer.NextToken` in `Exe\LexerBenchmark.map`).
  If they differ, up to ~2.5 % of the difference can come from the layout
  alone: say so in the report. The same layout built twice reproduces within
  ~0.2 %. The map file belongs to the last build with `map`, a later build
  without it leaves it stale: rebuild with `map` right before reading it.
- **The "before" variant** of a comparison: export the commit into the
  scratchpad (`git archive <commit> | tar -x -C <folder>`), copy into it
  `Source/ThirdParty/FastMM5/FastMM5.pas` (archives and worktrees do not
  contain the submodule) and the current `build.cmd` (older commits do not
  have its `map` parameter), and build the copy with
  `build.cmd Benchmark/LexerBenchmark.dproj Release Win32 map`; its
  executable and map file are in the copy's `Exe\`. Run both executables with
  an explicit `-file`.
- Exit codes: 0 success, 1 input file not found, 2 invalid parameter,
  3 lexer error (exception, unbalanced counters or a changed token count),
  4 unexpected error. On failure the error goes to stderr and stdout ends with
  `Result: FAILED (exit code N)`.
- Started in a console window of its own (from the IDE or Explorer), the
  benchmark waits for Enter before exiting so the output stays readable. It
  does not wait when started from a command prompt or with redirected input
  or output, so automated runs never block.
- The numbers are lower than TestApp's "Start time test", which also calls
  `TokenString` for every token. Compare only runs of the same build variant
  on the same machine.

### Environment (this machine)

- Delphi 11 Alexandria installed at `C:\Program Files (x86)\Embarcadero\Studio\22.0`
  (also a Delphi 10.4 install at `...\Studio\21.0`; use 22.0).
- The environment is prepared by `rsvars.bat`:
  `C:\Program Files (x86)\Embarcadero\Studio\22.0\bin\rsvars.bat`
  (sets `BDS`, PATH, etc.).
- MSBuild: use the .NET Framework 4.0 build engine at
  `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe`.
  Plain `msbuild` is **not** on PATH; always call it with the full path.
- DUnit sources live at `$(BDS)\Source\DUnit\src` (the test project already
  adds this to `DCC_UnitSearchPath`).

### Calling MSBuild directly

Only needed when the scripts do not fit. Run MSBuild inside a `cmd` context
that sources `rsvars.bat`, otherwise `$(BDS)` and the Delphi compiler targets
are undefined. PowerShell example that builds the unit tests for automated
runs (Console, Win32):

```powershell
cmd /c "call ""C:\Program Files (x86)\Embarcadero\Studio\22.0\bin\rsvars.bat"" >nul 2>&1 && set PATH=%BDS%\bin;%PATH% && ""C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe"" ""C:\GitHub Repos\FastPascalLexer\UnitTests\PasLexerTests.dproj"" /t:Build /p:Config=Console /p:Platform=Win32 /v:minimal"
```

The group project `PascalLexerGroup.groupproj` builds `TestApp`,
`PasLexerTests`, `LexerBenchmark` and `CodeStyleExpert`. Available group
targets: `Build`, `Clean`, `Make`, plus per-project `<Project>`,
`<Project>:Clean` and `<Project>:Make` for each of the four projects.
`CodeStyleExpert` is Win32 only: its `Projects` item has the condition
`'$(Platform)'!='Win64'`, so a Win64 build of the group skips it. The IDE may
drop the condition when it saves the group; restore it then.

### Projects and configurations

- **Unit tests:** `UnitTests\PasLexerTests.dproj` — configurations `Debug`,
  `Release` (GUI runner) and `Console` (based on `Debug`, defines
  `CONSOLE_TESTRUNNER`: console app, text output, exit code), platforms
  `Win32` and `Win64`. Builds without compiler warnings.
- **GUI test app:** `TestApp\TestApp.dproj` (VCL, links FastMM5) —
  configurations `Debug` (defines `DEBUG`, enables
  `ReportMemoryLeaksOnShutdown`) and `Release` (defines `RELEASE`), platforms
  `Win32` and `Win64`. Do not add files from `UnitTests\TestData\` to a
  project: they are test input and may not compile in every configuration.
- **Console benchmark:** `Benchmark\LexerBenchmark.dproj` — configurations
  `Debug` and `Release` (default), platforms `Win32` and `Win64`.
- **IDE plugin:** `IDEPlugin\CodeStyleExpert.dproj` (DLL, runtime packages
  `rtl;vcl;designide`) — configurations `Debug` (default) and `Release`,
  platform `Win32` only (the IDE is 32-bit). Writes `Exe\CodeStyleExpert.dll`,
  DCUs go to `DCU\IDEPlugin\<Platform><Config>\`. The pre-build event
  (`movedll.cmd`) renames a DLL that the IDE holds loaded to `.dll~`.
- All configurations and platforms write the executables to the same `Exe\`
  folder, so the last build wins: build the variant you intend to run right
  before running it. DCUs go to `DCU\<Platform><Config>\`.

### After a build

- Outputs in `Exe\` and `DCU\` are generated artifacts; do not commit them.
- Keep line endings CRLF in any source file you touch.

---

## 6. Git workflow

- **Always ask before committing or pushing.** Before any `git commit` or
  `git push` (including `--amend`, merge commits and pushed tags), show the
  user the repository, branch, files to be committed and the commit message,
  and wait for an explicit "yes" in chat. One approval covers one commit only.
- Do not stage (`git add`) files the user has not asked to commit.
- Never commit build outputs (`Exe\`, `DCU\`) or agent docs (`AGENTS.md`,
  `CLAUDE.md`) unless the user explicitly asks for it.
- FastMM5 is a submodule: never commit changes inside
  `Source/ThirdParty/FastMM5`. When the pinned commit changes after a pull,
  run `git submodule update --init`.

---

## Agent skills

### Issue tracker

Issues are tracked in GitHub Issues of `Mozzg/FastPascalLexer` (`gh` CLI). See `docs/agents/issue-tracker.md`.

### Triage labels

Default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `CONTEXT.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
