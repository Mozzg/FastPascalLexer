# Parser

Read before changing the parser (`Source/uPasParser.pas`,
`Source/uPasParserGrammar.pas`, `Source/uPasParserTypes.pas`) or code that
reads its tree (the code style check).

`TPasParser` (`uPasParser.pas`) loads a file or a string (`ParseFile`,
`ParseString`), feeds it to its own `TPasLexer` and builds a tree of grammar
nodes derived from `TBaseLexemeNode` (`uPasParserGrammar.pas`). Shared types
live in `uPasParserTypes.pas`. The parser exists to check the code style of
files, so it keeps the layout of the source. It may allocate (it creates tree
nodes) and use virtual methods, but must avoid needless work.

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
