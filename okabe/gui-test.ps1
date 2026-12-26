# Start the real program on a test database, look at it, close it normally. Windows PowerShell 5.1.
# -OldExe: an exe to leave in the folder as KeePass.exe, as after unzipping over an older copy.
param([string]$App, [string]$Db, [string]$Shot, [string]$OldExe)
$ErrorActionPreference = 'Stop'
$user = Join-Path $env:APPDATA 'KeePass'
if (Test-Path $user) { throw "$user exists before the test" }
$exe = Join-Path $App 'KeePass-Okabe.exe'
$cfg = Join-Path $App 'KeePass.config.xml'
$proof = Join-Path $App 'plugin-proof.txt'
$dll = Join-Path $App 'Plugins\OkabeTest.dll'
[void][Reflection.Assembly]::LoadFrom($exe)
if ($OldExe) {
  "== with $OldExe left in the folder as KeePass.exe, and existing settings"
  Copy-Item $OldExe (Join-Path $App 'KeePass.exe') -Force
  Remove-Item $proof, $Db
  [xml]$x = Get-Content $cfg
  $n = $x.Configuration.SelectSingleNode('Defaults/OptionsTabIndex')
  if (-not $n) {
    $f = $x.Configuration.SelectSingleNode('Defaults')
    if (-not $f) { $f = $x.DocumentElement.AppendChild($x.CreateElement('Defaults')) }
    $n = $f.AppendChild($x.CreateElement('OptionsTabIndex'))
  }
  $n.InnerText = '3'
  $x.Save($cfg)
} else {
  if (Test-Path $cfg) { throw 'the zip must not hold KeePass.config.xml' }
  # A small plugin: it asks for the assembly "KeePass", as every plugin does, and notes which file it got.
  $cs = Join-Path $env:TEMP 'OkabeTest.cs'
  Set-Content $cs @'
[assembly: System.Reflection.AssemblyProduct("KeePass Plugin")]
[assembly: System.Reflection.AssemblyTitle("OkabeTest")]
[assembly: System.Reflection.AssemblyVersion("1.0.0.0")]
namespace OkabeTest {
  public sealed class OkabeTestExt : KeePass.Plugins.Plugin {
    public override bool Initialize(KeePass.Plugins.IPluginHost host) {
      string dir = System.IO.Path.GetDirectoryName(System.Reflection.Assembly.GetEntryAssembly().Location);
      System.IO.File.WriteAllText(System.IO.Path.Combine(dir, "plugin-proof.txt"), typeof(KeePass.Plugins.Plugin).Assembly.Location);
      return host != null;
    }
  }
}
'@
  & "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:library "/out:$dll" "/r:$exe" /r:System.Windows.Forms.dll /r:System.Drawing.dll $cs
  if ($LASTEXITCODE) { throw 'the test plugin did not compile' }
}
$k = New-Object KeePassLib.Keys.CompositeKey
$k.AddUserKey((New-Object KeePassLib.Keys.KcpPassword('gui-throwaway')))
$d = New-Object KeePassLib.PwDatabase
$d.New([KeePassLib.Serialization.IOConnectionInfo]::FromPath($Db), $k)
$d.KdfParameters = (New-Object KeePassLib.Cryptography.KeyDerivation.Argon2Kdf).GetDefaultParameters()
$d.Save($null); $d.Close()
$before = if (Test-Path $cfg) { (Get-FileHash $cfg).Hash }
$p = Start-Process $exe -PassThru -ArgumentList "`"$Db`"", '-pw:gui-throwaway'
$title = ''; $net = @()
for ($i = 0; $i -lt 30; $i++) {
  Start-Sleep 2; $p.Refresh()
  if ($p.HasExited) { throw "KeePass ended early, code $($p.ExitCode)" }
  $title = $p.MainWindowTitle
  $net += @(Get-NetTCPConnection -OwningProcess $p.Id -ErrorAction SilentlyContinue)
  if ($i -ge 9 -and $title -like '*gui.kdbx*') { break }
}
"window title: $title"
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$r = [Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object Drawing.Bitmap $r.Width, $r.Height
[Drawing.Graphics]::FromImage($bmp).CopyFromScreen(0, 0, 0, 0, $bmp.Size)
$bmp.Save($Shot)
if ($title -notlike '*gui.kdbx*') { throw 'the test database did not open in the window' }
if ($net.Count) { $net | Format-Table | Out-String; throw 'KeePass opened a network connection' }
'no TCP connection seen'
$used = @($p.Modules | Where-Object { $_.FileName -like "$App*" } | ForEach-Object ModuleName)
"files of the folder in use: $($used -join ', ')"
if ($used -contains 'KeePass.exe') { throw 'the old KeePass.exe was loaded' }
[void]$p.CloseMainWindow()
if (-not $p.WaitForExit(30000)) { $p.Kill(); throw 'KeePass did not close' }
if (Test-Path $user) { Get-ChildItem $user -Recurse; throw "settings went to $user" }
if (-not (Test-Path $cfg) -or (Get-FileHash $cfg).Hash -eq $before) { throw 'the config beside the exe was not written' }
[xml]$x = Get-Content $cfg
if ($x.Configuration.Application.Start.CheckForUpdate -eq 'true') { throw 'update check is on' }
if ($OldExe -and $x.Configuration.Defaults.OptionsTabIndex -ne '3') { throw 'an existing setting was lost' }
if (Test-Path (Join-Path $App 'KeePass-Okabe.config.xml')) { throw 'settings went to a new file name' }
if (-not (Test-Path $proof)) { throw 'the test plugin was not loaded' }
if ((Get-Content $proof) -ne $exe) { throw "the plugin got another KeePass: $(Get-Content $proof)" }
'the test plugin works with this exe'
'config written beside the exe, nothing in %APPDATA%\KeePass, update check off'
