# Exercise staging, switching, rollback and removal in a disposable desktop.
# The simulated player uses local stubs and never opens the real app.
[CmdletBinding()]
param([string]$Movie120,[string]$Movie60)
$ErrorActionPreference='Stop'
$skill=Join-Path (Split-Path -Parent $PSScriptRoot) 'skills\codex-astral-boot'
$source=Join-Path $skill 'scripts\Windows.ps1'
$sandbox=Join-Path ([IO.Path]::GetTempPath()) ('Astral tests '+[Guid]::NewGuid().ToString('N'))
$desktop=Join-Path $sandbox 'Desktop'
$private=Join-Path $sandbox 'Profile'
$root=Join-Path $private '.codex-astral-boot'
$null=New-Item -ItemType Directory -Path $sandbox,$desktop,$private,(Join-Path $sandbox 'scripts'),(Join-Path $sandbox 'assets')
$script=Join-Path $sandbox 'scripts\Windows.ps1'
$code=[IO.File]::ReadAllText($source)
$code=$code.Replace('CodexAstralBoot.Install.1',('AstralFixture.'+[Guid]::NewGuid().ToString('N')))
$code=$code.Replace('$homeDir=[Environment]::GetFolderPath(''UserProfile'')','$homeDir=Join-Path (Split-Path -Parent $PSScriptRoot) ''Profile''')
$code=$code.Replace('$desktop=[Environment]::GetFolderPath(''DesktopDirectory'')','$desktop=Join-Path (Split-Path -Parent $PSScriptRoot) ''Desktop''')
if($code.Contains('::GetFolderPath(') -or !$code.Contains('PSScriptRoot) ''Profile''') -or !$code.Contains('PSScriptRoot) ''Desktop''')){throw 'Sandbox isolation failed.'}
[IO.File]::WriteAllText($script,$code)
foreach($item in 'app.manifest','media.json','AstralBoot.cs','orbit.ps1'){
    Copy-Item -LiteralPath (Join-Path $skill "assets\$item") -Destination (Join-Path $sandbox 'assets')
}
$fx=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
# Exercise the GUI-only target verifier using a harmless local executable.
$target=Join-Path $sandbox 'Codex.exe'
$stub=Join-Path $sandbox 'stub.cs'
[IO.File]::WriteAllText($stub,'class Stub { public static int Main(){return 0;} }')
& "$fx\csc.exe" /nologo /target:winexe "/out:$target" $stub
if($LASTEXITCODE){throw 'Fixture compilation failed.'}
$lnk=Join-Path $desktop 'Codex Astral.lnk'
$other=Join-Path $desktop 'Codex.lnk'
$movie=Join-Path $root 'startup.mp4'
$store=Join-Path $sandbox 'assets\media.json'
$catalog=Get-Content $store -Raw|ConvertFrom-Json
[IO.File]::WriteAllText($other,'unrelated')
$generated=!$Movie120 -and !$Movie60
if($generated){
    $Movie120=Join-Path $sandbox 'sample high.mp4'
    $Movie60=Join-Path $sandbox 'sample small.mp4'
    foreach($it in @(@($Movie120,'1440p120','2560x1440','120'),@($Movie60,'720p60','1280x720','60'))){
        $p=$it[0];$edition=$it[1]
        & ffmpeg -nostdin -v error -f lavfi -i ('color=c=navy:s='+$it[2]+':r='+$it[3]+':d=2') -pix_fmt yuv420p -c:v libx264 -preset ultrafast -threads 4 -movflags +faststart -n $p
        if($LASTEXITCODE){throw 'Fixture generation failed.'}
        $catalog.editions.$edition.bytes=(Get-Item $p).Length
        $catalog.editions.$edition.sha256=(Get-FileHash $p).Hash.ToLowerInvariant()
    }
    [IO.File]::WriteAllText($store,($catalog|ConvertTo-Json -Depth 5))
}
if(!$Movie60 -or !$Movie120){throw 'Provide both video paths or neither.'}
function Assert-Result($Ok,[string]$Label){
    if(!$Ok){throw "FAILED $Label"}
    Write-Host "PASS $Label"
}
function Expect-Rejection([scriptblock]$Run,[string]$Pattern){
    $reason=''
    try{& $Run | Out-Null}catch{$reason=$_.Exception.Message}
    Assert-Result ($reason -match $Pattern) "Rejected $Pattern ($reason)"
}
function Invoke-Simulation([string]$Mode,[string]$Options) {
    $testDir=Join-Path $sandbox 'sim'
    $params=@{FilePath=(Join-Path $testDir 'Sim.exe');WorkingDirectory=$testDir;PassThru=$true;WindowStyle='Hidden'}
    if($Options){$params.ArgumentList=$Options}
    $proc=Start-Process @params
    if(!$proc.WaitForExit(98000) -or $proc.ExitCode){throw 'Simulation failed.'}
    $file=if($Mode -eq 'preview'){'last-preview'}else{'last-session'}
    $report=Get-Content (Join-Path $testDir "logs\$file.json") -Raw|ConvertFrom-Json
    Write-Host "$Mode $($report.reason) dispatch=$($report.dispatch_seconds)"
    return $report
}
Write-Host ('Test directory '+$sandbox)
Assert-Result (!(& $script -Action Status|ConvertFrom-Json).installed) 'Initial state'
[IO.File]::WriteAllText($lnk,'user-owned shortcut')
Expect-Rejection {& $script -Action Install -Target $target -VideoPath $Movie120} 'unrelated'
Assert-Result ([IO.File]::ReadAllText($lnk) -eq 'user-owned shortcut') 'Preserve an unrelated namesake'
Remove-Item -LiteralPath $lnk
Expect-Rejection {& $script -Action Install -Target $target -VideoPath $Movie60 -Edition 1440p120} 'SHA-256'
Assert-Result (!(Test-Path $root)) 'Failed install is clean'
& $script -Action Install -VideoPath $Movie120 -Target $target
Assert-Result ((Test-Path $lnk) -and (Test-Path $movie)) 'Desktop entry and video created'
$info=& $script -Action Check|ConvertFrom-Json
Assert-Result ($info.verified -and $info.edition -eq '1440p120' -and $info.shortcut) 'Installed content verified'
$before=(Get-FileHash $lnk).Hash
& $script -Action Install
Assert-Result ((Get-FileHash $lnk).Hash -eq $before) 'Idempotent'
Expect-Rejection {& $script -Action Install -Edition 720p60 -VideoPath $Movie120} 'SHA-256'
Assert-Result ((Get-FileHash $movie).Hash -eq $catalog.editions.'1440p120'.sha256) 'Invalid switch preserves current movie'
$sim=New-Item -ItemType Directory -Path (Join-Path $sandbox 'sim')
& "$fx\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 /define:SIMULATE "/out:$($sim.FullName)\Sim.exe" "/r:$fx\WPF\WindowsBase.dll" "/r:$fx\WPF\PresentationCore.dll" "/r:$fx\WPF\PresentationFramework.dll" "/r:$fx\System.Xaml.dll" "/r:$fx\System.Web.Extensions.dll" "$sandbox\assets\AstralBoot.cs"
if($LASTEXITCODE){throw 'Simulation compilation failed.'}
$report=Invoke-Simulation 'missing' ''
Assert-Result ($report.reason -eq 'missing_media' -and $report.activation_succeeded) 'Media missing fallback'
$simVideo=Join-Path $sim.FullName 'startup.mp4'
[IO.File]::Copy($movie,$simVideo,$false)
$report=Invoke-Simulation 'cold' ''
Assert-Result ($report.dispatch_seconds -gt 0 -and $report.dispatch_seconds -lt 1 -and $report.activation_succeeded -and $report.completed -and $report.handoff_immediate -and $report.video_width -eq 2560) 'Cold start and full playback'
$report=Invoke-Simulation 'reuse' '--warm --skip-after 1'
Assert-Result ($report.activation_reused -and !$report.activation_attempted -and $report.reason -eq 'skipped') 'Reuse and skip'
$report=Invoke-Simulation 'preview' '--preview --skip-after 1'
Assert-Result ($report.preview -and !$report.activation_attempted -and $report.media_opened -and $report.reason -eq 'skipped') 'Preview does not activate Codex'
Remove-Item -LiteralPath $simVideo
& $script -Action Install -Edition 720p60 -VideoPath $Movie60
Assert-Result ((Get-FileHash $movie).Hash -eq $catalog.editions.'720p60'.sha256 -and (Get-FileHash $lnk).Hash -eq $before) 'Switch edition in place'
Remove-Item -LiteralPath $movie
$report=& $script -Action Status |ConvertFrom-Json
Assert-Result ($report.installed -and !$report.media -and !$report.verified) 'Missing video is reported'
Expect-Rejection {& $script -Action Check} 'Film missing'
& $script -Action Install -VideoPath $Movie60
Assert-Result ((Get-FileHash $movie).Hash -eq $catalog.editions.'720p60'.sha256) 'Restore missing movie'
$extra=Join-Path $root 'unrelated.txt'
[IO.File]::WriteAllText($extra,'not ours')
Expect-Rejection {& $script -Action Uninstall} 'Extra files'
Assert-Result ((Test-Path $extra) -and (Test-Path $lnk)) 'Preserve unowned files'
Remove-Item -LiteralPath $extra
Remove-Item -LiteralPath $movie
& $script -Action Uninstall
Assert-Result (!(Test-Path $root) -and !(Test-Path $lnk) -and [IO.File]::ReadAllText($other) -eq 'unrelated') 'Clean uninstall preserves original shortcut'
Assert-Result (@(Get-ChildItem $private -Force).Count -eq 0) 'No staging residue'
& $script -Action Uninstall
