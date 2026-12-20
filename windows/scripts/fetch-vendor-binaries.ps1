$ErrorActionPreference = "Stop"

$RootDir = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$BinDir = Join-Path $RootDir "windows\Vendor\bin"
$TmpDir = Join-Path $RootDir "windows\Vendor\.tmp"

New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

Write-Host "==> Fetching Windows yt-dlp.exe..."
Invoke-WebRequest -Uri "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" -OutFile (Join-Path $BinDir "yt-dlp.exe")

Write-Host "==> Fetching Windows ffmpeg.exe & ffprobe.exe (BtbN Win64 GPL)..."
$FfmpegZip = Join-Path $TmpDir "ffmpeg.zip"
Invoke-WebRequest -Uri "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip" -OutFile $FfmpegZip
Expand-Archive -Path $FfmpegZip -DestinationPath (Join-Path $TmpDir "ffmpeg") -Force
$FfmpegExe = Get-ChildItem -Path (Join-Path $TmpDir "ffmpeg") -Filter "ffmpeg.exe" -Recurse | Select-Object -First 1
$FfprobeExe = Get-ChildItem -Path (Join-Path $TmpDir "ffmpeg") -Filter "ffprobe.exe" -Recurse | Select-Object -First 1
if (-not $FfmpegExe -or -not $FfprobeExe) { throw "Failed to locate ffmpeg.exe / ffprobe.exe in extracted archive" }
Copy-Item $FfmpegExe.FullName (Join-Path $BinDir "ffmpeg.exe") -Force
Copy-Item $FfprobeExe.FullName (Join-Path $BinDir "ffprobe.exe") -Force

Write-Host "==> Fetching Windows deno.exe..."
$DenoZip = Join-Path $TmpDir "deno.zip"
Invoke-WebRequest -Uri "https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip" -OutFile $DenoZip
Expand-Archive -Path $DenoZip -DestinationPath (Join-Path $TmpDir "deno") -Force
$DenoExe = Get-ChildItem -Path (Join-Path $TmpDir "deno") -Filter "deno.exe" -Recurse | Select-Object -First 1
if (-not $DenoExe) { throw "Failed to locate deno.exe in extracted archive" }
Copy-Item $DenoExe.FullName (Join-Path $BinDir "deno.exe") -Force

Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "==> Verifying Windows binaries..."
& (Join-Path $BinDir "yt-dlp.exe") --version
& (Join-Path $BinDir "ffmpeg.exe") -version | Select-Object -First 1
& (Join-Path $BinDir "ffprobe.exe") -version | Select-Object -First 1
& (Join-Path $BinDir "deno.exe") --version | Select-Object -First 1
