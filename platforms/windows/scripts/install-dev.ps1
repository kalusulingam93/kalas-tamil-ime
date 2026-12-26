# Developer install without the setup program. Run from an elevated PowerShell.
#   .\install-dev.ps1             install and add to the current user's keyboards
#   .\install-dev.ps1 -Uninstall  remove again
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$tip     = '0449:{E3BC993D-804F-4F9D-8D4A-8B350F5494DF}{06FA42D2-CAE5-4A9A-8DF1-AB0B7B9D26B8}'
$source  = "$(Split-Path $PSScriptRoot)\dist"
# Program Files is readable from app containers, which Start search needs.
$target  = "$env:ProgramFiles\KALAS\TamilTypewriter"
$regsvr  = @{ x64 = "$env:WINDIR\System32\regsvr32.exe"; x86 = "$env:WINDIR\SysWOW64\regsvr32.exe" }

function Register($arch, [string[]]$extra) {
    $p = Start-Process $regsvr[$arch] -ArgumentList (@('/s') + $extra + "`"$target\$arch\KalasTamilTypewriter.dll`"") -Wait -PassThru
    if ($p.ExitCode) { throw "regsvr32 ($arch) failed with $($p.ExitCode)" }
}

$languages = Get-WinUserLanguageList
if ($Uninstall) {
    foreach ($l in $languages) { [void]$l.InputMethodTips.Remove($tip) }
    Set-WinUserLanguageList $languages -Force
    'x64', 'x86' | ForEach-Object { Register $_ @('/u') }
    Remove-Item $target -Recurse -ErrorAction SilentlyContinue
    Write-Host 'Removed. Files still in use disappear after you sign out and run this again.'
    return
}

New-Item -ItemType Directory -Force $target | Out-Null
Copy-Item "$source\*" $target -Recurse -Force
'x64', 'x86' | ForEach-Object { Register $_ @() }

$tamil = $languages | Where-Object LanguageTag -like 'ta*' | Select-Object -First 1
if (-not $tamil) {
    $languages.Add('ta-IN')
    $tamil = $languages | Where-Object LanguageTag -like 'ta*' | Select-Object -First 1
    $tamil.InputMethodTips.Clear()   # otherwise Windows adds Tamil 99 as well
}
if (-not $tamil.InputMethodTips.Contains($tip)) { $tamil.InputMethodTips.Add($tip) }
Set-WinUserLanguageList $languages -Force
Write-Host 'Installed. Press Win+Space to switch.'
