# Instalator KStore dla Windows 10 / 11 (PowerShell).
# Uzycie:
#   irm https://raw.githubusercontent.com/RedPands2221/kstore/main/windows/install.ps1 | iex
$ErrorActionPreference = "Stop"

$Repo = if ($env:KSTORE_REPO) { $env:KSTORE_REPO } else { "RedPands2221/kstore" }
$Arch = if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq "Arm64") { "arm64" } else { "amd64" }
$InstallDir = Join-Path $env:LOCALAPPDATA "Programs\KStore"
$ExeName = "kstore-windows-$Arch.exe"
$ExeDest = Join-Path $InstallDir "kstore.exe"

Write-Host "KStore dla Windows - wyszukiwanie najnowszego wydania ($Arch)..." -ForegroundColor Cyan
$Releases = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases?per_page=20" -Headers @{ "User-Agent" = "KStore-Windows-Installer" }
$Rel = $Releases | Where-Object { $_.tag_name -like "windows-v*" } | Select-Object -First 1
if (-not $Rel) {
    throw "Nie znaleziono wydania windows-v* w repozytorium $Repo."
}

$Asset = $Rel.assets | Where-Object { $_.name -eq $ExeName } | Select-Object -First 1
if (-not $Asset) {
    throw "Brak pliku $ExeName w wydaniu $($Rel.tag_name)."
}
$ShaAsset = $Rel.assets | Where-Object { $_.name -eq "$ExeName.sha256" } | Select-Object -First 1

New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
$TmpExe = Join-Path $env:TEMP $ExeName
Write-Host "Pobieranie $($Rel.tag_name) ($ExeName)..." -ForegroundColor Cyan
Invoke-WebRequest -Uri $Asset.browser_download_url -OutFile $TmpExe -UseBasicParsing

if ($ShaAsset) {
    $TmpSha = "$TmpExe.sha256"
    Invoke-WebRequest -Uri $ShaAsset.browser_download_url -OutFile $TmpSha -UseBasicParsing
    $Expected = ((Get-Content $TmpSha -Raw).Trim() -split '\s+')[0].ToLower()
    $Actual = (Get-FileHash -Path $TmpExe -Algorithm SHA256).Hash.ToLower()
    Remove-Item $TmpSha -Force -ErrorAction SilentlyContinue
    if ($Actual -ne $Expected) {
        Remove-Item $TmpExe -Force -ErrorAction SilentlyContinue
        throw "Blad weryfikacji sumy SHA-256 ($Actual != $Expected)."
    }
    Write-Host "Suma SHA-256 poprawna." -ForegroundColor Green
}

Move-Item -Path $TmpExe -Destination $ExeDest -Force

# Skroty w Menu Start i na Pulpicie
$Wsh = New-Object -ComObject WScript.Shell
$StartMenu = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\KStore.lnk"
$Desktop = Join-Path ([Environment]::GetFolderPath("Desktop")) "KStore.lnk"
foreach ($LnkPath in @($StartMenu, $Desktop)) {
    $Sc = $Wsh.CreateShortcut($LnkPath)
    $Sc.TargetPath = $ExeDest
    $Sc.WorkingDirectory = $InstallDir
    $Sc.Description = "KStore - sklep z aplikacjami dla Windows"
    $Sc.Save()
}

Write-Host ""
Write-Host "Zainstalowano KStore w: $ExeDest" -ForegroundColor Green
if (Get-Command winget -ErrorAction SilentlyContinue) {
    Write-Host "winget: dostepny" -ForegroundColor Green
} else {
    Write-Host "winget: nie znaleziono (zainstaluj App Installer z Microsoft Store)" -ForegroundColor Yellow
}
if (Get-Command scoop -ErrorAction SilentlyContinue) { Write-Host "scoop: dostepny" -ForegroundColor Green }
if (Get-Command choco -ErrorAction SilentlyContinue) { Write-Host "choco: dostepny" -ForegroundColor Green }
Write-Host "Uruchamiam KStore..."
Start-Process -FilePath $ExeDest
