<#
.SYNOPSIS
    Builds WebJEA from this working tree and runs it as a Linux container under
    WSL containers (wslc), for integration testing.

.DESCRIPTION
    Every run rebuilds the image from the working tree (layer caching keeps
    unchanged steps fast), so the container always runs the code under test -
    never a published image. The image is tagged webjea:integration to keep it
    apart from ghcr.io/markdomansky/webjea, and is the pwsh target so
    `wslc exec -it webjea-integration pwsh` works.

    Uses wslc, the container CLI that ships with WSL, rather than Docker, so no
    Docker Desktop install or license is needed. wslc has no compose support,
    which is why this script replaces a compose file.

    Mounts .\scripts (the committed test webjea.json and scripts) and .\logs, and
    passes Entra settings and secrets from .env (gitignored). Create .env from the
    committed template first:

        Copy-Item .env.example .env

    Linux hosting requires Entra ID authentication. See
    Test/Integration/Show-ManualTestGuide.ps1 -Scenario LinuxContainer.

.PARAMETER Stop
    Stop and remove the container instead of building and starting it.

.PARAMETER RemoveImage
    With -Stop, also remove the webjea:integration image.

.PARAMETER NoBuild
    Start the container from the existing webjea:integration image without
    rebuilding it.

.PARAMETER Port
    Host port to publish the container's port 8080 on. Default 8080.

.PARAMETER EnvFile
    Environment file passed to the container. Default .env next to this script.

.EXAMPLE
    .\Start-IntegrationContainer.ps1
    Rebuild from the working tree and (re)start the container on port 8080.

.EXAMPLE
    .\Start-IntegrationContainer.ps1 -Stop -RemoveImage
#>
#Requires -Version 5.1
[CmdletBinding(DefaultParameterSetName = 'Start')]
param(
    [Parameter(ParameterSetName = 'Stop', Mandatory)]
    [switch]$Stop,

    [Parameter(ParameterSetName = 'Stop')]
    [switch]$RemoveImage,

    [Parameter(ParameterSetName = 'Start')]
    [switch]$NoBuild,

    [Parameter(ParameterSetName = 'Start')]
    [ValidateRange(1, 65535)]
    [int]$Port = 8080,

    [Parameter(ParameterSetName = 'Start')]
    [string]$EnvFile = (Join-Path $PSScriptRoot '.env')
)

$ErrorActionPreference = 'Stop'

$containerName = 'webjea-integration'
$image = 'webjea:integration'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path

function Invoke-Wslc
{
    & wslc @args
    if ($LASTEXITCODE -ne 0) { throw "wslc $($args -join ' ') failed with exit code $LASTEXITCODE" }
}

function ConvertTo-WslcEnvFile([string]$Path)
{
    # `wslc run --env-file` (like `docker run --env-file`) passes values verbatim,
    # so KEY="value" arrives WITH the quotes - unlike Compose's env_file, which
    # strips them. Normalize to Compose semantics: drop one pair of matching
    # surrounding quotes, skip blank and comment lines. Written to a temp file
    # (not passed as --env arguments) so secrets never appear on a command line.
    $lines = foreach ($line in Get-Content -LiteralPath $Path)
    {
        if ($line -match '^\s*(#|$)') { continue }
        $key, $value = $line -split '=', 2
        if ($null -eq $value) { throw "Malformed line in ${Path} (expected KEY=VALUE): '$key'" }
        if ($value -match '^\s*(["''])(.*)\1\s*$') { $value = $Matches[2] }
        '{0}={1}' -f $key.Trim(), $value
    }
    $tmp = [IO.Path]::Combine([IO.Path]::GetTempPath(), "webjea-integration-$([guid]::NewGuid().ToString('n')).env")
    # LF line endings: the container side reads the file as Linux text.
    [IO.File]::WriteAllText($tmp, (($lines -join "`n") + "`n"))
    $tmp
}

function Remove-IntegrationContainer
{
    $existing = & wslc list --all --quiet --filter "name=$containerName" 2>$null
    if ($existing)
    {
        Write-Host "Removing existing container $containerName"
        Invoke-Wslc remove --force $containerName | Out-Null
    }
}

if (-not (Get-Command wslc -ErrorAction SilentlyContinue))
{
    throw 'wslc not found. It ships with WSL: run "wsl --update", then check "wslc version".'
}

if ($Stop)
{
    Remove-IntegrationContainer
    if ($RemoveImage) { Invoke-Wslc rmi $image | Out-Null; Write-Host "Removed image $image" }
    return
}

if (-not (Test-Path $EnvFile))
{
    throw "Environment file not found: $EnvFile. Create it with: Copy-Item '$PSScriptRoot\.env.example' '$EnvFile', then fill in the Entra values."
}

if (-not $NoBuild)
{
    Write-Host "Building $image from $repoRoot"
    Invoke-Wslc build --file (Join-Path $repoRoot 'docker\Dockerfile') --target pwsh --build-arg VERSION=0.0.0-integration --tag $image $repoRoot
}

Remove-IntegrationContainer
New-Item -ItemType Directory -Force -Path (Join-Path $PSScriptRoot 'logs') | Out-Null

$runEnvFile = ConvertTo-WslcEnvFile $EnvFile
try
{
    Invoke-Wslc run --detach --name $containerName `
        --publish "${Port}:8080" `
        --env-file $runEnvFile `
        --volume "$(Join-Path $PSScriptRoot 'scripts'):/webjea/scripts" `
        --volume "$(Join-Path $PSScriptRoot 'logs'):/webjea/logs" `
        $image | Out-Null
}
finally
{
    Remove-Item -LiteralPath $runEnvFile -Force -ErrorAction SilentlyContinue
}

# A configuration error makes the app exit within a second or two of starting,
# while `run --detach` has already reported success. Check before claiming it is up.
Start-Sleep -Seconds 5
$state = ((& wslc inspect $containerName) -join "`n" | ConvertFrom-Json) | Select-Object -First 1
if ($state.State.Status -ne 'running')
{
    $output = & wslc logs --tail 30 $containerName 2>&1 | ForEach-Object { "    $_" }
    throw ("Container $containerName stopped (exit code $($state.State.ExitCode)). Its output:`n" + ($output -join "`n"))
}

Write-Host ''
Write-Host "WebJEA is starting on http://localhost:$Port/ (container $containerName)"
Write-Host "  Shell:  wslc exec -it $containerName pwsh"
Write-Host "  Logs:   .\logs\webjea.log  (or: wslc logs -f $containerName)"
Write-Host '  Stop:   .\Start-IntegrationContainer.ps1 -Stop'
