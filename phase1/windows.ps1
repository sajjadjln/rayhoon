# PowerShell 7 from an x64 Visual Studio Developer shell
[CmdletBinding()]
param([switch]$Long,[switch]$CheckOnly)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
if ($CheckOnly) {
 foreach ($file in 'win.cpp','panel.rs','src/win_window.rs','Cargo.lock','titles.txt','workers.cjs','filter.rs','report.py'){
  if (!(Test-Path $file)){throw "Missing $file"}
 }
 Write-Output 'Suite files present'
 return
}
if (!$IsWindows -or [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64'){throw 'Windows x64 required'}
foreach ($cmd in 'cl','cargo','rustc','node','python'){Get-Command $cmd | Out-Null}
$out=Join-Path $PSScriptRoot ('windows-'+(Get-Date -Format yyyyMMdd-HHmmss))
New-Item $out -ItemType Directory | Out-Null
function Invoke-Checked([string]$Tool,[string[]]$Params,[string]$File){
 if ($File){& $Tool @Params | Set-Content -Encoding utf8NoBOM (Join-Path $out $File)}
 else {& $Tool @Params}
 if ($LASTEXITCODE -ne 0){throw "$Tool exited $LASTEXITCODE"}
}
@{
 os=Get-CimInstance Win32_OperatingSystem | Select-Object Caption,BuildNumber,TotalVisibleMemorySize
 cpu=Get-CimInstance Win32_Processor | Select-Object Name
 gpu=Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion,CurrentRefreshRate,CurrentHorizontalResolution,CurrentVerticalResolution
 power=powercfg /getactivescheme
 rust=rustc -V
 node=node -v
} | ConvertTo-Json -Depth 4 | Set-Content "$out/environment.json"
Invoke-Checked cargo @('test','--locked','--release','--bin','phase1')
Invoke-Checked cargo @('build','--locked','--release','--bin','phase1')
$rank='target/release/phase1.exe'
foreach ($mode in 'validate','stress','clean','holdout','replay'){
 Invoke-Checked $rank @('typo',$mode) "$mode.csv"
}
Invoke-Checked rustc @('-O','--crate-type','cdylib','--target','wasm32-unknown-unknown','filter.rs','-o',"$out/filter.wasm")
Copy-Item workers.cjs,integrity.cjs $out
Invoke-Checked node @("$out/integrity.cjs") 'integrity.log'
Invoke-Checked node @("$out/workers.cjs") 'workers.csv'
Invoke-Checked cl @('/nologo','/O2','/EHsc','/utf-8','win.cpp','user32.lib','gdi32.lib','psapi.lib',"/Fo$out/win.obj","/Fe$out/win.exe")
Invoke-Checked "$out/win.exe" @('bench') 'native.csv'
Invoke-Checked "$out/win.exe" @('input') 'input.csv'
Invoke-Checked cargo @('build','--locked','--release','--features','gpui','--bin','panel')
Invoke-Checked 'target/release/panel.exe' @('bench') 'gpui.csv'
if($Long){
 Invoke-Checked "$out/win.exe" @('cycles') 'cycles-win.csv'
 Invoke-Checked "$out/win.exe" @('idle') 'idle-win.csv'
}
Get-FileHash $rank,'target/release/panel.exe',"$out/win.exe",'titles.txt','Cargo.lock' | Select-Object Hash,@{n='File';e={Split-Path $_.Path -Leaf}} | Export-Csv "$out/hashes.csv" -NoTypeInformation
Invoke-Checked python @('report.py',$out) 'summary.txt'
Get-Content "$out/summary.txt"
Write-Output "Results saved in $out"
$checks=@('windows-check.py',$out)
if($Long){$checks+='--long'}
Invoke-Checked python $checks
