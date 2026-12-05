# Delphi 12+ syntax: what is new and what the lexer and parser must change

Research for ticket [#19](https://github.com/Mozzg/FastPascalLexer/issues/19) (map
[#5](https://github.com/Mozzg/FastPascalLexer/issues/5)). Terms follow `CONTEXT.md`: unit, routine header, keyword,
reserved word, directive, compiler directive, source token, significant token, parsed state, lexeme node, blank line,
catalog, rule, issue. Code references are to commit `59613b3`.

## Question

Which syntax did Delphi 12 Athens and later versions add (up to the latest release), and what must the lexer and the
parser change to support it? For each item: exact rules, documented or inferred, impact on `uPasLexer.pas` /
`uPasLexerTypes.pas` (token kinds, hot path, benchmark) and on the grammar, the catalog rules it touches, and how the
implementation can be verified without a Delphi 12+ compiler.

## Answer in short

Releases checked: 12.0 Athens (Nov 2023), 12.1, 12.2, 12.3, 13.0 Florence (Sep 2025), 13.1 (Mar 2026), 13.2
(Sep 2026, the latest; November 2026 patch). **Syntax changed only in 12.0 and 13.0**; 12.1-12.3, 13.1 and 13.2 changed
compilers, toolchains and IDE only (13.2 has one generics *typing* change, no syntax).

| # | Version | Construct | Lexer | Parser | Status today (probe, section 4) |
|---|---|---|---|---|---|
| 1 | 12.0 | Multiline string `'''`...`'''` (odd run of 3, 5, 7... quotes) | **`StringHandler` (hot path)**: one token over several lines, line tracking like a multi-line compiler directive | none if the token stays `tkString`; layout already handles multi-line tokens | **fails**: `'''` is `tkUnterminatedString`, the content is lexed as code |
| 2 | 12.0 | String literals longer than 255 characters | none | none | works |
| 3 | 12.0 | `{$TEXTBLOCK NATIVE\|CR\|LF\|CRLF [ident]}` | none (an ordinary compiler directive) | none | works |
| 4 | 13.0 | Conditional operator `if C then A else B` (an expression) | none (`tkIf`, `tkThen`, `tkElse` exist) | new node at the Expression level | **fails** |
| 5 | 13.0 | `is not` (relational) | none | two-token operator in `ParseExpression` / `TBinaryExpressionLexemeNode` | parses with a **wrong tree**: `X is (not T)` |
| 6 | 13.0 | `not in` (relational) | none | two-token operator, as `is not` | **fails** |
| 7 | 13.0 | `noreturn` routine directive | new directive keyword `tkNoreturn` (keyword table and `TTokenKind`; not hot-path code, but shifts the layout) | add to `ROUTINE_DIRECTIVE_TOKENS` | **fails** |
| 8 | 13.0 | Generic constraints `interface`, `unmanaged` | none | accept `tkInterface` (and mark `unmanaged`) in `TGenericParametersLexemeNode` | `interface` **fails**, `unmanaged` parses as a type name |
| 9 | 13.0 | `class operator Initialize;` / `Finalize;` without parameters (implicit `Self`) | none | none | works |
| 10 | 13.0 | `NameOf(...)` intrinsic | none | none (an ordinary call) | works |
| 11 | 13.0 | `{$PUSHOPT}`, `{$POPOPT}`; `{$IFOPT}` with long switch names | none | none (only the future `{$IF}` evaluator of ticket #7 cares about `{$IFOPT}`) | works |

**Only item 1 touches the lexer hot path** (`StringHandler`). Item 7 changes only data of the lexer (keyword table,
enum), which still shifts the code layout of `uPasLexer` (RTTI of `TTokenKind` lives in `uPasLexerTypes`, linked before
it), so it needs the benchmark run and the layout check of `AGENTS.md` too. Everything else is parser-only or nothing.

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

"**Documented**" below = stated by Embarcadero (blog by the product manager or DocWiki). "**Inferred**" = derived from
the documented grammar, from the third-party implementations, or from Delphi 11 behavior; each needs a check with a
Delphi 12+/13+ compiler (section 5).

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
- Inferred (SonarDelphi, pasfmt, DelphiAST, Delphi 11 behavior):
  - **Opening** = a run of N quotes, N odd and N >= 3, at the start of a string token, *immediately* followed by CR or
    LF (both third-party lexers require the line break right after the run). A run followed by anything else keeps the
    Delphi 11 meaning: `'''abc'''` is the single-line string `'abc'`, `''''` is `'`, `''''''` is `''`,
    `''' '` is a single-line string. Real code relies on this, e.g. RAD Studio 13 demo
    `Format('''(TTestItem) StringField: '' + ...` (Embarcadero/RADStudio13Demos, `SampleCollections.pas`). An even run
    is never multiline.
  - In Delphi 11 an odd run of >= 3 quotes followed by a line break is an unterminated string (an error), so the new
    rule changes no valid Delphi 11 code.
  - **Closing** = the first later occurrence of N consecutive quotes (SonarDelphi, pasfmt). Shorter runs inside are
    text (DelphiAST `multiline.pas`: `''''` and `text''''` inside a 5-quote string). There is **no escaping** inside:
    `'` and `''` are literal text (pasfmt test `'''\n' ''\n'''`).
  - Any tokens may follow the closing quotes on their line (`''';`, `''')`, `''' + S`): the literal is an ordinary
    factor.
  - Indentation is compared as characters (SonarDelphi strips the exact whitespace prefix of the closing line, counting
    every char <= #32 and U+3000 as whitespace); tabs vs spaces are not normalized. Unknown how the compiler treats
    mixed tabs.
  - Whitespace or a comment after the opening quotes: not allowed by the docs; the compiler's exact reaction is unknown.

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
  - Unterminated (no closing run before `#0`): `tkUnterminatedString`, as today; where it ends (opening line or
    end of text) is an implementation decision.
  - **Token kind: keep `tkString`.** The parser treats the literal like any string (`IsStringLiteral`,
    `uPasParserGrammar.pas` line 1574, tests only the first character `'`); a new kind would have to be added to every
    `tkString` test of the grammar. Rules that need to know tell it by the text (`'''` + line break) or by the token
    spanning lines; a helper `IsMultilineString` can be added to the parser types. Alternative: a new
    `tkMultilineString`, only if rules need it often.
- **Hot path / benchmark:** yes, `StringHandler` is a `*Handler`. Expected cost ~0 (VirtualTrees.pas has no multiline
  strings; only the `''`-start branch grows), but the routine grows and the routines after it in the unit shift: run
  the 8-round benchmark and the layout check of `AGENTS.md` section 5. Place the cold scanning method after the hot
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
about 4K characters. Lexer and parser: none (the lexer has no length limit; probe `11_longliteral.pas` parses).
Rules: `LineLength` only.

### 2.3 `{$TEXTBLOCK}` directive (12.0)

Documented [E-12]: `{$TEXTBLOCK NATIVE/CR/LF/CRLF [<ident>]}`. Lexer: an ordinary `tkCompilerDirective` whose name kind
is `tkIdentifier` (as `{$R+}`); parser: none. Rules: `CompilerDirectiveCase`; it matters only for a rule that needs the
*value* of a multiline string.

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
- Inferred from the documented grammar:
  - `else` is **mandatory** (no dangling else): inside an `if` statement,
    `if A then X := if B then 1 else 2 else X := 3;` gives the inner `else` to the expression and the outer one to the
    statement.
  - It is allowed wherever an *Expression* is: assignment source, arguments, indexes, conditions, `case` selector, `for`
    bounds, default parameter values, constant declarations (a reader comment on Marco Cantù's blog says it works in
    constant expressions; not documented), set elements.
  - It is **not** a factor: `1 + if A then 2 else 3` and `X = if ...` (a RelOp operand is a SimpleExpression) need
    parentheses. The `then` and `else` parts are full Expressions, so the `else` part extends to the end of the
    expression, relational operators included.
  - It can nest in every part (`if if A then B else C then ...` is grammatical).
  - A statement starting with `if` is always the `if` statement.

**Lexer:** none.

**Parser** (`uPasParserGrammar.pas`):

- New node `TIfExpressionLexemeNode` (`ltIfExpression`) with condition, then and else expression; own tokens `if`,
  `then`, `else`.
- `ParseExpression` (line 1785): when called at `epRelational` (the Expression level) and `PeekToken = tkIf`, parse the
  new node and return it, without continuing with relational operators. `ParseFactor` keeps rejecting `tkIf`
  (strict, as documented) - or accepts it as a lenient extension; the strict variant is recommended.
- `TIfStatementLexemeNode` (line 3569) needs no change: its condition is a `ParseExpression`, and an `if` expression
  always consumes its own `else`.
- Check the lookahead helpers that scan tokens (`IsSubrangeAhead`, `IsArrayConstantAhead`, generic detection with
  `GENERIC_FOLLOW_TOKENS`, which already contains `tkThen`/`tkElse`) with an `if` expression inside.

**Catalog rules touched:** `SpacesAfterKeywords` (if/then/else in expressions), `ReservedWordCase` (works as is),
`ConditionKeywords`, `ElsePlacement` (decide whether they apply to expressions or only statements), `ContinuationIndent`,
`OperatorAtLineBreak`, `WrappedArguments` (wrapping before `then`/`else`), `BooleanComparison` (should check the
condition of an `if` expression too), `Complexity` (an `if` expression is a decision point), `NestingDepth`,
`SpacesParentheses`. Rules on `if` statements (`InvertIf`, `ElseAfterJump`, `IndentSingleStatement`,
`SameLineStatements`, `IndentBeginOfStatement`) must not take the expression for a statement. Candidate new rules
(category Language): an `if` expression as an operand without parentheses (the documented pitfall); nested `if`
expressions.

### 2.5 `is not` and `not in` (13.0)

**Rules.**

- Documented [DW-EXPR], [E-13]: new operators, "a shorter and more readable version" of the combined forms:
  `if Obj is not TFoo` = `if not (Obj is TFoo)`, `if x not in [Apple, Orange]` = `if not (x in [Apple, Orange])`.
- Inferred: both are **relational operators** (the precedence of `is` and `in`, the lowest level). The DocWiki
  precedence table could not be read; SonarDelphi puts both into `relationalOperator`. So `A is not B and C` is
  `A is not (B and C)`, as with `is`. They are two tokens: whether a line break or a comment may stand between the words
  is unknown (likely yes, as they are separate keywords).
- Ambiguity with Delphi 11: `X is not T` was already grammatical as `X is (not T)` (a unary `not` in the operand) and
  was a type error; now `is` followed by `not` is the operator. `X not in S` was never grammatical (`not` cannot follow
  an operand), so it is unambiguous. `not X in S` stays `(not X) in S`.

**Lexer:** none (`tkIs`, `tkNot`, `tkIn`).

**Parser:**

- `ParseExpression`: at `epRelational` the loop condition must also accept `tkNot` followed by `tkIn` (today
  `PeekToken in RELATIONAL_OPERATOR_TOKENS`, line 1795, stops at `not`: probe `05_notin.pas` fails).
- `TBinaryExpressionLexemeNode.InternalParseItself` (line 2249): after `tkIs` accept a following `tkNot`; for
  `tkNot` expect `tkIn`. The node stores one `FOperatorToken`/`FOperatorIndex`; add a negation flag (operator kind
  `tkIs`/`tkIn` + `IsNegated`) or an end index, and let `GetLexemeDetails` return `is not` / `not in`. Do not add
  pseudo token kinds to `TTokenKind` for this.
- Today `Obj is not TList` parses (probe `04_isnot.pas`) as `is` with a `TUnaryExpressionLexemeNode` operand: wrong for
  the rules (`SpacesNot` would see a unary `not`).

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
- Inferred: a directive, not a reserved word (an identifier elsewhere, like `static`); order among other directives
  free; functions probably not meant ("for procedure declaration") - the parser need not check.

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
variant parts of records); `record` no longer accepts records with managed fields. Inferred: `unmanaged` is a contextual
word, an identifier elsewhere (SonarDelphi lists it among the words usable as identifiers).

**Lexer:** none (`interface` is `tkInterface`; `unmanaged` stays `tkIdentifier`).

**Parser:** `TGenericParametersLexemeNode.InternalParseItself` (line 2203) accepts `[tkClass, tkRecord, tkConstructor]`
and otherwise calls `ParseType`; `tkInterface` there starts an interface *type* and fails (probe `07_constraints.pas`).
Add `tkInterface` to the set. `unmanaged` already parses as a type identifier (probe `07b_unmanaged.pas`); recognize it
by text if a rule needs to know.

**Catalog rules touched:** `SpacesGenericBrackets`, `ReservedWordCase` (works), `StandardIdentifierCase` or
`DirectiveCase` for the case of `unmanaged` (decide which).

### 2.8 Implicit `Self` in `Initialize` / `Finalize` (13.0)

Documented [DW-CMR]: `class operator Initialize;` (= `Initialize(out Self: TRec)`) and `class operator Finalize;`
(= `Finalize(var Self: TRec)`); implementation `class operator TRec.Initialize;`, fields used without prefix. Lexer and
parser: none (probe `08_cmrself.pas` parses). Rules: `HeaderMatch`, `EmptyParenthesesDeclarations`, `ParameterCount`.

### 2.9 `NameOf` (13.0)

Documented [E-13]: an intrinsic that returns the name of an identifier as a string; examples `NameOf(FConnection)`,
`NameOf(TForm2.Button1Click)` (gives `Button1Click`). Syntactically an ordinary call: lexer and parser none (probe
`09_nameof.pas` parses). Rules: `StandardIdentifierCase` (add `NameOf` to the standard routines), `StringLiterals`
(candidate: a literal equal to a visible identifier name -> suggest `NameOf`).

### 2.10 `{$PUSHOPT}`, `{$POPOPT}`, long names in `{$IFOPT}` (13.0)

Documented [E-13], [DW-NEW13]: `{$PUSHOPT}` saves the current compiler options, `{$POPOPT}` restores them; `{$IFOPT}`
accepts long switch names. Lexer: ordinary compiler directives (`{$IFOPT}` is already `tkIfOptDirective` and opens a
block); parser: none (probe `10_directives.pas` parses). The `{$IF}`/`{$IFOPT}` evaluator proposed in ticket #7 must
accept long names in `{$IFOPT}`. Rules: `CompilerDirectiveCase`, `CompilerDirectiveStyle` (short vs long switch names
now also in `{$IFOPT}`).

### 2.11 Releases without syntax changes

- 12.1, 12.2, 12.3: IDE, LSP, 64-bit compiler binaries, 64-bit IDE, LLDB, Android API levels; no language items.
- 13.1 [E-131]: Windows on Arm (Arm64EC) target, LSIF in DelphiLSP.
- 13.2 [E-132]: LLVM 20 toolchains, parallel code generation; a typing change: no more implicit conversion from
  `TObject`/`IInterface` to a constrained `T` (E2010). No syntax.

## 3. What does not change

- The lexer contract of `AGENTS.md` section 3 (directives, conditional directives, numbers, asm blocks): untouched.
- `NextToken`, `IdentifierHandler`, `SpaceHandler`, `CRHandler`, `GetIdentifierKindWithTree`: no code change.
- `TPasLexerState`: no new field (item 1 reuses the multi-line directive counters).
- `uPasParser.pas` / `uPasParserTypes.pas`: no change except possibly an `IsMultilineString` helper.

## 4. Probe: what the current code does

A scratch console program (outside the repository, `dcc32` with `-U..\Source`, Delphi 11, commit `59613b3`) ran
`TPasParser.ParseFile` on one sample unit per construct (the documented examples):

| Sample | Result |
|---|---|
| `01_multiline3.pas` (`'''` string with `'` and `''` inside) | FAILED 8:8 "expected expression, got tkUnterminatedString `'''`"; tokens: `'''` unterminated, then the content lines as identifiers/keywords (`with`!), `''';` unterminated |
| `02_multiline5.pas` (`'''''` with `'''` inside) | FAILED 8:8, same |
| `03_ifexpr.pas` (`const C = if ...`, `X := if ...`, call argument, nested in an `if` statement) | FAILED 4:7 "expected expression, got tkIf" |
| `04_isnot.pas` | parsed, but as `is` + unary `not` |
| `05_notin.pas` | FAILED 6:8 "expected tkThen, got tkNot" |
| `06_noreturn.pas` (3 forms from the GExperts notes) | FAILED 3:42 "expected declaration, got tkIdentifier noreturn" |
| `07_constraints.pas` (`<T: interface>`, `<T: IFoo, interface>`) | FAILED 6:21 "expected tkEnd, got tkGreater" |
| `07b_unmanaged.pas` (`<T: unmanaged>`, mixed lists) | parsed |
| `08_cmrself.pas` (`class operator Initialize;`) | parsed |
| `09_nameof.pas` | parsed |
| `10_directives.pas` (`{$PUSHOPT}`, `{$TEXTBLOCK NATIVE JSON}`, `{$IFOPT RANGECHECKS ON}`, `{$POPOPT}`) | parsed |
| `11_longliteral.pas` (400-character literal) | parsed |

## 5. How to verify without a Delphi 12+ compiler

1. **Unit tests from the documented examples** (each example of section 2 and the probe samples): lexer tests in
   `TestuPasLexerAdditional.pas` (token kinds, token text, `CurrentLine`/`CurrentLineStartPos` of the token after a
   multiline string), parser tests in `TestuPasParser.pas` (`CheckParsed`, node types, `CheckBinary` for
   `is not`/`not in`, the tree of `if ... else 'Large' + 'Nice'`).
2. **Edge-case tables from tools that track the real compilers**: the pasfmt multiline tests (valid: `'''\na\n'''`,
   `'''\n' ''\n'''`, `'''''\n'''\n'''''`, 7 quotes; single-line: `''' '`, `''''' '`, `''''''`, `''' '''`; unterminated:
   `'''\n//\n`) and DelphiAST `Test/Snippets` (`multiline.pas`, `ternaryop.pas`, `isnotnotin.pas`, `noreturn.pas`).
   Rewrite the cases as our own tests (LGPL code is not copied); a DelphiAST file may be copied to
   `UnitTests/TestData/` with its MPL header kept.
3. **Regression on the Delphi 11 corpus**: lex and parse the Delphi 11 sources and the stability corpus (ticket #6)
   before and after; the token streams must be identical (no valid Delphi 11 code contains an odd quote run >= 3
   followed by a line break, nor `not in`/`is not`/`if` in an expression), and the count of parsed units (1567 of
   1613) must not drop. `Format('''(...` style lines are the critical single-line cases.
4. **Real Delphi 12/13 code**: DelphiAST snippets, SonarDelphi / pasfmt test inputs, and GitHub code searches for
   `'''` + line break, `is not`, `not in`, `noreturn` as a small extra corpus.
5. **A real compiler for the open questions** (below): Delphi 13 Community Edition is free (Embarcadero blog
   "Delphi 13 Community Edition Is Now Available"); its license terms must be checked by the user before installing
   it, e.g. in a VM. With it, the dcc32 probe recipe of `AGENTS.md` works for the new syntax too.

**Open questions (inferred, to check with a Delphi 12+/13 compiler):** whitespace or a comment after the opening
quotes; a closing run longer than the opening one; mixed tabs/spaces in the indentation; concatenation of a multiline
string with `#13` without `+`; a multiline string in `{$IF}` expressions; `1 + if ...` and `X = if ...` without
parentheses (expected: errors); `if` expressions in constant declarations (expected: allowed); a line break or comment
between `is` and `not`; `noreturn` on functions and its order among directives; whether `unmanaged` is usable as an
identifier.

## 6. Recommendations for the implementation ticket

- Order by risk: (1) parser-only items 5, 6, 8 (small, no benchmark); (2) item 4, the `if` expression (new node,
  tests on precedence and nesting); (3) item 7 `noreturn` with the benchmark; (4) item 1, multiline strings, with the
  benchmark and the layout check, plus the `CONTEXT.md` update ("Blank line", and a term such as **Multiline string**).
- The lexer work fits one ticket (items 1 and 7, one benchmark series); the parser work another.
- Candidate catalog addition (for the catalog audit, not decided here): a **language version** rule that reports syntax
  newer than a chosen Delphi version (multiline strings, `if` expressions, `is not`/`not in`, `noreturn`, new
  constraints), for code that must still compile with older compilers.
