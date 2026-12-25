# PasDump and lexer-compare

`PasDump` (`PasDump/PasDump.dproj`, units `Source/uPasDump*.pas`) prints the
tokens of `TPasLexer.NextToken`: the same sequence as `GetTokens` of the lexer
tests. `PasDump\lexer-compare.cmd` runs two `PasDump` builds (a commit and the working
tree) over a corpus and shows where their token streams differ.

Build: `build.cmd PasDump/PasDump.dproj` (writes `Exe\PasDump.exe`; the last
build of any project wins in `Exe\`, see `AGENTS.md` section 5).
`Exe\PasDump.exe -help` lists the parameters.

## Tokens of test inputs

Use it before writing the expected tokens of a lexer test, and for the red step
of test-first: run the inputs of the new tests on the unchanged lexer and
compare each with its expected tokens.

- `-s "<expr>"`: one fragment, written as a Delphi string expression as in the
  test (`'a''b'`, `#13#10`, `#$0D`, `+`). Repeatable.
- `-f <file>`: a fragment file, one expression per line, copied verbatim from
  the `GetTokens(...)` arguments; a line ending with `+` continues on the next
  line; empty lines and `//` lines are skipped. For anything with quotes,
  braces or line breaks a fragment file avoids shell quoting.
- `<file or folder>`: a Pascal source; a folder is searched recursively for
  `*.pas`, `*.dpr`, `*.dpk`, `*.inc`.
- `-t`: also print the `GetSignificantTokens` literal and mark insignificant
  tokens with `~`.

Output per fragment:

```
== -s 1: 'a {$ENDIF} b'
tkIdentifier 1:1 'a'
tkSpace 1:2 ' '
!! EPasLexerException at 1:3 (token tkCompilerDirective): Directive states and counters arrays mismatch.
     1 | a {$ENDIF} b
       |   ^
GetTokens: [tkIdentifier, tkSpace]
```

A token line is `kind line:column text`, the text written as a Delphi string
expression (control characters as `#13#10`). The `GetTokens:` literal goes
straight into `CheckTokensEqual`. A lexer exception ends the input and is
printed with the source lines around it (the message is the one
`ExpectsLexerException` checks); the other inputs still run. A file prints its
token lines only, no literals. The output is UTF-8.

Exit codes: 0 success (a lexer exception is a result, not an error), 1 input
not found, 2 invalid parameter, 3 an invalid string expression (reported in the
output, the other inputs still run), 4 unexpected error.

## Corpus regression: `PasDump\lexer-compare.cmd`

**Mandatory after every change of `uPasLexer.pas`, `uPasLexerTypes.pas` or
`uPasExceptions.pas`:** run `PasDump\lexer-compare.cmd` on the Delphi 11
sources (the default) and explain every difference in the report. A change
meant only for speed must give `Result: SAME`.

```
PasDump\lexer-compare.cmd [-Base <commit>] [-Platform Win32|Win64] [-Max <n>] [-Context <n>] [-WorkDir <folder>] [<file or folder>...]
```

- "Before": the `Source` folder of `-Base` (default `HEAD`) with the `PasDump`
  units of the working tree, so any commit can be compared, also one from
  before `PasDump` existed. Built in `%TEMP%\LexerCompare`, cached per commit,
  platform and `PasDump` sources. A commit whose lexer API does not fit the
  current `PasDump` units fails to build (exit code 2, the log path is printed).
- "After": the working tree.
- The corpus: the given files and folders, default the `source` folder of
  Delphi 11 (2421 files, about 11 s for the whole run with cached builds).
- From Git Bash, a path with a space breaks `./PasDump/lexer-compare.cmd`, as
  with `Benchmark/bench-compare.cmd` (`lexer-performance.md`); call
  `powershell -NoProfile -ExecutionPolicy Bypass -File PasDump/lexer-compare.ps1 ...`
  directly then.

Output, `Key: Value` lines:

- `Files`, `Changed`: files compared and files whose digest differs (token
  kinds, positions, texts or the lexer exception).
- `ExceptionsBefore` / `ExceptionsAfter`, `NewException: <path>: <exception>`,
  `GoneException: <path>: <exception>`. The Delphi 11 sources have one lexer
  exception: Indy10 `IdStackWindows.pas` (a real missing `)` in a dead branch).
- `Diff[N]: <path>`, `DiffAt: line:column` and the blocks `--- before` /
  `--- after`: the token lines around the **first** difference of the file
  (`-Context`, default 30 lines on each side), the differing line marked `>`.
  After the first difference the streams usually shift, so later differences
  are its consequences. Only the first `-Max` changed files (default 20) get a
  block, the others are listed as `ChangedFile: <path>`.
- `Result: SAME` (exit code 0) or `Result: DIFFERENT` (exit code 5).

Other exit codes: 1 invalid parameter or missing path, 2 build failed, 3
`PasDump` failed, 4 unexpected error. Shared code with `bench-compare.ps1`
(exporting a commit, running a native command) lives in
`Benchmark/compare-common.ps1`.
