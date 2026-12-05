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
*  Created: 11.05.2025                                                         *
*  Description: Types and exception class for pascal parser TPasParser         *
*  Version: 0.4                                                                *
*  Last modified: 05.12.2026                                                   *
*  Contributor(s):                                                             *
*    Pervov Evgeny <operationm@list.ru>                                        *
*******************************************************************************)

unit uPasParserTypes;

interface

uses
  System.SysUtils,
  uPasExceptions, uPasLexer, uPasLexerTypes;

type
  // Error of the use of the parser and its lexeme tree: a wrong index or setting, a file that can not be read. Syntax
  // errors raise EPasGrammarParserException (uPasParserGrammar).
  EPasParserException = class(EPasBaseException)
  public
    constructor Create(const AMessage: string);
    constructor CreateFmt(const Msg: string; const Args: array of const);
  end;

  // Kinds of the nodes of the lexeme tree built by TPasParser
  TLexemeType = (
    ltRoot, // always at top
    // Units and their sections
    ltPasUnit,
    ltProgram,
    ltPackage,
    ltLibrary,
    ltInterface,
    ltImplementation,
    ltInitialization,
    ltFinalization,
    ltUses,
    ltUsesItem,
    ltRequires,
    ltContains,
    // Declaration sections and declarations
    ltLabelSection,
    ltConstSection,
    ltResourceStringSection,
    ltTypeSection,
    ltVarSection,
    ltThreadVarSection,
    ltExports,
    ltExportsItem,
    ltConstDeclaration,
    ltTypeDeclaration,
    ltVarDeclaration,
    ltFieldDeclaration,
    ltIdentifier,
    ltAttributeList,
    ltAttribute,
    ltGenericParameters,
    ltGenericArguments,
    // Routines
    ltRoutine,
    ltRoutineHeader,
    ltFormalParameters,
    ltParameter,
    ltRoutineDirective,
    // Types
    ltTypeIdentifier,
    ltSubrangeType,
    ltEnumType,
    ltEnumElement,
    ltSetType,
    ltArrayType,
    ltFileType,
    ltPointerType,
    ltProceduralType,
    ltClassType,
    ltClassReferenceType,
    ltRecordType,
    ltObjectType,
    ltInterfaceType,
    ltVisibilitySection,
    ltProperty,
    ltInterfaceGuid,
    ltVariantPart,
    ltVariant,
    // Statements
    ltBeginEnd,
    ltAssignment,
    ltCallStatement,
    ltLabeledStatement,
    ltGotoStatement,
    ltIfStatement,
    ltCaseStatement,
    ltCaseItem,
    ltElseBlock,
    ltRepeatStatement,
    ltWhileStatement,
    ltForStatement,
    ltForInStatement,
    ltWithStatement,
    ltTryStatement,
    ltExceptBlock,
    ltExceptionHandler,
    ltFinallyBlock,
    ltRaiseStatement,
    ltAsmStatement,
    ltInlineVarDeclaration,
    ltInlineConstDeclaration,
    // Expressions
    ltBinaryExpression,
    ltUnaryExpression,
    ltParenthesizedExpression,
    ltDesignator,
    ltLiteral,
    ltSetConstructor,
    ltRange,
    ltArgumentList,
    ltIndexList,
    ltAnonymousMethod,
    ltInheritedExpression,
    ltArrayConstant,
    ltRecordConstant,
    ltRecordConstantField
  );

  TLexemeTypeSet = set of TLexemeType;

  TParserErrorSeverity = (
    pesHint,
    pesWarning,
    pesError
  );

  TParseErrorItem = record
    LineNumber: Integer;
    LinePosition: Integer;
    ErrorSeverity: TParserErrorSeverity;
    Message: string;
  end;

  // Kind of a compiler directive token for the conditional compilation
  TCompilerDirectiveKind = (
    cdkNone, // not a compiler directive
    cdkIf, // {$IF}, {$IFDEF}, {$IFNDEF}, {$IFOPT}: opens a conditional directive block
    cdkElseIf,
    cdkElse,
    cdkEndIf, // {$ENDIF}, {$IFEND}: closes a conditional directive block
    cdkOther // any other directive: {$R+}, {$DEFINE X}, {$I File.inc}
  );

  // A token of the source as TPasParser keeps it. The lexer fills the position and the kind, the parser fills the layout
  // fields, which are computed from the full source text, so that code style checks see the real spacing even around
  // the removed compiler directives, and the conditional context of the token.
  TPasLexerMinimalState = record
    // Offset of the first character of the token in the source string, 0-based
    CurrentIndex: Cardinal;
    // Line of the first character of the token, 1-based
    CurrentLine: Cardinal;
    // Offset of the first character of the line in the source string, 0-based
    CurrentLineStartPos: Cardinal;
    CurrentToken: TTokenKind;
    TokenString: string;
    // Index of the token in TPasParser.SourceTokenItem
    SourceTokenIndex: Integer;
    // Count of the whitespace characters right before the token; for the first token on a line it is the indent
    SpaceBefore: Integer;
    // Count of the whitespace characters right after the token, 0 before a line break
    SpaceAfter: Integer;
    // No token except whitespace precedes the token on its line
    IsFirstOnLine: Boolean;
    // No token except whitespace and the line break follows the token on its line
    IsLastOnLine: Boolean;
    // Column of the first character of the token, 1-based, with the tabs expanded to TPasParser.TabWidth
    VisualColumn: Integer;
    // Count of the conditional directive blocks ({$IF...} up to {$ENDIF}) open at the token. A conditional directive
    // gets the level of its block: {$IFDEF}, {$ELSE} and {$ENDIF} of an outer block have 1, the code between them too.
    ConditionalDirectiveLevel: Integer;
    // Kind of a compiler directive token, cdkNone for the other tokens
    CompilerDirectiveKind: TCompilerDirectiveKind;
    // The token is in the first branch of every conditional directive block around it: the code that TPasParser parses.
    // For a conditional directive only the enclosing blocks are checked, not the block of the directive itself.
    IsInParsedBranch: Boolean;
    // Index of the token in TPasParser.ParsedStateItem, -1 if it is not parsed: a compiler directive, a token of another
    // branch than the first one, or a token of a line dropped from the parsed states
    ParsedStateIndex: Integer;

    procedure FillFromLexer(const ALexer: TPasLexer);
    function GetColumn: Integer;
    function GetTokenLength: Integer;

    // Column of the first character of the token, 1-based; a tab counts as one character (see VisualColumn)
    property Column: Integer read GetColumn;
    // Length of the token text in characters
    property TokenLength: Integer read GetTokenLength;
  end;

  PPasLexerMinimalState = ^TPasLexerMinimalState;
  TLexerStateArray = TArray<TPasLexerMinimalState>;
  PLexerStateArray = ^TLexerStateArray;

  // A line of the source text
  TPasLineInfo = record
    // Offset of the first character of the line in the source string, 0-based
    StartPos: Integer;
    // Length of the line without the line break
    LineLength: Integer;
    // Count of the leading whitespace characters
    Indent: Integer;
    // Width of the leading whitespace with the tabs expanded to TPasParser.TabWidth
    VisualIndent: Integer;
    // Index of the first source token that starts on the line, -1 if none (a line inside a multi-line directive)
    FirstTokenIndex: Integer;
    // Index of the last source token that starts on the line (usually its line break), -1 if none
    LastTokenIndex: Integer;
    // The line contains only whitespace and is not inside a comment or a multi-line compiler directive
    IsBlank: Boolean;
  end;

const
  LEXEME_NAMES: array[TLexemeType] of string = (
    'ltRoot',
    'ltPasUnit',
    'ltProgram',
    'ltPackage',
    'ltLibrary',
    'ltInterface',
    'ltImplementation',
    'ltInitialization',
    'ltFinalization',
    'ltUses',
    'ltUsesItem',
    'ltRequires',
    'ltContains',
    'ltLabelSection',
    'ltConstSection',
    'ltResourceStringSection',
    'ltTypeSection',
    'ltVarSection',
    'ltThreadVarSection',
    'ltExports',
    'ltExportsItem',
    'ltConstDeclaration',
    'ltTypeDeclaration',
    'ltVarDeclaration',
    'ltFieldDeclaration',
    'ltIdentifier',
    'ltAttributeList',
    'ltAttribute',
    'ltGenericParameters',
    'ltGenericArguments',
    'ltRoutine',
    'ltRoutineHeader',
    'ltFormalParameters',
    'ltParameter',
    'ltRoutineDirective',
    'ltTypeIdentifier',
    'ltSubrangeType',
    'ltEnumType',
    'ltEnumElement',
    'ltSetType',
    'ltArrayType',
    'ltFileType',
    'ltPointerType',
    'ltProceduralType',
    'ltClassType',
    'ltClassReferenceType',
    'ltRecordType',
    'ltObjectType',
    'ltInterfaceType',
    'ltVisibilitySection',
    'ltProperty',
    'ltInterfaceGuid',
    'ltVariantPart',
    'ltVariant',
    'ltBeginEnd',
    'ltAssignment',
    'ltCallStatement',
    'ltLabeledStatement',
    'ltGotoStatement',
    'ltIfStatement',
    'ltCaseStatement',
    'ltCaseItem',
    'ltElseBlock',
    'ltRepeatStatement',
    'ltWhileStatement',
    'ltForStatement',
    'ltForInStatement',
    'ltWithStatement',
    'ltTryStatement',
    'ltExceptBlock',
    'ltExceptionHandler',
    'ltFinallyBlock',
    'ltRaiseStatement',
    'ltAsmStatement',
    'ltInlineVarDeclaration',
    'ltInlineConstDeclaration',
    'ltBinaryExpression',
    'ltUnaryExpression',
    'ltParenthesizedExpression',
    'ltDesignator',
    'ltLiteral',
    'ltSetConstructor',
    'ltRange',
    'ltArgumentList',
    'ltIndexList',
    'ltAnonymousMethod',
    'ltInheritedExpression',
    'ltArrayConstant',
    'ltRecordConstant',
    'ltRecordConstantField'
  );

  // Node kinds grouped for code style checks
  UNIT_LEXEMES: TLexemeTypeSet = [ltPasUnit, ltProgram, ltPackage, ltLibrary];
  DECLARATION_SECTION_LEXEMES: TLexemeTypeSet = [ltLabelSection, ltConstSection, ltResourceStringSection, ltTypeSection,
      ltVarSection, ltThreadVarSection, ltExports];
  TYPE_LEXEMES: TLexemeTypeSet = [ltTypeIdentifier, ltSubrangeType, ltEnumType, ltSetType, ltArrayType, ltFileType,
      ltPointerType, ltProceduralType, ltClassType, ltClassReferenceType, ltRecordType, ltObjectType, ltInterfaceType];
  STRUCTURED_TYPE_LEXEMES: TLexemeTypeSet = [ltClassType, ltRecordType, ltObjectType, ltInterfaceType];
  STATEMENT_LEXEMES: TLexemeTypeSet = [ltBeginEnd, ltAssignment, ltCallStatement, ltLabeledStatement, ltGotoStatement,
      ltIfStatement, ltCaseStatement, ltRepeatStatement, ltWhileStatement, ltForStatement, ltForInStatement,
      ltWithStatement, ltTryStatement, ltRaiseStatement, ltAsmStatement, ltInlineVarDeclaration, ltInlineConstDeclaration];
  EXPRESSION_LEXEMES: TLexemeTypeSet = [ltBinaryExpression, ltUnaryExpression, ltParenthesizedExpression, ltDesignator,
      ltLiteral, ltSetConstructor, ltRange, ltAnonymousMethod, ltInheritedExpression, ltArrayConstant, ltRecordConstant];

implementation

{ EPasParserException }

constructor EPasParserException.Create(const AMessage: string);
begin
  inherited Create(AMessage);
end;

constructor EPasParserException.CreateFmt(const Msg: string; const Args: array of const);
begin
  Create(Format(Msg, Args));
end;

{ TPasLexerMinimalState }

procedure TPasLexerMinimalState.FillFromLexer(const ALexer: TPasLexer);
begin
  CurrentIndex := ALexer.LexerState.CurrentTokenPos;
  CurrentLine := ALexer.LexerState.CurrentLine;
  CurrentLineStartPos := ALexer.LexerState.CurrentLineStartPos;
  CurrentToken := ALexer.LexerState.CurrentToken;
  TokenString := ALexer.TokenString;
  SourceTokenIndex := -1;
  SpaceBefore := 0;
  SpaceAfter := 0;
  IsFirstOnLine := False;
  IsLastOnLine := False;
  VisualColumn := 0;
  ConditionalDirectiveLevel := 0;
  CompilerDirectiveKind := cdkNone;
  IsInParsedBranch := False;
  ParsedStateIndex := -1;
end;

function TPasLexerMinimalState.GetColumn: Integer;
begin
  Result := Integer(CurrentIndex - CurrentLineStartPos) + 1;
end;

function TPasLexerMinimalState.GetTokenLength: Integer;
begin
  Result := Length(TokenString);
end;

end.
