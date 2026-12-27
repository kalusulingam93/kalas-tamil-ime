# Builds the x64 and x86 DLLs into platforms/windows/dist.
# Needs: Visual Studio 2022 (Desktop C++), CMake, Rust with both MSVC targets.
$ErrorActionPreference = 'Stop'
$win  = Split-Path $PSScriptRoot
$root = Resolve-Path "$win/../.."
$env:RUSTFLAGS = '-C target-feature=+crt-static'

function Invoke-Checked { & $args[0] @($args[1..($args.Count - 1)]); if ($LASTEXITCODE) { throw "$($args[0]) failed" } }

foreach ($t in @(@{ Arch = 'x64'; Cmake = 'x64'; Rust = 'x86_64-pc-windows-msvc' },
                 @{ Arch = 'x86'; Cmake = 'Win32'; Rust = 'i686-pc-windows-msvc' })) {
    Invoke-Checked rustup target add $t.Rust
    Invoke-Checked cargo build --release --manifest-path "$root/Cargo.toml" -p kalas-tamil-ffi --target $t.Rust
    $lib   = "$root/target/$($t.Rust)/release/kalas_tamil_core.lib"
    $build = "$win/build/$($t.Arch)"
    Invoke-Checked cmake -S $win -B $build -A $t.Cmake "-DKTE_LIB=$lib"
    Invoke-Checked cmake --build $build --config Release
    $out = New-Item -ItemType Directory -Force "$win/dist/$($t.Arch)"
    Copy-Item "$build/Release/KalasTamilTypewriter.dll", "$root/layout/tamil-old-typewriter.json" $out
}
Write-Host "Built: $win\dist"
