param(
    [string]$Vice = (Join-Path $PSScriptRoot '..\GTK3VICE-3.10-win64\bin\x64sc.exe'),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot 'build')
)
$ErrorActionPreference = 'Stop'
$Vice = [System.IO.Path]::GetFullPath($Vice)
$OutputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
$program = Join-Path $OutputDirectory 'myscheme.prg'
$labelFile = Join-Path $OutputDirectory 'myscheme.labels'
if (-not (Test-Path -LiteralPath $Vice -PathType Leaf)) { throw "VICE not found: $Vice" }
if (-not (Test-Path -LiteralPath $program -PathType Leaf) -or
    -not (Test-Path -LiteralPath $labelFile -PathType Leaf)) {
    & (Join-Path $PSScriptRoot 'build.ps1') -OutputDirectory $OutputDirectory
}

function Read-BuildLabel([string]$Name) {
    $pattern = '^\s*' + [regex]::Escape($Name) + '\s*=\s*\$([0-9a-fA-F]+)\s*(?:;.*)?$'
    foreach ($line in Get-Content -LiteralPath $labelFile) {
        if ($line -match $pattern) { return [Convert]::ToInt32($Matches[1], 16) }
    }
    throw "Missing build label '$Name' in $labelFile"
}

$startAddress = Read-BuildLabel 'start'
$inputAddress = Read-BuildLabel 'getchar'
$programEnd = Read-BuildLabel 'program_end'
$programBytes = [System.IO.File]::ReadAllBytes($program)
$isWrappedProgram = $programBytes.Length -ge 17 -and $programBytes[14] -eq 77 -and $programBytes[15] -eq 83 -and $programBytes[16] -eq 50
if ($programBytes.Length -lt 3 -or
    (-not $isWrappedProgram -and ($programBytes[0] + 256 * $programBytes[1] + $programBytes.Length - 2) -ne $programEnd)) {
    throw 'The PRG and labels do not match; rebuild before launching VICE.'
}

# Monitor playback pauses at the first input request after bootstrap. It then
# removes the breakpoint and resumes at normal speed for interactive use.
$monitorFile = Join-Path $OutputDirectory 'run-vice.mon'
$monitorCommands = @(
    ('load "{0}" 0' -f $program.Replace('\', '/'))
    ('break exec ${0:x4}' -f $inputAddress)
    ('g ${0:x4}' -f $startAddress)
    'delete 1'
    'warp off'
    'g'
)
[System.IO.File]::WriteAllLines($monitorFile, $monitorCommands, [System.Text.UTF8Encoding]::new($false))
Write-Host 'Initializing Scheme with 16 MiB REU; VICE returns to normal speed at the prompt.'
& $Vice -default -warp -reu -reusize 16384 -initbreak ready -moncommands $monitorFile
