<#
  Compares the tokens of two lexer variants on a corpus: a "before" variant (the Source folder of a commit, HEAD by
  default) and an "after" variant (the working tree). Both are PasDump builds; the PasDump units of the working tree are
  used for both, so a commit from before PasDump existed can be compared too.
  Called by lexer-compare.cmd in this folder; the procedure is described in docs/agents/pas-dump.md.

  Steps:
  1. Before: exports the commit into a scratch folder, replaces the PasDump project and units with those of the
     working tree and builds PasDump/PasDump.dproj Release <Platform>. The build is cached per commit, platform and
     PasDump sources.
  2. After: builds the working tree the same way and copies the executable into the scratch folder.
  3. Runs both with -digest on the paths: one line per file (token count, MD5 of the tokens, lexer exception).
  4. For the first -Max changed files runs both on the file and prints the first difference of the token lines with
     -Context lines around it.

  Output: "Key: Value" lines and the difference blocks, ending with "Result: SAME", "Result: DIFFERENT" or
  "Result: FAILED (exit code N)".
  Exit codes: 0 - no difference, 1 - invalid parameter or missing path, 2 - build failed, 3 - PasDump failed,
  4 - unexpected error, 5 - the token streams differ.
#>
# Every parameter is named, so that the paths are not bound to them by position
[CmdletBinding(PositionalBinding = $false)]
param(
  # Commit of the "before" variant
  [string]$Base = 'HEAD',
  [ValidateSet('Win32', 'Win64')]
  [string]$Platform = 'Win32',
  # Changed files whose first difference is printed; the others are listed by path
  [int]$Max = 20,
  # Token lines printed before and after the first difference
  [int]$Context = 30,
  # Scratch folder for the builds and the digests; default: %TEMP%\LexerCompare
  [string]$WorkDir = '',
  # Files and folders to compare; default: the source folder of Delphi 11 (the parent of the bin folder of rsvars.bat)
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$Paths = @()
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $RepoRoot 'Benchmark\compare-common.ps1')
# Files of the working tree that make up PasDump, copied over the exported commit
$ToolFiles = @(
  'PasDump\PasDump.dpr',
  'PasDump\PasDump.dproj',
  'PasDump\PasDump.res',
  'Source\uPasDumpConsts.pas',
  'Source\uPasDumpTokens.pas',
  'Source\uPasDump.pas'
)
# A token line of PasDump: "kind line:column 'text'"
$TokenLinePattern = '^\S+ (\d+):(\d+) '

function Stop-Comparison([int]$ACode, [string]$AMessage) {
  [Console]::Error.WriteLine("lexer-compare: $AMessage")
  Write-Output "Result: FAILED (exit code $ACode)"
  exit $ACode
}

# Builds PasDump/PasDump.dproj Release <Platform> in the repository copy ARoot and copies the executable into ATargetDir
function Invoke-PasDumpBuild([string]$ARoot, [string]$ALogFile, [string]$ATargetDir, [string]$AHint) {
  $BuildOutput = Invoke-Native (Join-Path $ARoot 'build.cmd') @('PasDump/PasDump.dproj', 'Release', $Platform)
  $BuildCode = $LASTEXITCODE
  $BuildOutput | Out-File -FilePath $ALogFile -Encoding utf8
  if ($BuildCode -ne 0) {
    Stop-Comparison 2 "the build of $ARoot failed (exit code $BuildCode)$AHint, log: $ALogFile"
  }
  New-Item -ItemType Directory -Force -Path $ATargetDir | Out-Null
  Copy-Item (Join-Path $ARoot 'Exe\PasDump.exe') -Destination $ATargetDir -Force
}

# Short hash of the PasDump sources of the working tree: a cached "before" build is reused only with the same tool
function Get-ToolHash {
  $Md5 = [System.Security.Cryptography.MD5]::Create()
  try {
    $Bytes = New-Object System.Collections.Generic.List[byte]
    foreach ($File in $ToolFiles) {
      $Bytes.AddRange([System.IO.File]::ReadAllBytes((Join-Path $RepoRoot $File)))
    }
    return ([System.BitConverter]::ToString($Md5.ComputeHash($Bytes.ToArray())) -replace '-', '').Substring(0, 8)
  }
  finally {
    $Md5.Dispose()
  }
}

# Runs PasDump with -digest on the paths, returns a hashtable: path -> @{ Line; Error }
function Get-Digests([string]$AExe, [string]$AOutputFile) {
  $Lines = Invoke-Native $AExe (@('-digest') + $Paths)
  $Code = $LASTEXITCODE
  $Lines | Out-File -FilePath $AOutputFile -Encoding utf8
  if ($Code -ne 0) { Stop-Comparison 3 "$AExe -digest failed (exit code $Code), output: $AOutputFile" }
  $Result = [ordered]@{}
  foreach ($Line in $Lines) {
    $Fields = "$Line".Split("`t")
    if ($Fields.Count -lt 4) { Stop-Comparison 3 "unexpected digest line of ${AExe}: $Line" }
    $Result[$Fields[0]] = @{ Line = "$Line"; Error = $Fields[3] }
  }
  return $Result
}

# Prints the first difference of the token lines of AFile between the two variants
function Write-FirstDifference([int]$ANumber, [string]$AFile) {
  $Before = @(Invoke-Native $Exes.Before @($AFile))
  $After = @(Invoke-Native $Exes.After @($AFile))
  $Index = 0
  while (($Index -lt $Before.Count) -and ($Index -lt $After.Count) -and ($Before[$Index] -ceq $After[$Index])) {
    $Index++
  }
  $Position = 'end of the tokens'
  foreach ($Line in @($After[$Index], $Before[$Index])) {
    if ("$Line" -match $TokenLinePattern) {
      $Position = "$($Matches[1]):$($Matches[2])"
      break
    }
  }
  Write-Output ''
  Write-Output "Diff[$ANumber]: $AFile"
  Write-Output "DiffAt: $Position"
  foreach ($Variant in @('Before', 'After')) {
    if ($Variant -eq 'Before') { $Lines = $Before } else { $Lines = $After }
    Write-Output "--- $($Variant.ToLower())"
    $First = [Math]::Max(1, $Index - $Context)
    $Last = [Math]::Min($Lines.Count - 1, $Index + $Context)
    for ($i = $First; $i -le $Last; $i++) {
      if ($i -eq $Index) { $Mark = '> ' } else { $Mark = '  ' }
      Write-Output "$Mark$($Lines[$i])"
    }
  }
}

try {
  if ($Max -lt 0) { Stop-Comparison 1 "-Max must be 0 or more" }
  if ($Context -lt 0) { Stop-Comparison 1 "-Context must be 0 or more" }
  if ($Paths.Count -eq 0) {
    $RsVars = $env:DELPHI_RSVARS
    if (-not $RsVars) { $RsVars = 'C:\Program Files (x86)\Embarcadero\Studio\22.0\bin\rsvars.bat' }
    $Paths = @(Join-Path (Split-Path -Parent (Split-Path -Parent $RsVars)) 'source')
  }
  $Paths = @($Paths | ForEach-Object {
    if (-not (Test-Path $_)) { Stop-Comparison 1 "path not found: $_" }
    (Resolve-Path $_).Path
  })
  if (-not $WorkDir) { $WorkDir = Join-Path $env:TEMP 'LexerCompare' }
  New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
  # PasDump writes UTF-8
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8

  # 1. Before
  $Sha = Get-CommitSha $RepoRoot $Base
  if (-not $Sha) { Stop-Comparison 1 "unknown commit: $Base" }
  $BaseRoot = Join-Path $WorkDir ("base-" + $Sha.Substring(0, 12) + "-" + (Get-ToolHash) + "-$Platform")
  $BeforeDir = Join-Path $BaseRoot 'variant'
  if (Test-Path (Join-Path $BeforeDir 'PasDump.exe')) {
    Write-Output "Before: $Base ($Sha), cached build"
  }
  else {
    if (Test-Path $BaseRoot) { Remove-Item -Recurse -Force $BaseRoot }
    $SourceRoot = Join-Path $BaseRoot 'src'
    Export-Commit $RepoRoot $Sha $SourceRoot
    New-Item -ItemType Directory -Force -Path (Join-Path $SourceRoot 'PasDump') | Out-Null
    foreach ($File in $ToolFiles) {
      Copy-Item (Join-Path $RepoRoot $File) -Destination (Join-Path $SourceRoot $File) -Force
    }
    Invoke-PasDumpBuild $SourceRoot (Join-Path $BaseRoot 'build.log') $BeforeDir `
        ' - the lexer API of the commit may not fit the PasDump units of the working tree'
    Write-Output "Before: $Base ($Sha), built"
  }

  # 2. After
  $AfterDir = Join-Path $WorkDir "after-$Platform"
  Invoke-PasDumpBuild $RepoRoot (Join-Path $WorkDir "after-$Platform-build.log") $AfterDir ''
  Write-Output "After: working tree, built"
  Get-ChangedResWarnings $RepoRoot

  Write-Output "Platform: $Platform"
  foreach ($Path in $Paths) { Write-Output "Path: $Path" }

  # 3. Digests
  $Exes = @{ Before = (Join-Path $BeforeDir 'PasDump.exe'); After = (Join-Path $AfterDir 'PasDump.exe') }
  $DigestsBefore = Get-Digests $Exes.Before (Join-Path $WorkDir 'digest-before.txt')
  $DigestsAfter = Get-Digests $Exes.After (Join-Path $WorkDir 'digest-after.txt')
  $Changed = @()
  $Added = @()
  $NewExceptions = @()
  $GoneExceptions = @()
  foreach ($File in $DigestsAfter.Keys) {
    if (-not $DigestsBefore.Contains($File)) { $Added += $File; continue }
    $ErrorBefore = $DigestsBefore[$File].Error
    $ErrorAfter = $DigestsAfter[$File].Error
    if ($DigestsBefore[$File].Line -cne $DigestsAfter[$File].Line) { $Changed += $File }
    if ($ErrorAfter -and ($ErrorAfter -cne $ErrorBefore)) { $NewExceptions += "$File`: $ErrorAfter" }
    if ($ErrorBefore -and (-not $ErrorAfter)) { $GoneExceptions += "$File`: $ErrorBefore" }
  }
  $Removed = @($DigestsBefore.Keys | Where-Object { -not $DigestsAfter.Contains($_) })

  Write-Output "Files: $($DigestsAfter.Count)"
  Write-Output "Changed: $($Changed.Count)"
  Write-Output "ExceptionsBefore: $(@($DigestsBefore.Values | Where-Object { $_.Error }).Count)"
  Write-Output "ExceptionsAfter: $(@($DigestsAfter.Values | Where-Object { $_.Error }).Count)"
  foreach ($Item in $NewExceptions) { Write-Output "NewException: $Item" }
  foreach ($Item in $GoneExceptions) { Write-Output "GoneException: $Item" }
  foreach ($Item in $Added) { Write-Output "OnlyAfter: $Item" }
  foreach ($Item in $Removed) { Write-Output "OnlyBefore: $Item" }

  # 4. First differences
  for ($i = 0; $i -lt $Changed.Count; $i++) {
    if ($i -lt $Max) {
      Write-FirstDifference ($i + 1) $Changed[$i]
    }
    else {
      Write-Output "ChangedFile: $($Changed[$i])"
    }
  }

  if (($Changed.Count -eq 0) -and ($Added.Count -eq 0) -and ($Removed.Count -eq 0)) {
    Write-Output "Result: SAME"
    exit 0
  }
  Write-Output ''
  Write-Output "Result: DIFFERENT"
  exit 5
}
catch {
  Stop-Comparison 4 "unexpected error: $($_.Exception.Message)"
}
