# Lexer contract

Read before changing the behavior of `TPasLexer` (`Source/uPasLexer.pas`,
`Source/uPasLexerTypes.pas`). Read `README.md` too: it explains that
whitespace and comment tokens are emitted by design and that `SetData`
already produces the first token. Every edit of these units also follows
`docs/agents/lexer-performance.md`.

- **The lexer does not own its input.** `SetData(var ADataString: string)`
  stores a raw pointer into the caller's string. The string must stay alive
  and unmodified until lexing is finished.
- **End of input is the terminating `#0`** of the Delphi string (`#0` is
  dispatched to `NullHandler`, which yields `tkEOF`); a `#0` inside the text
  also ends tokenization.
- **Compiler directives.** `{$` ends only at `}` and `(*$` only at `*)`;
  quotes inside are not taken into account, as in Delphi
  (`(*$HPPEMIT '{}'*)` is one directive), with two exceptions found with
  dcc32 22.0: the expression of `{$IF}` and `{$ELSEIF}` is read as code,
  so a `}` inside a string (`''` is a quote, a string without its closing
  quote ends at the line end) or inside a `//`, `{ }` or `(* *)` comment
  does not end it (`{$IF '}' = '}'}` is one directive; `"` starts no
  string there); and a file name in quotes right after `{$I}`,
  `{$INCLUDE}`, `{$R}`, `{$RESOURCE}`, `{$L}` or `{$LINK}` and a space or
  tab may hold `}` and `*)` (no escapes, only the first name).
  `(*$IF ...*)` and `(*$ELSEIF ...*)` end at the first `*)`: Delphi
  rejects every such directive (E2029, it reads `*)` as `*` and `)`).
  A directive is one `tkCompilerDirective` token even when it spans several
  lines: its line breaks are counted in `CompilerDirectiveLineBreakCount` /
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
  arrays. A repeated `{$ELSE}` is valid (Delphi compiles it), `{$ELSEIF}`
  after `{$ELSE}` raises "Unexpected ELSE" (E2029 in Delphi). With
  `IgnoreCompilerDirectiveChecks` a directive that matches no open block is
  skipped.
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

## Checking a rule against Delphi

- **Check Delphi's own behavior with dcc32** before changing a lexing rule:
  write a tiny `program` in the scratchpad and compile it with
  `dcc32 -Q -NSSystem Probe.dpr` after `rsvars.bat`. One construct per probe:
  after the first error the messages that follow are often noise.
- **Tokens of a test input**: `PasDump` prints them, with the `GetTokens`
  literal ready for the test; see `pas-dump.md`.
- **Regression corpus.** The Delphi 11 sources
  (`C:\Program Files (x86)\Embarcadero\Studio\22.0\source`, 2421 `.pas`,
  `.dpr`, `.dpk` and `.inc` files): lexing all of them gives no lexer error
  except Indy10 `IdStackWindows.pas` (a real missing `)` in a dead branch,
  lines 1591 and 1604). A change of a lexing rule must leave their token
  streams unchanged unless the change is meant to alter them; check it with
  `PasDump\lexer-compare.cmd` (`pas-dump.md`).
