@echo off
rem Compares the lexer speed of two LexerBenchmark builds (Release, map file, alternating rounds, code layout).
rem Works from cmd, PowerShell and Git Bash; the current directory does not matter.
rem
rem Usage: Benchmark\bench-compare.cmd [-Base <commit>] [-BeforeExe <exe>] [-AfterExe <exe>] [-Rounds <n>] [-File <path>]
rem                                    [-Platform Win32^|Win64] [-WorkDir <folder>]
rem   Default: "before" is HEAD built in %TEMP%\LexerBenchmarkCompare (cached per commit), "after" is the working
rem   tree built with build.cmd, 8 rounds over UnitTests\TestData\VirtualTrees.pas on Win32.
rem   An -BeforeExe / -AfterExe executable needs LexerBenchmark.map from the same build next to it.
rem
rem Output: "Key: Value" lines ending with "Result: OK"; see Benchmark\bench-compare.ps1 and
rem docs\agents\lexer-performance.md.
rem Exit code: 0 - compared (see the Verdict line), 1 - invalid parameter or missing file, 2 - build failed,
rem 3 - benchmark failed, 4 - unexpected error.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0bench-compare.ps1" %*
exit /b %ERRORLEVEL%
