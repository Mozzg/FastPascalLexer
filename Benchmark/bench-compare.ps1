<#
  Compares the lexer speed of two LexerBenchmark builds: a "before" variant (a commit, HEAD by default, or an
  existing executable) and an "after" variant (the working tree, or an existing executable).
  Called by bench-compare.cmd in the repository root; the procedure is described in docs/agents/lexer-performance.md.

  Steps:
  1. Before: exports the commit into a scratch folder, adds FastMM5.pas and the current build.cmd, builds
     Benchmark/LexerBenchmark.dproj Release <Platform> with a map file. The build is cached per commit and platform.
  2. After: builds the working tree the same way (or takes -AfterExe) and copies the executable and the map file
     into the scratch folder, so that later builds do not replace them.
  3. Runs both variants -Rounds times, alternating (every round starts with the other variant than the previous one),
     and compares the medians of their MedianMs values.
  4. Compares the code layout of both map files: the offsets modulo 64 of the routines of uPasLexer.

  Output: "Key: Value" lines, ending with "Result: OK" or "Result: FAILED (exit code N)".
  Exit codes: 0 - compared (see Verdict), 1 - invalid parameter or missing file, 2 - build failed,
  3 - benchmark failed, 4 - unexpected error.
#>
param(
  # Commit of the "before" variant, ignored with -BeforeExe
  [string]$Base = 'HEAD',
  # LexerBenchmark.exe of the "before" variant, with LexerBenchmark.map next to it
  [string]$BeforeExe = '',
  # LexerBenchmark.exe of the "after" variant, with LexerBenchmark.map next to it; default: build the working tree
  [string]$AfterExe = '',
  [int]$Rounds = 8,
  # Input file of the benchmark; default: UnitTests\TestData\VirtualTrees.pas
  [string]$File = '',
  [ValidateSet('Win32', 'Win64')]
  [string]$Platform = 'Win32',
  # Scratch folder for the builds; default: %TEMP%\LexerBenchmarkCompare
  [string]$WorkDir = ''
)

$ErrorActionPreference = 'Stop'
$Invariant = [System.Globalization.CultureInfo]::InvariantCulture
$RepoRoot = Split-Path -Parent $PSScriptRoot
# Routines whose offset modulo 64 moves MedianMs (docs/agents/lexer-performance.md, "Code layout moves the speed")
$KeyRoutines = @('NextToken', 'GetIdentifierKindWithTree', 'IdentifierHandler', 'SpaceHandler', 'CRHandler')
# A slowdown above this needs the user's decision
$SlowdownLimitPercent = 2.0

function Stop-Comparison([int]$ACode, [string]$AMessage) {
  [Console]::Error.WriteLine("bench-compare: $AMessage")
  Write-Output "Result: FAILED (exit code $ACode)"
  exit $ACode
}

function Format-Number([double]$AValue) {
  return $AValue.ToString('0.000', $Invariant)
}

function Get-Median([double[]]$AValues) {
  $Sorted = $AValues | Sort-Object
  $Count = $Sorted.Count
  if ($Count % 2 -eq 1) {
    return [double]$Sorted[($Count - 1) / 2]
  }
  return ([double]$Sorted[$Count / 2 - 1] + [double]$Sorted[$Count / 2]) / 2
}

# Runs a native command, returns its stdout and stderr lines as strings; the exit code is in $LASTEXITCODE.
# Windows PowerShell 5.1 turns the first stderr line of a redirected native command into a terminating error
# when $ErrorActionPreference is 'Stop', so it is 'Continue' here.
function Invoke-Native([string]$ACommand, [string[]]$AArguments) {
  $ErrorActionPreference = 'Continue'
  & $ACommand @AArguments 2>&1 | ForEach-Object { "$_" }
}

# Builds Benchmark/LexerBenchmark.dproj Release <Platform> with a map file in the repository copy ARoot
function Invoke-BenchmarkBuild([string]$ARoot, [string]$ALogFile) {
  $BuildOutput = Invoke-Native (Join-Path $ARoot 'build.cmd') @('Benchmark/LexerBenchmark.dproj', 'Release', $Platform, 'map')
  $BuildCode = $LASTEXITCODE
  $BuildOutput | Out-File -FilePath $ALogFile -Encoding utf8
  if ($BuildCode -ne 0) {
    Stop-Comparison 2 "the build of $ARoot failed (exit code $BuildCode), log: $ALogFile"
  }
}

# Copies LexerBenchmark.exe and LexerBenchmark.map from ASourceDir into ATargetDir; the map must be from the same build
function Save-Variant([string]$ASourceDir, [string]$ATargetDir) {
  $Exe = Join-Path $ASourceDir 'LexerBenchmark.exe'
  $Map = Join-Path $ASourceDir 'LexerBenchmark.map'
  if (-not (Test-Path $Exe)) { Stop-Comparison 1 "executable not found: $Exe" }
  if (-not (Test-Path $Map)) { Stop-Comparison 1 "map file not found: $Map (build with the map parameter of build.cmd)" }
  $Gap = [Math]::Abs(((Get-Item $Exe).LastWriteTime - (Get-Item $Map).LastWriteTime).TotalSeconds)
  if ($Gap -gt 120) {
    Stop-Comparison 1 "the map file is stale (written $([int]$Gap) s apart from the executable): $Map"
  }
  New-Item -ItemType Directory -Force -Path $ATargetDir | Out-Null
  Copy-Item $Exe, $Map -Destination $ATargetDir -Force
}

# Offsets of the routines of uPasLexer (name without the unit prefix -> offset) and the code size of the unit
function Get-Layout([string]$AMapFile) {
  $Routines = @{}
  $CodeSize = 0
  foreach ($Line in [System.IO.File]::ReadLines($AMapFile)) {
    if ($Line -match '^\s*0001:([0-9A-F]{8})\s+([0-9A-F]{8})\s+C=CODE\s.*\sM=uPasLexer\s') {
      $CodeSize = [Convert]::ToInt64($Matches[2], 16)
    }
    elseif ($Line -match '^\s*0001:([0-9A-F]{8})\s+uPasLexer\.(\S+)\s*$') {
      $Routines[$Matches[2]] = [Convert]::ToInt64($Matches[1], 16)
    }
  }
  return @{ Routines = $Routines; CodeSize = $CodeSize }
}

# Runs the benchmark once, returns MedianMs, MinMs and Tokens
function Invoke-Benchmark([string]$AExe) {
  $Lines = Invoke-Native $AExe @('-file', $File)
  $Code = $LASTEXITCODE
  $Values = @{}
  foreach ($Line in $Lines) {
    if ("$Line" -match '^(\w+): (.*)$') {
      $Values[$Matches[1]] = $Matches[2].Trim()
    }
  }
  if (($Code -ne 0) -or ($Values['Result'] -ne 'OK')) {
    Stop-Comparison 3 "$AExe failed (exit code $Code): $($Lines -join ' | ')"
  }
  return @{
    MedianMs = [double]::Parse($Values['MedianMs'], $Invariant)
    MinMs = [double]::Parse($Values['MinMs'], $Invariant)
    Tokens = $Values['Tokens']
  }
}

try {
  if ($Rounds -lt 1) { Stop-Comparison 1 "-Rounds must be at least 1" }
  if (-not $File) { $File = Join-Path $RepoRoot 'UnitTests\TestData\VirtualTrees.pas' }
  if (-not (Test-Path $File)) { Stop-Comparison 1 "input file not found: $File (see AGENTS.md, fresh clone setup)" }
  $File = (Resolve-Path $File).Path
  if (-not $WorkDir) { $WorkDir = Join-Path $env:TEMP 'LexerBenchmarkCompare' }
  New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null

  # 1. Before
  if ($BeforeExe) {
    if (-not (Test-Path $BeforeExe)) { Stop-Comparison 1 "executable not found: $BeforeExe" }
    $BeforeDir = Join-Path $WorkDir "before-exe-$Platform"
    Save-Variant (Split-Path -Parent (Resolve-Path $BeforeExe).Path) $BeforeDir
    Write-Output "Before: $BeforeExe"
  }
  else {
    $Sha = Invoke-Native 'git' @('-C', $RepoRoot, 'rev-parse', '--verify', '--quiet', "$Base^{commit}")
    if ($LASTEXITCODE -ne 0) { Stop-Comparison 1 "unknown commit: $Base" }
    $Sha = "$Sha".Trim()
    $BaseRoot = Join-Path $WorkDir ("base-" + $Sha.Substring(0, 12) + "-$Platform")
    $BeforeDir = Join-Path $BaseRoot 'variant'
    if (Test-Path (Join-Path $BeforeDir 'LexerBenchmark.map')) {
      Write-Output "Before: $Base ($Sha), cached build"
    }
    else {
      if (Test-Path $BaseRoot) { Remove-Item -Recurse -Force $BaseRoot }
      $SourceRoot = Join-Path $BaseRoot 'src'
      New-Item -ItemType Directory -Force -Path $SourceRoot | Out-Null
      $TarFile = Join-Path $BaseRoot 'src.tar'
      & git -C $RepoRoot archive --format=tar -o $TarFile $Sha
      if ($LASTEXITCODE -ne 0) { Stop-Comparison 4 "git archive of $Sha failed" }
      # Windows tar: the tar of Git Bash, first on PATH when called from there, cannot read "C:\" paths
      & (Join-Path $env:SystemRoot 'System32\tar.exe') -xf $TarFile -C $SourceRoot
      if ($LASTEXITCODE -ne 0) { Stop-Comparison 4 "extracting $TarFile failed" }
      # Archives do not contain the FastMM5 submodule; older commits have no map parameter in build.cmd
      $FastMMDir = Join-Path $SourceRoot 'Source\ThirdParty\FastMM5'
      New-Item -ItemType Directory -Force -Path $FastMMDir | Out-Null
      Copy-Item (Join-Path $RepoRoot 'Source\ThirdParty\FastMM5\FastMM5.pas') -Destination $FastMMDir -Force
      Copy-Item (Join-Path $RepoRoot 'build.cmd') -Destination $SourceRoot -Force
      Invoke-BenchmarkBuild $SourceRoot (Join-Path $BaseRoot 'build.log')
      Save-Variant (Join-Path $SourceRoot 'Exe') $BeforeDir
      Write-Output "Before: $Base ($Sha), built"
    }
  }

  # 2. After
  $AfterDir = Join-Path $WorkDir "after-$Platform"
  if ($AfterExe) {
    if (-not (Test-Path $AfterExe)) { Stop-Comparison 1 "executable not found: $AfterExe" }
    Save-Variant (Split-Path -Parent (Resolve-Path $AfterExe).Path) $AfterDir
    Write-Output "After: $AfterExe"
  }
  else {
    Invoke-BenchmarkBuild $RepoRoot (Join-Path $WorkDir "after-$Platform-build.log")
    Save-Variant (Join-Path $RepoRoot 'Exe') $AfterDir
    Write-Output "After: working tree, built"
    # A build may rewrite the tracked *.res files (AGENTS.md, "Files not to change")
    $ChangedRes = & git -C $RepoRoot status --porcelain -- '*.res'
    foreach ($Res in $ChangedRes) {
      Write-Output "Warning: the build changed $("$Res".Substring(3)); restore it with git checkout -- <file> unless the task is about resources"
    }
  }

  Write-Output "Platform: $Platform"
  Write-Output "File: $File"
  Write-Output "Rounds: $Rounds"

  # 3. Alternating rounds
  $Exes = @{ Before = (Join-Path $BeforeDir 'LexerBenchmark.exe'); After = (Join-Path $AfterDir 'LexerBenchmark.exe') }
  $Results = @{ Before = @(); After = @() }
  for ($Round = 1; $Round -le $Rounds; $Round++) {
    if ($Round % 2 -eq 1) { $Order = @('Before', 'After') } else { $Order = @('After', 'Before') }
    foreach ($Variant in $Order) {
      $Results[$Variant] += , (Invoke-Benchmark $Exes[$Variant])
    }
    Write-Output ("RoundMedianMs[{0}]: Before={1} After={2} First={3}" -f $Round,
        (Format-Number $Results.Before[$Round - 1].MedianMs), (Format-Number $Results.After[$Round - 1].MedianMs), $Order[0])
  }

  $TokensBefore = ($Results.Before | ForEach-Object { $_.Tokens } | Sort-Object -Unique)
  $TokensAfter = ($Results.After | ForEach-Object { $_.Tokens } | Sort-Object -Unique)
  Write-Output "TokensBefore: $TokensBefore"
  Write-Output "TokensAfter: $TokensAfter"
  if ("$TokensBefore" -ne "$TokensAfter") {
    Write-Output "Warning: the token counts differ, the variants tokenize the file differently"
  }

  $MedianBefore = Get-Median ($Results.Before | ForEach-Object { $_.MedianMs })
  $MedianAfter = Get-Median ($Results.After | ForEach-Object { $_.MedianMs })
  $MinBefore = Get-Median ($Results.Before | ForEach-Object { $_.MinMs })
  $MinAfter = Get-Median ($Results.After | ForEach-Object { $_.MinMs })
  $DiffPercent = ($MedianAfter - $MedianBefore) / $MedianBefore * 100
  Write-Output "MedianOfMedianMsBefore: $(Format-Number $MedianBefore)"
  Write-Output "MedianOfMedianMsAfter: $(Format-Number $MedianAfter)"
  Write-Output "MedianOfMinMsBefore: $(Format-Number $MinBefore)"
  Write-Output "MedianOfMinMsAfter: $(Format-Number $MinAfter)"
  Write-Output ("DiffPercent: {0}" -f $DiffPercent.ToString('+0.0;-0.0;0.0', $Invariant))

  # 4. Code layout
  $LayoutBefore = Get-Layout (Join-Path $BeforeDir 'LexerBenchmark.map')
  $LayoutAfter = Get-Layout (Join-Path $AfterDir 'LexerBenchmark.map')
  Write-Output "LexerCodeBytes: $($LayoutBefore.CodeSize) -> $($LayoutAfter.CodeSize)"
  $KeyMoved = $false
  foreach ($Name in $KeyRoutines) {
    $FullName = "TPasLexer.$Name"
    if (-not ($LayoutBefore.Routines.ContainsKey($FullName) -and $LayoutAfter.Routines.ContainsKey($FullName))) {
      Write-Output "LayoutKey[$Name]: missing in a map file"
      $KeyMoved = $true
      continue
    }
    $ModBefore = $LayoutBefore.Routines[$FullName] % 64
    $ModAfter = $LayoutAfter.Routines[$FullName] % 64
    $Mark = ''
    if ($ModBefore -ne $ModAfter) { $Mark = ' moved'; $KeyMoved = $true }
    Write-Output "LayoutKey[$Name]: $ModBefore -> $ModAfter$Mark"
  }
  # The other routines of uPasLexer whose offset modulo 64 changed: by name for the hot path (NextToken*, *Handler
  # and the routines they call for every identifier), only counted for the cold code
  $HotMoved = @()
  $ColdMovedCount = 0
  foreach ($FullName in ($LayoutAfter.Routines.Keys | Sort-Object)) {
    $Name = $FullName -replace '^TPasLexer\.', ''
    if (($KeyRoutines -contains $Name) -or (-not $LayoutBefore.Routines.ContainsKey($FullName))) { continue }
    $ModBefore = $LayoutBefore.Routines[$FullName] % 64
    $ModAfter = $LayoutAfter.Routines[$FullName] % 64
    if ($ModBefore -eq $ModAfter) { continue }
    if ($FullName -match '^TPasLexer\.(NextToken\w*|\w+Handler|SkipToIdentifierEnd)$') {
      $HotMoved += "$Name $ModBefore->$ModAfter"
    }
    else {
      $ColdMovedCount++
    }
  }
  Write-Output "LayoutHotMoved: $($HotMoved.Count)"
  if ($HotMoved.Count -gt 0) { Write-Output "LayoutHotRoutines: $($HotMoved -join ', ')" }
  Write-Output "LayoutColdMoved: $ColdMovedCount"
  $NewRoutines = @($LayoutAfter.Routines.Keys | Where-Object { -not $LayoutBefore.Routines.ContainsKey($_) } | Sort-Object)
  $GoneRoutines = @($LayoutBefore.Routines.Keys | Where-Object { -not $LayoutAfter.Routines.ContainsKey($_) } | Sort-Object)
  if ($NewRoutines.Count -gt 0) { Write-Output "LayoutNewRoutines: $($NewRoutines -join ', ')" }
  if ($GoneRoutines.Count -gt 0) { Write-Output "LayoutRemovedRoutines: $($GoneRoutines -join ', ')" }

  if ($DiffPercent -gt $SlowdownLimitPercent) {
    Write-Output "Verdict: SLOWER - more than $SlowdownLimitPercent %, the user decides whether to keep the change"
  }
  else {
    Write-Output "Verdict: OK"
  }
  if ($KeyMoved) {
    Write-Output "LayoutNote: key routines moved, up to ~2.5 % of the difference can come from the layout alone"
  }
  Write-Output "Result: OK"
  exit 0
}
catch {
  Stop-Comparison 4 "unexpected error: $($_.Exception.Message)"
}
