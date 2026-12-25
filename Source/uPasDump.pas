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
*  Classes: EPasDumpError, TPasDump                                            *
*  Description: Console tool that prints the tokens of TPasLexer for test      *
*    fragments (Delphi string expressions) and Pascal source files: token      *
*    lines, the literals of the lexer tests and lexer exceptions with the      *
*    source around them, or one digest line per input for lexer-compare.cmd.  *
*  Version: 0.1                                                                *
*  Last modified: 08.12.2026                                                   *
*  Contributor(s):                                                             *
*    Pervov Evgeny <operationm@list.ru>                                        *
*******************************************************************************)

unit uPasDump;

interface

uses
  System.SysUtils, System.Classes, System.StrUtils, System.IOUtils, System.Generics.Collections, System.Generics.Defaults,
  Winapi.Windows,
  uPasLexerTypes, uPasParser,
  uPasDumpConsts, uPasDumpTokens;

type
  // Failure of the tool carrying the process exit code to report
  EPasDumpError = class(Exception)
  private
    FExitCode: Integer;
  public
    constructor Create(AExitCode: Integer; const AMessage: string);

    // Process exit code describing the failure
    property ExitCode: Integer read FExitCode;
  end;

  // Kind of an input of the tool
  TDumpInputKind = (dikFragment, dikFile);

  // One input in the order of the command line
  TDumpInput = record
    Kind: TDumpInputKind;
    // Name in the output: "-s N" or "<fragment file>:<line>" for a fragment, the full path for a file
    Name: string;
    // Delphi string expression of a fragment; empty for a file
    Expression: string;
  end;

  // Main class of the tool: reads the command line and prints the tokens of every input
  TPasDump = class(TObject)
  private
    FDump: TTokenDump;
    FInputs: TList<TDumpInput>;
    // -t: also the GetSignificantTokens literal and marks of the insignificant tokens
    FSignificant: Boolean;
    // -digest: one digest line per input instead of the tokens
    FDigest: Boolean;
    FHelpRequested: Boolean;
    // Number of -s parameters read so far, names the fragments of the command line
    FFragmentParameterCount: Integer;
    // Number of fragments whose string expression is invalid
    FInvalidExpressionCount: Integer;
    procedure AddInput(AKind: TDumpInputKind; const AName, AExpression: string);
    // Adds the fragments of a fragment file: a line ending with + continues on the next line, empty lines and lines
    // starting with // are skipped
    procedure AddFragmentFile(const AFileName: string);
    // Adds a source file, or the Pascal sources of a folder and its subfolders sorted by path
    procedure AddPath(const APath: string);
    procedure ReadParameters;
    // Prints the lexer exception of the last tokenized input with the source lines around it
    procedure PrintException(const AText: string);
    // Tokenizes the text of AInput and prints it; a fragment also prints the literals of the tests
    procedure PrintTokens(const AInput: TDumpInput; const AText: string);
    procedure ProcessInput(const AInput: TDumpInput);
  public
    constructor Create;
    destructor Destroy; override;

    // Runs the tool described by the command line and returns the process exit code; raises EPasDumpError when the
    // command line or an input is invalid
    function Execute: Integer;
  end;

implementation

{ EPasDumpError }

constructor EPasDumpError.Create(AExitCode: Integer; const AMessage: string);
begin
  inherited Create(AMessage);
  FExitCode := AExitCode;
end;

{ TPasDump }

constructor TPasDump.Create;
begin
  inherited Create;
  FInputs := TList<TDumpInput>.Create;
  FDump := TTokenDump.Create;
end;

destructor TPasDump.Destroy;
begin
  FreeAndNil(FDump);
  FreeAndNil(FInputs);
  inherited Destroy;
end;

procedure TPasDump.AddInput(AKind: TDumpInputKind; const AName, AExpression: string);
var
  Input: TDumpInput;
begin
  Input.Kind := AKind;
  Input.Name := AName;
  Input.Expression := AExpression;
  FInputs.Add(Input);
end;

procedure TPasDump.AddFragmentFile(const AFileName: string);
var
  Lines: TArray<string>;
  Line, Expression, FullName: string;
  i, FirstLine: Integer;
begin
  FullName := ExpandFileName(AFileName);
  if not FileExists(FullName) then
    raise EPasDumpError.Create(EXIT_CODE_FILE_NOT_FOUND, Format(EMESSAGE_INPUT_NOT_FOUND, [FullName]));

  Lines := TFile.ReadAllLines(FullName, TEncoding.UTF8);
  Expression := '';
  FirstLine := 0;
  for i := 0 to High(Lines) do
  begin
    Line := Lines[i].Trim;
    if (Expression = '') and ((Line = '') or Line.StartsWith(FRAGMENT_COMMENT_PREFIX)) then
      Continue;
    if Expression = '' then
      FirstLine := i + 1
    else
      Expression := Expression + ' ';
    Expression := Expression + Line;
    if not Line.EndsWith(FRAGMENT_CONTINUATION) then
    begin
      AddInput(dikFragment, Format(TEXT_FRAGMENT_FILE_LINE, [FullName, FirstLine]), Expression);
      Expression := '';
    end;
  end;
  // A continuation at the end of the file: the expression is reported as invalid
  if Expression <> '' then
    AddInput(dikFragment, Format(TEXT_FRAGMENT_FILE_LINE, [FullName, FirstLine]), Expression);
end;

procedure TPasDump.AddPath(const APath: string);
var
  FullName, FileName, Extension: string;
  Files: TArray<string>;
begin
  FullName := ExcludeTrailingPathDelimiter(ExpandFileName(APath));
  if FileExists(FullName) then
  begin
    AddInput(dikFile, FullName, '');
    Exit;
  end;
  if not DirectoryExists(FullName) then
    raise EPasDumpError.Create(EXIT_CODE_FILE_NOT_FOUND, Format(EMESSAGE_INPUT_NOT_FOUND, [FullName]));

  Files := TDirectory.GetFiles(FullName, '*', TSearchOption.soAllDirectories);
  // The same order on every run, so that two runs can be compared line by line
  TArray.Sort<string>(Files, TIStringComparer.Ordinal);
  for FileName in Files do
  begin
    Extension := ExtractFileExt(FileName);
    if MatchText(Extension, SOURCE_EXTENSIONS) then
      AddInput(dikFile, FileName, '');
  end;
end;

procedure TPasDump.ReadParameters;
var
  i: Integer;
  Parameter, Switch: string;
begin
  i := 1;
  while i <= ParamCount do
  begin
    Parameter := ParamStr(i);
    Inc(i);
    // A parameter without a switch prefix is a file or a folder
    if (Parameter = '') or (not CharInSet(Parameter[1], SWITCH_PREFIXES)) then
    begin
      AddPath(Parameter);
      Continue;
    end;

    Switch := Copy(Parameter, 2, MaxInt);
    if SameText(Switch, SWITCH_HELP) or (Switch = SWITCH_HELP_SHORT) then
      FHelpRequested := True
    else if SameText(Switch, SWITCH_SIGNIFICANT) then
      FSignificant := True
    else if SameText(Switch, SWITCH_DIGEST) then
      FDigest := True
    else if SameText(Switch, SWITCH_FRAGMENT_FILE) or SameText(Switch, SWITCH_FRAGMENT) then
    begin
      if i > ParamCount then
        raise EPasDumpError.Create(EXIT_CODE_INVALID_PARAMETER, Format(EMESSAGE_MISSING_VALUE, [Parameter]));
      if SameText(Switch, SWITCH_FRAGMENT_FILE) then
        AddFragmentFile(ParamStr(i))
      else
      begin
        Inc(FFragmentParameterCount);
        AddInput(dikFragment, Format(TEXT_FRAGMENT_PARAMETER, [FFragmentParameterCount]), ParamStr(i));
      end;
      Inc(i);
    end
    else
      raise EPasDumpError.Create(EXIT_CODE_INVALID_PARAMETER, Format(EMESSAGE_UNKNOWN_SWITCH, [Parameter]));
  end; // while i <= ParamCount
end;

procedure TPasDump.PrintException(const AText: string);
var
  Lines: TArray<string>;
  LineIndex: Integer;
begin
  Writeln(Format(TEXT_EXCEPTION, [FDump.ErrorClassName, FDump.ErrorLine, FDump.ErrorColumn,
      TOKEN_NAMES[FDump.ErrorToken], FDump.ErrorMessage]));
  // Only a lexer exception has a position
  if FDump.ErrorLine < 1 then
    Exit;

  Lines := AText.Split([#13#10, #13, #10]);
  for LineIndex := FDump.ErrorLine - EXCEPTION_CONTEXT_LINES to FDump.ErrorLine + EXCEPTION_CONTEXT_LINES do
  begin
    if (LineIndex < 1) or (LineIndex > Length(Lines)) then
      Continue;
    // A tab is shown as one space, so that the caret stays under the column of the lexer
    Writeln(Format(TEXT_SOURCE_LINE, [LineIndex, Lines[LineIndex - 1].Replace(#9, ' ')]));
    if LineIndex = FDump.ErrorLine then
      Writeln(Format(TEXT_SOURCE_CARET, [StringOfChar(' ', FDump.ErrorColumn - 1)]));
  end;
end;

procedure TPasDump.PrintTokens(const AInput: TDumpInput; const AText: string);
var
  i: Integer;
begin
  FDump.Tokenize(AText);
  if FDigest then
  begin
    Writeln(AInput.Name + DIGEST_SEPARATOR + FDump.GetDigest);
    Exit;
  end;

  for i := 0 to FDump.Count - 1 do
    Writeln(FDump.GetTokenLine(i, FSignificant));
  if FDump.Failed then
    PrintException(AText);
  if AInput.Kind = dikFragment then
  begin
    Writeln(Format(TEXT_GET_TOKENS, [FDump.GetTokensLiteral(False)]));
    if FSignificant then
      Writeln(Format(TEXT_GET_SIGNIFICANT_TOKENS, [FDump.GetTokensLiteral(True)]));
  end;
  Writeln;
end;

procedure TPasDump.ProcessInput(const AInput: TDumpInput);
var
  Text: string;
begin
  if AInput.Kind = dikFile then
  begin
    if not FDigest then
      Writeln(Format(TEXT_FILE_HEADER, [AInput.Name]));
    PrintTokens(AInput, TPasParser.GetFileDataString(AInput.Name));
    Exit;
  end;

  if not FDigest then
    Writeln(Format(TEXT_FRAGMENT_HEADER, [AInput.Name, AInput.Expression]));
  try
    Text := TStringExpression.Decode(AInput.Expression);
  except
    on E: EStringExpressionError do
    begin
      Inc(FInvalidExpressionCount);
      if FDigest then
        Writeln(AInput.Name + DIGEST_SEPARATOR + Format(TEXT_INVALID_FRAGMENT, [E.Column, E.Message]))
      else
      begin
        Writeln(Format(TEXT_INVALID_FRAGMENT, [E.Column, E.Message]));
        Writeln;
      end;
      Exit;
    end;
  end;
  PrintTokens(AInput, Text);
end;

function TPasDump.Execute: Integer;
var
  Input: TDumpInput;
begin
  // Token texts and comments may hold any characters
  SetTextCodePage(Output, CP_UTF8);
  SetTextCodePage(ErrOutput, CP_UTF8);
  ReadParameters;
  if FHelpRequested then
  begin
    Writeln(TEXT_USAGE);
    Exit(EXIT_CODE_SUCCESS);
  end;
  if FInputs.Count = 0 then
    raise EPasDumpError.Create(EXIT_CODE_INVALID_PARAMETER, TEXT_NO_INPUT);

  for Input in FInputs do
    ProcessInput(Input);
  if FInvalidExpressionCount > 0 then
    Result := EXIT_CODE_INVALID_EXPRESSION
  else
    Result := EXIT_CODE_SUCCESS;
end;

end.
