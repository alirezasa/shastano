<#
.SYNOPSIS
  فعال‌سازی ورود با صفحه‌ی اختصاصی (Forms + LDAP روی Active Directory) برای سکوی نوآوری.

.DESCRIPTION
  پیش‌نیاز: Providerهای ShastanLdapMember و ShastanLdapRole در web.config وب‌اپلیکیشن، Security Token Service
  و Central Administration روی «همه‌ی» سرورهای شیرپوینت ثبت شده باشند (docs/02-authentication-fba-ldap.md بخش ۳ و ۴).
  این اسکریپت:
    1. وجود Providerها را در web.config وب‌اپلیکیشن (هر Zone) و Security Token Service بررسی می‌کند؛ بدون آن‌ها تغییری نمی‌دهد
    2. روی Zoneهای سایت (Zone = Auto: نشانی داخلی و عمومی از AAM) احراز هویت را تنظیم می‌کند:
         Authentication.Mode = Both  → Windows (شبکه‌ی داخلی، Crawl جست‌وجو) + Forms (LDAP)
         Authentication.Mode = Forms → فقط Forms (روی Zone Default همچنان Windows می‌ماند تا Crawl کار کند)
    3. صفحه‌ی ورود اختصاصی /_layouts/15/Shastan/login.aspx را تعیین می‌کند
  افزودن Role Claim گروه‌های AD به گروه‌های SHN-* با Install-ShastanPortal.ps1 انجام می‌شود (بعد از همین اسکریپت).

.EXAMPLE
  .\Set-ShastanFormsAuth.ps1 -WhatIfOnly
  .\Set-ShastanFormsAuth.ps1
#>
[CmdletBinding()]
param(
  [string]$ConfigPath = (Join-Path $PSScriptRoot 'shastan.config.json'),
  [switch]$WhatIfOnly
)
$ErrorActionPreference = 'Stop'
if (-not (Get-PSSnapin Microsoft.SharePoint.PowerShell -ErrorAction SilentlyContinue)) { Add-PSSnapin Microsoft.SharePoint.PowerShell }
function Write-Ok([string]$m) { Write-Host "    [OK] $m" -ForegroundColor Green }
function Write-Note([string]$m) { Write-Host "    [!] $m" -ForegroundColor Yellow }
. (Join-Path $PSScriptRoot 'ShastanCommon.ps1')

$config = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-ShastanConfig $config
$auth = Get-ShastanAuth $config
if (-not $auth.Forms) { Write-Note "Authentication.Mode = $($auth.Mode)؛ صفحه‌ی ورود اختصاصی لازم نیست. تغییری اعمال نشد."; return }

$site = Get-SPSite $config.SiteUrl
$wa = $site.WebApplication
$site.Dispose()
$zones = @(Resolve-ShastanZones $wa $config)
Write-Host "Web Application: $($wa.Name) ($($wa.Url))   Zone: $($zones -join ', ')   ورود: $($auth.Mode)"

# ---------------------------------------------------------------- ۱. بررسی Providerها در web.config
$problems = @()
$files = @()
foreach ($z in $zones) {
  $iis = $wa.IisSettings[$z]
  if (-not $iis) { $problems += "Zone $z در این Web Application گسترش داده نشده است."; continue }
  $files += (Join-Path $iis.Path.FullName 'web.config')
}
$files += Join-Path ([Microsoft.SharePoint.Utilities.SPUtility]::GetVersionedGenericSetupPath('WebServices\SecurityToken', 15)) 'web.config'
foreach ($file in ($files | Select-Object -Unique)) {
  if (-not (Test-Path $file)) { $problems += "فایل پیدا نشد: $file"; continue }
  $text = Get-Content $file -Raw
  foreach ($p in @($auth.MembershipProvider, $auth.RoleProvider)) {
    if ($text -notmatch ('name="' + [regex]::Escape($p) + '"')) { $problems += "Provider «$p» در $file ثبت نشده است." }
  }
}
if ($problems) {
  $problems | ForEach-Object { Write-Note $_ }
  $msg = "ابتدا Providerها را طبق docs/02-authentication-fba-ldap.md (بخش ۳ و ۴) در web.config ها (روی همه‌ی سرورهای وب) اضافه کنید. تغییری اعمال نشد."
  if ($WhatIfOnly) { Write-Note $msg; return }
  throw $msg
}
Write-Ok "Providerهای $($auth.MembershipProvider) و $($auth.RoleProvider) در web.config وب‌اپلیکیشن و STS ثبت شده‌اند (روی همین سرور)"
Write-Note 'web.config سایت Central Administration (برای People Picker) و سایر سرورهای وب را هم طبق راهنما به‌روز کنید.'

Write-Host "`nبرنامه:"
foreach ($z in $zones) {
  $withWin = $auth.Windows -or $z -eq [Microsoft.SharePoint.Administration.SPUrlZone]::Default
  Write-Host "    Zone $z : $(if ($withWin) { 'Windows (NTLM) + ' })Forms ($($auth.MembershipProvider) / $($auth.RoleProvider))، صفحه‌ی ورود $($auth.SignInPage)"
}
if ($WhatIfOnly) { Write-Note 'حالت WhatIfOnly: تغییری اعمال نشد.'; return }

# ---------------------------------------------------------------- ۲ و ۳. Zone و صفحه‌ی ورود
foreach ($z in $zones) {
  $providers = @()
  # Zone Default باید Windows داشته باشد (Crawl جست‌وجو و ابزارهای مدیریتی)
  if ($auth.Windows -or $z -eq [Microsoft.SharePoint.Administration.SPUrlZone]::Default) {
    $providers += New-SPAuthenticationProvider -UseWindowsIntegratedAuthentication -DisableKerberos
  }
  $providers += New-SPAuthenticationProvider -ASPNETMembershipProvider $auth.MembershipProvider -ASPNETRoleProviderName $auth.RoleProvider
  Set-SPWebApplication -Identity $wa -Zone $z -AuthenticationProvider $providers -SignInRedirectURL $auth.SignInPage
  Write-Ok "Zone $z : $(($providers | ForEach-Object { $_.DisplayName }) -join ' + ')، صفحه‌ی ورود $($auth.SignInPage)"
}
Write-Host "`nانجام شد. گام بعد: Install-ShastanPortal.ps1 (Role Claim گروه‌های AD در گروه‌های SHN-*)" -ForegroundColor Green
