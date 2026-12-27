# Run in Windows PowerShell from the extracted project directory.
[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [Parameter(Mandatory=$true)]
    [ValidatePattern('^[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*$')]
    [string]$Router,
    [ValidateRange(1,65535)][int]$Port=22
)
$ErrorActionPreference='Stop'
$package = Join-Path $PSScriptRoot 'dist\zapretui-0.3.3.tar.gz'
$manifest = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'dist\SHA256SUMS')
# Windows PowerShell 5.1 propagates -WhatIf into Get-FileHash's path lookup.
$sha = [Security.Cryptography.SHA256]::Create()
try {
    $stream = [IO.File]::OpenRead($package)
    try { $hash = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
    finally { $stream.Dispose() }
} finally { $sha.Dispose() }
if ($manifest.Trim() -cne "$hash  zapretui-0.3.3.tar.gz") {throw 'Local archive checksum mismatch.'}
Write-Host "Verified package $hash"
if (-not $PSCmdlet.ShouldProcess($Router,'Install ZapretUI and the bundled Zapret 2 engine')) {return}
$base = '/tmp/zapretui-' + [Guid]::NewGuid().ToString('N')
$scp = Get-Command scp.exe -CommandType Application | Select-Object -First 1
$ssh = Get-Command ssh.exe -CommandType Application | Select-Object -First 1
& $scp.Source -O -P $Port $package ("{0}:{1}.tgz" -f $Router,$base)
if ($LASTEXITCODE -ne 0) {throw 'SCP upload failed. Verify the router SSH login, fingerprint and port.'}
# Only a generated hex path and the local SHA-256 digest are interpolated here.
$remote = "set -e; umask 077; mkdir '$base'; trap 'rm -f $base.tgz; rm -rf $base' EXIT; echo '$hash  $base.tgz' | sha256sum -c -; tar -xzf '$base.tgz' -C '$base'; sh '$base/zapretui/install.sh'"
& $ssh.Source -p $Port $Router $remote
if ($LASTEXITCODE -ne 0) {throw 'The router returned an installation error. See the message above.'}
Write-Host 'Open VPN > Zapret and check the resource readings. A new engine is installed stopped.'
