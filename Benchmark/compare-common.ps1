<#
  Helpers shared by the scripts that compare a commit with the working tree: Benchmark\bench-compare.ps1 (lexer
  speed) and PasDump\lexer-compare.ps1 (lexer tokens). Dot-source it: . (Join-Path $RepoRoot 'Benchmark\compare-common.ps1')
#>

# Runs a native command, returns its stdout and stderr lines as strings; the exit code is in $LASTEXITCODE.
# Windows PowerShell 5.1 turns the first stderr line of a redirected native command into a terminating error
# when $ErrorActionPreference is 'Stop', so it is 'Continue' here.
function Invoke-Native([string]$ACommand, [string[]]$AArguments) {
  $ErrorActionPreference = 'Continue'
  & $ACommand @AArguments 2>&1 | ForEach-Object { "$_" }
}

# Full SHA of the commit ABase of the repository ARepoRoot, or an empty string when there is no such commit
function Get-CommitSha([string]$ARepoRoot, [string]$ABase) {
  $Sha = Invoke-Native 'git' @('-C', $ARepoRoot, 'rev-parse', '--verify', '--quiet', "$ABase^{commit}")
  if ($LASTEXITCODE -ne 0) { return '' }
  return "$Sha".Trim()
}

# Writes the files of commit ASha into the new folder ASourceRoot, ready for build.cmd: adds FastMM5.pas (archives do
# not contain the submodule) and the build.cmd of the working tree (older commits have no map parameter in it).
# Throws on failure.
function Export-Commit([string]$ARepoRoot, [string]$ASha, [string]$ASourceRoot) {
  New-Item -ItemType Directory -Force -Path $ASourceRoot | Out-Null
  $TarFile = Join-Path (Split-Path -Parent $ASourceRoot) 'src.tar'
  & git -C $ARepoRoot archive --format=tar -o $TarFile $ASha
  if ($LASTEXITCODE -ne 0) { throw "git archive of $ASha failed" }
  # Windows tar: the tar of Git Bash, first on PATH when called from there, cannot read "C:\" paths
  & (Join-Path $env:SystemRoot 'System32\tar.exe') -xf $TarFile -C $ASourceRoot
  if ($LASTEXITCODE -ne 0) { throw "extracting $TarFile failed" }
  $FastMMDir = Join-Path $ASourceRoot 'Source\ThirdParty\FastMM5'
  New-Item -ItemType Directory -Force -Path $FastMMDir | Out-Null
  Copy-Item (Join-Path $ARepoRoot 'Source\ThirdParty\FastMM5\FastMM5.pas') -Destination $FastMMDir -Force
  Copy-Item (Join-Path $ARepoRoot 'build.cmd') -Destination $ASourceRoot -Force
}

# Lines of the warnings about the tracked *.res files that a build of the working tree rewrote (AGENTS.md, "Files not
# to change")
function Get-ChangedResWarnings([string]$ARepoRoot) {
  $ChangedRes = & git -C $ARepoRoot status --porcelain --untracked-files=no -- '*.res'
  foreach ($Res in $ChangedRes) {
    "Warning: the build changed $("$Res".Substring(3)); restore it with git checkout -- <file> unless the task is about resources"
  }
}
