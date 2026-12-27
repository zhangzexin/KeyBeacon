#Requires -Version 7.0
param([string] $Tag = '')

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$target = 'x86_64-pc-windows-msvc'
$zipName = 'KeyBeacon-Windows-x64.zip'
$dist = Join-Path $PSScriptRoot 'target/package'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("KeyBeacon-" + [guid]::NewGuid())
$stage = Join-Path $temp 'portable'
$verify = Join-Path $temp 'verify'

$priorTarget = $env:CARGO_TARGET_DIR
$priorFlags = $env:CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_RUSTFLAGS
Push-Location $PSScriptRoot
try {
    $env:CARGO_TARGET_DIR = Join-Path $PSScriptRoot 'target'
    $metadata = cargo metadata --locked --format-version 1 --filter-platform $target
    if ($LASTEXITCODE) { throw 'Cannot resolve locked dependencies' }
    $packages = (($metadata -join [Environment]::NewLine) | ConvertFrom-Json).packages
    $app = $packages | Where-Object name -eq 'keybeacon'
    if ($Tag -and $Tag -cne "windows-v$($app.version)") {
        throw "Release tag must match Cargo.toml (windows-v$($app.version))"
    }

    cargo test --locked --target $target
    if ($LASTEXITCODE) { throw 'Tests failed' }
    # Link the MSVC runtime into the executable so a clean PC needs no redist.
    $env:CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_RUSTFLAGS = '-C target-feature=+crt-static'
    cargo build --release --locked --target $target
    if ($LASTEXITCODE) { throw 'Release build failed' }

    New-Item -ItemType Directory -Path $stage, $verify, $dist -Force | Out-Null
    $exe = Join-Path $stage 'KeyBeacon.exe'
    Copy-Item "target/$target/release/keybeacon.exe" $exe
    Copy-Item 'README.md', 'README_EN.md', '../LICENSE', '../NOTICE' $stage
    foreach ($pkg in $packages | Where-Object { $_.source }) {
        $licenses = @(Get-ChildItem (Split-Path $pkg.manifest_path) -File |
            Where-Object Name -Match '^(LICENSE|COPYING|NOTICE)')
        if (!$licenses.Count) { throw "Missing license for $($pkg.name)" }
        $folder = Join-Path $stage "third-party/$($pkg.name)-$($pkg.version)"
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        foreach ($license in $licenses) { Copy-Item -LiteralPath $license.FullName -Destination $folder }
    }

    $zip = Join-Path $dist $zipName
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, (Join-Path $temp $zipName))
    Expand-Archive -LiteralPath (Join-Path $temp $zipName) -DestinationPath $verify
    foreach ($file in 'KeyBeacon.exe','README.md','README_EN.md','LICENSE','NOTICE','third-party') {
        if (!(Test-Path -LiteralPath (Join-Path $verify $file))) { throw "Missing $file in ZIP" }
    }
    $check = Start-Process (Join-Path $verify 'KeyBeacon.exe') -ArgumentList '--check' -WorkingDirectory $verify -PassThru
    if (!$check.WaitForExit(30000)) {
        $check.Kill()
        throw 'Packaged executable timed out'
    }
    if ($check.ExitCode -ne 0) { throw "Packaged icon or shader check failed ($($check.ExitCode))" }
    Move-Item -LiteralPath (Join-Path $temp $zipName) -Destination $zip -Force
    $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    # A CRLF terminator becomes part of the filename in macOS shasum -c.
    [IO.File]::WriteAllText("$zip.sha256", "$hash  $zipName`n", [Text.Encoding]::ASCII)
    Write-Host "Verified $zip ($hash)"
} finally {
    $env:CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_RUSTFLAGS = $priorFlags
    $env:CARGO_TARGET_DIR = $priorTarget
    Pop-Location
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
