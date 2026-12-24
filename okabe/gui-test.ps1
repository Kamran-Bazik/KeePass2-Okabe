# Start the real program on a test database, look at it, close it normally. Windows PowerShell 5.1.
param([string]$App, [string]$Db, [string]$Shot)
$ErrorActionPreference = 'Stop'
$user = Join-Path $env:APPDATA 'KeePass'
if (Test-Path $user) { throw "$user exists before the test" }
[void][Reflection.Assembly]::LoadFrom((Join-Path $App 'KeePass.exe'))
$k = New-Object KeePassLib.Keys.CompositeKey
$k.AddUserKey((New-Object KeePassLib.Keys.KcpPassword('gui-throwaway')))
$d = New-Object KeePassLib.PwDatabase
$d.New([KeePassLib.Serialization.IOConnectionInfo]::FromPath($Db), $k)
$d.KdfParameters = (New-Object KeePassLib.Cryptography.KeyDerivation.Argon2Kdf).GetDefaultParameters()
$d.Save($null); $d.Close()
$cfg = Join-Path $App 'KeePass.config.xml'
$before = (Get-FileHash $cfg).Hash
$p = Start-Process (Join-Path $App 'KeePass.exe') -PassThru -ArgumentList "`"$Db`"", '-pw:gui-throwaway'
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
[void]$p.CloseMainWindow()
if (-not $p.WaitForExit(30000)) { $p.Kill(); throw 'KeePass did not close' }
if (Test-Path $user) { Get-ChildItem $user -Recurse; throw "settings went to $user" }
if ((Get-FileHash $cfg).Hash -eq $before) { throw 'the config beside the exe was not written' }
[xml]$x = Get-Content $cfg
if ($x.Configuration.Application.Start.CheckForUpdate -eq 'true') { throw 'update check is on' }
'config written beside the exe, nothing in %APPDATA%\KeePass, update check off'
