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
*  Created: 10.05.2025                                                         *
*  Description: Exceptions for TPasLexer and TPasParser classes                *
*  Version: 0.4                                                                *
*  Last modified: 05.12.2026                                                   *
*  Contributor(s):                                                             *
*    Pervov Evgeny <operationm@list.ru>                                        *
*******************************************************************************)

unit uPasExceptions;

interface

uses
  System.SysUtils,
  uPasLexer, uPasLexerTypes, uPasParser, uPasParserGrammar, uPasParserTypes;

type
  EPasBaseException = class(Exception);

  EPasLexerException = class(EPasBaseException)
  private
    FLineNumber: Cardinal;
    FLineCharIndex: Cardinal;
    FCurrentToken: TTokenKind;
  public
    constructor Create(const AMessage: string; ALexer: TPasLexer = nil);
    constructor CreateFmt(const Msg: string; const Args: array of const; ALexer: TPasLexer = nil);

    property LineNumber: Cardinal read FLineNumber;
    property LineCharIndex: Cardinal read FLineCharIndex;
    property CurrentToken: TTokenKind read FCurrentToken;
  end;

  EPasParserException = class(EPasBaseException)
  public
    constructor Create(const AMessage: string; AParser: TPasParser = nil);
    constructor CreateFmt(const Msg: string; const Args: array of const; AParser: TPasParser = nil);
  end;

  EPasGrammarParserException = class(EPasLexerException)
  protected
    constructor Create(const AMessage: string; ALexer: TPasLexer = nil); overload; deprecated 'don''t use this constructor';
    constructor CreateFmt(const Msg: string; const Args: array of const;
        ALexer: TPasLexer = nil); overload; deprecated 'don''t use this constructor';
  public
    constructor Create(const AMessage: string; ALexeme: TBaseLexemeNode = nil); overload;
    constructor CreateFmt(const Msg: string; const Args: array of const; ALexeme: TBaseLexemeNode = nil); overload;
  end;

function GetTokenSetStringForOR(ATokenSet: TTokenKindSet): string;

resourcestring
  EMESSAGE_TIMER_NOT_AVAILABLE = 'Error creating %s, high resolution timer is not available.';
  EMESSAGE_TIMER_NOT_INITIALIZED = 'Error, high precision timer was not initialized.';
  EMESSAGE_TIMER_WAIT_FAILED = 'Error, failed wait for waitable timer.';

  EMESSAGE_UNEXPECTED_ELSE_DIRECTIVE = 'Unexpected ELSE or ELSEIF compiler directive.';
  EMESSAGE_DIRECTIVE_STATE_COUNTER_MISMATCH = 'Directive states and counters arrays mismatch.';
  EMESSAGE_DIRECTIVE_COUNTERS_MISMATCH_ELSE = 'Lexer counters mismatch at ELSE or ELSEIF directive.';
  EMESSAGE_DIRECTIVE_COUNTERS_NOTFOUND_ON_RESTORE = 'Could not find saved counters data to restore at ELSE or ELSEIF directive.';
  EMESSAGE_FILE_DOES_NOT_EXISTS = 'File does not exists (%s).';
  EMESSAGE_FAILED_TO_READ_FILE = 'Failed to read file (%s): %s.';

  EMESSAGE_GET_INDEX_OUT_OF_RANGE = 'Requested index out of range (%d).';
  EMESSAGE_INVALID_TAB_WIDTH = 'Invalid tab width %d, it must be at least 1.';

  EMESSAGE_GRAMMAR_UNEXPECTED_ENDOFBLOCK = 'Unexpected end of block (%s).';
  EMESSAGE_GRAMMAR_UNEXPECTED_TOKEN = 'Unexpected token, expected %s, got %s.';
  EMESSAGE_GRAMMAR_UNEXPECTED_ENDOFFILE = 'Unexpected end of file, expected %s.';
  // Description of the actual token in EMESSAGE_GRAMMAR_UNEXPECTED_TOKEN: token kind and text
  EMESSAGE_GRAMMAR_TOKEN_DESCRIPTION = '%s "%s"';

  // Descriptions of the expected grammar elements for EMESSAGE_GRAMMAR_UNEXPECTED_TOKEN
  EMESSAGE_EXPECTED_MODULE = 'unit, program, library or package';
  EMESSAGE_EXPECTED_DECLARATION = 'declaration';
  EMESSAGE_EXPECTED_IDENTIFIER = 'identifier';
  EMESSAGE_EXPECTED_TYPE = 'type';
  EMESSAGE_EXPECTED_EXPRESSION = 'expression';
  EMESSAGE_EXPECTED_ROUTINE = 'procedure, function, constructor, destructor or operator';
  EMESSAGE_EXPECTED_VISIBILITY = 'visibility specifier';
  EMESSAGE_EXPECTED_LABEL = 'label';
  EMESSAGE_EXPECTED_EXCEPT_OR_FINALLY = 'except or finally';

implementation

{ }

function GetTokenSetStringForOR(ATokenSet: TTokenKindSet): string;
const
  OR_BOOL_ARRAY: array [False .. True] of string = ('|', '');
var
  Token: TTokenKind;
begin
  Result := EmptyStr;
  for Token in ATokenSet do
    Result := Result + OR_BOOL_ARRAY[Result = EmptyStr] + TOKEN_NAMES[Token];
  Result := '[' + Result + ']';
end;

{ EPasLexerException }

constructor EPasLexerException.Create(const AMessage: string; ALexer: TPasLexer = nil);
begin
  if not Assigned(ALexer) then
    FCurrentToken := tkUnknown
  else
  begin
    FLineNumber := ALexer.LexerState.CurrentLine;
    FLineCharIndex := ALexer.LexerState.CurrentTokenPos - ALexer.LexerState.CurrentLineStartPos + 1;
    FCurrentToken := ALexer.LexerState.CurrentToken;
  end;

  inherited Create(AMessage);
end;

constructor EPasLexerException.CreateFmt(const Msg: string; const Args: array of const; ALexer: TPasLexer = nil);
begin
  Create(Format(Msg, Args), ALexer);
end;

{ EPasParserException }

constructor EPasParserException.Create(const AMessage: string; AParser: TPasParser = nil);
begin
  inherited Create(AMessage);
end;

constructor EPasParserException.CreateFmt(const Msg: string; const Args: array of const; AParser: TPasParser = nil);
begin
  Create(Format(Msg, Args), AParser);
end;

{ EPasGrammarParserException }

constructor EPasGrammarParserException.Create(const AMessage: string; ALexer: TPasLexer = nil);
begin
  inherited Create(AMessage, ALexer);
end;

constructor EPasGrammarParserException.CreateFmt(const Msg: string; const Args: array of const; ALexer: TPasLexer = nil);
begin
  inherited CreateFmt(Msg, Args, ALexer);
end;

constructor EPasGrammarParserException.Create(const AMessage: string; ALexeme: TBaseLexemeNode = nil);
begin
  inherited Create(AMessage);

  if Assigned(ALexeme) then
  begin
    FLineNumber := ALexeme.StatesCurrentIndexLineNumber;
    FLineCharIndex := ALexeme.StatesCurrentIndexLineCharIndex;
    FCurrentToken := ALexeme.StatesCurrentIndexToken;
  end;
end;

constructor EPasGrammarParserException.CreateFmt(const Msg: string; const Args: array of const; ALexeme: TBaseLexemeNode = nil);
begin
  Create(Format(Msg, Args), ALexeme);
end;

end.
