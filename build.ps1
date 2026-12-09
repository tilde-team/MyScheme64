param(
    [string]$Assembler = (Join-Path $PSScriptRoot '..\64tass-1.60.3243\64tass.exe'),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot 'build'),
    [switch]$Test,
    [switch]$Conformance,
    [string]$Vice = (Join-Path $PSScriptRoot '..\GTK3VICE-3.10-win64\bin\x64sc.exe'),
    [ValidateRange(1, 86400)][int]$TestTimeoutSeconds = 1800
)
$ErrorActionPreference = 'Stop'
$OutputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
$Assembler = [System.IO.Path]::GetFullPath($Assembler)
if (-not (Test-Path -LiteralPath $Assembler -PathType Leaf)) { throw "64tass not found: $Assembler" }
if ($Test -or $Conformance) {
    $Vice = [System.IO.Path]::GetFullPath($Vice)
    if (-not (Test-Path -LiteralPath $Vice -PathType Leaf)) { throw "VICE not found: $Vice" }
}
$null = New-Item -ItemType Directory -Path $OutputDirectory -Force
Push-Location -LiteralPath $PSScriptRoot
try {
    python tools/pack_prelude.py
    if ($LASTEXITCODE -ne 0) { throw 'Bootstrap packing failed' }
    $labelFile = Join-Path $OutputDirectory 'myscheme.labels'
    $listingFile = Join-Path $OutputDirectory 'myscheme.list'
    $programFile = Join-Path $OutputDirectory 'myscheme.prg'
    & $Assembler -a -B -C --cbm-prg -l $labelFile -L $listingFile -o $programFile main.asm
    if ($LASTEXITCODE -ne 0) { throw "Assembly failed ($LASTEXITCODE)" }
    # -Test covers 16 evaluator suites (717 cases), sharing one initialized
    # 16 MiB REU snapshot. Raw reader-extra datums instead use the optional
    # py65 tool tools/test_reader_native.py with graph writing enabled.
    # files.json needs the real-disk harness; repl.json needs ROM keyboard I/O.
    $viceWorkDirectory = Join-Path $OutputDirectory 'vice-tests'
    if ($Test) {
        $testArguments = @(
            'tools/vice_tests.py', '--prg', $programFile, '--labels', $labelFile,
            '--vice', $Vice, '--work-dir', $viceWorkDirectory,
            '--timeout', [string]$TestTimeoutSeconds,
            '--json', (Join-Path $OutputDirectory 'authored-results.json')
        )
        foreach ($suite in @(
            'base-more', 'conformance-audit', 'control', 'core', 'data',
            'derived', 'gc', 'libraries', 'macros', 'numeric-read',
            'ports', 'r7rs-required', 'reader', 'reu',
            'runtime', 'syntax'
        )) {
            $testArguments += @('--tests', (Join-Path 'tests' ($suite + '.json')))
        }
        & python @testArguments
        if ($LASTEXITCODE -ne 0) { throw "Native VICE execution tests failed ($LASTEXITCODE)" }
    }
    if ($Conformance) {
        $chibiSuite = Join-Path $OutputDirectory 'chibi-profile.json'
        $chibiAudit = Join-Path $OutputDirectory 'chibi-profile-audit.json'
        python tools/extract_chibi_tests.py --output $chibiSuite --audit $chibiAudit
        if ($LASTEXITCODE -ne 0) { throw "Chibi test extraction failed ($LASTEXITCODE)" }
        python tools/vice_tests.py --prg $programFile --labels $labelFile --vice $Vice --tests $chibiSuite --work-dir $viceWorkDirectory --timeout $TestTimeoutSeconds --json (Join-Path $OutputDirectory 'chibi-results.json')
        if ($LASTEXITCODE -ne 0) { throw "Native VICE Chibi conformance tests failed ($LASTEXITCODE)" }
    }
} finally { Pop-Location }
