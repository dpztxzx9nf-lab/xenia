param([Parameter(Mandatory=$true)][string]$OutputDirectory, [switch]$RunTests)
$ErrorActionPreference='Stop'
$source=$PSScriptRoot
$out=[IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Path $out -Force | Out-Null
$csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if(-not(Test-Path -LiteralPath $csc)){throw 'Windows .NET Framework compiler unavailable'}
& $csc /nologo /target:winexe /optimize+ /debug- /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll "/win32icon:$source\Xenia.ico" "/out:$out\XeniaLauncher.exe" "$source\UpdateCore.cs" "$source\Launcher.cs" "$source\UpdateTrust.cs"
if($LASTEXITCODE -ne 0){throw 'Launcher compilation failed'}
if($RunTests){
  foreach($fixture in @('FixtureOne','FixtureTwo')){
    & $csc /nologo /target:exe "/out:$out\$fixture.exe" "$source\$fixture.cs"
    if($LASTEXITCODE -ne 0){throw 'Fixture compilation failed'}
  }
  & $csc /nologo /target:exe /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll "/out:$out\UpdateTests.exe" "$source\UpdateCore.cs" "$source\UpdateTests.cs"
  if($LASTEXITCODE -ne 0){throw 'Updater tests compilation failed'}
  & $csc /nologo /target:exe /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll "/out:$out\VerifyBundle.exe" "$source\UpdateCore.cs" "$source\UpdateTrust.cs" "$source\VerifyBundle.cs"
  if($LASTEXITCODE -ne 0){throw 'Bootstrap verifier compilation failed'}
  $fixtureRun=Join-Path $out ('fixture-run-'+[Guid]::NewGuid().ToString('N'))
  & "$out\UpdateTests.exe" $fixtureRun "$out\FixtureOne.exe" "$out\FixtureTwo.exe"
  if($LASTEXITCODE -ne 0){throw 'Updater tests failed'}
}
