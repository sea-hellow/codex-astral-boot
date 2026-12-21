# Windows PowerShell 5.1. All changes stay in the user's own launcher folder and one new link.
[CmdletBinding()]
param(
    [ValidateSet('Install','Preview','Status','Check','Uninstall','Download')][string]$Action='Status',
    [ValidateSet('1440p120','1440p60','720p120','720p60')][string]$Edition,
    [string]$VideoPath,
    [string]$OutputDirectory='.',
    [string]$Target
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
if([Environment]::OSVersion.Platform -ne 'Win32NT'){throw 'Use portable.py on macOS or Linux.'}
$assets=Join-Path (Split-Path -Parent $PSScriptRoot) 'assets'
$catalog=Get-Content -LiteralPath (Join-Path $assets 'media.json') -Raw -Encoding UTF8 |ConvertFrom-Json
$homeDir=[Environment]::GetFolderPath('UserProfile')
$desktop=[Environment]::GetFolderPath('DesktopDirectory')
if(!$homeDir -or !$desktop){throw 'A user profile and desktop are required.'}
$root=Join-Path $homeDir '.codex-astral-boot'
$link=Join-Path $desktop 'Codex Astral.lnk'
$exe='AstralBoot.exe'
$marker='codex-astral-boot/1'
$version='1.0.0'
$wsh=New-Object -ComObject WScript.Shell

function Assert-PlainItem([string]$Path,[bool]$Folder=$false) {
    $it=Get-Item -LiteralPath $Path -Force
    if(($it.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $it.PSIsContainer -ne $Folder){
        throw "Unexpected link or item: $Path"
    }
}
function Get-Digest([string]$Path) {
    Assert-PlainItem $Path
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-EditionInfo([string]$Key) {
    if($Key -cnotin @('1440p120','1440p60','720p120','720p60')){throw 'Unknown edition.'}
    $item=$catalog.editions.$Key
    if($catalog.release -cne ('v'+$version) -or $item.name -cne ('astral-vi-'+$Key+'.mp4') -or
       $item.sha256 -cnotmatch '^[0-9a-f]{64}$' -or [long]$item.bytes -le 4096){throw 'Invalid film catalog.'}
    return $item
}
function Assert-Film([string]$Path,$Item) {
    Assert-PlainItem $Path
    if((Get-Item -LiteralPath $Path).Length -ne [long]$Item.bytes -or (Get-Digest $Path) -ne $Item.sha256){
        throw 'Film size or SHA-256 mismatch. Check the selected edition and retry with a fresh download.'
    }
}
function Receive-Part([string]$Url,[string]$File,$Metadata) {
    $client=New-Object Net.WebClient
    $client.Headers['User-Agent']='Codex-Astral-Boot/1.0'
    $tls=[Net.ServicePointManager]::SecurityProtocol
    try{
        [Net.ServicePointManager]::SecurityProtocol=$tls -bor [Net.SecurityProtocolType]::Tls12
        for($attempt=1;$attempt -le 3;$attempt++){
            try{
                $client.DownloadFile($Url,$File)
                Assert-Film $File $Metadata
                return
            }catch{
                if(Test-Path -LiteralPath $File){Assert-PlainItem $File;Remove-Item -LiteralPath $File}
                if($attempt -eq 3){throw}
                Start-Sleep -Seconds (2*$attempt)
            }
        }
    }finally{[Net.ServicePointManager]::SecurityProtocol=$tls;$client.Dispose()}
}
function Copy-Film([string]$Folder,[string]$Key,[string]$Local) {
    $item=Get-EditionInfo $Key
    $destination=Join-Path $Folder 'startup.mp4'
    $source=$null
    if($Local){
        $source=(Resolve-Path -LiteralPath $Local).Path
        if(!(Test-Path -LiteralPath $source -PathType Container)){
            Assert-PlainItem $source
            [IO.File]::Copy($source,$destination,$false)
            Assert-Film $destination $item
            return
        }
        Assert-PlainItem $source $true
    }
    $base='https://github.com/sea-hellow/codex-astral-boot/releases/download/'+$catalog.release+'/'
    $split=$null -ne $item.PSObject.Properties['parts']
    if(!$split){
        if($source){
            $p=Join-Path $source $item.name
            Assert-PlainItem $p
            [IO.File]::Copy($p,$destination,$false)
        }else{
            Write-Host ("Downloading {0} ({1:N1} MiB)" -f $item.name,([long]$item.bytes/1MB))
            Receive-Part ($base+$item.name) $destination $item
        }
    }else{
        $sum=0L
        $serial=0
        foreach($part in $item.parts){
            $serial++
            if($part.name -cne ('{0}.{1:000}' -f $item.name,$serial) -or [long]$part.bytes -le 0 -or
               $part.sha256 -cnotmatch '^[0-9a-f]{64}$'){throw 'Invalid release part.'}
            $sum+=[long]$part.bytes
        }
        if($sum -ne [long]$item.bytes){throw 'Incorrect part sizes.'}
        $piece=Join-Path $Folder 'current.part'
        $stream=[IO.File]::Open($destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        try{
            $serial=0
            foreach($part in $item.parts){
                $serial++
                Write-Host ("{0}  {1}/{2}" -f $item.name,$serial,$item.parts.Count)
                if($source){
                    $path=Join-Path $source $part.name
                    Assert-Film $path $part
                }else{
                    Receive-Part ($base+$part.name) $piece $part
                    $path=$piece
                }
                $inputStream=[IO.File]::OpenRead($path)
                try{$inputStream.CopyTo($stream)}finally{$inputStream.Dispose()}
                if(!$source){Remove-Item -LiteralPath $piece}
            }
        }finally{
            $stream.Dispose()
            if(Test-Path -LiteralPath $piece){Assert-PlainItem $piece;Remove-Item -LiteralPath $piece}
        }
    }
    Assert-Film $destination $item
}
function Save-StandaloneFilm {
    $key=if($Edition){$Edition}else{'1440p120'}
    $info=Get-EditionInfo $key
    $folder=(Resolve-Path -LiteralPath $OutputDirectory).Path
    Assert-PlainItem $folder $true
    $dest=Join-Path $folder $info.name
    if(Test-Path -LiteralPath $dest){
        Assert-Film $dest $info
        return $dest
    }
    $temp=Join-Path $folder ('.astral-download-'+[Guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $temp
    $file=Join-Path $temp 'startup.mp4'
    try{
        Copy-Film $temp $key $VideoPath
        [IO.File]::Move($file,$dest)
        return $dest
    }finally{
        if(Test-Path -LiteralPath $file){Assert-PlainItem $file;Remove-Item -LiteralPath $file}
        [IO.Directory]::Delete($temp,$false)
    }
}
function Get-CodexTarget([string]$Specified) {
    if($Specified){
        $path=(Resolve-Path -LiteralPath $Specified).Path
        Assert-PlainItem $path
        if([IO.Path]::GetFileName($path) -ine 'Codex.exe' -or $path.StartsWith('\\')){throw 'Specify the local GUI Codex.exe.'}
        $reader=[IO.BinaryReader]::new([IO.File]::OpenRead($path))
        try{
            if($reader.ReadUInt16() -ne 0x5a4d){throw 'Invalid Windows executable.'}
            $reader.BaseStream.Position=60
            $reader.BaseStream.Position=$reader.ReadUInt32()
            if($reader.ReadUInt32() -ne 0x4550){throw 'Invalid PE signature.'}
            $reader.BaseStream.Position+=88
            if($reader.ReadUInt16() -ne 2){throw 'A desktop GUI executable is required. The terminal CLI cannot be used.'}
        }finally{$reader.Dispose()}
        return $path
    }
    $ids=@()
    if(Get-Command Get-StartApps -ErrorAction SilentlyContinue){
        $ids=@(Get-StartApps | Where-Object {$_.AppID -cmatch '^OpenAI\.Codex_[A-Za-z0-9]+!App$'} | ForEach-Object {$_.AppID})
    }
    if(!$ids.Count -and (Get-Command Get-AppxPackage -ErrorAction SilentlyContinue)){
        $ids=@(Get-AppxPackage -Name OpenAI.Codex | ForEach-Object {$_.PackageFamilyName+'!App'} |
            Where-Object {$_ -cmatch '^OpenAI\.Codex_[A-Za-z0-9]+!App$'})
    }
    if($ids.Count -ne 1){throw 'Install the Windows Codex desktop app or pass -Target with the full path to the GUI Codex.exe.'}
    return $ids[0]
}
function Build-Player([string]$Folder) {
    $fx=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
    $compiler=Join-Path $fx 'csc.exe'
    if(!(Test-Path -LiteralPath $compiler) -or !(Test-Path -LiteralPath "$fx\WPF\PresentationCore.dll")){
        throw '64-bit Windows with .NET Framework 4.8 and WPF is required.'
    }
    $options=@('/nologo','/platform:x64','/target:winexe','/optimize+','/codepage:65001',
        "/out:$Folder\$exe","/win32manifest:$assets\app.manifest",
        "/r:$fx\WPF\WindowsBase.dll","/r:$fx\WPF\PresentationCore.dll",
        "/r:$fx\WPF\PresentationFramework.dll","/r:$fx\System.Xaml.dll","/r:$fx\System.Web.Extensions.dll")
    $icon=Join-Path $Folder 'orbit.ico'
    try{
        & "$assets\orbit.ps1" -Destination $icon
        & $compiler @options "/win32icon:$icon" "$assets\AstralBoot.cs" | Out-Host
        if($LASTEXITCODE -ne 0){throw 'Player build failed.'}
    }finally{
        if(Test-Path -LiteralPath $icon){Assert-PlainItem $icon;Remove-Item -LiteralPath $icon}
    }
}
function Invoke-Player([string]$Folder,[string]$Mode) {
    $player=Join-Path $Folder $exe
    $proc=Start-Process -FilePath $player -WorkingDirectory $Folder -WindowStyle Hidden -ArgumentList $Mode -Wait -PassThru
    if($proc.ExitCode -ne 0){throw "Player failed $Mode. Check Windows media components and ensure the desktop target exists."}
    if($Mode -eq '--check'){
        $report=Get-Content -LiteralPath (Join-Path $Folder 'logs\last-check.json') -Encoding utf8 -Raw|ConvertFrom-Json
        if($report.reason -ne 'check_passed' -or $report.activation_attempted){throw 'Player check failed.'}
    }
}
function Assert-Link([string]$File) {
    Assert-PlainItem $File
    $shortcut=$wsh.CreateShortcut($File)
    if($shortcut.TargetPath -ine (Join-Path $root $exe) -or $shortcut.WorkingDirectory -ine $root -or
       $shortcut.Arguments -or $shortcut.Description -cne 'Codex Astral | Starflight VI'){
        throw 'Codex Astral.lnk already exists or was changed. Keeping it untouched.'
    }
}
function Get-InstallState {
    if(!(Test-Path -LiteralPath $root)){
        if(Test-Path -LiteralPath $link){throw 'An unrelated Codex Astral.lnk exists. Keeping it untouched.'}
        return $null
    }
    Assert-PlainItem $root $true
    $path=Join-Path $root 'install.json'
    Assert-PlainItem $path
    $state=Get-Content -LiteralPath $path -Raw -Encoding UTF8 |ConvertFrom-Json
    if($state.owner -cne $marker){throw 'The destination belongs to another program.'}
    if((Get-Digest (Join-Path $root $exe)) -ne $state.player -or
       (Get-Digest (Join-Path $root 'target.txt')) -ne $state.target){throw 'Changed launcher or target. No files modified.'}
    if(Test-Path -LiteralPath $link){Assert-Link $link}
    $spec=Get-EditionInfo $state.edition
    $film=Join-Path $root 'startup.mp4'
    if(Test-Path -LiteralPath $film){Assert-Film $film $spec}
    elseif($Action -notin @('Install','Uninstall','Status')){throw 'Film missing. Use Install to restore the selected edition.'}
    return $state
}
function Assert-SafeFolder([string]$Folder) {
    if([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Folder)) -ine $homeDir -or
       [IO.Path]::GetFileName($Folder) -cnotmatch '^\.codex-astral-boot(?:\.(stage|old)\.[a-f0-9]{32})?$'){
        throw 'Path outside the managed installation.'
    }
    Assert-PlainItem $Folder $true
    foreach($f in Get-ChildItem -LiteralPath $Folder -Force){
        if($f.Name -eq 'logs'){
            Assert-PlainItem $f.FullName $true
            foreach($log in Get-ChildItem -LiteralPath $f.FullName -Force){
                if($log.Name -notin @('last-check.json','last-session.json','last-preview.json')){throw 'Extra log file. Keeping the folder.'}
                Assert-PlainItem $log.FullName
            }
        }elseif($f.Name -in @($exe,'install.json','target.txt','startup.mp4','entry.lnk')){
            Assert-PlainItem $f.FullName
            if($f.Name -eq 'entry.lnk' -and $Folder -ieq $root){throw 'Unexpected shortcut in runtime.'}
        }else{throw 'Extra files in launcher folder. Keeping the folder.'}
    }
}
function Remove-ManagedFolder([string]$Folder) {
    Assert-SafeFolder $Folder
    $logs=Join-Path $Folder 'logs'
    if(Test-Path -LiteralPath $logs){
        foreach($log in 'last-check.json','last-preview.json','last-session.json'){
            $p=Join-Path $logs $log
            if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}
        }
        [IO.Directory]::Delete($logs,$false)
    }
    foreach($file in $exe,'startup.mp4','install.json','target.txt','entry.lnk'){
        $p=Join-Path $Folder $file
        if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}
    }
    [IO.Directory]::Delete($Folder,$false)
}
function Assert-PlayerIdle {
    if(Get-Process -Name 'AstralBoot' -ErrorAction SilentlyContinue){throw 'Wait for the intro to close before continuing.'}
}
function Invoke-AstralSetup {
    if($Action -eq 'Download'){return Save-StandaloneFilm}
    $state=Get-InstallState
    $hasLink=Test-Path -LiteralPath $link
    $hasMovie=Test-Path -LiteralPath (Join-Path $root 'startup.mp4') -PathType Leaf
    if($Action -eq 'Status' -or $Action -eq 'Check'){
        if(!$state){
            if($Action -eq 'Check'){throw 'Codex Astral is not installed.'}
            return '{"installed":false}'
        }
        if($Action -eq 'Check'){
            if(!$hasLink){throw 'The shortcut is missing. Run Install to restore it.'}
            Assert-SafeFolder $root
            Invoke-Player $root '--check'
        }
        return ([ordered]@{installed=$true;edition=$state.edition;shortcut=$hasLink;verified=($hasLink -and $hasMovie);media=$hasMovie;version=$state.version}|ConvertTo-Json -Compress)
    }
    if($Action -eq 'Uninstall'){
        if(!$state){return 'Not installed.'}
        Assert-PlayerIdle
        Assert-SafeFolder $root
        if($hasLink){Assert-Link $link;Remove-Item -LiteralPath $link -Force}
        Remove-ManagedFolder $root
        return 'Removed Codex Astral. The original Codex installation and shortcuts are unchanged.'
    }
    $key=if($Edition){$Edition}elseif($state){$state.edition}else{'1440p120'}
    Assert-PlayerIdle
    if($Action -eq 'Preview' -and $state -and $state.edition -eq $key -and !$VideoPath){
        Assert-SafeFolder $root
        Invoke-Player $root '--preview'
        return 'Preview closed. Codex activation was disabled.'
    }
    $targetValue=''
    if($Action -eq 'Install'){
        if($state){
            Assert-SafeFolder $root
            if(!$Target){$targetValue=(Get-Content -LiteralPath (Join-Path $root 'target.txt') -Raw -Encoding utf8).Trim()}
        }
        if(!$targetValue -or $targetValue -cmatch '^OpenAI\.Codex_'){$targetValue=Get-CodexTarget $Target}
        else{$targetValue=Get-CodexTarget $targetValue}
        if($state -and $hasLink -and $hasMovie -and $state.version -eq $version -and $state.edition -eq $key -and !$VideoPath -and
           $targetValue -ceq (Get-Content -LiteralPath (Join-Path $root 'target.txt') -Raw -Encoding utf8).Trim()){
            Invoke-Player $root '--check'
            return "Already installed and verified: Codex Astral $key."
        }
    }
    $stage=Join-Path $homeDir ('.codex-astral-boot.stage.'+[Guid]::NewGuid().ToString('N'))
    $backup=Join-Path $homeDir ('.codex-astral-boot.old.'+[Guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $stage
    try{
        Build-Player $stage
        $local=$VideoPath
        if(!$local -and $hasMovie -and $state -and $state.edition -eq $key){$local=Join-Path $root 'startup.mp4'}
        Copy-Film $stage $key $local
        if($Action -eq 'Preview'){
            Invoke-Player $stage '--preview'
            return 'Preview closed. Nothing installed.'
        }
        $config=Join-Path $stage 'target.txt'
        [IO.File]::WriteAllText($config,$targetValue,[Text.UTF8Encoding]::new($false))
        $doc=[ordered]@{owner=$marker;version=$version;edition=$key;player=(Get-Digest (Join-Path $stage $exe));target=(Get-Digest $config)}
        [IO.File]::WriteAllText((Join-Path $stage 'install.json'),($doc|ConvertTo-Json -Compress),[Text.UTF8Encoding]::new($false))
        Invoke-Player $stage '--check'
        Assert-PlayerIdle
        $moved=$false;$added=$false;$swapped=$false
        Assert-SafeFolder $stage
        if($state){
            $null=Get-InstallState
            Assert-SafeFolder $root
            [IO.Directory]::Move($root,$backup)
            $moved=$true
        }
        try{
            [IO.Directory]::Move($stage,$root)
            $swapped=$true
            if(!$hasLink){
                $tmp=Join-Path $root 'entry.lnk'
                $shortcut=$wsh.CreateShortcut($tmp)
                $shortcut.TargetPath=Join-Path $root $exe
                $shortcut.Description='Codex Astral | Starflight VI'
                $shortcut.WorkingDirectory=$root
                $shortcut.Save()
                Assert-Link $tmp
                [IO.File]::Move($tmp,$link)
                $added=$true
            }
            Assert-Link $link
            Invoke-Player $root '--check'
        }catch{
            if($added){Assert-Link $link;Remove-Item -LiteralPath $link -Force}
            if($swapped){[IO.Directory]::Move($root,$stage)}
            if($moved){[IO.Directory]::Move($backup,$root)}
            throw
        }
        if($moved){Remove-ManagedFolder $backup}
        return "Installed and verified: Codex Astral $key. Open the new desktop shortcut."
    }finally{
        if(Test-Path -LiteralPath $stage){Remove-ManagedFolder $stage}
    }
}
$mutex=[Threading.Mutex]::new($false,'Local\CodexAstralBoot.Install.1')
$locked=$false
try{
    try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
    if(!$locked){throw 'Another Codex Astral setup is running.'}
    Invoke-AstralSetup
}finally{
    if($locked){$mutex.ReleaseMutex()}
    $mutex.Dispose()
}
