# Conditional directives: parsing all branches and parsing with defines

Research for ticket [#7](https://github.com/Mozzg/FastPascalLexer/issues/7) (map [#5](https://github.com/Mozzg/FastPascalLexer/issues/5)).
Terms follow `CONTEXT.md`: conditional directive block, branch, parsed branch, parsed token, significant token, parsed
state, lexeme node.

## Question

How can `TPasParser` (a) parse **all branches** of the conditional directive blocks, so that code style rules check the
code of every branch, and (b) parse **with a given set of defines** (only the branches the compiler would take)? What do
other tools do, what does each approach change here, what does it cost, and what limits does it leave?

## Answer in short

- **Recommended: "branch selection + several parse runs over shared source tokens".** Lexing and layout stay as they
  are (once per file). A *branch selector* decides, per run, which branch of every block is parsed; each run builds its
  own parsed states and its own lexeme tree with the **unchanged** grammar.
  - **Defines mode (b)** = one run whose selector evaluates the conditions: a define set (predefined symbols of the
    target platform + the project defines + `{$DEFINE}`/`{$UNDEF}` met in parsed code) and a small `{$IF}` evaluator
    (`Defined`, `CompilerVersion`, `RTLVersion`, `SizeOf` of built-in types, `and`/`or`/`not`, comparisons) with a
    third value *unknown*, which falls back to the first branch (today's rule).
  - **All-branches mode (a)** = run 0 as in (b) (or the first-branch rule), then extra *coverage runs* that each pick
    branches not parsed yet, keeping the choices consistent per symbol within a run, until every branch was parsed once
    (with a run limit). Issues of the extra runs are reported only on tokens that earlier runs did not parse.
- **Cost:** no change to the lexer (no benchmark impact) and none to `uPasParserGrammar.pas`. Changes are in
  `uPasParserTypes.pas` (block/branch table), `uPasParser.pas` (selection, parse variants), a new evaluator unit and the
  checker (loop over runs, merge issues). On the Delphi 11 sources the minimum run count that parses every branch once
  is 1 for 71 % of the units, 1.4 on average, 12 at most (measured below).
- **Not recommended:** a tree with alternative-branch nodes (Delphi branches often split constructs; it would touch
  the whole 4100-line grammar), the clang-format branch-index scheme (up to 12 600 runs for `System.pas`), and
  variability-aware parsing (TypeChef/SuperC: SAT solvers, LR tables, far beyond a style checker).

## 1. The current state in this repository

### Lexer (`Source/uPasLexer.pas`)

- The lexer tokenizes **every branch**; directives are single `tkCompilerDirective` tokens and
  `CompilerDirectiveToken` gives the directive name kind (`CompilerDirectiveHandler`, about line 755).
- It keeps `IfDirectiveStateArray` / `IfDirectiveSavedCountersArray` and checks that every branch ends with the bracket
  counters (`RoundCount`, `SquareCount`, `ConditionalDirectiveBlockCount`, `uPasLexerTypes.pas` line 223) of the first
  branch; each new branch restarts from the counters at the block start (`StartElseDirectiveBranch`, lines 843-883).
  So every branch is already known to be bracket-balanced in the same way as the first one: a useful precondition for
  parsing any branch.
- It does **not** restore `IsAsmBlock` / `IsProperty` at a branch start: a later branch is lexed in the context left by
  the end of the previous branch. Only these two flags change token kinds (BASM strings, property directives), so the
  effect is rare.
- `{$DEFINE}`, `{$UNDEF}`, `{$I}` are not in the keyword table (`uPasLexerTypes.pas` lines 387-392 hold only the
  conditional directive names); their directive token kind is `tkIdentifier`, the parser would read the name from the
  token text. No lexer change is needed for any option below.

### Parser (`Source/uPasParser.pas`, `uPasParserTypes.pas`)

- `ReadSourceTokens` (line 253) reads all source tokens and decides the conditional context on the fly:
  `FillCompilerDirectiveContext` (line 310) keeps a `TArray<Boolean>` stack of open blocks and implements the
  **first-branch rule** (`{$ELSEIF}`/`{$ELSE}` set "code is in parsed branch" to False). The result is stored per source
  token: `ConditionalDirectiveLevel`, `CompilerDirectiveKind`, `IsInParsedBranch` (`TPasLexerMinimalState`,
  `uPasParserTypes.pas` line 170). There is **no explicit table of blocks and branches**.
- `FillLayout` (line 418) computes all layout fields from the source text over the source tokens; it does not depend on
  branches. This is exactly what rules need for every token in every branch, and it is shared by any number of runs.
- `FillParsedStates` (line 493) copies the tokens with `IsInParsedBranch` and no directive kind into `FParsedStates`,
  drops lines that hold only removed tokens and comments, and writes `ParsedStateIndex` back into the source tokens.
- `BuildLexemeTree` (line 537) creates `TRootLexemeNode.Create(@FParsedStates, FParsedStatesCount)`.

### Grammar (`Source/uPasParserGrammar.pas`)

- `TLexemeCursor` (line 112) works on a `PLexerStateArray` plus a count and builds its own list of significant
  indexes. Node ranges (`StatesStartIndex`/`StatesEndIndex`) index that array. The grammar knows **nothing** about
  conditional directives. Any selection of tokens can be fed to it unchanged.
- `GetCommentsAbove`, `GetTrailingComment`, `GetRoutineHeaderComments` (`uPasParser.pas` lines 894-960) go from a node
  to the source tokens through `FirstState.SourceTokenIndex` / `LastState.SourceTokenIndex`, so they work for a node of
  any run.

### Code style check (`Source/uCodeStyleChecker.pas`, `uCodeStyleBasicRules.pas`)

- `TCodeStyleChecker` parses once and gives the rules `Parser.RootLexeme`, `ParsedStateItem` and `LineItem`. Issues are
  line/column + message; nothing assumes a second tree, but nothing prevents it.

### Known limit today

`docs/agents/parser.md`: mutually exclusive blocks (`{$IFDEF MSWINDOWS}...{$ENDIF}{$IFDEF POSIX}...{$ENDIF}`) are both parsed under
the first-branch rule; 1567 of 1613 units of the Delphi 11 sources parse, the rest fail for this reason, CLR-only code,
or invalid code in dead branches.

## 2. How other tools handle conditional compilation

| Tool | Inactive code | Defines / `$IF` | All branches? |
|---|---|---|---|
| DelphiAST (`SimpleParser.Lexer.pas`) | Tokenized, marked *junk* (`GetIsJunk` with `FDefineStack > 0`), skipped by `NextNoJunk` | `FDefines` list, `InitDefinesDefinedByCompiler` (host compiler symbols); `EvaluateConditionalExpression` handles only `CompilerVersion`/`RTLVersion` comparisons and flat `[NOT] DEFINED(X)` chains with AND/OR, no precedence; anything else is False | `UseDefines := False` feeds all branches into one parse: not a real mode, `{$IFDEF A} procedure X; {$ELSE} procedure X(I: Integer); {$ENDIF}` breaks it |
| Castalia parser (`CastaliaPasLex.pas`) | Same mwPasLex design, junk tokens | `$IF` only with `DEFINED`; other `$IF` pushes no block but its `$IFEND` pops one | No |
| FPC compiler (`compiler/scanner.pas`) | `skipuntildirective` scans characters, **no tokens** | `preproc_factor`: `DEFINED`, `SIZEOF`, `DECLARED` via the real symbol tables, constants | No |
| fcl-passrc (`pscanner.pp`, pas2js, fpdoc) | `PPIsSkipping` drops tokens | `TCondDirectiveEvaluator`: `defined`, `undefined`, `option`; the rest through `OnEvalFunction`/`OnEvalVariable` hooks, unknown gives `'0'` | No |
| Roslyn (C#) | One `DisabledTextTrivia` per inactive region attached to the next token; directives stay structured (`DirectiveTriviaSyntax`, `IsActive`, `BranchTaken`); the tree round-trips the text | `CSharpParseOptions.PreprocessorSymbolNames` + `#define`; one parse = one configuration | Via **several compilations**: each configuration/target framework is its own project over the same file (linked documents); the formatter preserves disabled text as is |
| clang / clangd | `SkipExcludedConditionalBlock` lexes raw, no tokens; `PPCallbacks::SourceRangeSkipped`, `PreprocessingRecord::getSkippedRanges`; clangd sends `inactiveRegions` | Full preprocessor, one configuration from `compile_commands.json` | No |
| clang-format (`UnwrappedLineParser.cpp`) | Per run, tokens of unreachable branches are skipped by `readToken`; directive lines are still emitted | Conditions are **not** evaluated (only `#if 0`, `#if false` are never taken) | **Yes**: `parse()` repeats; run *k* takes branch *k* of the conditionals of each depth (`PP.LevelBranchIndex`, `PP.LevelBranchCount`); results are merged as text replacements, the first run that formats a token wins (`FormatToken::Finalized`); a conflict makes the result empty |
| Pascal Analyzer (Peganza) | Ignored ("not activated code") | Project defines, `.dproj`, `/D=`, `$DEFINE`, predefined compiler symbols + `_PEGANZA_` | No, one configuration |
| SonarDelphi (`DelphiPreprocessor`) | `BranchingDirective.execute` keeps the first successful branch, deletes the tokens of the others | Defines from the `.dproj`; `$IF` evaluator: `Defined`, `SizeOf` of intrinsic types, `CompilerVersion`, operators; anything else *unknown* = not taken | No |
| tree-sitter-c | All branches in one CST: `preproc_if`/`preproc_else` nodes per context (top level, field list, enumerator list) | None | **Yes**, but only when each branch is a complete sequence of items of its context; otherwise ERROR nodes |
| TypeChef (OOPSLA 2011) | Partial preprocessor keeps conditionals; every token has a presence condition | SAT/BDD over presence conditions | **Yes**: parser combinators fork and join, `Choice` nodes in the AST; heavy |
| SuperC (PLDI 2012) | Configuration-preserving preprocessor | BDDs | **Yes**: Fork-Merge LR parsing, subparsers fork at conditionals and merge, static choice nodes; needs LR tables |

The general approaches, named for the rest of this document:

- **A. One tree per define set.** Evaluate the conditions, parse the active code; repeat for other define sets.
  Roslyn (with linked projects), Pascal Analyzer, SonarDelphi, DelphiAST.
- **B. One tree with alternative-branch nodes.** tree-sitter.
- **C. Several runs with a branch selection per run, merged on tokens or edits.** clang-format.
- **D. Inactive code kept as trivia, not parsed.** Roslyn, clang, FPC, and this parser today (first-branch rule
  instead of evaluation).
- **E. Variability-aware parsing.** TypeChef, SuperC.

## 3. Delphi's `$IF` language: what can be evaluated without a compiler

From the Embarcadero docwiki (IF directive, Conditional compilation, IFEND, Compiler Versions):

- `{$IF}`/`{$ELSEIF}` take any Boolean constant expression: declared constants and constant expressions, `Defined(X)`,
  `Declared(Ident)` (a simple symbol or type visible in the current scope), `SizeOf` (also of typed constants),
  `System.CompilerVersion` and `RTLVersion` (35 in Delphi 11, symbol `VER350`), `and`/`or`/`not`, comparisons and
  arithmetic. An unknown identifier makes the expression False.
- Since XE4 `$IF` may end with `$ENDIF` or `$IFEND`; `{$LEGACYIFEND ON}` requires `$IFEND` (the lexer already accepts
  both).
- What each part needs:
  - `{$IFDEF}`, `{$IFNDEF}`, `Defined()`: only the define set. Predefined per target (`VER350`, `MSWINDOWS`,
    `WIN32`/`WIN64`, `CPUX86`/`CPUX64`, `CPU32BITS`/`CPU64BITS`, `CONDITIONALEXPRESSIONS`, `UNICODE`, `ASSEMBLER`,
    `NATIVECODE`, `DCC`, ...), the project's `DCC_Define` of the active configuration, `{$DEFINE}`/`{$UNDEF}` in parsed
    code, and include files.
  - `CompilerVersion`, `RTLVersion`, `SizeOf(Pointer)`, `SizeOf(NativeInt)` and other built-in types: a fixed table per
    compiler and platform.
  - `{$IFOPT X+}`: the switch state: the defaults of the configuration plus the switch directives met so far.
  - `Declared()`, user constants, `SizeOf` of user types: symbol tables across the used units and constant folding.
    A parser of one unit can only answer *unknown* (as SonarDelphi and fcl-passrc do).

## 4. Measurement: how many runs does "every branch once" need?

An awk script over the 2122 `.pas` files of `C:\Program Files (x86)\Embarcadero\Studio\22.0\source` (directives matched
by text, so a directive inside a comment or string is counted too; an estimate). 963 files have conditional directive
blocks: 25 525 blocks with 34 616 branches.

**Minimum runs so that every branch is parsed at least once.** For a block, runs = the sum over its branches of
max(1, the largest run count of the blocks inside the branch); blocks in sequence share runs, so a file needs the
maximum over its top-level blocks.

| Runs | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 9-12 |
|---|---|---|---|---|---|---|---|---|
| Files | 1510 | 465 | 109 | 19 | 10 | 3 | 2 | 4 |

Mean 1.40 runs per file. Largest: `System.Rtti.pas` 12, `System.pas` 11, `IdGlobalProtocols.pas` 10, `IdGlobal.pas` 9.
The sources of this repository: 31 files need 1 run, 3 need 2, one needs 4, one needs 5.

**clang-format's scheme** (run *k* takes branch *k* at each depth, runs = product over depths of the largest branch
count at that depth): 1507 files need 1 run, but `System.pas` needs 12 600, `System.SysUtils.pas` 240, `IdGlobal.pas`
128. Long `{$IF}...{$ELSEIF}` chains at several depths multiply; the scheme does not fit Delphi RTL-style code.

## 5. Options for this parser

### Option A: defines mode (one evaluated run)

Replace the first-branch decision with a *branch selector* that evaluates conditions.

- **Changes:**
  - `uPasParserTypes.pas`: a table of blocks and branches (block: opening/closing directive source token index, level,
    parent branch; branch: block, index in block, directive token, first/last source token) and a `BranchIndex` per
    source token (the innermost branch, -1 outside blocks). `ReadSourceTokens` fills it instead of the `Boolean` stack.
  - New unit, e.g. `uPasConditionalEvaluator.pas`: define set (case-insensitive), predefined symbols per platform,
    `{$DEFINE}`/`{$UNDEF}` handling in source order and only in selected code, a tokenizer of the directive text (a
    separate `TPasLexer` on the directive string is enough; not on the lexer hot path) and a recursive-descent
    evaluator with tri-state results (true, false, unknown). Unknown follows a policy: first branch by default.
  - `uPasParser.pas`: `FillParsedStates` takes the selection (a set of selected branches) instead of reading
    `IsInParsedBranch`; a setting for the mode and the defines.
  - Grammar and lexer: none.
- **Cost:** small to medium (estimate 400-700 lines with tests). Speed: one extra pass over the directives only;
  parse time unchanged.
- **Benefit beyond (b):** with platform symbols set, mutually exclusive `{$IFDEF MSWINDOWS}`/`{$IFDEF POSIX}` blocks no
  longer give syntax errors (the known limit of section 1); CLR-only and dead branches are skipped like the compiler
  does.
- **Limits:** code in non-selected branches is not checked; `{$I}` files are not expanded, so defines set in include
  files (e.g. `jedi.inc`) are missing unless include files are read for their defines; `Declared()`, user constants,
  `SizeOf` of user types and `{$IFOPT}` without switch tracking are unknown.

### Option C': coverage runs (all branches, recommended form of C)

Several runs, each with its own selection; every branch is parsed in at least one run.

- **Run plan (greedy, symbol-consistent):** run 0 is the defines run of option A (or the first-branch rule). Each next
  run walks the blocks in source order: a block whose condition is known *in this run* (its symbols were already
  fixed by an earlier choice in the same run, or by the define set) follows the evaluator; otherwise it takes a branch
  not parsed yet, if any, and fixes the symbols of that branch's condition (`{$IFDEF X}` taken: X defined; `{$ELSE}`
  of it: X undefined); else the branch run 0 took. Exclusive groups (`MSWINDOWS`/`POSIX`/`LINUX`/`MACOS`/...,
  `WIN32`/`WIN64`, `CPUX86`/`CPUX64`) keep platform choices consistent. Stop when every branch was parsed or at a run
  limit (e.g. 16); report the branches left.
- **Changes on top of option A:**
  - `uPasParser.pas`: a parse-variant object (e.g. `TPasParseVariant`: selection, parsed states, `ParsedStateIndex`
    map from source tokens, root node, token-node map, errors). `TPasParser` keeps a list of variants and its current
    properties (`ParsedStateItem`, `RootLexeme`, `TokenNode`, `ErrorItem`) delegate to variant 0, so existing callers
    and tests stay valid. `IsInParsedBranch` and `ParsedStateIndex` of the source tokens mean "in run 0"; per-run
    membership comes from the variant.
  - Checker (`uCodeStyleChecker.pas`): run the rules per variant; keep all issues of run 0, from the other runs only
    issues on tokens that no earlier run parsed (deduplicates and avoids noise from artificial combinations); a syntax
    error in an extra run becomes one issue/hint for that branch, it does not fail the file.
  - Grammar and lexer: none.
- **Cost:** medium (estimate +300-500 lines over option A, plus tests). Speed: lexing and layout once; per extra run a
  copy of the selected states (records with a `string`: reference counting), a cursor and a tree. With 1.4 runs per
  file on average, the grammar phase grows by about 40 % in all-branches mode on RTL-like code; zero for files without
  blocks. Memory: one tree per run, freed after the check. Could be a profile/checker option for the speed target of
  map #5.
- **Limits:** not every *combination* of branches is parsed, only every branch once, so an issue that exists only in a
  combination may be missed; combinations chosen for unknown conditions may be invalid (dead branches that never
  compiled, CLR-only code) and give syntax errors in their run; the lexer context flags (`IsAsmBlock`, `IsProperty`)
  across branches; the limits of option A for evaluation and includes.

### Option C: clang-format branch-index runs

As C', but run *k* takes branch *k* of every block and conditions are not evaluated. Simplest to plan, but the run count
explodes on the RTL (section 4) and combinations ignore symbol consistency. Not recommended; C' keeps its strength
(reuse of the single-branch parser) without these costs.

### Option B: one tree with alternative-branch nodes

Keep directives in the cursor stream and let the grammar build a node with one child per branch wherever a block
appears.

- **Changes:** every parse helper of `uPasParserGrammar.pas` (4142 lines) must accept a block at any point;
  `TLexemeCursor` must expose directives; node ranges over parsed states no longer form one sequence; all rules must
  handle alternative children.
- **Cost:** large, high risk.
- **Limits:** Delphi code often puts a block inside a construct (a different parameter list, an extra ancestor
  `class(TObject {$IFDEF X}, IFoo{$ENDIF})`, `if ... then {$IFDEF A} Foo {$ELSE} Bar {$ENDIF};`, half of an
  `if`/`begin` in each branch). tree-sitter accepts only complete items per branch and produces ERROR nodes otherwise.
  Not recommended.

### Option D: keep inactive code as trivia (today)

Already in place with the first-branch rule: layout of all tokens exists, but rules that need nodes see only parsed
code. No cost, does not answer (a) or (b).

### Option E: variability-aware parsing (TypeChef, SuperC)

Complete over all configurations, but needs presence conditions with SAT/BDD and a fork/merge parser (SuperC needs LR
tables, which do not fit a hand-written recursive-descent grammar). Very large cost; not justified for style checks.

### Comparison

| Option | Answers | Lexer | Grammar | Parser / types | Checker | Speed | Main limit |
|---|---|---|---|---|---|---|---|
| A defines run | (b) | none | none | block table, selection | none | same | other branches unchecked |
| C' coverage runs | (a) + (b) | none | none | + variants | per-run rules, merge | +40 % grammar on average in (a) | not all combinations |
| C branch-index | (a) | none | none | variants | per-run, merge | up to 12 600 runs | run explosion |
| B alternatives | (a) | small | rewrite | large | all rules | one parse | split constructs |
| D trivia (today) | neither | none | none | none | none | same | only first branch |
| E variability-aware | (a) + (b) | none | rewrite | very large | all rules | slower | cost |

## 6. Recommendation

Implement **A, then C'**, as two steps:

1. **Block/branch table + branch selector + defines mode (A).** Keep the first-branch rule as one selector (default,
   so `TestConditionalBranches` and `TestConditionalContext` keep their meaning). Add the evaluator unit with tri-state
   results. Tests in `TestuPasParser.pas`: `{$IFDEF}`/`{$IFNDEF}`/`{$IF Defined() and not Defined()}`,
   `{$ELSEIF}` chains, `{$DEFINE}`/`{$UNDEF}` only in selected code, `CompilerVersion`, unknown fallback,
   `MSWINDOWS`/`POSIX` exclusive blocks parsing in defines mode. Re-run the Delphi sources corpus: the parse rate in
   defines mode (Win32 platform symbols) should rise above 1567/1613.
2. **Parse variants + coverage runs (C')** with run limit and issue merging in the checker. Tests: a unit with two
   blocks needing two runs, a nested block needing more, a branch with a syntax error that does not fail run 0, issue
   deduplication.

The checker then gets three modes: first branch (today), defines (the project's defines and platform: input from the
`.dproj` of the active configuration in the plugin and the console checker; a separate ticket), and all branches
(defines run + coverage runs).

### Limits the recommendation leaves

- Every branch is parsed once, not every combination of branches.
- `{$I}` include files are not expanded: their code is not checked and their defines are unknown (a later option:
  read include files for `{$DEFINE}`/`{$UNDEF}` only).
- `Declared()`, user constants, `SizeOf` of user types: unknown, resolved by the fallback policy; `{$IFOPT}` is
  unknown unless switch directives are tracked.
- Branches that never compiled (dead code, CLR-only code) produce syntax errors in their coverage run; they are
  reported per branch, not as a failed file.
- A later branch is lexed with the `IsAsmBlock` / `IsProperty` state left by the previous branch (lexer, rare).
- All-branches mode costs extra grammar time (about 40 % on average for RTL-like code, more for heavily conditional
  units); it should be optional for the speed target.

## Sources

Local (this repository, commit `59613b3`):

- `Source/uPasParser.pas`: `ReadSourceTokens` (253), `FillCompilerDirectiveContext` (310), `FillLayout` (418),
  `FillParsedStates` (493), `BuildLexemeTree` (537), comment helpers (877-960).
- `Source/uPasParserTypes.pas`: `TCompilerDirectiveKind` (158), `TPasLexerMinimalState` (170).
- `Source/uPasParserGrammar.pas`: `TLexemeCursor` (112, 1174-1240), `TRootLexemeNode.Create` (4099).
- `Source/uPasLexer.pas`: `TPasLexerState` (48-80), `CompilerDirectiveHandler` (755), `OpenConditionalDirectiveBlock` /
  `StartElseDirectiveBranch` / `CloseConditionalDirectiveBlock` (826-920), `EndPostHandler` / `AsmPostHandler` (930-950).
- `Source/uPasLexerTypes.pas`: `TPasLexerStateCounters` (223), keyword table of directives (387-392).
- `Source/uCodeStyleChecker.pas`, `Source/uCodeStyleBasicRules.pas`: how rules use the parser.
- Corpus measurement: awk over `C:\Program Files (x86)\Embarcadero\Studio\22.0\source\**\*.pas` (section 4).

External:

- DelphiAST lexer: https://github.com/RomanYankovsky/DelphiAST/blob/master/Source/SimpleParser/SimpleParser.Lexer.pas
- Castalia parser: https://github.com/jacobthurman/Castalia-Delphi-Parser/blob/master/CastaliaPasLex.pas
- FPC scanner: https://gitlab.com/freepascal.org/fpc/source/-/blob/main/compiler/scanner.pas ; `$IF` functions:
  https://www.freepascal.org/docs-html/prog/progsu126.html ; `FPC_FULLVERSION`:
  https://www.freepascal.org/docs-html/prog/progse5.html
- fcl-passrc scanner: https://gitlab.com/freepascal.org/fpc/source/-/blob/main/packages/fcl-passrc/src/pscanner.pp
- Roslyn syntax model: https://learn.microsoft.com/en-us/dotnet/csharp/roslyn-sdk/work-with-syntax ; lexer:
  https://github.com/dotnet/roslyn/blob/main/src/Compilers/CSharp/Portable/Parser/Lexer.cs ; formatter trivia:
  https://github.com/dotnet/roslyn/tree/main/src/Workspaces/SharedUtilitiesAndExtensions/Compiler/CSharp/Formatting/Engine/Trivia
- clang: https://github.com/llvm/llvm-project/blob/main/clang/include/clang/Lex/PPCallbacks.h ,
  https://github.com/llvm/llvm-project/blob/main/clang/include/clang/Lex/PreprocessingRecord.h ; clangd inactive
  regions: https://github.com/llvm/llvm-project/blob/main/clang-tools-extra/clangd/Protocol.h ; clang-format:
  https://github.com/llvm/llvm-project/blob/main/clang/lib/Format/UnwrappedLineParser.cpp ,
  https://github.com/llvm/llvm-project/blob/main/clang/lib/Format/TokenAnalyzer.cpp
- Pascal Analyzer: https://www.peganza.com/PALHelp/properties___parser.htm ,
  https://www.peganza.com/PALHelp/how_to_use_palcmd_exe_.htm
- SonarDelphi: https://github.com/integrated-application-development/sonar-delphi
- tree-sitter-c grammar: https://github.com/tree-sitter/tree-sitter-c/blob/master/grammar.js
- TypeChef: Kästner et al., OOPSLA 2011, https://doi.org/10.1145/2048066.2048128 , https://github.com/ckaestne/TypeChef
- SuperC: Gazzillo, Grimm, PLDI 2012, https://doi.org/10.1145/2254064.2254103 , https://paulgazzillo.com/papers/pldi12.pdf
- Delphi docwiki: https://docwiki.embarcadero.com/RADStudio/Sydney/en/IF_directive_(Delphi) ,
  https://docwiki.embarcadero.com/RADStudio/Sydney/en/Conditional_compilation_(Delphi) ,
  https://docwiki.embarcadero.com/RADStudio/Sydney/en/IFEND_directive_(Delphi) ,
  https://docwiki.embarcadero.com/RADStudio/Alexandria/en/Compiler_Versions
