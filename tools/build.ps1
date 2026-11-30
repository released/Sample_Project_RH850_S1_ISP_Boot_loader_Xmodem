param([ValidateSet('boot','app','transfer','all')][string]$Kind='all',[string]$Project='', [string]$Compiler='')
$ErrorActionPreference='Stop'
$boot=Split-Path -Parent $PSScriptRoot;$base=Split-Path -Leaf $boot
$bus=($base -split '_')[-1]
if(!$Compiler){$Compiler=Join-Path ${env:ProgramFiles(x86)} 'Renesas Electronics\CS+\CC\CubeSuite+.exe'}
if(!(Test-Path -LiteralPath $Compiler)){throw 'Installed CS+ is required;use -Compiler to select CubeSuite+.exe.'}
$items=if($Kind -eq 'all'){@('boot','app','transfer')}else{@($Kind)}
foreach($item in $items){
    $folder=if($Project -and $Kind -ne 'all'){$Project}else{switch($item){
        boot{$boot}app{Join-Path (Split-Path -Parent $boot) ($base+'_app')}
        transfer{Join-Path (Split-Path -Parent $boot) ('Sample_Project_RH850_S1_'+$(if($bus -eq 'I2C'){'I2C_Slave_Transfer'}else{$bus+'_Transfer'}))}
    }}
    $folder=(Resolve-Path -LiteralPath $folder).Path;$name=Split-Path -Leaf $folder
    & (Join-Path $PSScriptRoot 'device_build.ps1') -Action prepare -Project $folder -Kind $item
    $logs=Join-Path $folder 'tmp\build';[IO.Directory]::CreateDirectory($logs)|Out-Null
    $log=Join-Path $logs ($item+'_rebuild.log')
    $p=Start-Process -FilePath $Compiler -ArgumentList ('/br "'+(Join-Path $folder ($name+'.mtpj'))+'"') -WindowStyle Hidden -PassThru -Wait -RedirectStandardOutput $log -RedirectStandardError ($log+'.stderr')
    $result=[IO.File]::ReadAllText($log);$result -split '\r?\n'|Select-Object -Last 16|Write-Host
    if(($null -ne $p.ExitCode -and $p.ExitCode -ne 0) -or $result -notmatch 'Build ended\(Error:0, Warning:\d+\)' -or $result -match 'Failed:[1-9]'){throw ('RH850 serial build/post-build failed: '+$log)}
    & (Join-Path $PSScriptRoot 'device_build.ps1') -Action post -Project $folder -Kind $item
}
Write-Host 'PASS selected RH850 serial linked-image/build guards. Hardware NOT RUN.'