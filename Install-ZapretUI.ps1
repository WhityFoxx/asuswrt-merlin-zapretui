# Run in Windows PowerShell from the extracted project directory.
[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [Parameter(Mandatory=$true)]
    [ValidatePattern('^[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*$')]
    [string]$Router,
    [ValidateRange(1,65535)][int]$Port=22
)
$ErrorActionPreference='Stop'
$package = Join-Path $PSScriptRoot 'dist\zapretui-0.3.0.tar.gz'
$manifest = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'dist\SHA256SUMS')
$hash = (Get-FileHash -LiteralPath $package -Algorithm SHA256).Hash.ToLowerInvariant()
if ($manifest.Trim() -cne "$hash  zapretui-0.3.0.tar.gz") {throw 'Local archive checksum mismatch.'}
Write-Host "Verified package $hash"
if (-not $PSCmdlet.ShouldProcess($Router,'Install ZapretUI and the bundled Zapret 2 engine')) {return}
$base = '/tmp/zapretui-' + [Guid]::NewGuid().ToString('N')
$scp = Get-Command scp.exe -CommandType Application
$ssh = Get-Command ssh.exe -CommandType Application
& $scp.Source -O -P $Port $package ("{0}:{1}.tgz" -f $Router,$base)
if ($LASTEXITCODE -ne 0) {throw 'SCP upload failed. Verify the router SSH login, fingerprint and port.'}
# Only a generated hex path and the local SHA-256 digest are interpolated here.
$remote = "set -e; umask 077; echo '$hash  $base.tgz' | sha256sum -c -; mkdir '$base'; tar -xzf '$base.tgz' -C '$base'; sh '$base/zapretui/install.sh'"
& $ssh.Source -p $Port $Router $remote
if ($LASTEXITCODE -ne 0) {throw 'The router returned an installation error. See the message above.'}
Write-Host 'Open VPN > Zapret and check the resource readings. A new engine is installed stopped.'
