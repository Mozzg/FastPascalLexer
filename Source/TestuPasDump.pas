unit TestuPasDump;

{
  Tests for the building blocks of the PasDump console tool (uPasDumpTokens): the decoder of Delphi string expressions
  that turns the inputs of the lexer tests into text, and the token dump of one input (token lines, literals of the
  tests, exception, digest).
}

interface

uses
  System.SysUtils, TestFramework,
  uPasLexerTypes, uPasDumpTokens;

type
  TestTStringExpression = class(TTestCase)
  private
    // Checks that AExpression raises EStringExpressionError at AColumn
    procedure CheckDecodeError(const AExpression: string; AColumn: Integer);
  published
    procedure TestDecodeQuotedStrings;
    procedure TestDecodeCharCodes;
    procedure TestDecodeConcatenation;
    procedure TestDecodeErrors;
  end;

  TestTTokenDump = class(TTestCase)
  private
    FDump: TTokenDump;
  public
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestQuoteText;
    // The literal of all tokens is the sequence of GetTokens of the lexer tests
    procedure TestTokensLiteral;
    procedure TestSignificantTokensLiteral;
    procedure TestTokenLines;
    procedure TestLexerException;
    procedure TestDigest;
  end;

implementation

const
  CRLF = #13#10;

{ TestTStringExpression }

procedure TestTStringExpression.CheckDecodeError(const AExpression: string; AColumn: Integer);
var
  Raised: Boolean;
begin
  Raised := False;
  try
    TStringExpression.Decode(AExpression);
  except
    on E: EStringExpressionError do
    begin
      Raised := True;
      CheckEquals(AColumn, E.Column, 'Error column of ' + AExpression);
    end;
  end;
  CheckTrue(Raised, 'Expected EStringExpressionError for: ' + AExpression);
end;

procedure TestTStringExpression.TestDecodeQuotedStrings;
begin
  CheckEquals('abc', TStringExpression.Decode('''abc'''), 'Plain string');
  CheckEquals('', TStringExpression.Decode(''''''), 'Empty string');
  CheckEquals('''', TStringExpression.Decode(''''''''''), 'A single quote');
  CheckEquals('a''b', TStringExpression.Decode('''a''''b'''), 'Doubled quote inside');
  CheckEquals('{$IF ''}''}', TStringExpression.Decode('''{$IF ''''}''''}'''), 'Braces and quotes');
  CheckEquals(' x ', TStringExpression.Decode('  '' x ''  '), 'Spaces around the expression');
end;

procedure TestTStringExpression.TestDecodeCharCodes;
begin
  CheckEquals(CRLF, TStringExpression.Decode('#13#10'), 'Decimal codes');
  CheckEquals('AJ', TStringExpression.Decode('#$41#$4a'), 'Hexadecimal codes');
  CheckEquals(#0, TStringExpression.Decode('#0'), 'Zero code');
  CheckEquals(#$FFFF, TStringExpression.Decode('#$FFFF'), 'Largest code');
end;

procedure TestTStringExpression.TestDecodeConcatenation;
begin
  CheckEquals('a' + CRLF + 'b', TStringExpression.Decode('''a''#13#10''b'''), 'Parts without +');
  CheckEquals('ab', TStringExpression.Decode('''a'' + ''b'''), 'Plus with spaces');
  CheckEquals('a'#9'b', TStringExpression.Decode('''a''+#9+''b'''), 'Plus without spaces');
end;

procedure TestTStringExpression.TestDecodeErrors;
begin
  CheckDecodeError('', 1);
  CheckDecodeError('   ', 1);
  CheckDecodeError('''abc', 1);
  CheckDecodeError('''a'' ''bc', 5);
  CheckDecodeError('#', 1);
  CheckDecodeError('#$', 1);
  CheckDecodeError('#$10000', 1);
  CheckDecodeError('#65536', 1);
  CheckDecodeError('''a'' +', 5);
  CheckDecodeError('+ ''a''', 1);
  CheckDecodeError('''a'' + + ''b''', 5);
  CheckDecodeError('abc', 1);
  CheckDecodeError('''a''x', 4);
end;

{ TestTTokenDump }

procedure TestTTokenDump.SetUp;
begin
  FDump := TTokenDump.Create;
end;

procedure TestTTokenDump.TearDown;
begin
  FreeAndNil(FDump);
end;

procedure TestTTokenDump.TestQuoteText;
begin
  CheckEquals('''abc''', TTokenDump.QuoteText('abc'), 'Plain text');
  CheckEquals('''''', TTokenDump.QuoteText(''), 'Empty text');
  CheckEquals('''a''''b''', TTokenDump.QuoteText('a''b'), 'Quote inside');
  CheckEquals('#13#10', TTokenDump.QuoteText(CRLF), 'Line break only');
  CheckEquals('''a''#9''b''', TTokenDump.QuoteText('a'#9'b'), 'Control character inside');
  CheckEquals('''{ x }''#13#10', TTokenDump.QuoteText('{ x }' + CRLF), 'Control characters at the end');
end;

procedure TestTTokenDump.TestTokensLiteral;
begin
  FDump.Tokenize('a := 1;');
  CheckEquals('[tkIdentifier, tkSpace, tkAssign, tkSpace, tkNumber, tkSemiColon]', FDump.GetTokensLiteral(False),
      'All tokens');
  FDump.Tokenize('');
  CheckEquals('[tkEOF]', FDump.GetTokensLiteral(False), 'Empty input gives tkEOF as GetTokens does');
end;

procedure TestTTokenDump.TestSignificantTokensLiteral;
begin
  FDump.Tokenize('a {c} b');
  CheckEquals('[tkIdentifier, tkIdentifier]', FDump.GetTokensLiteral(True), 'Significant tokens');
end;

procedure TestTTokenDump.TestTokenLines;
begin
  FDump.Tokenize('a' + CRLF + '  b');
  CheckEquals(4, FDump.Count, 'Token count');
  CheckEquals('tkIdentifier 1:1 ''a''', FDump.GetTokenLine(0, False), 'First token');
  CheckEquals('tkLineBreak 1:2 #13#10', FDump.GetTokenLine(1, False), 'Line break');
  CheckEquals('tkSpace 2:1 ''  ''', FDump.GetTokenLine(2, False), 'Spaces of the second line');
  CheckEquals('tkIdentifier 2:3 ''b''', FDump.GetTokenLine(3, False), 'Token of the second line');
  CheckEquals('~ tkSpace 2:1 ''  ''', FDump.GetTokenLine(2, True), 'Marked insignificant token');
  CheckEquals('  tkIdentifier 2:3 ''b''', FDump.GetTokenLine(3, True), 'Significant token with marks');
end;

procedure TestTTokenDump.TestLexerException;
begin
  FDump.Tokenize('a {$ENDIF}');
  CheckTrue(FDump.Failed, 'Failed');
  CheckEquals('EPasLexerException', FDump.ErrorClassName, 'Exception class');
  CheckEquals(1, FDump.ErrorLine, 'Error line');
  CheckEquals(3, FDump.ErrorColumn, 'Error column');
  CheckEquals('[tkIdentifier, tkSpace]', FDump.GetTokensLiteral(False), 'Tokens before the exception');
  CheckNotEquals('', FDump.ErrorMessage, 'Error message');
  CheckEquals(Format('EPasLexerException at 1:3 (token %s): %s', [TOKEN_NAMES[FDump.ErrorToken], FDump.ErrorMessage]),
      FDump.GetErrorText, 'Error text');

  FDump.Tokenize('a');
  CheckFalse(FDump.Failed, 'A next input starts without the exception');
  CheckEquals('', FDump.GetErrorText, 'No error text');
end;

procedure TestTTokenDump.TestDigest;
var
  Digest, Fields: TArray<string>;
  First: string;
begin
  FDump.Tokenize('a b');
  First := FDump.GetDigest;
  Fields := First.Split([#9]);
  CheckEquals(3, Length(Fields), 'Digest fields');
  CheckEquals('3', Fields[0], 'Token count');
  CheckEquals(32, Length(Fields[1]), 'MD5 in hexadecimal');
  CheckEquals('', Fields[2], 'No exception');

  FDump.Tokenize('a b');
  CheckEquals(First, FDump.GetDigest, 'Same input, same digest');
  FDump.Tokenize('a c');
  CheckNotEquals(First, FDump.GetDigest, 'Other text');
  FDump.Tokenize('a' + CRLF + 'b');
  CheckNotEquals(First, FDump.GetDigest, 'Other position and kind');

  FDump.Tokenize('a {$ENDIF}');
  Digest := FDump.GetDigest.Split([#9]);
  CheckEquals(FDump.GetErrorText, Digest[2], 'Exception in the digest');
end;

initialization
  RegisterTest(TestTStringExpression.Suite);
  RegisterTest(TestTTokenDump.Suite);

end.
