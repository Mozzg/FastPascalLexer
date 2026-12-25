(*******************************************************************************
*  Copyright © 2026 Pervov Evgeny                                              *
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
*  Created: 08.12.2026                                                         *
*  Classes: EStringExpressionError, TStringExpression, TTokenDump              *
*  Description: Building blocks of the PasDump console tool: the decoder of    *
*    Delphi string expressions (the inputs of the lexer tests) and the token   *
*    dump of one input (token lines, literals of the tests, digest).           *
*  Version: 0.1                                                                *
*  Last modified: 08.12.2026                                                   *
*  Contributor(s):                                                             *
*    Pervov Evgeny <operationm@list.ru>                                        *
*******************************************************************************)

unit uPasDumpTokens;

interface

uses
  System.SysUtils, System.Hash,
  uPasLexer, uPasLexerTypes,
  uPasDumpConsts;

type
  // Invalid Delphi string expression; Column is the 1-based column of the character where the error was found
  EStringExpressionError = class(Exception)
  private
    FColumn: Integer;
  public
    constructor Create(AColumn: Integer; const AMessage: string);

    // 1-based column of the character where the error was found
    property Column: Integer read FColumn;
  end;

  // Decoder of Delphi string expressions as written in the tests: quoted strings with '' for a quote, character codes
  // (#13, #$0D) and +. Quoted strings and character codes may follow each other without +.
  TStringExpression = class(TObject)
  public
    // Returns the text of the expression; raises EStringExpressionError for an invalid one
    class function Decode(const AExpression: string): string;
  end;

  // One token of a dump; Line and Column are 1-based
  TDumpToken = record
    Kind: TTokenKind;
    Line: Integer;
    Column: Integer;
    Text: string;
  end;

  // Tokens of one input in the order of TPasLexer.NextToken, the same sequence as GetTokens of the lexer tests, and the
  // lexer exception that ended the input, if any
  TTokenDump = class(TObject)
  private
    FLexer: TPasLexer;
    // Text of the current input; the lexer reads it through a pointer, the field keeps it alive
    FText: string;
    FTokens: TArray<TDumpToken>;
    FCount: Integer;
    FFailed: Boolean;
    FErrorClassName: string;
    FErrorMessage: string;
    FErrorLine: Integer;
    FErrorColumn: Integer;
    FErrorToken: TTokenKind;
    procedure AddCurrentToken;
    function GetToken(AIndex: Integer): TDumpToken;
  public
    constructor Create;
    destructor Destroy; override;

    // Writes a text as a Delphi string expression on one line: quoted runs, '' for a quote, #N for the characters
    // below #32; an empty text gives ''
    class function QuoteText(const AText: string): string;
    // Tokenizes AText; a lexer exception ends the tokens and is kept in the Error* properties, it is not raised
    procedure Tokenize(const AText: string);
    // "kind line:column 'text'"; with AMarkInsignificant the line starts with "~ " for an insignificant token and with
    // two spaces for a significant one
    function GetTokenLine(AIndex: Integer; AMarkInsignificant: Boolean): string;
    // Literal of the token kinds as written in the tests: "[tkIdentifier, tkSpace]", of all tokens (GetTokens) or of
    // the significant ones (GetSignificantTokens)
    function GetTokensLiteral(ASignificantOnly: Boolean): string;
    // "<exception class> at <line>:<column> (token <kind>): <message>", empty without an exception
    function GetErrorText: string;
    // "<count><TAB><MD5 of the token lines><TAB><error text>": equal digests mean equal token lines and exceptions
    function GetDigest: string;

    property Count: Integer read FCount;
    property Tokens[AIndex: Integer]: TDumpToken read GetToken;
    // True when a lexer exception ended the input
    property Failed: Boolean read FFailed;
    property ErrorClassName: string read FErrorClassName;
    property ErrorMessage: string read FErrorMessage;
    property ErrorLine: Integer read FErrorLine;
    property ErrorColumn: Integer read FErrorColumn;
    property ErrorToken: TTokenKind read FErrorToken;
  end;

implementation

{ EStringExpressionError }

constructor EStringExpressionError.Create(AColumn: Integer; const AMessage: string);
begin
  inherited Create(AMessage);
  FColumn := AColumn;
end;

{ TStringExpression }

class function TStringExpression.Decode(const AExpression: string): string;
const
  BLANKS = [' ', #9];
  DECIMAL_DIGITS = ['0'..'9'];
  HEX_DIGITS = ['0'..'9', 'A'..'F', 'a'..'f'];
var
  Builder: TStringBuilder;
  i, ExpressionLength, PartStart, DigitsStart, Code: Integer;
  // Column of a + still waiting for its right operand, 0 when there is none
  PlusColumn: Integer;
  HasPart, IsValidCode: Boolean;
  Ch: Char;
begin
  ExpressionLength := Length(AExpression);
  PlusColumn := 0;
  HasPart := False;
  Builder := TStringBuilder.Create;
  try
    i := 1;
    while i <= ExpressionLength do
    begin
      Ch := AExpression[i];
      if Ch = EXPRESSION_QUOTE then
      begin
        PartStart := i;
        Inc(i);
        while True do
        begin
          if i > ExpressionLength then
            raise EStringExpressionError.Create(PartStart, EMESSAGE_UNTERMINATED_STRING);
          if AExpression[i] <> EXPRESSION_QUOTE then
          begin
            Builder.Append(AExpression[i]);
            Inc(i);
          end
          else if (i < ExpressionLength) and (AExpression[i + 1] = EXPRESSION_QUOTE) then
          begin
            Builder.Append(EXPRESSION_QUOTE);
            Inc(i, 2);
          end
          else
          begin
            Inc(i);
            Break;
          end;
        end; // while True
        HasPart := True;
        PlusColumn := 0;
      end
      else if Ch = EXPRESSION_CHAR_CODE then
      begin
        PartStart := i;
        Inc(i);
        if (i <= ExpressionLength) and (AExpression[i] = EXPRESSION_HEX_PREFIX) then
        begin
          Inc(i);
          DigitsStart := i;
          while (i <= ExpressionLength) and CharInSet(AExpression[i], HEX_DIGITS) do
            Inc(i);
          IsValidCode := (i > DigitsStart)
              and TryStrToInt(EXPRESSION_HEX_PREFIX + Copy(AExpression, DigitsStart, i - DigitsStart), Code);
        end
        else
        begin
          DigitsStart := i;
          while (i <= ExpressionLength) and CharInSet(AExpression[i], DECIMAL_DIGITS) do
            Inc(i);
          IsValidCode := (i > DigitsStart) and TryStrToInt(Copy(AExpression, DigitsStart, i - DigitsStart), Code);
        end;
        if (not IsValidCode) or (Code < 0) or (Code > EXPRESSION_MAX_CHAR_CODE) then
          raise EStringExpressionError.Create(PartStart, EMESSAGE_INVALID_CHAR_CODE);
        Builder.Append(Char(Code));
        HasPart := True;
        PlusColumn := 0;
      end
      else if Ch = EXPRESSION_PLUS then
      begin
        if not HasPart then
          raise EStringExpressionError.Create(i, EMESSAGE_MISSING_LEFT_OPERAND);
        if PlusColumn > 0 then
          raise EStringExpressionError.Create(PlusColumn, EMESSAGE_MISSING_OPERAND);
        PlusColumn := i;
        Inc(i);
      end
      else if CharInSet(Ch, BLANKS) then
        Inc(i)
      else
        raise EStringExpressionError.Create(i, Format(EMESSAGE_UNEXPECTED_CHAR, [Ch]));
    end; // while i <= ExpressionLength

    if not HasPart then
      raise EStringExpressionError.Create(1, EMESSAGE_EMPTY_EXPRESSION);
    if PlusColumn > 0 then
      raise EStringExpressionError.Create(PlusColumn, EMESSAGE_MISSING_OPERAND);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

{ TTokenDump }

constructor TTokenDump.Create;
begin
  inherited Create;
  FLexer := TPasLexer.Create;
end;

destructor TTokenDump.Destroy;
begin
  FreeAndNil(FLexer);
  inherited Destroy;
end;

procedure TTokenDump.AddCurrentToken;
const
  // Growth of the token array: doubled, starting from this capacity
  MIN_CAPACITY = 64;
begin
  if FCount = Length(FTokens) then
  begin
    if FCount < MIN_CAPACITY then
      SetLength(FTokens, MIN_CAPACITY)
    else
      SetLength(FTokens, FCount * 2);
  end;
  FTokens[FCount].Kind := FLexer.TokenID;
  FTokens[FCount].Line := FLexer.LexerState.CurrentLine;
  FTokens[FCount].Column := Integer(FLexer.LexerState.CurrentTokenPos - FLexer.LexerState.CurrentLineStartPos) + 1;
  FTokens[FCount].Text := FLexer.TokenString;
  Inc(FCount);
end;

function TTokenDump.GetToken(AIndex: Integer): TDumpToken;
begin
  Result := FTokens[AIndex];
end;

class function TTokenDump.QuoteText(const AText: string): string;
var
  Builder: TStringBuilder;
  InQuotes: Boolean;
  Ch: Char;
begin
  if AText = '' then
    Exit(EXPRESSION_QUOTE + EXPRESSION_QUOTE);

  Builder := TStringBuilder.Create;
  try
    InQuotes := False;
    for Ch in AText do
    begin
      if Ch < FIRST_PRINTABLE_CHAR then
      begin
        if InQuotes then
        begin
          Builder.Append(EXPRESSION_QUOTE);
          InQuotes := False;
        end;
        Builder.Append(EXPRESSION_CHAR_CODE).Append(Ord(Ch));
      end
      else
      begin
        if not InQuotes then
        begin
          Builder.Append(EXPRESSION_QUOTE);
          InQuotes := True;
        end;
        if Ch = EXPRESSION_QUOTE then
          Builder.Append(EXPRESSION_QUOTE);
        Builder.Append(Ch);
      end;
    end; // for Ch in AText
    if InQuotes then
      Builder.Append(EXPRESSION_QUOTE);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

procedure TTokenDump.Tokenize(const AText: string);
begin
  FCount := 0;
  FFailed := False;
  FErrorClassName := '';
  FErrorMessage := '';
  FErrorLine := 0;
  FErrorColumn := 0;
  FErrorToken := tkUnknown;
  FText := AText;
  try
    // The same sequence as GetTokens of the lexer tests: SetData reads the first token
    FLexer.SetData(FText);
    repeat
      AddCurrentToken;
    until not FLexer.NextToken;
  except
    on E: Exception do
    begin
      // Any exception ends the input and is reported as its result, so that one input does not stop the others
      FFailed := True;
      FErrorClassName := E.ClassName;
      FErrorMessage := E.Message;
      if E is EPasLexerException then
      begin
        FErrorLine := EPasLexerException(E).LineNumber;
        FErrorColumn := EPasLexerException(E).LineCharIndex;
        FErrorToken := EPasLexerException(E).CurrentToken;
      end;
    end;
  end;
end;

function TTokenDump.GetTokenLine(AIndex: Integer; AMarkInsignificant: Boolean): string;
begin
  Result := Format(TEXT_TOKEN_LINE, [TOKEN_NAMES[FTokens[AIndex].Kind], FTokens[AIndex].Line, FTokens[AIndex].Column,
      QuoteText(FTokens[AIndex].Text)]);
  if not AMarkInsignificant then
    Exit;
  if FTokens[AIndex].Kind in INSIGNIFICANT_TOKENS then
    Result := MARK_INSIGNIFICANT + Result
  else
    Result := MARK_SIGNIFICANT + Result;
end;

function TTokenDump.GetTokensLiteral(ASignificantOnly: Boolean): string;
var
  Builder: TStringBuilder;
  i: Integer;
  IsFirst: Boolean;
begin
  Builder := TStringBuilder.Create;
  try
    IsFirst := True;
    for i := 0 to FCount - 1 do
    begin
      if ASignificantOnly and (FTokens[i].Kind in INSIGNIFICANT_TOKENS) then
        Continue;
      if not IsFirst then
        Builder.Append(TEXT_LITERAL_SEPARATOR);
      Builder.Append(TOKEN_NAMES[FTokens[i].Kind]);
      IsFirst := False;
    end;
    Result := Format(TEXT_LITERAL, [Builder.ToString]);
  finally
    Builder.Free;
  end;
end;

function TTokenDump.GetErrorText: string;
begin
  if not FFailed then
    Exit('');
  // The text is one line of the output and of the digest
  Result := Format(TEXT_EXCEPTION_DIGEST, [FErrorClassName, FErrorLine, FErrorColumn, TOKEN_NAMES[FErrorToken],
      FErrorMessage.Replace(#13#10, ' ').Replace(#13, ' ').Replace(#10, ' ')]);
end;

function TTokenDump.GetDigest: string;
type
  // Fields of a token hashed before its text; the text length separates the texts of neighbor tokens
  TDigestItem = packed record
    Kind: Integer;
    Line: Integer;
    Column: Integer;
    TextLength: Integer;
  end;
var
  Hash: THashMD5;
  Item: TDigestItem;
  ErrorText: string;
  i: Integer;
begin
  Hash := THashMD5.Create;
  for i := 0 to FCount - 1 do
  begin
    Item.Kind := Ord(FTokens[i].Kind);
    Item.Line := FTokens[i].Line;
    Item.Column := FTokens[i].Column;
    Item.TextLength := Length(FTokens[i].Text);
    Hash.Update(Item, SizeOf(Item));
    if Item.TextLength > 0 then
      Hash.Update(Pointer(FTokens[i].Text)^, Item.TextLength * SizeOf(Char));
  end;
  ErrorText := GetErrorText;
  if ErrorText <> '' then
    Hash.Update(Pointer(ErrorText)^, Length(ErrorText) * SizeOf(Char));
  Result := IntToStr(FCount) + DIGEST_SEPARATOR + Hash.HashAsString + DIGEST_SEPARATOR + ErrorText;
end;

end.
