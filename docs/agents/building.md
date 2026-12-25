# Building: environment, projects, direct MSBuild

Read when `build.cmd` / `test.cmd` (`AGENTS.md` section 5) do not fit, or for
the projects, their configurations and platforms.

## Environment (this machine)

- Delphi 11 Alexandria installed at `C:\Program Files (x86)\Embarcadero\Studio\22.0`
  (also a Delphi 10.4 install at `...\Studio\21.0`; use 22.0).
- The environment is prepared by `rsvars.bat`:
  `C:\Program Files (x86)\Embarcadero\Studio\22.0\bin\rsvars.bat`
  (sets `BDS`, PATH, etc.).
- MSBuild: use the .NET Framework 4.0 build engine at
  `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe`.
  Plain `msbuild` is **not** on PATH; always call it with the full path.
- DUnit sources live at `$(BDS)\Source\DUnit\src` (the test project already
  adds this to `DCC_UnitSearchPath`).

## Calling MSBuild directly

Run MSBuild inside a `cmd` context that sources `rsvars.bat`, otherwise
`$(BDS)` and the Delphi compiler targets are undefined. PowerShell example
that builds the unit tests for automated runs (Console, Win32):

```powershell
cmd /c "call ""C:\Program Files (x86)\Embarcadero\Studio\22.0\bin\rsvars.bat"" >nul 2>&1 && set PATH=%BDS%\bin;%PATH% && ""C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe"" ""C:\GitHub Repos\FastPascalLexer\UnitTests\PasLexerTests.dproj"" /t:Build /p:Config=Console /p:Platform=Win32 /v:minimal"
```

The group project `PascalLexerGroup.groupproj` builds `TestApp`,
`PasLexerTests`, `LexerBenchmark`, `PasDump` and `CodeStyleExpert`. Available
group targets: `Build`, `Clean`, `Make`, plus per-project `<Project>`,
`<Project>:Clean` and `<Project>:Make` for each of the five projects.
`CodeStyleExpert` is Win32 only: its `Projects` item has the condition
`'$(Platform)'!='Win64'`, so a Win64 build of the group skips it. The IDE may
drop the condition when it saves the group; restore it then.

## Projects and configurations

- **Unit tests:** `UnitTests\PasLexerTests.dproj` — configurations `Debug`,
  `Release` (GUI runner) and `Console` (based on `Debug`, defines
  `CONSOLE_TESTRUNNER`: console app, text output, exit code), platforms
  `Win32` and `Win64`. Builds without compiler warnings.
- **GUI test app:** `TestApp\TestApp.dproj` (VCL, links FastMM5) —
  configurations `Debug` (defines `DEBUG`, enables
  `ReportMemoryLeaksOnShutdown`) and `Release` (defines `RELEASE`), platforms
  `Win32` and `Win64`. Do not add files from `UnitTests\TestData\` to a
  project: they are test input and may not compile in every configuration.
- **Console benchmark:** `Benchmark\LexerBenchmark.dproj` — configurations
  `Debug` and `Release` (default), platforms `Win32` and `Win64`.
- **Token dump tool:** `PasDump\PasDump.dproj` (console, see `pas-dump.md`) —
  configurations `Debug` and `Release` (default), platforms `Win32` and
  `Win64`.
- **IDE plugin:** `IDEPlugin\CodeStyleExpert.dproj` (DLL, runtime packages
  `rtl;vcl;designide`) — configurations `Debug` (default) and `Release`,
  platform `Win32` only (the IDE is 32-bit). Writes `Exe\CodeStyleExpert.dll`,
  DCUs go to `DCU\IDEPlugin\<Platform><Config>\`. The pre-build event
  (`movedll.cmd`) renames a DLL that the IDE holds loaded to `.dll~`.
- DCUs go to `DCU\<Platform><Config>\`.
