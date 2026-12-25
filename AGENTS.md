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
    `TestuCodeStyleProfile.pas`, `TestuPasDump.pas` — the DUnit tests
    (section 4).
  - `uLexerBenchmark.pas`, `uLexerBenchmarkConsts.pas` — the console benchmark.
  - `uPasDump*.pas` — the console tool PasDump (token dump).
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
- `Benchmark/` — console benchmark of the lexer speed (`LexerBenchmark.dpr`),
  and the speed comparison script `bench-compare.cmd` (see section 5).
- `IDEPlugin/` — test IDE plugin (DLL expert) `CodeStyleExpert.dpr` that checks
  the code style of the compiled units with the parser; its feature is later
  moved to the DICE plugin (see `IDEPlugin/README.md`).
- `PasDump/` — console tool `PasDump.dpr` that prints the tokens of the lexer
  for test inputs and sources, and the token comparison script
  `lexer-compare.cmd` (see section 5).
- `build.cmd`, `test.cmd` — build and test scripts (see section 5).
- `docs/agents/` — agent docs reached from the pointers in this file.
- `PascalLexerGroup.groupproj` — the group project (TestApp, PasLexerTests,
  LexerBenchmark, PasDump, CodeStyleExpert), the repository entry point.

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
machine. Claude Code loads it only when the Read tool opens a `.pas`,
`.dpr` or `.dpk` file (reading through Bash does not load it, an Edit or
Write loads it after the change): **open a Delphi file with Read before the
first Delphi edit.** A user hook (`~/.claude/hooks/delphi-read-before-edit.ps1`)
refuses a Delphi edit until then. Section 2 adds project-specific details and
exceptions; where they differ from the company code style, section 2 takes
precedence.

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
  (`TestApp/`, `UnitTests/`, `Benchmark/`, `IDEPlugin/`, `PasDump/`) holds only the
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

Read the doc of the code you change before the first edit:

- **Lexer behavior** (what becomes a token, directives, numbers, asm blocks,
  the state arrays): `docs/agents/lexer.md`, the lexer contract and how to
  check a rule against dcc32.
- **Any edit of `uPasLexer.pas`, `uPasLexerTypes.pas` or `uPasExceptions.pas`**:
  `docs/agents/lexer-performance.md`, the mandatory performance rules. Every
  change of the lexer hot path is measured with `Benchmark\bench-compare.cmd`;
  when `MedianMs` gets more than 2 % worse, stop and ask the user. Every change
  is also checked with `PasDump\lexer-compare.cmd` on the Delphi 11 sources
  (`docs/agents/pas-dump.md`), explaining every token difference.
- **The parser or code that reads its tree** (`uPasParser*.pas`, the code
  style check): `docs/agents/parser.md`.

---

## 4. Tests

- **Test first.** Every change of lexer or parser behavior and every bug fix
  starts with its test: write the test, run it on the unchanged code and see
  it go **red**, every check of it (DUnit stops a method at its first failed
  check, so check the others one by one), then change the code until it is
  green. A check that is green on the unchanged code guards existing
  behavior; keep it only when that is its purpose. Use the `tdd` skill. For
  lexer tests, `PasDump` shows the tokens of every new input on the unchanged
  lexer at once, each input on its own, with the `GetTokens` literal ready for
  the test (`docs/agents/pas-dump.md`).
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
- Tests of PasDump (the string expression decoder, token lines, digest) go
  into `Source/TestuPasDump.pas`.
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

The scripts load the Delphi environment and call MSBuild. `test.cmd` and
`build.cmd` are in the repository root, the comparison scripts in the folders
of their tools. They work from cmd, PowerShell (`.\test.cmd`) and Git Bash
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
  benchmark. Any other value of the fourth parameter is an error.
- `Benchmark\bench-compare.cmd` — compares the lexer speed of a commit
  (default `HEAD`) and the working tree; see `docs/agents/lexer-performance.md`.
- `PasDump\lexer-compare.cmd` — compares the lexer tokens of a commit (default
  `HEAD`) and the working tree on a corpus (default the Delphi 11 sources); see
  `docs/agents/pas-dump.md`.
- Exit code 0 means success. On another machine set `DELPHI_RSVARS` (path to
  `rsvars.bat` of Delphi 11) and `MSBUILD_EXE` (path to `MSBuild.exe`).
- All configurations and platforms write the executables to the same `Exe\`
  folder, so the last build wins: build the variant you intend to run right
  before running it.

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

### Other build details

Direct MSBuild calls, the group targets, the projects with their
configurations and platforms, and the Delphi install of this machine:
`docs/agents/building.md`.

### After a build

- Outputs in `Exe\` and `DCU\` are generated artifacts; do not commit them.
- Keep line endings CRLF in any source file you touch.

---

## 6. Git workflow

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
