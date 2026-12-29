param([switch]$Package)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-Location $PSScriptRoot

function Test-Rayhoon([string]$Executable, [string]$Report) {
    $out = Join-Path $PWD $Report
    New-Item -ItemType Directory -Force $out | Out-Null
    $process = Start-Process -FilePath $Executable -ArgumentList @('--self-test', ('"' + $out + '"')) -PassThru
    if (!$process.WaitForExit(90000)) {
        $process.Kill()
        throw "Rayhoon smoke test timed out"
    }
    $log = Join-Path $out 'checks.txt'
    if (Test-Path $log) { Get-Content $log }
    if ($process.ExitCode -ne 0 -or !(Test-Path $log) -or (Get-Content $log -Tail 1) -ne 'PASS') {
        throw "Rayhoon smoke test failed with exit code $($process.ExitCode)"
    }
}

cargo test --locked --release --manifest-path ../core/Cargo.toml
cargo rustc --locked --release --manifest-path ../core/Cargo.toml --lib --crate-type cdylib
dotnet restore Rayhoon.csproj --locked-mode -r win-x64 -p:SelfContained=true -p:PublishReadyToRun=true
dotnet publish Rayhoon.csproj --no-restore -c Release -r win-x64 --self-contained true -p:PublishReadyToRun=true -p:DebugType=None -o .build/publish
if (!(Test-Path .build/publish/rayhoon_core.dll)) { throw "Missing Rust search engine" }
Test-Rayhoon .build/publish/Rayhoon.exe .build/report
if (!$Package) { return }

New-Item -ItemType Directory -Force dist | Out-Null
$compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
if (!(Test-Path $compiler)) { $compiler = (Get-Command ISCC.exe).Source }
& $compiler /Qp setup.iss
$zip = Join-Path $PWD 'dist/Rayhoon-Portable-x64.zip'
if (Test-Path $zip) { [IO.File]::Delete($zip) }
[IO.Compression.ZipFile]::CreateFromDirectory((Resolve-Path .build/publish).Path, $zip,
    [IO.Compression.CompressionLevel]::Fastest, $false)
$files = Get-Item dist/Rayhoon-Setup-x64.exe, dist/Rayhoon-Portable-x64.zip
$files | ForEach-Object { (Get-FileHash $_.FullName).Hash.ToLowerInvariant() + '  ' + $_.Name } |
    Set-Content -Encoding ascii dist/SHA256SUMS

if ($env:GITHUB_ACTIONS -eq 'true') {
    # Install into this job's disposable directory and verify both distributions.
    $install = Join-Path $env:RUNNER_TEMP 'Rayhoon Install'
    $setup = Start-Process dist/Rayhoon-Setup-x64.exe -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',('/DIR="' + $install + '"')) -Wait -PassThru
    if ($setup.ExitCode -ne 0) { throw "Setup failed with exit code $($setup.ExitCode)" }
    Test-Rayhoon (Join-Path $install Rayhoon.exe) .build/installed-check
    $portable = Join-Path $env:RUNNER_TEMP 'Rayhoon Portable'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $portable)
    Test-Rayhoon (Join-Path $portable Rayhoon.exe) .build/portable-check
}
