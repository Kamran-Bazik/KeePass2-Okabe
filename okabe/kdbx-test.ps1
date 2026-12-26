# Test databases only: random entries and a throwaway password. Runs in Windows PowerShell 5.1 (.NET Framework).
#   -Mode write|read   -App <folder with KeePass-Okabe.exe or the author's KeePass.exe>   -Dir <test folder>   [-NoNative]
param([string]$Mode, [string]$App, [string]$Dir, [switch]$NoNative)
$ErrorActionPreference = 'Stop'
$exe = Join-Path $App 'KeePass-Okabe.exe'
if (-not (Test-Path $exe)) { $exe = Join-Path $App 'KeePass.exe' }
$asm = [Reflection.Assembly]::LoadFrom($exe)
"{0} | {1}-bit | {2} | native={3}" -f $Mode, (8 * [IntPtr]::Size), $asm.FullName, (-not $NoNative)
[KeePassLib.Native.NativeLib]::AllowNative = -not $NoNative
[KeePassLib.Cryptography.SelfTest]::Perform()   # KeePass's own test vectors; throws when one is wrong
'self-test passed'

$pass = 'throwaway-Test-pw-\u00e4\u4e2d'
$text = -join ('p', [char]0xE4, [char]0x4E2D, [char]0x0633, ' <&"''> ', "line1`r`nline2")
$blob = New-Object byte[] 300000
for ($i = 0; $i -lt $blob.Length; $i++) { $blob[$i] = ($i * 7 + ($i -shr 8)) -band 255 }

function New-Key([string]$p) {
  $k = New-Object KeePassLib.Keys.CompositeKey
  $k.AddUserKey((New-Object KeePassLib.Keys.KcpPassword($p)))
  $k
}
function Need($ok, [string]$what) { if (-not $ok) { throw "FAILED: $what" } }
function New-Ps([bool]$prot, [string]$s) { New-Object KeePassLib.Security.ProtectedString($prot, $s) }

$ns = 'KeePassLib.Cryptography.KeyDerivation'
$a2 = $asm.GetType("$ns.Argon2Type")
$cases = @(
  @{ N = 'argon2d-aes';       K = [Activator]::CreateInstance($asm.GetType("$ns.Argon2Kdf"), @([Enum]::Parse($a2, 'D')));  C = (New-Object KeePassLib.Cryptography.Cipher.StandardAesEngine) },
  @{ N = 'argon2id-chacha20'; K = [Activator]::CreateInstance($asm.GetType("$ns.Argon2Kdf"), @([Enum]::Parse($a2, 'ID'))); C = (New-Object KeePassLib.Cryptography.Cipher.ChaCha20Engine) },
  @{ N = 'aeskdf-aes';        K = [Activator]::CreateInstance($asm.GetType("$ns.AesKdf"));                                C = (New-Object KeePassLib.Cryptography.Cipher.StandardAesEngine) }
)
foreach ($c in $cases) {
  $file = Join-Path $Dir ($c.N + '.kdbx')
  $ioc = [KeePassLib.Serialization.IOConnectionInfo]::FromPath($file)
  if ($Mode -eq 'write') {
    $db = New-Object KeePassLib.PwDatabase
    $db.New($ioc, (New-Key $pass))
    $db.DataCipherUuid = $c.C.CipherUuid
    $db.KdfParameters = $c.K.GetDefaultParameters()
    $g = New-Object KeePassLib.PwGroup($true, $true, 'Test group', [KeePassLib.PwIcon]::Folder)
    $db.RootGroup.AddGroup($g, $true)
    for ($i = 0; $i -lt 200; $i++) {
      $e = New-Object KeePassLib.PwEntry($true, $true)
      $e.Strings.Set('Title', (New-Ps $false "Entry $i"))
      $e.Strings.Set('Password', (New-Ps $true "$text $i"))
      $e.CustomData.Set('okabe', 'v4 field')   # only KDBX 4 can store this
      if ($i -eq 7) { $e.Binaries.Set('blob.bin', (New-Object KeePassLib.Security.ProtectedBinary($true, $blob))) }
      $g.AddEntry($e, $true)
    }
    $db.Save($null); $db.Close()
  }
  $h = [IO.File]::ReadAllBytes($file)
  Need ([BitConverter]::ToUInt32($h, 0) -eq 2594363651) "$($c.N): signature"
  Need ([BitConverter]::ToUInt16($h, 10) -eq 4) "$($c.N): file is KDBX 4"

  $db = New-Object KeePassLib.PwDatabase
  $db.Open($ioc, (New-Key $pass), $null)
  Need ($db.KdfParameters.KdfUuid.Equals($c.K.Uuid)) "$($c.N): KDF"
  Need ($db.DataCipherUuid.Equals($c.C.CipherUuid)) "$($c.N): cipher"
  $all = @($db.RootGroup.GetEntries($true))
  Need ($all.Count -eq 200) "$($c.N): 200 entries, got $($all.Count)"
  foreach ($e in $all) {
    $n = $e.Strings.ReadSafe('Title') -replace '^Entry ', ''
    Need ($e.Strings.ReadSafe('Password') -ceq "$text $n") "$($c.N): password of entry $n"
    Need ($e.CustomData.Get('okabe') -eq 'v4 field') "$($c.N): custom data of entry $n"
    if ($n -eq '7') {
      $b = $e.Binaries.Get('blob.bin').ReadData()
      Need ([Convert]::ToBase64String($b) -ceq [Convert]::ToBase64String($blob)) "$($c.N): attachment"
    }
  }
  $db.Close()

  $bad = $false
  try { $x = New-Object KeePassLib.PwDatabase; $x.Open($ioc, (New-Key 'wrong'), $null) } catch { $bad = $true }
  Need $bad "$($c.N): a wrong password must be refused"

  $h[$h.Length - 500] = $h[$h.Length - 500] -bxor 1
  $dam = Join-Path $Dir 'damaged.kdbx'; [IO.File]::WriteAllBytes($dam, $h)
  $bad = $false
  try { $x = New-Object KeePassLib.PwDatabase; $x.Open([KeePassLib.Serialization.IOConnectionInfo]::FromPath($dam), (New-Key $pass), $null) } catch { $bad = $true }
  Remove-Item $dam
  Need $bad "$($c.N): a damaged file must be refused"
  "OK $($c.N) $($h.Length) bytes"
}
$mods = @([Diagnostics.Process]::GetCurrentProcess().Modules | Where-Object { $_.ModuleName -like 'KeePassLibN*' })
if ($NoNative) { Need ($mods.Count -eq 0) 'native library must not be loaded' }
else { Need ($mods.Count -eq 1) 'native library must be loaded'; "native library: $($mods[0].FileName)" }
