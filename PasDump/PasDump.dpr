// Console tool that prints the tokens of TPasLexer for test fragments and Pascal sources, run "PasDump.exe -help" for
// the parameters
program PasDump;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  uPasLexer in '..\Source\uPasLexer.pas',
  uPasLexerTypes in '..\Source\uPasLexerTypes.pas',
  uPasExceptions in '..\Source\uPasExceptions.pas',
  uPasParser in '..\Source\uPasParser.pas',
  uPasParserTypes in '..\Source\uPasParserTypes.pas',
  uPasParserGrammar in '..\Source\uPasParserGrammar.pas',
  uPasDumpConsts in '..\Source\uPasDumpConsts.pas',
  uPasDumpTokens in '..\Source\uPasDumpTokens.pas',
  uPasDump in '..\Source\uPasDump.pas';

{$R *.res}

var
  Dump: TPasDump;
begin
  try
    Dump := TPasDump.Create;
    try
      ExitCode := Dump.Execute;
    finally
      Dump.Free;
    end;
  except
    on E: EPasDumpError do
    begin
      ExitCode := E.ExitCode;
      Writeln(ErrOutput, Format(TEXT_ERROR, [E.Message]));
    end;
    on E: Exception do
    begin
      ExitCode := EXIT_CODE_UNEXPECTED_ERROR;
      Writeln(ErrOutput, Format(TEXT_UNEXPECTED_ERROR, [E.ClassName, E.Message]));
    end;
  end;
end.
