@echo off
rem Compares the tokens of the lexer of a commit (default HEAD) and of the working tree on a corpus with PasDump.
rem Works from cmd, PowerShell and Git Bash; the current directory does not matter.
rem
rem Usage: PasDump\lexer-compare.cmd [-Base <commit>] [-Platform Win32^|Win64] [-Max <n>] [-Context <n>] [-WorkDir <folder>]
rem                                  [<file or folder>...]
rem   Default: "before" is HEAD built in %TEMP%\LexerCompare (cached per commit), "after" is the working tree,
rem   the corpus is the source folder of Delphi 11; the first difference of the first 20 changed files is printed
rem   with 30 token lines around it.
rem
rem Output: "Key: Value" lines and difference blocks ending with "Result: SAME" or "Result: DIFFERENT"; see
rem PasDump\lexer-compare.ps1 and docs\agents\pas-dump.md.
rem Exit code: 0 - no difference, 1 - invalid parameter or missing path, 2 - build failed, 3 - PasDump failed,
rem 4 - unexpected error, 5 - the token streams differ.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0lexer-compare.ps1" %*
exit /b %ERRORLEVEL%
