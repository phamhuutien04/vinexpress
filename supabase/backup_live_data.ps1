<#
.SYNOPSIS
    Sao lưu dự phòng toàn bộ cơ sở dữ liệu Supabase (Schema + Data + Auth)
    và Edge Functions của dự án VinExpress về thư mục backups/.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\supabase\backup_live_data.ps1
#>
param(
    [string]$DbUrl = ""
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$backupDir = Join-Path $repoRoot "backups\vinexpress_$timestamp"

# Doc phien ban PostgreSQL va pooler URL da link cua project (neu co)
$pgVerFile = Join-Path $repoRoot "supabase\.temp\postgres-version"
$poolerFile = Join-Path $repoRoot "supabase\.temp\pooler-url"
$serverMajor = 17
if (Test-Path $pgVerFile) {
    $rawVer = (Get-Content $pgVerFile -Raw).Trim()
    if ($rawVer -match '^(\d+)') { $serverMajor = [int]$Matches[1] }
}
$defaultPoolerUrl = ""
if (Test-Path $poolerFile) {
    $defaultPoolerUrl = (Get-Content $poolerFile -Raw).Trim()
}

# Tim pg_dump phien ban cao nhat trong Program Files hoac PATH
$candidates = @()
$candidates += Get-ChildItem "C:\Program Files\PostgreSQL\*\bin\pg_dump.exe" -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty FullName
$pgDumpCmd = Get-Command pg_dump -ErrorAction SilentlyContinue
if ($pgDumpCmd) { $candidates += $pgDumpCmd.Source }
$candidates = $candidates | Select-Object -Unique

$pgDumpPath = $null
$pgDumpMajor = 0
foreach ($cand in $candidates) {
    try {
        $verOut = & $cand --version 2>$null
        if ($verOut -match '(\d+)\.\d+') {
            $maj = [int]$Matches[1]
            if ($maj -gt $pgDumpMajor) {
                $pgDumpMajor = $maj
                $pgDumpPath = $cand
            }
        }
    } catch {}
}

$hasDocker = $null -ne (Get-Command docker -ErrorAction SilentlyContinue)

if (-not $pgDumpPath -and -not $hasDocker) {
    Write-Host ""
    Write-Host "MAY CHUA CAI pg_dump (PostgreSQL $serverMajor)!" -ForegroundColor Red
    Write-Host "Hay chay lenh sau de cai dung ban PostgreSQL ${serverMajor}:" -ForegroundColor Yellow
    Write-Host "  winget install --id PostgreSQL.PostgreSQL.$serverMajor -e" -ForegroundColor Green
    Write-Host "Cai xong dong/mo lai PowerShell roi chay lai script nay." -ForegroundColor Yellow
    exit 1
}

if ($pgDumpPath -and $pgDumpMajor -lt $serverMajor) {
    Write-Host ""
    Write-Host "LECH PHIEN BAN POSTGRESQL!" -ForegroundColor Red
    Write-Host "Server Supabase dang chay PostgreSQL $serverMajor, nhung pg_dump tren may chi la ban $pgDumpMajor ($pgDumpPath)." -ForegroundColor Yellow
    Write-Host "pg_dump $pgDumpMajor se bi tu choi khi ket noi len server $serverMajor." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Hay cai ban PostgreSQL ${serverMajor} bang 1 lenh:" -ForegroundColor Cyan
    Write-Host "  winget install --id PostgreSQL.PostgreSQL.$serverMajor -e" -ForegroundColor Green
    Write-Host "Cai xong dong/mo lai PowerShell roi chay lai script nay." -ForegroundColor Yellow
    exit 1
}

Write-Host ""
Write-Host "=== BACKUP DU PHONG SUPABASE VINEXPRESS ===" -ForegroundColor Cyan

if ([string]::IsNullOrWhiteSpace($DbUrl)) {
    if (-not [string]::IsNullOrWhiteSpace($defaultPoolerUrl)) {
        Write-Host "Da tim thay Session Pooler mac dinh cua project:" -ForegroundColor Green
        Write-Host "  $defaultPoolerUrl" -ForegroundColor Gray
        $inputUrl = Read-Host "Nhan Enter de dung dia chi nay (hoac dan URI khac)"
        $DbUrl = if ([string]::IsNullOrWhiteSpace($inputUrl)) { $defaultPoolerUrl } else { $inputUrl.Trim() }
    } else {
        $DbUrl = (Read-Host "Dan Database URI (postgresql://...)").Trim()
    }
}

if ([string]::IsNullOrWhiteSpace($DbUrl) -or $DbUrl -notmatch '^postgres(ql)?://') {
    Write-Host "URI khong hop le (phai bat dau bang postgresql://)." -ForegroundColor Red
    exit 1
}

# Tach phan mat khau khoi URI (neu co placeholder) va nhap rieng qua PGPASSWORD
$plainPwd = $null
if ($DbUrl -match ':(?:\[YOUR[^\]]*PASSWORD\])@') {
    $DbUrl = $DbUrl -replace ':\[YOUR[^\]]*PASSWORD\]@', '@'
}

# Neu URI chua co mat khau trong chuoi, hoi mat khau va truyen bang PGPASSWORD (khong bao gio loi ky tu @, #, $)
if ($DbUrl -notmatch '^postgres(ql)?://[^:@/]+:[^@/]+@') {
    $securePwd = Read-Host "Nhap mat khau Database Supabase (an khi go)" -AsSecureString
    $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePwd)
    try {
        $plainPwd = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    } finally {
        [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
    if ([string]::IsNullOrWhiteSpace($plainPwd)) {
        Write-Error "Mat khau khong duoc de trong."
        exit 1
    }
}

New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

$schemaFile = Join-Path $backupDir "01_schema_live.sql"
$dataFile = Join-Path $backupDir "02_data_auth_and_public.sql"
$fullSqlSource = Join-Path $repoRoot "supabase\backup_full_project_latest.sql"
$functionsSource = Join-Path $repoRoot "supabase\functions"
$configSource = Join-Path $repoRoot "lib\core\config\supabase_config.dart"

Write-Host "[1/4] Dang sao chep SQL khoi tao moi nhat & Edge Functions..." -ForegroundColor Cyan
if (Test-Path $fullSqlSource) {
    Copy-Item $fullSqlSource (Join-Path $backupDir "00_full_schema_from_repo.sql")
}
if (Test-Path $functionsSource) {
    Copy-Item $functionsSource (Join-Path $backupDir "edge_functions") -Recurse
}
if (Test-Path $configSource) {
    Copy-Item $configSource (Join-Path $backupDir "supabase_config.dart.bak")
}

$prevPgPassword = $env:PGPASSWORD
try {
    if ($null -ne $plainPwd) {
        $env:PGPASSWORD = $plainPwd
    }

    Write-Host "[2/4] Dang xuat schema bang pg_dump $pgDumpMajor..." -ForegroundColor Cyan
    & $pgDumpPath --schema-only --no-owner --no-privileges --schema=public -f $schemaFile --dbname=$DbUrl
    if ($LASTEXITCODE -ne 0) {
        throw "pg_dump schema that bai (ExitCode=$LASTEXITCODE). Kiem tra lai mat khau Database trong Project Settings -> Database."
    }

    Write-Host "[3/4] Dang xuat du lieu (auth + public) dang INSERT bang pg_dump $pgDumpMajor..." -ForegroundColor Cyan
    & $pgDumpPath --data-only --column-inserts --no-owner --no-privileges --schema=auth --schema=public -f $dataFile --dbname=$DbUrl
    if ($LASTEXITCODE -ne 0) {
        throw "pg_dump data that bai (ExitCode=$LASTEXITCODE)."
    }
} finally {
    $env:PGPASSWORD = $prevPgPassword
}

Write-Host "[4/4] Dang tao file huong dan khoi phuc..." -ForegroundColor Cyan
$readme = @"
BAN BACKUP DU PHONG VINEXPRESS - $timestamp
============================================================

Noi dung thu muc backup:
- 00_full_schema_from_repo.sql : Toan bo bang + ham RPC moi nhat tu ma nguon
- 01_schema_live.sql           : Cau truc schema live tu Supabase cu
- 02_data_auth_and_public.sql  : Toan bo du lieu + tai khoan dang nhap (auth & public)
- edge_functions/              : 7 Edge Functions (PayOS, Agora, Tao nhan vien)
- supabase_config.dart.bak     : Cau hinh ket noi Supabase cu

CACH KHOI PHUC SANG PROJECT SUPABASE MOI:
1. Dat bien mat khau: `$env:PGPASSWORD = "<MAT_KHAU_PROJECT_MOI>"
2. Chay schema:
   psql "<NEW_SESSION_POOLER_URL>" -f 01_schema_live.sql
3. Do du lieu:
   psql "<NEW_SESSION_POOLER_URL>" -f 02_data_auth_and_public.sql
4. Deploy Edge Functions & cai Secrets (PAYOS_*, AGORA_*).
5. Cap nhat url & publishableKey trong lib/core/config/supabase_config.dart.
"@
Set-Content -Path (Join-Path $backupDir "HUONG_DAN_KHOI_PHUC.txt") -Value $readme -Encoding UTF8

Write-Host ""
Write-Host "HOAN TAT BACKUP TAI: $backupDir" -ForegroundColor Green
Get-ChildItem $backupDir | Select-Object Name, Length | Format-Table -AutoSize
