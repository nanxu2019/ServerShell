$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$ndk = $env:OHOS_NATIVE_HOME
if ([string]::IsNullOrWhiteSpace($ndk) -and (-not [string]::IsNullOrWhiteSpace($env:DEVECO_STUDIO_HOME))) {
    $ndk = Join-Path $env:DEVECO_STUDIO_HOME "sdk\default\openharmony\native"
}
if ([string]::IsNullOrWhiteSpace($ndk)) {
    throw "Set OHOS_NATIVE_HOME (or DEVECO_STUDIO_HOME) to the OHOS NDK directory before running this script."
}
$clang = Join-Path $ndk "llvm\bin\clang.exe"
$ar = Join-Path $ndk "llvm\bin\llvm-ar.exe"

if (-not (Test-Path $clang)) {
    throw ("OHOS NDK clang not found: {0}. Set OHOS_NATIVE_HOME or DEVECO_STUDIO_HOME." -f $clang)
}

function Build-RustOhosTarget {
    param(
        [Parameter(Mandatory = $true)][string]$RustTarget,
        [Parameter(Mandatory = $true)][string]$LlvmTriplet,
        [Parameter(Mandatory = $true)][string]$AbiDir
    )

    $upper = $RustTarget.ToUpperInvariant().Replace('-', '_')
    $lower = $RustTarget.Replace('-', '_')
    Set-Item -Path ("Env:CARGO_TARGET_" + $upper + "_LINKER") -Value $clang
    Set-Item -Path ("Env:CARGO_TARGET_" + $upper + "_AR") -Value $ar
    Set-Item -Path ("Env:CC_" + $lower) -Value $clang
    Set-Item -Path ("Env:AR_" + $lower) -Value $ar
    $env:RUSTFLAGS = "--cfg ohos -C link-arg=--target=$LlvmTriplet -C link-arg=-fuse-ld=lld"

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    cargo +nightly build --release --target $RustTarget -Z build-std=std,panic_abort
    $ErrorActionPreference = $previousErrorAction
    if ($LASTEXITCODE -ne 0) {
        throw ("cargo build failed for {0}" -f $RustTarget)
    }

    $out = Join-Path $root "entry\libs\$AbiDir"
    New-Item -ItemType Directory -Path $out -Force | Out-Null
    Copy-Item "target\$RustTarget\release\libsbm_ssh.so" (Join-Path $out "libsbm_ssh.so") -Force
    Write-Host ("Generated: {0}\libsbm_ssh.so" -f $out)
}

Push-Location (Join-Path $root "crates\sbm_ssh")
try {
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    rustup target add aarch64-unknown-linux-ohos x86_64-unknown-linux-ohos *>$null
    $ErrorActionPreference = $previousErrorAction
    Build-RustOhosTarget -RustTarget "aarch64-unknown-linux-ohos" -LlvmTriplet "aarch64-linux-ohos" -AbiDir "arm64-v8a"
    Build-RustOhosTarget -RustTarget "x86_64-unknown-linux-ohos" -LlvmTriplet "x86_64-linux-ohos" -AbiDir "x86_64"
} finally {
    Pop-Location
}
