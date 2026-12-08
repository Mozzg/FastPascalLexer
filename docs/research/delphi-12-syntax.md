# Delphi 12+ syntax: what is new and what the lexer and parser must change

Research for ticket [#19](https://github.com/Mozzg/FastPascalLexer/issues/19) (map
[#5](https://github.com/Mozzg/FastPascalLexer/issues/5)). Terms follow `CONTEXT.md`: unit, routine header, keyword,
reserved word, directive, compiler directive, source token, significant token, parsed state, lexeme node, blank line,
catalog, rule, issue. Code references are to commit `59613b3` (`Source/` is unchanged up to `383271b`, on which the
probe of section 4 was re-run).

**Compiler.** Delphi 13.1 Florence (`dcc32.exe` / `dcc64.exe` 37.0.59082.6021, "compiler version 37.0") is installed on
this machine at `C:\Program Files (x86)\Embarcadero\Studio\37.0`. It is used **only as a syntax oracle**: every rule
below marked "verified" was checked with it (probes and recipe in section 5). Delphi 11 (22.0) stays the main compiler
of the project: builds, tests, benchmarks and the regression corpus use only 22.0.

## Question

Which syntax did Delphi 12 Athens and later versions add (up to the latest release), and what must the lexer and the
parser change to support it? For each item: exact rules, documented or inferred, impact on `uPasLexer.pas` /
`uPasLexerTypes.pas` (token kinds, hot path, benchmark) and on the grammar, the catalog rules it touches, and how the
implementation can be verified.

## Answer in short

Releases checked: 12.0 Athens (Nov 2023), 12.1, 12.2, 12.3, 13.0 Florence (Sep 2025), 13.1 (Mar 2026), 13.2
(Sep 2026, the latest; November 2026 patch). **Syntax changed only in 12.0 and 13.0**; 12.1-12.3, 13.1 and 13.2 changed
compilers, toolchains and IDE only (13.2 has one generics *typing* change, no syntax).

| # | Version | Construct | Lexer | Parser | Status today (probe, section 4) |
|---|---|---|---|---|---|
| 1 | 12.0 | Multiline string `'''`...`'''` (odd run of 3, 5, 7... quotes) | **`StringHandler` (hot path)**: one token over several lines, line tracking like a multi-line compiler directive | none if the token stays `tkString`; layout already handles multi-line tokens | **fails**: `'''` is `tkUnterminatedString`, the content is lexed as code |
| 2 | 12.0 | String literals longer than 255 characters | none | none | works |
| 3 | 12.0 | `{$TEXTBLOCK NATIVE\|CR\|LF\|CRLF [ident]}` | none (an ordinary compiler directive) | none | works |
| 4 | 13.0 | Conditional operator `if C then A else B` (an expression) | none (`tkIf`, `tkThen`, `tkElse` exist) | new node, parsed as a **factor** (any operand position, `1 + if ...` is valid) | **fails** |
| 5 | 13.0 | `is not` (relational) | none | two-token operator in `ParseExpression` / `TBinaryExpressionLexemeNode`; right operand a type name | parses with a **wrong tree**: `X is (not T)` |
| 6 | 13.0 | `not in` (relational) | none | two-token operator, as `is not` | **fails** |
| 7 | 13.0 | `noreturn` routine directive | new directive keyword `tkNoreturn` (keyword table and `TTokenKind`; not hot-path code, but shifts the layout) | add to `ROUTINE_DIRECTIVE_TOKENS` | **fails** |
| 8 | 13.0 | Generic constraints `interface`, `unmanaged` | none | accept `tkInterface` (and mark `unmanaged`) in `TGenericParametersLexemeNode` | `interface` **fails**, `unmanaged` parses as a type name |
| 9 | 13.0 | `class operator Initialize;` / `Finalize;` without parameters (implicit `Self`) | none | none | works |
| 10 | 13.0 | `NameOf(...)` intrinsic | none | none (an ordinary call) | works |
| 11 | 13.0 | `{$PUSHOPT}`, `{$POPOPT}`; `{$IFOPT}` with long switch names | none | none (only the future `{$IF}` evaluator of ticket #7 cares about `{$IFOPT}`) | works |

**Only item 1 touches the lexer hot path** (`StringHandler`). Item 7 changes only data of the lexer (keyword table,
enum), which still shifts the code layout of `uPasLexer` (RTTI of `TTokenKind` lives in `uPasLexerTypes`, linked before
it), so it needs the benchmark run and the layout check of `docs/agents/lexer-performance.md` too. Everything else is parser-only or nothing.

All inferred rules and open questions were checked with dcc32 37.0 (section 5, "Answers"). Where the compiler
**contradicted** the earlier findings:

- The `if` expression **is a factor**: `1 + if A then 2 else 3`, `X = if ...`, `not if ...` compile; its `else` part
  runs to the end of the enclosing expression. It is **not** allowed in constant expressions (E2026). Parser impact
  changes: `ParseFactor` accepts `tkIf` (2.4).
- The right operand of `is` / `is not` is a type name only: `O is not TList or False` is `(O is not TList) or False`.
  Plain `is` behaves so in Delphi 11 too (`O is TList and True` = `(O is TList) and True`), and our parser builds
  `O is (TList and True)` today (2.5).
- `noreturn` is accepted on functions; in class declarations it must follow the binding directives (2.6).
- Multiline string: the closing run is found anywhere (text before it on its line is an error, E2658), a multiline
  literal cannot be concatenated with `#13` or `'...'` without `+`, an unterminated one runs to the end of the file
  (2.1). The token rule of the lexer stays as proposed.
- Found on the way, not Delphi 12 specific: in `{$IF}` / `{$ELSEIF}` a quoted `}` does not end the directive (Delphi 11
  too); our lexer ends it there (2.1, 2.3).

## 1. Sources

Primary sources were read where they could be fetched. The Embarcadero DocWiki (docwiki.embarcadero.com) answers
HTTP 403 to the fetch tool (Cloudflare); its text was taken from search-engine extracts of the pages, marked
"DocWiki (extract)" below. The offline help of Delphi 11 has none of the new syntax.

- **[E-12]** Marco Cantù, "[Yukon Beta Blog] Delphi Language: Modernizing String Literals", Embarcadero blog, Sep 2023:
  <https://blogs.embarcadero.com/yukon-beta-blog-delphi-language-modernizing-string-literals/> (same text on
  <https://blog.marcocantu.com/blog/2023-09-yukonbeta-stringliterals.html>).
- **[E-12L]** "3 x 12 IDE, Installer and Delphi Language Enhancements in Delphi 12", Embarcadero blog:
  <https://blogs.embarcadero.com/3-x-12-ide-installer-and-delphi-language-enhancements-in-delphi-12/> (the 12 language
  items of 12.0).
- **[DW-STR]** DocWiki (extract), "String Types (Delphi)", section "Long and Multiline String Literals":
  <https://docwiki.embarcadero.com/RADStudio/Athens/en/String_Types_(Delphi)>.
- **[E-13T]** Marco Cantù, "Coming in RAD Studio 13: A Conditional Ternary Operator for the Delphi Language", Embarcadero
  blog, Jul 2025: <https://blogs.embarcadero.com/coming-in-rad-studio-13-a-conditional-ternary-operator-for-the-delphi-language/>.
- **[DW-COND]** DocWiki (extract), "Conditional Operators (Delphi)":
  <https://docwiki.embarcadero.com/RADStudio/Florence/en/Conditional_Operators_(Delphi)>.
- **[DW-EXPR]** DocWiki (extract), "Expressions (Delphi)", section "The is not and not in Operators":
  <https://docwiki.embarcadero.com/RADStudio/Florence/en/Expressions_(Delphi)>.
- **[DW-GEN]** DocWiki (extract), "Constraints in Generics":
  <https://docwiki.embarcadero.com/RADStudio/Florence/en/Constraints_in_Generics>.
- **[DW-CMR]** DocWiki (extract), "Custom Managed Records":
  <https://docwiki.embarcadero.com/RADStudio/Florence/en/Custom_Managed_Records>.
- **[DW-NEW13]** DocWiki (extract), "What's New" (Florence): <https://docwiki.embarcadero.com/RADStudio/Florence/en/What's_New>
  (noreturn, `{$IFOPT}` long names, new constraints).
- **[E-13]** "RAD Studio 13: Every New And Enhanced Feature", Embarcadero blog:
  <https://blogs.embarcadero.com/rad-studio-13-every-new-and-enhanced-feature/>, and "Announcing the Availability of
  RAD Studio 13 Florence": <https://blogs.embarcadero.com/announcing-the-availability-of-rad-studio-13-florence/>.
- **[E-131]** "Announcing the Availability of RAD Studio 13 Florence Update 1":
  <https://blogs.embarcadero.com/announcing-the-availability-of-rad-studio-13-florence-update-1/>.
- **[E-132]** "RAD Studio 13.2 Florence Is Here": <https://blogs.embarcadero.com/rad-studio-13-2-florence-is-here/>;
  generics change described in <https://holgerscode.com/blog/delphi-13-2-linux>.
- 12.1 / 12.2 / 12.3: <https://blogs.embarcadero.com/rad-studio-12-2-every-new-and-enhanced-feature/>,
  <https://blogs.embarcadero.com/announcing-the-availability-of-rad-studio-12-3-athens/> (no language items).
- **Implementations by third parties that track the real compilers** (secondary, used for the inferred rules):
  - SonarDelphi grammar `delphi-frontend/src/main/antlr3/au/com/integradev/delphi/antlr/Delphi.g`
    (<https://github.com/integrated-application-development/sonar-delphi>, LGPL-3.0): `lookaheadMultilineString`,
    `ifExpression`, `relationalOperator` (`NOT IN`, `IS NOT`), `genericConstraint` (`INTERFACE`, `UNMANAGED`),
    `NORETURN // Delphi 13+`.
  - pasfmt lexer `core/src/defaults/lexer.rs` (<https://github.com/integrated-application-development/pasfmt>,
    LGPL-3.0): `text_literal` and the tests `lex_multiline_string_literals`, `lex_invalid_multiline_string_literals`.
  - DelphiAST `Test/Snippets` (<https://github.com/RomanYankovsky/DelphiAST>, MPL 2.0): `multiline.pas`,
    `ternaryop.pas`, `isnotnotin.pas`, `noreturn.pas`.
  - GExperts formatter notes: <https://blog.dummzeuch.de/2026/01/27/gexperts-code-formatter-delphi-13-language-support/>;
    DelphiDabbler: <https://delphidabbler.blogspot.com/2023/10/delphi-gets-multi-line-string-con.html>.
- **[DCC13]** Delphi 13.1 command-line compilers `dcc32.exe` / `dcc64.exe` 37.0.59082.6021 on this machine; probe
  programs as in section 5. Error codes and messages below are quoted from its output. Delphi 11 `dcc32.exe` 22.0 was
  run on the same probes to show what it rejects.

"**Documented**" below = stated by Embarcadero (blog by the product manager or DocWiki). "**Inferred**" = derived from
the documented grammar, from the third-party implementations, or from Delphi 11 behavior. "**Verified**" = checked
with [DCC13]; every inferred rule of the first version of this file was checked, and corrected where the compiler
disagreed.

## 2. The syntax changes in detail

### 2.1 Multiline string literals (12.0)

**Rules.**

- Documented [E-12], [DW-STR]:
  - It starts with a triple quote `'''` **followed by a new line**; no text may follow the opening quotes on that line.
  - It spans any number of source lines and ends with a closing `'''` **on a line of its own**: no text before it
    on that line (only the indentation).
  - The indentation of the closing quotes is the base indentation: that much leading whitespace is removed from every
    line; a line indented less than the closing quotes is a compiler error (also shown by Error Insight).
  - The line break after the opening quotes and the last line break before the closing quotes are not part of the value.
  - A larger **odd** number of quotes (5, 7...) can be used instead of three, so that `'''` can appear in the text.
  - `{$TEXTBLOCK NATIVE|CR|LF|CRLF [<ident>]}` sets the line breaks put into the value; the ident (HTML, XML, JSON,
    SQL...) is ignored by the compiler and meant for tools [E-12].
- Verified with [DCC13] (first inferred from SonarDelphi, pasfmt, DelphiAST and Delphi 11 behavior; values printed
  by the probe programs, `\r\n` = CR LF):
  - **Opening** = a run of N quotes, N odd and N >= 3, that *starts* the literal and is *immediately* followed by CR or
    LF. A run followed by anything else keeps the Delphi 11 meaning: spaces, a tab, `// c` or `{ c }` after `'''` give
    E2052 "Unterminated string" (`'''` = `'` + escaped quote). Single-line values: `''' '` = `' `, `''''' '` = `'' `,
    `''''''` = `''`, `''' '''` = `' '`, `'''abc'''` = `'abc'`, `''''` = `'`. Real code relies on this, e.g. RAD Studio
    13 demo `Format('''(TTestItem) StringField: '' + ...` (Embarcadero/RADStudio13Demos, `SampleCollections.pas`). An
    even run + line break is the Delphi 11 string (`''''` = `'`, then the next line is code). A run inside a
    concatenated literal does not open one: `'a'#13'''` and `#13'''` + line break give E2052.
  - In Delphi 11 an odd run of >= 3 quotes followed by a line break is an unterminated string (an error), so the new
    rule changes no valid Delphi 11 code.
  - **Closing** = the first later occurrence of N consecutive quotes, **anywhere**, also in the middle of a line.
    Shorter runs inside are text (`''''`, `text''''`, `a ''' b` and `'''` inside a 5-quote string; 5 and 6 quotes
    inside a 7-quote string). Only whitespace may precede the closing run on its line: `x ''' y` or `a''''` inside a
    3-quote string close it and give E2658 "There should be no non-whitespace characters before the closing quotes of
    the text block". A longer run closes with its first N quotes and the rest starts a new token: `''''` at the end of a
    3-quote string gives E2052 for the 4th quote, `'''''` gives E2066 "Missing operator or semicolon" (an empty string
    follows); a content line `''''` closes at once (E2659, below).
  - **No escaping** inside: `'` and `''` stay literal text (`first ' single` / `second '' double` keep 1 and 2
    quotes). Comments and directives inside are text (`{ x } // y (* z *) {$R+}`).
  - Operators, `;` and `)` may follow the closing quotes (`''';`, `''')`, `''' + '!'`, `+` on the next line). The
    literal cannot be concatenated without `+`: `'''#13#10'y'` and `''''abc'` (closing + `'abc'`) give E2066. So a
    multiline literal is never part of a `'a'#13'b'` chain, on either side.
  - Empty block (`'''` + line break + `'''`): E2659 "Empty text block is not allowed".
  - **Indentation** is compared as characters, tabs vs spaces are not normalized: closing `#9'''` with content
    `    x` gives E2657 "Inconsistent indent characters"; the same mixed prefix `#9'  '` on every line is fine;
    indentation beyond the base stays in the value (`#9#9x` with closing `#9` gives `#9x`). A line indented less than
    the closing quotes also gives E2657 (reported on the closing line). Empty lines, and whitespace-only lines
    shorter than the base, are empty lines of the value (`x\r\n\r\ny`).
  - Line breaks of the value come from `{$TEXTBLOCK}`, not from the file: an LF-only source gives `a\r\nb` with the
    default (NATIVE = CRLF on Win32); `LF`, `CR`, `CRLF` give `a\nb`, `a\rb`, `a\r\nb`.
  - **Unterminated** (no closing run): no E2052; the literal runs to the end of the file ("'END' expected but end of
    file found").
  - A multiline string is allowed in a `{$IF}` expression and evaluated (`{$IF '''` ... `''' = 'x'}` is true), and a
    `}` inside it does not end the directive. The same holds for single-line strings, also in Delphi 11:
    `{$IF '}' = '}'}` and `{$ELSEIF '}' = '}'}` compile with 22.0, while `{$MESSAGE HINT 'a}b'}` ends at the first `}`
    and `(*$IF '*)' = '*)'*)` at the first `*)`. Our `CompilerDirectiveHandler` ends `{$IF` at the first `}`:
    `{$IF '}' = '}'}` is lexed as `{$IF '}`, `' = '`, `}`, `'}` (a gap of the lexer contract, `docs/agents/lexer.md`,
    not Delphi 12 specific; by grep, no file of the Delphi 11 or 13.1 sources has a quoted `}` in `{$IF}`).
  - Delphi 11 (22.0) rejects the literal: E2052 "Unterminated string" on the opening line.

**Lexer.**

- Today `StringHandler` (`uPasLexer.pas` line 386) reads `'''` + line break as `'` + escaped quote + line end =
  `tkUnterminatedString`, and lexes the content lines as code (probe, section 4).
- Change: in `StringHandler`, only on the path where the token starts with `''` (today the escaped-quote branch at the
  first character), count the quote run; if it is odd, >= 3 and followed by CR/LF, call a separate **private** method
  that scans to the closing run. Normal strings pay nothing new; strings starting with `''` pay one comparison.
  - The token spans lines: reuse the mechanism of multi-line compiler directives (`CompilerDirectiveLineBreakCount`,
    `CompilerDirectiveLineStartPos`, `WasLineChange`; `CompilerDirectiveHandler` lines 800-815, consumed in
    `NextToken` lines 1192-1206). No new field of `TPasLexerState` is needed; the two fields may get a neutral name
    (e.g. `MultiLineTokenLineBreakCount`), which changes no layout.
  - The scan stops right after the first run of N quotes, wherever it is on its line (as the compiler); the next
    character starts a new token: after `''''` the 4th quote starts a string, after `'''#13` a `#13` token follows.
    The lexer does not check the indentation and the text before the closing run (E2657, E2658, E2659): those are
    errors of code that does not compile, a check is the business of a rule, not of the hot path.
  - Unterminated (no closing run before `#0`): `tkUnterminatedString`, as today; where it ends is an implementation
    decision. The compiler takes the rest of the file into the literal; ending the token at the end of the text matches
    that and keeps the content from being lexed as code.
  - Not part of this item: the quoted `}` in `{$IF}` / `{$ELSEIF}` (rules above) needs `CompilerDirectiveHandler` to
    skip quoted strings in these two directives only; a separate ticket, since it changes Delphi 11 lexing too.
  - **Token kind: keep `tkString`.** The parser treats the literal like any string (`IsStringLiteral`,
    `uPasParserGrammar.pas` line 1574, tests only the first character `'`); a new kind would have to be added to every
    `tkString` test of the grammar. Rules that need to know tell it by the text (`'''` + line break) or by the token
    spanning lines; a helper `IsMultilineString` can be added to the parser types. Alternative: a new
    `tkMultilineString`, only if rules need it often.
- **Hot path / benchmark:** yes, `StringHandler` is a `*Handler`. Expected cost ~0 (VirtualTrees.pas has no multiline
  strings; only the `''`-start branch grows), but the routine grows and the routines after it in the unit shift: run
  `bench-compare.cmd` (8 rounds and the layout check, `docs/agents/lexer-performance.md`). Place the cold scanning method after the hot
  routines in the implementation section and keep it private (no RTTI, no VMT entry).

**Parser.**

- Grammar: none (the literal is one `tkString` parsed state).
- Layout (`TPasParser.FillLayout`, `uPasParser.pas` line 418) already recomputes lines from the text and handles tokens
  over several lines: a line on which no token starts stays not blank and has `FirstTokenIndex` < 0 until a later
  token starts on it. Two consequences for rules: (a) the content lines are not code lines (their `Indent` is string
  data); (b) on the closing line the first token that *starts* there is the one after `'''` (`;`), and the line's
  `Indent` is the indent of the closing quotes. `CONTEXT.md` "Blank line" must also exclude lines inside a multiline
  string.

**Catalog rules touched** (`uCodeStyleProfileCatalog.pas`):

- Lines inside the string are data, a rule must neither report nor "fix" them: `TrailingSpaces`, `TabsInsideLines`,
  `ConsecutiveBlankLines`, `BlankLinesInsideBlocks`, all `Indentation` rules (`IndentStatements`, `ContinuationIndent`,
  ...), `StatementsPerLine`, `LineEndings` (a file line break inside the string may be part of the value, depending on
  `{$TEXTBLOCK}`).
- `LineLength` (implemented in `uCodeStyleBasicRules.pas`): decide whether content lines count.
- String rules apply to the literal: `ControlCharacters` (line breaks and tabs are the point of a multiline string),
  `StringLiterals`, `ForbiddenWords`.
- `ReservedWordCase` (implemented): today the content is lexed as code (the probe gets `tkWith` from a content line);
  the file fails to parse, so no wrong issue appears yet; the lexer change removes the cause.
- Candidate new options: alignment of the closing quotes (with the statement or with the content).

### 2.2 Long string literals (12.0)

Documented [E-12], [DW-STR]: literals may be longer than 255 characters; no syntax change; the editor limits a line to
about 4K characters. Verified: a 400-character literal compiles with [DCC13]; Delphi 11 gives E2056 "String literals
may have at most 255 elements". Lexer and parser: none (the lexer has no length limit; probe `S11_LongLiteral.pas`
parses). Rules: `LineLength` only.

### 2.3 `{$TEXTBLOCK}` directive (12.0)

Documented [E-12]: `{$TEXTBLOCK NATIVE/CR/LF/CRLF [<ident>]}`. Lexer: an ordinary `tkCompilerDirective` whose name kind
is `tkIdentifier` (as `{$R+}`); parser: none. Rules: `CompilerDirectiveCase`; it matters only for a rule that needs the
*value* of a multiline string. Verified: the four modes (values in 2.1); the ident (`JSON`, `XML`, even `SQL extra`) is
ignored; an unknown mode (`{$TEXTBLOCK FOO}`) gives E1030 "Invalid compiler directive: 'TEXTBLOCK'", as does every
`{$TEXTBLOCK}` in Delphi 11.

Also in 12.0, no syntax: `NativeInt` became a weak alias, NaN comparisons, new predefined symbol **`LLVM`** in all
LLVM-based compilers [E-12L] (relevant only for the predefined-symbol table of the `{$IF}` evaluator of ticket #7).

### 2.4 Conditional operator `if ... then ... else ...` (13.0)

**Rules.**

- Documented [E-13T], [DW-COND]:
  - Syntax `if <BoolExpr> then <thenValue> else <elseValue>`; `if` is a statement or an operator "depending on the
    position in the source code" [E-13T].
  - Grammar [DW-COND]: `Expression -> SimpleExpression [RelOp SimpleExpression]` gets the new alternative
    `-> IF Expression THEN Expression ELSE Expression`.
  - All other operators bind tighter: `if L < 100 then 'Small' else 'Large' + 'Nice'` is
    `if L < 100 then 'Small' else ('Large' + 'Nice')`; the docs advise extra parentheses.
  - The two branches must have the same or a compatible type (common type, "LUB"); only the chosen branch is evaluated.
  - Examples: `X := if Left < 100 then 22 else 45;`, `ShowMessage(if Left < 100 then 'Small' else 'Big')`.
- Verified with [DCC13] (values printed by the probe; first inferred from the documented grammar):
  - The documented precedence: `if L < 100 then 'Small' else 'Large' + 'Nice'` gives `LargeNice` for L = 200.
  - `else` is **mandatory**: `X := if A then 1;` gives E2029 "'ELSE' expected but ';' found". No dangling else: with
    A = True, B = False, `if A then X := if B then 1 else 2 else X := 3;` sets X = 2 (inner `else` to the expression,
    outer one to the statement).
  - Allowed in every expression position of statements: assignment source, arguments (also an open array
    `Format('%d', [if ...])`), array indexes, `if`/`while` conditions, `case` selector, `for` bounds, set elements.
  - **Not** allowed in constant expressions (correction: a reader comment on Marco Cantù's blog said it works there):
    untyped and typed constants, array bounds and default parameter values give E2026 "Constant expression expected".
    The error is semantic (no syntax error), so our parser need not reject it there.
  - It **is a factor** (correction: the documented grammar puts it only at the Expression level): `1 + if A then 2
    else 3`, `X = if A then 1 else 2`, `'a' + if ...`, `2 * if ...`, `not if ...`, `-if ...` compile without
    parentheses. The `then` and `else` parts are full Expressions, so the `else` part runs to the end of the enclosing
    expression: with A = False, `2 * if A then 1 else 3 + 4` = 14 (`2 * (if A then 1 else (3 + 4))`),
    `10 - if A then 1 else 2 - 3` = 11, `True = if A then False else 1 < 2` = True, and
    `2 > if A then 1 else 3 and True` gives E2015 "Operator not applicable to this operand type" (`3 and True`).
  - It nests in every part: `if if A then B else not B then 1 else 2`, `if A then if B then 1 else 2 else 3`,
    `if A then 1 else if B then 2 else 3`.
  - A statement starting with `if` is always the `if` statement: `if A then 1 else 2;` gives E2014 "Statement
    expected, but expression of type 'Integer' found".
  - Delphi 11 rejects it: E2014 (the same message: it reads the `if` statement).

**Lexer:** none.

**Parser** (`uPasParserGrammar.pas`):

- New node `TIfExpressionLexemeNode` (`ltIfExpression`) with condition, then and else expression; own tokens `if`,
  `then`, `else`.
- `ParseFactor` (line 1804): on `tkIf` create the new node; it parses the condition, the `then` part and the `else`
  part each with a full `ParseExpression` (`epRelational`). This one change covers every position (the compiler
  accepts `if` as an operand), and the greedy `else` part gives the verified trees: in `2 * if A then 1 else 3 + 4` the
  node takes `3 + 4`, and the operator loops of the callers then see the end of the expression. `ParseExpression`
  (line 1785) needs no special case. (The first version of this file recommended a strict variant that rejects `if`
  as a factor: the compiler disagrees.)
- `TIfStatementLexemeNode` (line 3569) needs no change: its condition is a `ParseExpression`, and an `if` expression
  always consumes its own `else`. The parser need not reject `if` expressions in constant declarations (E2026 is
  semantic).
- Check the lookahead helpers that scan tokens (`IsSubrangeAhead`, `IsArrayConstantAhead`, generic detection with
  `GENERIC_FOLLOW_TOKENS`, which already contains `tkThen`/`tkElse`) with an `if` expression inside.

**Catalog rules touched:** `SpacesAfterKeywords` (if/then/else in expressions), `ReservedWordCase` (works as is),
`ConditionKeywords`, `ElsePlacement` (decide whether they apply to expressions or only statements), `ContinuationIndent`,
`OperatorAtLineBreak`, `WrappedArguments` (wrapping before `then`/`else`), `BooleanComparison` (should check the
condition of an `if` expression too), `Complexity` (an `if` expression is a decision point), `NestingDepth`,
`SpacesParentheses`. Rules on `if` statements (`InvertIf`, `ElseAfterJump`, `IndentSingleStatement`,
`SameLineStatements`, `IndentBeginOfStatement`) must not take the expression for a statement. Candidate new rules
(category Language): an `if` expression as an operand without parentheses (the documented pitfall, and valid code:
with A = False `2 * if A then 1 else 3 + 4` is 14, not 10); nested `if` expressions.

### 2.5 `is not` and `not in` (13.0)

**Rules.**

- Documented [DW-EXPR], [E-13]: new operators, "a shorter and more readable version" of the combined forms:
  `if Obj is not TFoo` = `if not (Obj is TFoo)`, `if x not in [Apple, Orange]` = `if not (x in [Apple, Orange])`.
- Verified with [DCC13] (first inferred from SonarDelphi's `relationalOperator`; the DocWiki precedence table could not
  be read), `O` a `TStringList`, `F = Pear`:
  - Results: `O is not TList` True, `O is not TStrings` False, `F not in [Apple, Orange]` True, `F not in [Pear]`
    False.
  - Both are at the relational level, left associative: `F not in [Apple] = True` and `O is not TList = True` are
    True (`(F not in [Apple]) = True`); `F not in [Apple] and True` gives E2015, as `F in [Apple] and True` does
    (`[Apple] and True`).
  - **Correction for `is not`:** the right operand of `is` and `is not` is a type name only, and the operators after
    it apply to the result: `O is not TList or False` compiles and gives True, `O is not TList and False` gives False
    (the first version said `A is not (B and C)`). The left side is relational as usual: `False or O is not TList`
    gives E2015 (`(False or O) is not ...`). Plain `is` behaves the same in Delphi 11 (`O is TList and True` compiles
    with 22.0 and gives False), so this is a pre-existing difference of our parser, which builds
    `O is (TList and True)`.
  - Line breaks and comments between the words are allowed: `is` + line break + `not`, `is { c } not`,
    `is // c` + line break + `not`, `not` + line break + `in`, `not (* c *) in` all compile.
  - `not F in [Apple]` stays `(not F) in [Apple]` (E2015 for an enumeration).
  - Delphi 11 rejects them: `O is not TList` E2015 (it reads `O is (not TList)`), `F not in [...]` E2066 "Missing
    operator or semicolon".
- Ambiguity with Delphi 11: `X is not T` was already grammatical as `X is (not T)` (a unary `not` in the operand) and
  was a type error; now `is` followed by `not` is the operator. `X not in S` was never grammatical (`not` cannot follow
  an operand), so it is unambiguous. `not X in S` stays `(not X) in S`.

**Lexer:** none (`tkIs`, `tkNot`, `tkIn`).

**Parser:**

- `ParseExpression`: at `epRelational` the loop condition must also accept `tkNot` followed by `tkIn` (today
  `PeekToken in RELATIONAL_OPERATOR_TOKENS`, line 1795, stops at `not`: probe `S05_NotIn.pas` fails).
- `TBinaryExpressionLexemeNode.InternalParseItself` (line 2249): after `tkIs` accept a following `tkNot`; for
  `tkNot` expect `tkIn`. The node stores one `FOperatorToken`/`FOperatorIndex`; add a negation flag (operator kind
  `tkIs`/`tkIn` + `IsNegated`) or an end index, and let `GetLexemeDetails` return `is not` / `not in`. Do not add
  pseudo token kinds to `TTokenKind` for this.
- Today `Obj is not TList` parses (probe `S04_IsNot.pas`) as `is` with a `TUnaryExpressionLexemeNode` operand: wrong
  for the rules (`SpacesNot` would see a unary `not`).
- Optional, for `is` and `is not` together: parse the right operand as a type name and let the multiplicative and
  additive operators that follow take the `is` node as their left operand, to get the compiler's tree
  `(O is not TList) or False`. It changes the trees of valid Delphi 11 code (`O is TList and B`); such code is rare,
  and the wrong tree only matters to rules that look at operands. Decide in the implementation ticket.

**Catalog rules touched:** `SpacesWordOperators` (spaces around and *between* the two words), `SpacesNot` (must skip
the `not` of these operators), `OperatorAtLineBreak`. Candidate new rule: prefer `is not` / `not in` over
`not (X is T)` - or forbid them for code that must compile with Delphi 12 or older (see "language version" in section 6).

### 2.6 `noreturn` directive (13.0)

**Rules.**

- Documented [E-13], [DW-NEW13] (and the German DocWiki "Deklarationen und Anweisungen" via extract): a directive for
  procedure declarations; it promises that the routine never returns (raises or halts); it suppresses W1035 for callers
  and allows dead-code removal; **not allowed on procedural types** (method types, anonymous methods).
- Examples (GExperts notes, DelphiAST, Qiita): `procedure FatalError(const Msg: string); noreturn;`,
  `procedure CriticalFailure(const Msg: string); stdcall; noreturn;`,
  `class procedure Fatal(const Msg: string); static; noreturn;`; DelphiAST repeats it in the implementation header.
- Verified with [DCC13]:
  - A directive, not a reserved word: a variable, a type and a parameter named `noreturn` compile.
  - **Accepted on functions** too (correction: the first version guessed procedures only), also methods of classes,
    without a warning.
  - Order: in a standalone routine free (`noreturn; stdcall;`, `stdcall; noreturn;`, `overload; noreturn;`,
    `noreturn; overload;`). In a class or record method declaration it is one of the directives that must follow the
    binding directives: `noreturn; virtual;` (also `dynamic`, `overload`, `reintroduce`, `message`) gives E2169 "Field
    definition not allowed after methods or properties", the same rule that rejects `stdcall; virtual;` in Delphi 11;
    `virtual; noreturn;`, `noreturn; static;`, `noreturn; stdcall;`, `noreturn; inline;`, `deprecated; noreturn;`
    compile, and so does a repeated `noreturn; noreturn;`.
  - Not on procedural types: `procedure; noreturn;`, `procedure of object; noreturn;`,
    `reference to procedure; noreturn;` in a type give E2029 "'=' expected but ';' found", in a variable E2029 "',' or
    ':' expected but ';' found": there the word is not a directive (it reads the next declaration).
  - Also allowed: interface methods, `external` routines, nested routines, `forward` declarations; the defining
    header may repeat it or omit it.
  - It suppresses W1035: a function whose `else` branch calls a `noreturn` procedure gets no W1035; without the
    directive it gets "W1035 Return value of function 'NeedsResult' might be undefined".
  - Delphi 11 rejects it: E2070 "Unknown directive: 'noreturn'".
  - The parser need not check the order (it does not check it for other directives either).

**Lexer:** recommended: add `noreturn` to `DELPHI_KEYWORDS` (`uPasLexerTypes.pas` line 267) in the *directives* range
(after `nodefault`, line 356), a new `tkNoreturn` in `TTokenKind` and `TOKEN_NAMES`, `DELPHI_KEYWORDS_COUNT` 133 -> 134.
This keeps the directive rules uniform: `TReservedWordCaseRule` derives the reserved words from the order of
`DELPHI_KEYWORDS`, and `DirectiveCase` will take the directives range the same way. No hot-path code changes, but the
`TTokenKind` RTTI and the keyword data grow, which shifts the layout of `uPasLexer`: run the benchmark and the layout
check. Alternative without a lexer change: the parser recognizes the identifier text `noreturn` in directive position;
then `DirectiveCase` needs a special case.

**Parser:** add `tkNoreturn` to `ROUTINE_DIRECTIVE_TOKENS` (line 71), not to `PROCEDURAL_DIRECTIVE_TOKENS`; `IsDirectiveAhead`
already keeps `noreturn := ...` as an identifier.

**Catalog rules touched:** `DirectiveCase`, `KeywordNames` (a name `noreturn`), `HeaderMatch` (directive repeated in the
implementation or not), `WrappedHeaders`.

### 2.7 Generic constraints `interface` and `unmanaged` (13.0)

**Rules.** Documented [DW-GEN], [DW-NEW13]: a constraint list may hold interface types, at most one class type and the
words `constructor`, `class`, `record`, **`interface`** or **`unmanaged`**. `interface`: the argument must be an
interface type (no class); example `TMyClass2<T: IFoo, interface> = class`. `unmanaged`: only unmanaged types (usable in
variant parts of records); `record` no longer accepts records with managed fields.

Verified with [DCC13]:

- Valid: `<T: interface>`, `<T: IFoo, interface>`, `<T: interface, IFoo>`, `<T: unmanaged>`,
  `<K: interface; V: unmanaged>`, both on types and on generic methods; `T` of an `unmanaged` record in a variant part.
- Conflicts are semantic errors, E2516 "Constraint '...' is conflicting with previous constraints": `class, interface`,
  `interface, constructor`, `record, unmanaged`, `unmanaged, interface`. Wrong arguments: `TA<TObject>` for
  `interface` gives E2667 "Type parameter 'T' must be an interface type", `TC<string>` for `unmanaged` E2668 "Type
  parameter 'T' must be a unmanaged type".
- `unmanaged` is an identifier elsewhere (first inferred from SonarDelphi): a type, a variable and a parameter named
  `unmanaged` compile.
- Not reproduced: `TR<T: record>` instantiated with a record that has a `string` field compiles with 37.0 (the
  documented "`record` no longer accepts records with managed fields"); not syntax, no impact here.
- Delphi 11 rejects them: E2029 "Identifier expected but 'INTERFACE' found", E2003 "Undeclared identifier:
  'unmanaged'".

**Lexer:** none (`interface` is `tkInterface`; `unmanaged` stays `tkIdentifier`).

**Parser:** `TGenericParametersLexemeNode.InternalParseItself` (line 2203) accepts `[tkClass, tkRecord, tkConstructor]`
and otherwise calls `ParseType`; `tkInterface` there starts an interface *type* and fails (probe `S07_Constraints.pas`).
Add `tkInterface` to the set. `unmanaged` already parses as a type identifier (probe `S07b_Unmanaged.pas`); recognize
it by text if a rule needs to know. The parser need not check conflicts (semantic).

**Catalog rules touched:** `SpacesGenericBrackets`, `ReservedWordCase` (works), `StandardIdentifierCase` or
`DirectiveCase` for the case of `unmanaged` (decide which).

### 2.8 Implicit `Self` in `Initialize` / `Finalize` (13.0)

Documented [DW-CMR]: `class operator Initialize;` (= `Initialize(out Self: TRec)`) and `class operator Finalize;`
(= `Finalize(var Self: TRec)`); implementation `class operator TRec.Initialize;`, fields used without prefix.
Verified: `Value := 42;` in `Initialize` gives a local record `Value = 42`, `Finalize` runs; Delphi 11 gives E2640
"Initialize operator only allowed in record type and takes one out parameter" (E2641 for `Finalize`). Lexer and
parser: none (probe `S08_CmrSelf.pas` parses). Rules: `HeaderMatch`, `EmptyParenthesesDeclarations`, `ParameterCount`.

### 2.9 `NameOf` (13.0)

Documented [E-13]: an intrinsic that returns the name of an identifier as a string; examples `NameOf(FConnection)`,
`NameOf(TForm2.Button1Click)` (gives `Button1Click`). Verified: locals, parameters, `Self`, types (`TForm2`), routines,
`TForm2.Button1Click` and `System.Length` (gives `Length`) work; a field, property or method through the implicit `Self`
(`NameOf(FConnection)` in a method, the [E-13] example if `FConnection` is a field) gives E2372 "Identifier expected"
in 13.1, `NameOf(TForm2.FConnection)` E2096 "Method identifier expected", `NameOf(1 + 2)` E2372; Delphi 11 gives E2003
"Undeclared identifier: 'NameOf'". All are semantic: syntactically an ordinary call, lexer and parser none (probe
`S09_NameOf.pas` parses). Rules: `StandardIdentifierCase` (add `NameOf` to the standard routines), `StringLiterals`
(candidate: a literal equal to a visible identifier name -> suggest `NameOf`).

### 2.10 `{$PUSHOPT}`, `{$POPOPT}`, long names in `{$IFOPT}` (13.0)

Documented [E-13], [DW-NEW13]: `{$PUSHOPT}` saves the current compiler options, `{$POPOPT}` restores them; `{$IFOPT}`
accepts long switch names. Lexer: ordinary compiler directives (`{$IFOPT}` is already `tkIfOptDirective` and opens a
block); parser: none (probe `S10_Directives.pas` parses). The `{$IF}`/`{$IFOPT}` evaluator proposed in ticket #7 must
accept long names in `{$IFOPT}`. Verified: after `{$R+} {$PUSHOPT} {$R-}`, both `{$IFOPT R-}` and
`{$IFOPT RANGECHECKS OFF}` are true; after `{$POPOPT}` both `{$IFOPT R+}` and `{$IFOPT RANGECHECKS ON}` are true;
nesting works; `{$POPOPT}` without `{$PUSHOPT}` gives W1078 "{$POPOPT} with no matching {$PUSHOPT}"; an unknown long
name (`{$IFOPT FOOBAR ON}`) gives E1030. Delphi 11 gives E1030 "Invalid compiler directive" for `{$PUSHOPT}`,
`{$POPOPT}` and `{$IFOPT RANGECHECKS ON}`. Rules: `CompilerDirectiveCase`, `CompilerDirectiveStyle` (short vs long
switch names now also in `{$IFOPT}`).

### 2.11 Releases without syntax changes

- 12.1, 12.2, 12.3: IDE, LSP, 64-bit compiler binaries, 64-bit IDE, LLDB, Android API levels; no language items.
- 13.1 [E-131]: Windows on Arm (Arm64EC) target, LSIF in DelphiLSP. 13.1 is the compiler of [DCC13]: all 13.0 syntax
  of this file compiles with it.
- 13.2 [E-132]: LLVM 20 toolchains, parallel code generation; a typing change: no more implicit conversion from
  `TObject`/`IInterface` to a constrained `T` (E2010). No syntax.

## 3. What does not change

- The lexer contract of `docs/agents/lexer.md` (directives, conditional directives, numbers, asm blocks): untouched.
- `NextToken`, `IdentifierHandler`, `SpaceHandler`, `CRHandler`, `GetIdentifierKindWithTree`: no code change.
- `TPasLexerState`: no new field (item 1 reuses the multi-line directive counters).
- `uPasParser.pas` / `uPasParserTypes.pas`: no change except possibly an `IsMultilineString` helper.

## 4. Probe: what the current code does

One sample unit per construct, from the documented examples. The files of the first run (`01_multiline3.pas`...,
commit `59613b3`) were not kept; the samples were recreated from its descriptions, with file names that are valid unit
names, and fixed where the compiler rejected them (below). Each sample **compiles with dcc32 and dcc64 37.0**
([DCC13]), so the table shows valid Delphi 13 code; Delphi 11 dcc32 rejects each one. A scratch console program
(outside the repository, Delphi 11 `dcc32` with `-U..\Source`, commit `383271b`) ran `TPasParser.ParseFile` on them:

| Sample | Delphi 11 dcc32 | `TPasParser` on `383271b` |
|---|---|---|
| `S01_Multiline3.pas` (`'''` string with `'` and `''` inside) | E2052 | FAILED 11:8 "expected expression, got tkUnterminatedString `'''`"; tokens: `'''` unterminated, then the content lines as identifiers/keywords (`with`!), `''';` unterminated |
| `S02_Multiline5.pas` (`'''''` with `'''` and `''''` inside) | E2052 | FAILED 11:8, same |
| `S03_IfExpr.pas` (`X := if ...`, call argument, `else 'Large' + 'Nice'`, nested in an `if` statement, `1 + if ...`) | E2014 | FAILED 17:8 "expected expression, got tkIf" |
| `S04_IsNot.pas` | E2015 | parsed, but as `is` + `TUnaryExpressionLexemeNode` |
| `S05_NotIn.pas` | E2066 | FAILED 12:13 "expected tkThen, got tkNot" |
| `S06_Noreturn.pas` (3 forms from the GExperts notes) | E2070 | FAILED 5:43 "expected declaration, got tkIdentifier noreturn" |
| `S07_Constraints.pas` (`<T: interface>`, `<T: IFoo, interface>`) | E2029 | FAILED 9:25 "expected tkEnd, got tkGreater" |
| `S07b_Unmanaged.pas` (`<T: unmanaged>`, `<K: unmanaged; V: IFoo>`) | E2003 | parsed |
| `S08_CmrSelf.pas` (`class operator Initialize;`) | E2640 | parsed |
| `S09_NameOf.pas` | E2003 | parsed |
| `S10_Directives.pas` (`{$PUSHOPT}`, `{$TEXTBLOCK NATIVE JSON}`, `{$IFOPT RANGECHECKS ON}`, `{$POPOPT}`) | E1030 | parsed |
| `S11_LongLiteral.pas` (400-character literal) | E2056 | parsed |

Fixes against the first run, found by compiling: `03_ifexpr.pas` began with `const C = if ...`, which is E2026 (2.4);
it now has `1 + if ...` instead, and the parser fails at the first `if` expression (`X := if ...`, line 17) instead of
the constant. `09_nameof.pas` used `NameOf(FConnection)` on a field, which is E2372 (2.9); it now uses a parameter and
still parses. All results are the same as in the first run; only the positions moved.

## 5. How to verify

1. **The Delphi 13.1 compiler as an oracle** ([DCC13]): before a lexing or grammar rule is implemented, and for any
   doubt during review, compile a tiny probe with it; where a value matters (the content of a multiline string, the
   result of an `if` expression, `is not`), run the executable and print the value. Recipe (Git Bash or cmd; no
   `rsvars.bat` needed, `bin\dcc32.cfg` holds the library path):
   - Put `Probe.dpr` (a `program` with `{$APPTYPE CONSOLE}`) into a scratch folder **outside the repository**, go
     there, create a subfolder `out` and run
     `"C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\dcc32.exe" -Q -NSSystem -Eout -N0out Probe.dpr`, then
     `out\Probe.exe`. `dcc64.exe` in the same folder checks Win64. A unit is compiled the same way
     (`dcc32 ... Sample.pas`; the unit name must match the file name).
   - Compile the same probe with Delphi 11 (`...\Studio\22.0\bin\dcc32.exe`, same switches) to show what it rejects.
   - One construct per probe for rejected forms: after the first error the messages that follow are often noise.
   - 37.0 is only an oracle: never build the repository projects with it and never call its `rsvars.bat` for them;
     `build.cmd`, `test.cmd`, the benchmark and the corpus stay on 22.0.
2. **Unit tests from the documented examples** (each example of section 2 and the probe samples): lexer tests in
   `TestuPasLexerAdditional.pas` (token kinds, token text, `CurrentLine`/`CurrentLineStartPos` of the token after a
   multiline string), parser tests in `TestuPasParser.pas` (`CheckParsed`, node types, `CheckBinary` for
   `is not`/`not in`, the tree of `if ... else 'Large' + 'Nice'`, `2 * if A then 1 else 3 + 4`), plus the verified
   edge cases of section 2 and of the table below.
3. **Edge-case tables from tools that track the real compilers**: the pasfmt multiline tests (valid: `'''\na\n'''`,
   `'''\n' ''\n'''`, `'''''\n'''\n'''''`, 7 quotes; single-line: `''' '`, `''''' '`, `''''''`, `''' '''`; unterminated:
   `'''\n//\n`) and DelphiAST `Test/Snippets` (`multiline.pas`, `ternaryop.pas`, `isnotnotin.pas`, `noreturn.pas`).
   Rewrite the cases as our own tests (LGPL code is not copied); a DelphiAST file may be copied to
   `UnitTests/TestData/` with its MPL header kept. Equivalent cases were checked with [DCC13] (2.1).
4. **Regression on the Delphi 11 corpus**: lex and parse the Delphi 11 sources and the stability corpus (ticket #6)
   before and after; the token streams must be identical (no valid Delphi 11 code contains an odd quote run >= 3
   followed by a line break, nor `not in`/`is not`/`if` in an expression), and the count of parsed units (1567 of
   1613) must not drop. `Format('''(...` style lines are the critical single-line cases.
5. **Real Delphi 12/13 code**: DelphiAST snippets, SonarDelphi / pasfmt test inputs, and GitHub code searches for
   `'''` + line break, `is not`, `not in`, `noreturn` as a small extra corpus. The Delphi 13.1 sources
   (`...\Studio\37.0\source`, 2471 `.pas` files) are a corpus for the new syntax: by a rough grep, `noreturn;` in 48
   files, `is not <Type>` in about 34, a line ending in `'''` in about 13, `:= if` in 1, `not in` in none. They were not
   lexed for this research.

**Answers to the open questions of the first version** (all with [DCC13]; "expected" = what the first version assumed):

| Question | Probe | Result | Compiler message |
|---|---|---|---|
| Whitespace after the opening quotes | `'''` + spaces (or a tab) + line break | not an opening: Delphi 11 single-line string | E2052 "Unterminated string" |
| Comment after the opening quotes | `''' // c`, `''' { c }` + line break | same | E2052 |
| Closing run longer than the opening one | 3-quote string closed by `''''` / `'''''` | closes with the first 3 quotes, the rest is a new token | E2052 (4 quotes) / E2066 "Missing operator or semicolon" (5) |
| Mixed tabs/spaces in the indentation | closing `#9'''`, content `    x`; same mixed prefix on every line | compared as characters: error; equal prefixes are fine | E2657 "Inconsistent indent characters" |
| Multiline string + `#13` without `+` | `'''#13#10'y'` after the closing quotes | **not allowed** | E2066 |
| Multiline string in `{$IF}` | `{$IF '''` ... `''' = 'x'}` | **allowed**, evaluated; a `}` inside does not end the directive | - |
| `1 + if ...`, `X = if ...` without parentheses (expected: errors) | `X := 1 + if A then 2 else 3;`, `B := X = if A then 1 else 2;` | **compile** (`if` is a factor; `else` part greedy) | - |
| `if` expression in a constant declaration (expected: allowed) | `const C = if True then 1 else 2;`, typed constant, array bound, default parameter | **rejected** (semantic) | E2026 "Constant expression expected" |
| Line break or comment between `is` and `not` | `is` + line break + `not`, `is { c } not`, `is // c`; also for `not in` | allowed | - |
| `noreturn` on functions | `function F: Integer; noreturn;` | **allowed** | - |
| Order of `noreturn` among directives | `noreturn; stdcall;`, `noreturn; overload;` standalone; `noreturn; virtual;` in a class | free in standalone routines; in classes not before `virtual`, `dynamic`, `overload`, `reintroduce`, `message` | E2169 "Field definition not allowed after methods or properties" |
| `unmanaged` as an identifier | `type unmanaged = Integer;`, variable, parameter | allowed | - |

Other inferred rules checked: delimiter matching with 5 and 7 quotes and shorter runs inside, the single-line cases
`''' '`, `''''' '`, `''''''`, `''' '''`, the base indent, a line indented less than the closing quotes (E2657), no
escapes inside, mandatory `else` (E2029), the precedence of `is not` / `not in` (corrected for the right operand of
`is not`), `noreturn` not on procedural types (E2029), the `interface` / `unmanaged` constraints, implicit `Self` in
`class operator Initialize;`, `NameOf`, `{$PUSHOPT}` / `{$POPOPT}`, long names in `{$IFOPT}`, `{$TEXTBLOCK}`: results in
the "Verified" notes of section 2. New findings without an earlier question: the closing run is recognized in the middle
of a line (E2658), an empty block is an error (E2659), an unterminated multiline string runs to the end of the file,
and the quoted `}` in `{$IF}` (also Delphi 11).

## 6. Recommendations for the implementation ticket

- Order by risk: (1) parser-only items 5, 6, 8 (small, no benchmark); (2) item 4, the `if` expression (new node
  parsed in `ParseFactor`, tests on precedence, nesting and operand positions); (3) item 7 `noreturn` with the
  benchmark; (4) item 1, multiline strings, with the benchmark and the layout check, plus the `CONTEXT.md` update
  ("Blank line", and a term such as **Multiline string**).
- The lexer work fits one ticket (items 1 and 7, one benchmark series); the parser work another.
- Check every new lexing or grammar rule against [DCC13] with the recipe of section 5 before implementing it, and
  write the verified edge cases of section 2 as tests.
- Separate tickets (found here, not Delphi 12 specific): the quoted `}` in `{$IF}` / `{$ELSEIF}` (lexer, changes
  Delphi 11 lexing; `CompilerDirectiveHandler` is on the hot path, so it needs the benchmark); the tree of
  `O is T and B` (parser, 2.5), unless the `is not` work takes it.
- Candidate catalog addition (for the catalog audit, not decided here): a **language version** rule that reports syntax
  newer than a chosen Delphi version (multiline strings, `if` expressions, `is not`/`not in`, `noreturn`, new
  constraints), for code that must still compile with older compilers.
