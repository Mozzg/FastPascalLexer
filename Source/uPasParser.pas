(*******************************************************************************
*  Copyright © 2025 - 2026 Pervov Evgeny                                       *
*                                                                              *
*  Licensed under the Apache License, Version 2.0 (the "License");             *
*  you may not use this file except in compliance with the License.            *
*  You may obtain a copy of the License at                                     *
*                                                                              *
*      http://www.apache.org/licenses/LICENSE-2.0                              *
*                                                                              *
*  Unless required by applicable law or agreed to in writing, software         *
*  distributed under the License is distributed on an "AS IS" BASIS,           *
*  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.    *
*  See the License for the specific language governing permissions and         *
*  limitations under the License.                                              *
*                                                                              *
*  Author: Pervov Evgeny                                                       *
*  Created: 16.03.2025                                                         *
*  Class: TPasParser                                                           *
*  Description: Pascal source code parser based on TPasLexer tokenizer/lexer   *
*  Version: 0.5                                                                *
*  Last modified: 05.12.2026                                                   *
*  Contributor(s):                                                             *
*    Pervov Evgeny <operationm@list.ru>                                        *
*******************************************************************************)

unit uPasParser;

interface

uses
  System.SysUtils, System.Classes, System.Math, Winapi.Windows,
  uPasLexer, uPasParserTypes, uPasLexerTypes, uPasParserGrammar;

const
  // Expected average count of characters per token, used to size the token arrays
  SIZE_TOKEN_RATIO = 3.5;
  MIN_TOKEN_CAPACITY = 16;
  // Tab width for the visual columns, the same as the default of the Delphi editor
  DEFAULT_TAB_WIDTH = 8;

type
  TParserParsedStateEnumerator = class;
  TParserErrorEnumerator = class;

  // Parser of Pascal source code.
  // It reads all tokens of the source with TPasLexer (SourceTokenItem), keeps the tokens of the code compiled when the
  // first branch of every conditional directive is taken, without the compiler directives (ParsedStateItem), and builds
  // the lexeme tree from them (RootLexeme). The tokens of both lists carry the layout data for code style checks: line,
  // column, whitespace around the token and its place on the line, and the conditional context of the token
  // (conditional directive level, compiler directive kind, parsed branch); LineItem describes the lines of the source.
  TPasParser = class(TObject)
  private
    FLexer: TPasLexer;
    FDataString: string;
    // All tokens of the source, including the compiler directives and the branches that are not parsed
    FSourceTokens: TLexerStateArray;
    FSourceTokensCount: Integer;
    // Tokens of the parsed code: without the compiler directives and the branches that are not parsed
    FParsedStates: TLexerStateArray;
    FParsedStatesCount: Integer;
    FLines: TArray<TPasLineInfo>;
    FRootLexemeNode: TBaseLexemeNode;
    // Node of every parsed state, built by the first call of GetTokenNode
    FTokenNodes: TArray<TBaseLexemeNode>;
    FTabWidth: Integer;
    FErrorOutputArray: TArray<TParseErrorItem>;
    FParsedStateEnumerator: TParserParsedStateEnumerator;
    FErrorEnumerator: TParserErrorEnumerator;

    function InternalParse: Boolean;
    // Reads all tokens of the source with their conditional context
    procedure ReadSourceTokens;
    // Kind of the compiler directive whose name the lexer reads as ADirectiveToken
    function GetDirectiveKind(ADirectiveToken: TTokenKind): TCompilerDirectiveKind;
    // Fills the conditional context of the compiler directive just read and applies the directive to the open
    // conditional directive blocks: AOpenBlocks has an entry for every open block, True when the code around the block
    // is parsed; AIsCodeInParsedBranch tells whether the code after the directive is parsed
    procedure FillCompilerDirectiveContext(var AToken: TPasLexerMinimalState; var AOpenBlocks: TArray<Boolean>;
        var AIsCodeInParsedBranch: Boolean);
    // Visual column (0-based) after the character AChar that starts at the visual column AColumn
    function GetNextVisualColumn(AColumn: Integer; AChar: Char): Integer;
    // Splits the source into lines
    procedure FillLines;
    // Fills the lines and the layout fields of the source tokens
    procedure FillLayout;
    // Copies the tokens of the code to parse into the parsed states
    procedure FillParsedStates;
    // Builds the lexeme tree; on a syntax error adds it to the errors and returns False
    function BuildLexemeTree: Boolean;
    procedure FillTokenNodes;
    // True when the line (0-based) holds comments and no code, also a blank line inside a multi-line comment
    function IsCommentLine(ALineIndex: Integer): Boolean;
    // True when the line (0-based) continues a comment started on a line above
    function IsLineInsideComment(ALineIndex: Integer): Boolean;
    procedure AddError(ALineNumber, ALinePosition: Integer; const AMessage: string);

    function GetSourceTokenCount: Integer;
    function GetSourceTokenItem(AIndex: Integer): TPasLexerMinimalState;
    function GetParsedStateCount: Integer;
    function GetParsedStateItem(AIndex: Integer): TPasLexerMinimalState;
    function GetLineCount: Integer;
    function GetLineItem(ALineNumber: Integer): TPasLineInfo;
    function GetTokenNode(AIndex: Integer): TBaseLexemeNode;
    procedure SetTabWidth(AValue: Integer);
    function GetErrorCount: Integer;
    function GetErrorItem(AIndex: Integer): TParseErrorItem;
  public
    constructor Create;
    destructor Destroy; override;

    class function TryGetEncodingByPreamble(ABuffer: Pointer; ASize: Integer): TEncoding; overload;
    class function TryGetEncodingByPreamble(AStream: TStream): TEncoding; overload;
    class function GetFileDataString(const AFileName: string): string;

    // Parses the source. Returns False when the source has a syntax error or unbalanced conditional directives,
    // ErrorItem describes the error and RootLexeme is nil. The tokens and the lines are available in both cases (after
    // a lexer error, the tokens read before it).
    function ParseFile(const AFileName: string): Boolean;
    function ParseString(const ADataString: string): Boolean;
    procedure Clear;

    // Comments are returned as the source token indexes of their comment tokens, without the ends of lines inside them
    // (tkCommentLineBreak): a comment spanning several lines gives a tkCurlyComment or tkStarParenComment token on every
    // line. The comments of the lines dropped from the parsed states are found too.

    // Source token indexes of the comment tokens from AFirstIndex to ALastIndex of the source tokens
    function GetCommentsBetween(AFirstIndex, ALastIndex: Integer): TArray<Integer>;
    // Comment tokens on the lines right above ANode: the lines that hold only comments, without a blank line between
    // them and the node. Empty when the node does not start its line. A comment started after code on its line is not
    // taken.
    function GetCommentsAbove(ANode: TBaseLexemeNode): TArray<Integer>;
    // First comment token at the end of the last line of ANode: after the node and an optional ';' or ',', followed by
    // nothing but comments up to the end of the line; -1 if there is none
    function GetTrailingComment(ANode: TBaseLexemeNode): Integer;
    // Comment tokens between the header of ARoutine and its first local section or its body; empty for a routine without
    // a body (forward, external)
    function GetRoutineHeaderComments(ARoutine: TRoutineLexemeNode): TArray<Integer>;

    property DataString: string read FDataString;
    // All tokens of the source, including the compiler directives and the branches that are not parsed
    property SourceTokenCount: Integer read GetSourceTokenCount;
    property SourceTokenItem[AIndex: Integer]: TPasLexerMinimalState read GetSourceTokenItem;
    // Tokens of the parsed code, the lexeme nodes refer to them
    property ParsedStateCount: Integer read GetParsedStateCount;
    property ParsedStateItem[AIndex: Integer]: TPasLexerMinimalState read GetParsedStateItem;
    // Lines of the source; ALineNumber is 1-based like TPasLexerMinimalState.CurrentLine
    property LineCount: Integer read GetLineCount;
    property LineItem[ALineNumber: Integer]: TPasLineInfo read GetLineItem;
    property ErrorCount: Integer read GetErrorCount;
    property ErrorItem[AIndex: Integer]: TParseErrorItem read GetErrorItem;
    // Root of the lexeme tree, nil when the source has an error
    property RootLexeme: TBaseLexemeNode read FRootLexemeNode;
    // Node of the parsed state AIndex: the innermost node whose range holds the state and whose children do not cover
    // it. For a significant token this is the node that has it among its own tokens (GetOwnTokenIndexes); whitespace
    // and comments get the innermost node around them. nil when the tree is not built. The map is built on the first
    // call, so parsing does not pay for it when no check needs it.
    property TokenNode[AIndex: Integer]: TBaseLexemeNode read GetTokenNode;
    // Width of a tab for VisualColumn and VisualIndent, DEFAULT_TAB_WIDTH by default; applies to the next parsing
    property TabWidth: Integer read FTabWidth write SetTabWidth;

    property ParsedStateEnum: TParserParsedStateEnumerator read FParsedStateEnumerator;
    property ErrorEnum: TParserErrorEnumerator read FErrorEnumerator;
  end;

  TParserParsedStateEnumerator = class(TObject)
  strict private
    FOwner: TPasParser;
    FCurrentIndex: Integer;
  protected
    function GetCurrent: TPasLexerMinimalState;
  public
    constructor Create(AOwner: TPasParser);

    function GetEnumerator: TParserParsedStateEnumerator;
    function MoveNext: Boolean;

    property Current: TPasLexerMinimalState read GetCurrent;
  end;

  TParserErrorEnumerator = class(TObject)
  strict private
    FOwner: TPasParser;
    FCurrentIndex: Integer;
  protected
    function GetCurrent: TParseErrorItem;
  public
    constructor Create(AOwner: TPasParser);

    function GetEnumerator: TParserErrorEnumerator;
    function MoveNext: Boolean;

    property Current: TParseErrorItem read GetCurrent;
  end;

implementation

uses
  uPasExceptions;

const
  // Whitespace characters, the same as for tkSpace of the lexer
  WHITESPACE_CHARS = [#1..#9, #11..#12, #14..#32];
  // Tokens that are not content of a line for the layout fields
  LINE_LAYOUT_TOKENS = [tkSpace, tkLineBreak, tkCommentLineBreak];
  // Tokens of the comment text: a comment spanning several lines is one of them on every line
  COMMENT_TEXT_TOKENS = [tkCurlyComment, tkSingleLineComment, tkStarParenComment];

{ TPasParser }

constructor TPasParser.Create;
begin
  inherited Create;

  FLexer := TPasLexer.Create;
  FTabWidth := DEFAULT_TAB_WIDTH;
  FParsedStateEnumerator := TParserParsedStateEnumerator.Create(Self);
  FErrorEnumerator := TParserErrorEnumerator.Create(Self);
end;

destructor TPasParser.Destroy;
begin
  FreeAndNil(FRootLexemeNode);
  FreeAndNil(FErrorEnumerator);
  FreeAndNil(FParsedStateEnumerator);
  FreeAndNil(FLexer);

  inherited Destroy;
end;

function TPasParser.InternalParse: Boolean;
var
  WasLexerError: Boolean;
begin
  WasLexerError := False;
  try
    ReadSourceTokens;
  except
    on E: EPasLexerException do
    begin
      AddError(E.LineNumber, E.LineCharIndex, E.Message);
      WasLexerError := True;
    end;
  end;

  // After a lexer error the tokens read before it are available, but the tree is not built
  FillLayout;
  FillParsedStates;
  if WasLexerError then
    Exit(False);
  Result := BuildLexemeTree;
end;

procedure TPasParser.ReadSourceTokens;
var
  Capacity: Integer;
  IsCodeInParsedBranch: Boolean;
  OpenBlocks: TArray<Boolean>;
  Token: PPasLexerMinimalState;
begin
  Capacity := Max(Trunc(Length(FDataString) / SIZE_TOKEN_RATIO), MIN_TOKEN_CAPACITY);
  SetLength(FSourceTokens, Capacity);
  FSourceTokensCount := 0;
  // The conditional context changes only at the directives: the context of the code is kept between them
  IsCodeInParsedBranch := True;
  try
    FLexer.SetData(FDataString);
    while FLexer.TokenID <> tkEOF do
    begin
      if FSourceTokensCount >= Capacity then
      begin
        Capacity := Capacity * 2;
        SetLength(FSourceTokens, Capacity);
      end;

      Token := @FSourceTokens[FSourceTokensCount];
      Token^.FillFromLexer(FLexer);
      Token^.SourceTokenIndex := FSourceTokensCount;
      if FLexer.TokenID = tkCompilerDirective then
        FillCompilerDirectiveContext(Token^, OpenBlocks, IsCodeInParsedBranch)
      else
      begin
        Token^.ConditionalDirectiveLevel := FLexer.LexerState.Counters.ConditionalDirectiveBlockCount;
        Token^.IsInParsedBranch := IsCodeInParsedBranch;
      end;
      Inc(FSourceTokensCount);

      FLexer.NextToken;
    end;
  finally
    SetLength(FSourceTokens, FSourceTokensCount);
  end;
end;

function TPasParser.GetDirectiveKind(ADirectiveToken: TTokenKind): TCompilerDirectiveKind;
begin
  case ADirectiveToken of
    tkIfDefDirective, tkIfNDefDirective, tkIf, tkIfOptDirective:
      Result := cdkIf;
    tkElseIfDirective:
      Result := cdkElseIf;
    tkElse:
      Result := cdkElse;
    tkEndIfDirective, tkIfEndDirective:
      Result := cdkEndIf;
  else
    Result := cdkOther;
  end;
end;

procedure TPasParser.FillCompilerDirectiveContext(var AToken: TPasLexerMinimalState; var AOpenBlocks: TArray<Boolean>;
    var AIsCodeInParsedBranch: Boolean);
var
  Level: Integer;
begin
  // Only the first branch of every block is parsed. A conditional directive gets the conditional directive level of
  // its block: {$IF...} of the block it opens, {$ENDIF} of the block it closes; it is in the parsed branch when the
  // code around its block is parsed.
  AToken.CompilerDirectiveKind := GetDirectiveKind(FLexer.LexerState.CompilerDirectiveToken);
  Level := Length(AOpenBlocks);
  // With IgnoreCompilerDirectiveChecks the lexer skips a directive that matches no open block
  if (Level = 0) and (AToken.CompilerDirectiveKind in [cdkElseIf, cdkElse, cdkEndIf]) then
    AToken.CompilerDirectiveKind := cdkOther;

  case AToken.CompilerDirectiveKind of
    cdkIf:
    begin
      SetLength(AOpenBlocks, Level + 1);
      AOpenBlocks[Level] := AIsCodeInParsedBranch;
      AToken.ConditionalDirectiveLevel := Level + 1;
      AToken.IsInParsedBranch := AIsCodeInParsedBranch;
    end;
    cdkElseIf, cdkElse:
    begin
      AToken.ConditionalDirectiveLevel := Level;
      AToken.IsInParsedBranch := AOpenBlocks[Level - 1];
      AIsCodeInParsedBranch := False;
    end;
    cdkEndIf:
    begin
      AToken.ConditionalDirectiveLevel := Level;
      AToken.IsInParsedBranch := AOpenBlocks[Level - 1];
      AIsCodeInParsedBranch := AOpenBlocks[Level - 1];
      SetLength(AOpenBlocks, Level - 1);
    end;
  else
    AToken.ConditionalDirectiveLevel := Level;
    AToken.IsInParsedBranch := AIsCodeInParsedBranch;
  end;
end;

function TPasParser.GetNextVisualColumn(AColumn: Integer; AChar: Char): Integer;
begin
  if AChar = #9 then
    Result := (AColumn div FTabWidth + 1) * FTabWidth
  else
    Result := AColumn + 1;
end;

procedure TPasParser.FillLines;
var
  Text: PChar;
  TextLength, Position, LineStart, LineIndex, Indent, VisualIndent, i: Integer;
begin
  Text := PChar(FDataString);
  TextLength := Length(FDataString);

  // Line breaks are CR LF, CR or LF, the same as for the lexer
  LineIndex := 0;
  for Position := 0 to TextLength - 1 do
    if (Text[Position] = #10) or ((Text[Position] = #13) and (Text[Position + 1] <> #10)) then
      Inc(LineIndex);
  // A line break at the end of the text does not start a new line
  if (TextLength > 0) and CharInSet(Text[TextLength - 1], [#10, #13]) then
    SetLength(FLines, LineIndex)
  else
    SetLength(FLines, LineIndex + 1);

  LineIndex := 0;
  LineStart := 0;
  Position := 0;
  while (Position < TextLength) and (LineIndex < Length(FLines)) do
  begin
    if CharInSet(Text[Position], [#10, #13]) then
    begin
      FLines[LineIndex].StartPos := LineStart;
      FLines[LineIndex].LineLength := Position - LineStart;
      Inc(LineIndex);
      if (Text[Position] = #13) and (Text[Position + 1] = #10) then
        Inc(Position);
      LineStart := Position + 1;
    end;
    Inc(Position);
  end;
  if LineIndex < Length(FLines) then
  begin
    FLines[LineIndex].StartPos := LineStart;
    FLines[LineIndex].LineLength := TextLength - LineStart;
  end;

  for i := 0 to High(FLines) do
  begin
    Indent := 0;
    VisualIndent := 0;
    while (Indent < FLines[i].LineLength) and CharInSet(Text[FLines[i].StartPos + Indent], WHITESPACE_CHARS) do
    begin
      VisualIndent := GetNextVisualColumn(VisualIndent, Text[FLines[i].StartPos + Indent]);
      Inc(Indent);
    end;
    FLines[i].Indent := Indent;
    FLines[i].VisualIndent := VisualIndent;
    // Set by FillLayout, which knows the tokens of the line
    FLines[i].IsBlank := False;
    FLines[i].FirstTokenIndex := -1;
    FLines[i].LastTokenIndex := -1;
  end;
end;

procedure TPasParser.FillLayout;
var
  i, LineIndex, EndLineIndex, EndPos, LastContentLineIndex, NextContentLineIndex: Integer;
  VisualLineIndex, VisualPosition, VisualColumn: Integer;
  EndLineIndexes: TArray<Integer>;
  Token: PPasLexerMinimalState;
  Text: PChar;
begin
  FillLines;
  SetLength(EndLineIndexes, FSourceTokensCount);
  Text := PChar(FDataString);

  LineIndex := 0;
  LastContentLineIndex := -1;
  VisualLineIndex := -1;
  VisualPosition := 0;
  VisualColumn := 0;
  for i := 0 to FSourceTokensCount - 1 do
  begin
    Token := @FSourceTokens[i];
    // The lines are recomputed from the text: the lexer counts a directive spanning several lines as one line
    while (LineIndex < High(FLines)) and (FLines[LineIndex + 1].StartPos <= Integer(Token^.CurrentIndex)) do
      Inc(LineIndex);
    Token^.CurrentLine := LineIndex + 1;
    Token^.CurrentLineStartPos := FLines[LineIndex].StartPos;
    // A line on which no token starts is inside a multi-line directive and stays not blank. A line inside a comment
    // starts right after a tkCommentLineBreak and is not blank either, even with whitespace only.
    if FLines[LineIndex].FirstTokenIndex < 0 then
    begin
      FLines[LineIndex].FirstTokenIndex := i;
      FLines[LineIndex].IsBlank := (FLines[LineIndex].Indent = FLines[LineIndex].LineLength)
          and not ((i > 0) and (FSourceTokens[i - 1].CurrentToken = tkCommentLineBreak));
    end;
    FLines[LineIndex].LastTokenIndex := i;

    // The visual column goes on from the previous token of the line, so every character is passed once
    if VisualLineIndex <> LineIndex then
    begin
      VisualLineIndex := LineIndex;
      VisualPosition := FLines[LineIndex].StartPos;
      VisualColumn := 0;
    end;
    while VisualPosition < Integer(Token^.CurrentIndex) do
    begin
      VisualColumn := GetNextVisualColumn(VisualColumn, Text[VisualPosition]);
      Inc(VisualPosition);
    end;
    Token^.VisualColumn := VisualColumn + 1;

    EndLineIndex := LineIndex;
    EndPos := Integer(Token^.CurrentIndex) + Token^.TokenLength - 1;
    while (EndLineIndex < High(FLines)) and (FLines[EndLineIndex + 1].StartPos <= EndPos) do
      Inc(EndLineIndex);
    EndLineIndexes[i] := EndLineIndex;

    Token^.IsFirstOnLine := LastContentLineIndex < LineIndex;
    if not (Token^.CurrentToken in LINE_LAYOUT_TOKENS) then
      LastContentLineIndex := EndLineIndex;

    if (i > 0) and (FSourceTokens[i - 1].CurrentToken = tkSpace) then
      Token^.SpaceBefore := FSourceTokens[i - 1].TokenLength;
    if (i < FSourceTokensCount - 1) and (FSourceTokens[i + 1].CurrentToken = tkSpace) then
      Token^.SpaceAfter := FSourceTokens[i + 1].TokenLength;
  end;

  NextContentLineIndex := MaxInt;
  for i := FSourceTokensCount - 1 downto 0 do
  begin
    Token := @FSourceTokens[i];
    Token^.IsLastOnLine := NextContentLineIndex > EndLineIndexes[i];
    if not (Token^.CurrentToken in LINE_LAYOUT_TOKENS) then
      NextContentLineIndex := Integer(Token^.CurrentLine) - 1;
  end;
end;

procedure TPasParser.FillParsedStates;
var
  i, j, LineOutputStart, LineSourceStart: Integer;
  LineHasCode, LineHasRemovedTokens: Boolean;
  Token: PPasLexerMinimalState;
begin
  SetLength(FParsedStates, FSourceTokensCount);
  FParsedStatesCount := 0;
  LineOutputStart := 0;
  LineSourceStart := 0;
  LineHasCode := False;
  LineHasRemovedTokens := False;
  for i := 0 to FSourceTokensCount - 1 do
  begin
    Token := @FSourceTokens[i];
    if Token^.IsInParsedBranch and (Token^.CompilerDirectiveKind = cdkNone) then
    begin
      Token^.ParsedStateIndex := FParsedStatesCount;
      FParsedStates[FParsedStatesCount] := Token^;
      Inc(FParsedStatesCount);
      if not (Token^.CurrentToken in INSIGNIFICANT_TOKENS) then
        LineHasCode := True;
    end
    else
      LineHasRemovedTokens := True;

    if Token^.CurrentToken in [tkLineBreak, tkCommentLineBreak] then
    begin
      // A line that held only removed tokens, whitespace and comments is dropped completely
      if LineHasRemovedTokens and not LineHasCode then
      begin
        FParsedStatesCount := LineOutputStart;
        for j := LineSourceStart to i do
          FSourceTokens[j].ParsedStateIndex := -1;
      end;
      LineOutputStart := FParsedStatesCount;
      LineSourceStart := i + 1;
      LineHasCode := False;
      LineHasRemovedTokens := False;
    end;
  end;
  SetLength(FParsedStates, FParsedStatesCount);
end;

function TPasParser.BuildLexemeTree: Boolean;
begin
  FRootLexemeNode := TRootLexemeNode.Create(@FParsedStates, FParsedStatesCount);
  try
    FRootLexemeNode.ParseItself;
    Result := True;
  except
    on E: EPasGrammarParserException do
    begin
      FreeAndNil(FRootLexemeNode);
      AddError(E.LineNumber, E.LineCharIndex, E.Message);
      Result := False;
    end;
  else
    FreeAndNil(FRootLexemeNode);
    raise;
  end;
end;

procedure TPasParser.FillTokenNodes;
var
  Node, Child: TBaseLexemeNode;
  StateIndex, EndIndex, ChildIndex: Integer;
begin
  SetLength(FTokenNodes, FParsedStatesCount);
  // A node fills the states of its range that its children do not cover, so every state is passed once. The ranges of
  // the children are ordered and do not overlap.
  Node := FRootLexemeNode;
  while Assigned(Node) do
  begin
    ChildIndex := 0;
    StateIndex := Node.StatesStartIndex;
    EndIndex := Node.StatesEndIndex;
    while StateIndex <= EndIndex do
    begin
      if ChildIndex < Node.ChildCount then
      begin
        Child := Node.Children[ChildIndex];
        if StateIndex >= Child.StatesStartIndex then
        begin
          StateIndex := Max(StateIndex, Child.StatesEndIndex + 1);
          Inc(ChildIndex);
          Continue;
        end;
      end;
      FTokenNodes[StateIndex] := Node;
      Inc(StateIndex);
    end;
    Node := Node.NextTraversal;
  end;
end;

function TPasParser.IsCommentLine(ALineIndex: Integer): Boolean;
var
  i: Integer;
begin
  Result := False;
  if FLines[ALineIndex].FirstTokenIndex < 0 then
    Exit;

  for i := FLines[ALineIndex].FirstTokenIndex to FLines[ALineIndex].LastTokenIndex do
    if FSourceTokens[i].CurrentToken in COMMENT_TEXT_TOKENS + [tkCommentLineBreak] then
      Result := True
    else if not (FSourceTokens[i].CurrentToken in [tkSpace, tkLineBreak]) then
      Exit(False);
end;

function TPasParser.IsLineInsideComment(ALineIndex: Integer): Boolean;
var
  FirstIndex: Integer;
begin
  // The text of a comment is one token on every line: there is no whitespace token between the line break and it
  FirstIndex := FLines[ALineIndex].FirstTokenIndex;
  Result := (FirstIndex > 0) and (FSourceTokens[FirstIndex - 1].CurrentToken = tkCommentLineBreak);
end;

procedure TPasParser.AddError(ALineNumber, ALinePosition: Integer; const AMessage: string);
var
  ErrorIndex: Integer;
begin
  ErrorIndex := Length(FErrorOutputArray);
  SetLength(FErrorOutputArray, ErrorIndex + 1);
  FErrorOutputArray[ErrorIndex].LineNumber := ALineNumber;
  FErrorOutputArray[ErrorIndex].LinePosition := ALinePosition;
  FErrorOutputArray[ErrorIndex].ErrorSeverity := pesError;
  FErrorOutputArray[ErrorIndex].Message := AMessage;
end;

function TPasParser.GetSourceTokenCount: Integer;
begin
  Result := FSourceTokensCount;
end;

function TPasParser.GetSourceTokenItem(AIndex: Integer): TPasLexerMinimalState;
begin
  if (AIndex < 0) or (AIndex >= FSourceTokensCount) then
    raise EPasParserException.CreateFmt(EMESSAGE_GET_INDEX_OUT_OF_RANGE, [AIndex], Self);

  Result := FSourceTokens[AIndex];
end;

function TPasParser.GetParsedStateCount: Integer;
begin
  Result := FParsedStatesCount;
end;

function TPasParser.GetParsedStateItem(AIndex: Integer): TPasLexerMinimalState;
begin
  if (AIndex < 0) or (AIndex >= FParsedStatesCount) then
    raise EPasParserException.CreateFmt(EMESSAGE_GET_INDEX_OUT_OF_RANGE, [AIndex], Self);

  Result := FParsedStates[AIndex];
end;

function TPasParser.GetLineCount: Integer;
begin
  Result := Length(FLines);
end;

function TPasParser.GetLineItem(ALineNumber: Integer): TPasLineInfo;
begin
  if (ALineNumber < 1) or (ALineNumber > Length(FLines)) then
    raise EPasParserException.CreateFmt(EMESSAGE_GET_INDEX_OUT_OF_RANGE, [ALineNumber], Self);

  Result := FLines[ALineNumber - 1];
end;

function TPasParser.GetTokenNode(AIndex: Integer): TBaseLexemeNode;
begin
  if (AIndex < 0) or (AIndex >= FParsedStatesCount) then
    raise EPasParserException.CreateFmt(EMESSAGE_GET_INDEX_OUT_OF_RANGE, [AIndex], Self);

  if not Assigned(FRootLexemeNode) then
    Exit(nil);
  if Length(FTokenNodes) <> FParsedStatesCount then
    FillTokenNodes;
  Result := FTokenNodes[AIndex];
end;

procedure TPasParser.SetTabWidth(AValue: Integer);
begin
  if AValue < 1 then
    raise EPasParserException.CreateFmt(EMESSAGE_INVALID_TAB_WIDTH, [AValue], Self);

  FTabWidth := AValue;
end;

function TPasParser.GetErrorCount: Integer;
begin
  Result := Length(FErrorOutputArray);
end;

function TPasParser.GetErrorItem(AIndex: Integer): TParseErrorItem;
begin
  if (AIndex < 0) or (AIndex >= Length(FErrorOutputArray)) then
    raise EPasParserException.CreateFmt(EMESSAGE_GET_INDEX_OUT_OF_RANGE, [AIndex], Self);

  Result := FErrorOutputArray[AIndex];
end;

class function TPasParser.TryGetEncodingByPreamble(ABuffer: Pointer; ASize: Integer): TEncoding;
var
  Preamble: TBytes;
begin
  if (not Assigned(ABuffer)) or (ASize <= 0) then Exit(nil);
  Result := nil;

  Preamble := TEncoding.UTF8.GetPreamble;
  if (Length(Preamble) <= ASize) and CompareMem(ABuffer, Pointer(Preamble), Length(Preamble)) then
    Exit(TEncoding.UTF8);

  Preamble := TEncoding.Unicode.GetPreamble;
  if (Length(Preamble) <= ASize) and CompareMem(ABuffer, Pointer(Preamble), Length(Preamble)) then
    Exit(TEncoding.Unicode);

  Preamble := TEncoding.BigEndianUnicode.GetPreamble;
  if (Length(Preamble) <= ASize) and CompareMem(ABuffer, Pointer(Preamble), Length(Preamble)) then
    Exit(TEncoding.BigEndianUnicode);
end;

class function TPasParser.TryGetEncodingByPreamble(AStream: TStream): TEncoding;
const
  MAX_PREAMBLE_SIZE = 10;
var
  OldPosition: Int64;
  Buffer: Pointer;
  Size: Integer;
  Preamble: TBytes;
begin
  Result := nil;
  OldPosition := AStream.Position;

  GetMem(Buffer, MAX_PREAMBLE_SIZE);
  try
    Size := Min(MAX_PREAMBLE_SIZE, AStream.Size - AStream.Position);
    if Size > 0 then
    begin
      AStream.ReadBuffer(Buffer^, Size);
      AStream.Seek(OldPosition, soBeginning);
    end;
    Result := TryGetEncodingByPreamble(Buffer, Size);
  finally
    FreeMem(Buffer);
    if Assigned(Result) then
    begin
      Preamble := Result.GetPreamble;
      OldPosition := OldPosition + Length(Preamble);
      AStream.Seek(OldPosition, soBeginning);
    end;
  end;
end;

class function TPasParser.GetFileDataString(const AFileName: string): string;
const
  MAX_BUFFER_SIZE = 512;
var
  DataEncoding, SecondaryEncoding: TEncoding;
  FileStream: TFileStream;
  MemStream: TMemoryStream;
  DataStartPosition: Int64;
  Buffer, ConvertedBuffer: TBytes;
  BufferSize, Mask: Integer;
  WasError: Boolean;
begin
  if not FileExists(AFileName) then
    raise EPasParserException.CreateFmt(EMESSAGE_FILE_DOES_NOT_EXISTS, [AFileName]);

  MemStream := TMemoryStream.Create;
  try
    FileStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    try
      MemStream.LoadFromStream(FileStream);
      DataStartPosition := MemStream.Seek(0, soBeginning);
    finally
      FileStream.Free;
    end;

    DataEncoding := TryGetEncodingByPreamble(MemStream);

    if Assigned(DataEncoding) then
      DataStartPosition := MemStream.Position
    else
    begin
      BufferSize := Min(MAX_BUFFER_SIZE, MemStream.Size);
      SetLength(Buffer, BufferSize);
      MemStream.ReadBuffer(Buffer, Length(Buffer));

      Mask := IS_TEXT_UNICODE_UNICODE_MASK or IS_TEXT_UNICODE_REVERSE_MASK;
      IsTextUnicode(Buffer, Length(Buffer), @Mask);

      if (BufferSize mod 2 = 0) and ((Mask and IS_TEXT_UNICODE_UNICODE_MASK) <> 0) then
        DataEncoding := TEncoding.Unicode
      else if (BufferSize mod 2 = 0) and ((Mask and IS_TEXT_UNICODE_REVERSE_MASK) <> 0) then
        DataEncoding := TEncoding.BigEndianUnicode
      else
        DataEncoding := TEncoding.UTF8;
    end;

    if DataEncoding.IsSingleByte then
      SecondaryEncoding := TEncoding.UTF8
    else
      SecondaryEncoding := TEncoding.ANSI;

    SetLength(Buffer, MemStream.Size);
    MemStream.Seek(DataStartPosition, soBeginning);
    MemStream.ReadBuffer(Buffer, MemStream.Size - DataStartPosition);
    MemStream.Clear;

    if DataEncoding.CodePage <> TEncoding.Unicode.CodePage then
    begin
      WasError := False;
      try
        ConvertedBuffer := TEncoding.Convert(DataEncoding, TEncoding.Unicode, Buffer)
      except
        WasError := True;
      end;

      if WasError then
      begin
        WasError := False;
        try
          ConvertedBuffer := TEncoding.Convert(SecondaryEncoding, TEncoding.Unicode, Buffer)
        except
          WasError := True;
        end;

        if WasError then
        begin
          SetLength(ConvertedBuffer, Length(Buffer));
          Move(Buffer[0], ConvertedBuffer[0], Length(Buffer));
        end;
      end;
    end
    else
    begin
      SetLength(ConvertedBuffer, Length(Buffer));
      Move(Buffer[0], ConvertedBuffer[0], Length(Buffer));
    end;

    SetLength(Buffer, 0);

    try
      Result := TEncoding.Unicode.GetString(ConvertedBuffer);
      Exit;
    except
      on E: Exception do
        raise EPasParserException.CreateFmt(EMESSAGE_FAILED_TO_READ_FILE, [AFileName, E.Message]);
    end;
  finally
    MemStream.Free;
  end;
end;

function TPasParser.ParseFile(const AFileName: string): Boolean;
begin
  Result := ParseString(GetFileDataString(AFileName));
end;

function TPasParser.ParseString(const ADataString: string): Boolean;
begin
  Clear;
  FDataString := ADataString;

  Result := InternalParse;
end;

procedure TPasParser.Clear;
begin
  // The tree refers to the parsed states, it is freed first
  FreeAndNil(FRootLexemeNode);
  FDataString := EmptyStr;
  FSourceTokens := nil;
  FSourceTokensCount := 0;
  FParsedStates := nil;
  FParsedStatesCount := 0;
  FLines := nil;
  FTokenNodes := nil;
  FErrorOutputArray := nil;
end;

function TPasParser.GetCommentsBetween(AFirstIndex, ALastIndex: Integer): TArray<Integer>;
var
  i, ResultCount: Integer;
begin
  AFirstIndex := Max(AFirstIndex, 0);
  ALastIndex := Min(ALastIndex, FSourceTokensCount - 1);
  SetLength(Result, Max(ALastIndex - AFirstIndex + 1, 0));
  ResultCount := 0;
  for i := AFirstIndex to ALastIndex do
    if FSourceTokens[i].CurrentToken in COMMENT_TEXT_TOKENS then
    begin
      Result[ResultCount] := i;
      Inc(ResultCount);
    end;
  SetLength(Result, ResultCount);
end;

function TPasParser.GetCommentsAbove(ANode: TBaseLexemeNode): TArray<Integer>;
var
  FirstState: TPasLexerMinimalState;
  NodeLineIndex, TopLineIndex: Integer;
begin
  Result := nil;
  FirstState := ANode.FirstState;
  if not FirstState.IsFirstOnLine then
    Exit;

  // Line indexes are 0-based here
  NodeLineIndex := Integer(FirstState.CurrentLine) - 1;
  TopLineIndex := NodeLineIndex;
  while (TopLineIndex > 0) and IsCommentLine(TopLineIndex - 1) do
    Dec(TopLineIndex);
  // The lines of a comment started after code belong to that code
  while (TopLineIndex < NodeLineIndex) and IsLineInsideComment(TopLineIndex) do
    Inc(TopLineIndex);

  if TopLineIndex < NodeLineIndex then
    Result := GetCommentsBetween(FLines[TopLineIndex].FirstTokenIndex, FirstState.SourceTokenIndex - 1);
end;

function TPasParser.GetTrailingComment(ANode: TBaseLexemeNode): Integer;
var
  i: Integer;
begin
  Result := -1;
  i := ANode.LastState.SourceTokenIndex + 1;
  while (i < FSourceTokensCount) and (FSourceTokens[i].CurrentToken = tkSpace) do
    Inc(i);
  // The separator after a statement or a parameter belongs to the parent node
  if (i < FSourceTokensCount) and (FSourceTokens[i].CurrentToken in [tkSemiColon, tkComma]) then
  begin
    Inc(i);
    while (i < FSourceTokensCount) and (FSourceTokens[i].CurrentToken = tkSpace) do
      Inc(i);
  end;
  if (i >= FSourceTokensCount) or not (FSourceTokens[i].CurrentToken in COMMENT_TEXT_TOKENS) then
    Exit;

  Result := i;
  // Only whitespace and comments may follow it up to the end of the line
  Inc(i);
  while (i < FSourceTokensCount) and not (FSourceTokens[i].CurrentToken in [tkLineBreak, tkCommentLineBreak]) do
  begin
    if not (FSourceTokens[i].CurrentToken in COMMENT_TEXT_TOKENS + [tkSpace]) then
      Exit(-1);
    Inc(i);
  end;
end;

function TPasParser.GetRoutineHeaderComments(ARoutine: TRoutineLexemeNode): TArray<Integer>;
var
  NextNode: TBaseLexemeNode;
begin
  Result := nil;
  if not (Assigned(ARoutine.Header) and Assigned(ARoutine.Body)) then
    Exit;

  // The node after the header is the first local section or the body
  NextNode := ARoutine.Header.NextSibling;
  Result := GetCommentsBetween(ARoutine.Header.LastState.SourceTokenIndex + 1, NextNode.FirstState.SourceTokenIndex - 1);
end;

{ TParserParsedStateEnumerator }

constructor TParserParsedStateEnumerator.Create(AOwner: TPasParser);
begin
  inherited Create;

  FOwner := AOwner;
  FCurrentIndex := -1;
end;

function TParserParsedStateEnumerator.GetCurrent: TPasLexerMinimalState;
begin
  Result := FOwner.ParsedStateItem[FCurrentIndex];
end;

function TParserParsedStateEnumerator.GetEnumerator: TParserParsedStateEnumerator;
begin
  Result := TParserParsedStateEnumerator.Create(FOwner);
end;

function TParserParsedStateEnumerator.MoveNext: Boolean;
begin
  Inc(FCurrentIndex);
  Result := FCurrentIndex < FOwner.FParsedStatesCount;
end;

{ TParserErrorEnumerator }

constructor TParserErrorEnumerator.Create(AOwner: TPasParser);
begin
  inherited Create;

  FOwner := AOwner;
  FCurrentIndex := -1;
end;

function TParserErrorEnumerator.GetCurrent: TParseErrorItem;
begin
  Result := FOwner.ErrorItem[FCurrentIndex];
end;

function TParserErrorEnumerator.GetEnumerator: TParserErrorEnumerator;
begin
  Result := TParserErrorEnumerator.Create(FOwner);
end;

function TParserErrorEnumerator.MoveNext: Boolean;
begin
  Inc(FCurrentIndex);
  Result := FCurrentIndex < FOwner.ErrorCount;
end;

end.
