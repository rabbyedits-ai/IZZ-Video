$ErrorActionPreference = "Stop"

$RootDir = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$WinDir = Join-Path $RootDir "windows"
$SlnPath = Join-Path $WinDir "IZZVideo.Win.sln"
$AppCsproj = Join-Path $WinDir "IZZVideo.App\IZZVideo.App.csproj"
$VendorBin = Join-Path $WinDir "Vendor\bin"
$ExtSrc = Join-Path $RootDir "browser-extension"
$DistDir = Join-Path $WinDir "dist"
$PortableDir = Join-Path $DistDir "portable"
$ZipPath = Join-Path $DistDir "IZZVideo-Windows-Portable.zip"
$IssPath = Join-Path $WinDir "installer\IZZVideo.iss"

foreach ($exe in @("yt-dlp.exe", "ffmpeg.exe", "ffprobe.exe", "deno.exe")) {
    if (-not (Test-Path (Join-Path $VendorBin $exe))) {
        throw "Missing standalone Windows binary: $VendorBin\$exe (run fetch-vendor-binaries.ps1 first)"
    }
}

Write-Host "==> Running IZZ Video Windows unit & bridge tests..."
dotnet test $SlnPath -c Release --verbosity normal

Write-Host "==> Publishing self-contained win-x64 IZZVideo.exe..."
if (Test-Path $DistDir) { Remove-Item -Path $DistDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $PortableDir | Out-Null

dotnet publish $AppCsproj `
    -c Release `
    -r win-x64 `
    --self-contained true `
    -p:PublishSingleFile=true `
    -p:IncludeNativeLibrariesForSelfExtract=true `
    -p:EnableCompressionInSingleFile=true `
    -o $PortableDir

Get-ChildItem -Path $PortableDir -Filter "*.pdb" -Recurse | Remove-Item -Force -ErrorAction SilentlyContinue

Write-Host "==> Bundling Windows Vendor executables & BrowserExtension..."
$BinOut = Join-Path $PortableDir "bin"
New-Item -ItemType Directory -Force -Path $BinOut | Out-Null
Copy-Item (Join-Path $VendorBin "*.exe") $BinOut -Force
Copy-Item $ExtSrc (Join-Path $PortableDir "BrowserExtension") -Recurse -Force

$ReadmeTxt = @"
IZZ Video v2.0.0 — Windows (x64) Video, Audio & Thumbnail Downloader
by @izzedits.ai (https://www.instagram.com/izzedits.ai/)

QUICK START:
1. Run IZZVideo.exe (or use IZZVideo-Windows-Setup.exe for Start Menu shortcuts).
2. First Launch (Windows SmartScreen note):
   Because IZZ Video is free open-source software without a paid commercial Authenticode certificate, Windows Defender SmartScreen may display "Windows protected your PC" on first launch.
   Click "More info" -> "Run anyway".
3. Zero Python, yt-dlp, FFmpeg, or Deno setup needed — all executables are bundled in .\bin\.
4. Browser Extension (Connect Video):
   Click "Connect" inside IZZ Video -> "Reveal Extension Folder" -> open chrome://extensions (or edge://extensions / brave://extensions) -> turn on Developer mode -> Load unpacked -> select IZZVideo-BrowserExtension.
"@
Set-Content -Path (Join-Path $PortableDir "READ ME FIRST.txt") -Value $ReadmeTxt -Encoding UTF8

Write-Host "==> Creating IZZVideo-Windows-Portable.zip..."
Compress-Archive -Path (Join-Path $PortableDir "*") -DestinationPath $ZipPath -Force

Write-Host "==> Compiling IZZVideo-Windows-Setup.exe with Inno Setup..."
$Iscc = (Get-Command iscc.exe -ErrorAction SilentlyContinue)?.Source
if (-not $Iscc) {
    $DefaultIscc = "C:\Program Files (x86)\Inno Setup 6\ISCC.exe"
    if (Test-Path $DefaultIscc) { $Iscc = $DefaultIscc }
}
if (-not $Iscc) { throw "Inno Setup Compiler (ISCC.exe) not found." }

& $Iscc $IssPath

Write-Host "==> Done!"
Get-ChildItem -Path $DistDir -File | Select-Object Name, Length
