<#
.SYNOPSIS
  راه‌اندازی سکوی نوآوری روی وب‌اپلیکیشن/دامنه‌ی جدید (سیستم داخلی)، بعد از انتقال لیست‌ها و کتابخانه‌ها با ShareGate.

.DESCRIPTION
  پیش‌نیاز: Site Collection مقصد ساخته شده، Alternate Access Mapping تنظیم شده، (برای صفحه‌ی ورود اختصاصی)
  Providerهای LDAP در web.config ها ثبت شده و لیست‌ها/کتابخانه‌ها با ShareGate منتقل شده‌اند.
  shastan.config.json را قبل از اجرا با نشانی و دامنه‌ی جدید پر کنید (docs/06-migration-internal.md).

  کارها (همه idempotent؛ اجرای دوباره ضرری ندارد):
    1. Set-ShastanFormsAuth.ps1 : Windows + Forms (LDAP) و صفحه‌ی ورود اختصاصی روی Zoneهای سایت (اگر Mode = Forms/Both)
    2. Install-ShastanPortal.ps1 : ستون‌ها، گروه‌ها (گروه‌های AD دامنه‌ی جدید + Role Claim برای ورود LDAP)، مجوزها،
       دسترسی ناشناس Zoneها، پوشه‌ی اختصاصی شرکت‌ها، صفحه‌ی خانه
    3. نشانی‌های مطلق قدیمی (srv-shp-web:8080، ...) در ستون‌های متنی/نشانی همه‌ی لیست‌ها به نشانی جدید تبدیل می‌شوند
    4. بررسی سلامت داده: آیتم‌های بیرون از پوشه‌ی شرکت، آیتم در پوشه‌ی شرکت دیگر، ارجاع به شرکت/مسئله‌ی ناموجود،
       شرکت بدون مجوز گروه AD، مورد محرمانه‌ی منتشرشده
    5. گزارش (و با -RemoveOldMembers حذف) اعضای دامنه‌ی قدیم در گروه‌های SHN-*
    6. Install-ShastanLayouts.ps1 + Deploy-ShastanFiles.ps1 + Test-ShastanAnonymous.ps1

.EXAMPLE
  .\Initialize-ShastanMigratedSite.ps1 -WhatIfOnly        # فقط گزارش؛ هیچ تغییری اعمال نمی‌شود
  .\Initialize-ShastanMigratedSite.ps1
  .\Initialize-ShastanMigratedSite.ps1 -SkipFormsAuth -SkipInstall -SkipDeploy -RemoveOldMembers
#>
[CmdletBinding()]
param(
  [string]$ConfigPath = (Join-Path $PSScriptRoot 'shastan.config.json'),
  # نام‌های میزبان قدیمی؛ پیش‌فرض: LegacyHosts در shastan.config.json
  [string[]]$OldHosts,
  # نام دامنه‌های قدیم (NetBIOS یا کامل)؛ پیش‌فرض: کلیدهای DomainMap در shastan.config.json
  [string[]]$OldDomain,
  # اعضای دامنه‌ی قدیم از گروه‌های SHN-* حذف شوند
  [switch]$RemoveOldMembers,
  # بدون پرسش ادامه بده حتی اگر لیست شرکت‌ها خالی است (نصب تازه، بدون انتقال داده)
  [switch]$AllowEmpty,
  [switch]$SkipFormsAuth,
  [switch]$SkipInstall,
  [switch]$SkipDeploy,
  [switch]$WhatIfOnly
)

$ErrorActionPreference = 'Stop'
if (-not (Get-PSSnapin Microsoft.SharePoint.PowerShell -ErrorAction SilentlyContinue)) { Add-PSSnapin Microsoft.SharePoint.PowerShell }
function Write-Step([string]$m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Write-Ok([string]$m) { Write-Host "    [OK] $m" -ForegroundColor Green }
function Write-Note([string]$m) { Write-Host "    [!] $m" -ForegroundColor Yellow }
. (Join-Path $PSScriptRoot 'ShastanCommon.ps1')

$config = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-ShastanConfig $config
$auth = Get-ShastanAuth $config
$apply = -not $WhatIfOnly
$listsJson = Join-Path $PSScriptRoot 'lists.json'
if (-not (Test-Path $listsJson)) { throw "lists.json یافت نشد؛ اسکریپت را از پوشه‌ی dist\sharepoint\provisioning (خروجی npm run build) اجرا کنید." }
$defs = Get-Content $listsJson -Raw -Encoding UTF8 | ConvertFrom-Json

# ---------------------------------------------------------------- ۰. بررسی مقصد
Write-Step 'سایت مقصد'
$web = Get-SPWeb $config.SiteUrl
$webApp = $web.Site.WebApplication
$zones = @(Resolve-ShastanZones $webApp $config)
Write-Host "    سایت: $($web.Url)   Web Application: $($webApp.Name) ($($webApp.Url))   Zone: $($zones -join ', ')   ورود: $($auth.Mode)"
if ($config.WebApplicationName -and $webApp.Name -ne $config.WebApplicationName) {
  Write-Note "نام وب‌اپلیکیشن «$($webApp.Name)» است، نه «$($config.WebApplicationName)»؛ SiteUrl را بررسی کنید."
}
Write-Host '    Alternate Access Mapping:'
Show-ShastanAlternateUrls $webApp
$siteUri = [Uri]([string]$config.SiteUrl)
$newBase = if ($config.PublicUrl) { ([Uri]([string]$config.PublicUrl)).GetLeftPart([UriPartial]::Authority) } else { $siteUri.GetLeftPart([UriPartial]::Authority) }
$aamHosts = @($webApp.AlternateUrls | Where-Object { $_.Uri } | ForEach-Object { $_.Uri.Host.ToLower() })
if ($aamHosts -notcontains $siteUri.Host.ToLower()) { Write-Note "میزبان $($siteUri.Host) در AAM این وب‌اپلیکیشن نیست؛ ابتدا AAM را اصلاح کنید." }
if ($config.PublicUrl -and $aamHosts -notcontains ([Uri]([string]$config.PublicUrl)).Host.ToLower()) { Write-Note "نشانی عمومی $($config.PublicUrl) در AAM این وب‌اپلیکیشن نیست." }

if (-not $OldHosts) { $OldHosts = @($config.LegacyHosts) }
$OldHosts = @($OldHosts | Where-Object { $_ } | ForEach-Object { ([string]$_).Trim().ToLower() } |
  Where-Object { $_ -and $aamHosts -notcontains $_ } | Select-Object -Unique)
Write-Host "    نشانی‌های قدیمی: $(if ($OldHosts) { $OldHosts -join ', ' } else { '(هیچ)' })"

if (-not $OldDomain -and $config.DomainMap) {
  $OldDomain = @($config.DomainMap.PSObject.Properties | Where-Object { [string]$_.Value -and $_.Name -ine [string]$_.Value } | ForEach-Object Name)
}
$OldDomain = @($OldDomain | Where-Object { $_ })
if ($config.DomainMap) {
  Write-Host "    نگاشت دامنه: $(($config.DomainMap.PSObject.Properties | ForEach-Object { "$($_.Name) → $($_.Value)" }) -join '، ')"
}

# داده هنوز منتقل نشده؟ اگر ستون‌ها قبل از ShareGate ساخته شوند، ShareGate ستون‌های قدیمی را کنار آن‌ها می‌سازد
# و داده در ستون‌هایی می‌نشیند که سامانه نمی‌خواند.
$probe = $web.Lists.TryGetList('Companies')
if ((-not $probe) -or ($probe.ItemCount -eq 0)) {
  Write-Host ''
  Write-Note "لیست Companies $(if ($probe) { 'خالی است' } else { 'وجود ندارد' })؛ یعنی داده‌ها هنوز با ShareGate منتقل نشده‌اند."
  Write-Note 'ترتیب درست: اول ShareGate (همه‌ی لیست‌ها و کتابخانه‌ها)، بعد همین اسکریپت. اگر نصب تازه بدون انتقال داده است، -AllowEmpty بزنید.'
  if ($apply -and -not $AllowEmpty) {
    $answer = Read-Host 'با وجود این ادامه می‌دهید؟ (y/n)'
    if ($answer -notmatch '^(y|yes|بله)$') { $web.Dispose(); Write-Host 'متوقف شد؛ تغییری اعمال نشد.' -ForegroundColor Yellow; return }
  }
}
$web.Dispose()

# ---------------------------------------------------------------- ۱ و ۲. ورود و ساختار
if ($auth.Forms -and -not $SkipFormsAuth) {
  Write-Step 'Set-ShastanFormsAuth.ps1'
  & (Join-Path $PSScriptRoot 'Set-ShastanFormsAuth.ps1') -ConfigPath $ConfigPath -WhatIfOnly:$WhatIfOnly
}
if (-not $SkipInstall) {
  Write-Step 'Install-ShastanPortal.ps1'
  & (Join-Path $PSScriptRoot 'Install-ShastanPortal.ps1') -ConfigPath $ConfigPath -WhatIfOnly:$WhatIfOnly
}

$web = Get-SPWeb $config.SiteUrl
$web.AllowUnsafeUpdates = $true

function Get-Items($list) {
  $q = New-Object Microsoft.SharePoint.SPQuery
  $q.ViewAttributes = "Scope='Recursive'"
  $q.RowLimit = 2000
  do {
    $items = $list.GetItems($q)
    foreach ($it in $items) { $it }
    $q.ListItemCollectionPosition = $items.ListItemCollectionPosition
  } while ($q.ListItemCollectionPosition)
}
function Lookup-Id($v) {
  if (-not $v) { return 0 }
  try { return (New-Object Microsoft.SharePoint.SPFieldLookupValue([string]$v)).LookupId } catch { return 0 }
}

# ---------------------------------------------------------------- ۳. نشانی‌های قدیمی
Write-Step 'نشانی‌های قدیمی در لیست‌ها'
$hostRx = if ($OldHosts) { '(?i)https?://(?:' + (($OldHosts | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')(?::\d+)?(?=/|$|["''\s])' } else { $null }
if (-not $hostRx) { Write-Ok 'نشانی قدیمی تعریف نشده (LegacyHosts)' }
else {
  $total = 0
  foreach ($def in $defs.lists) {
    $list = $web.Lists.TryGetList($def.title)
    if (-not $list) { Write-Note "$($def.title) وجود ندارد"; continue }
    $fields = @($def.fields | Where-Object { $_.type -in @('Text', 'Note') -and $_.name -ne 'Title' } | ForEach-Object { $_.name } |
      Where-Object { $list.Fields.ContainsFieldWithStaticName($_) })
    if ($def.key -eq 'settings') { $fields = @('Value') | Where-Object { $list.Fields.ContainsFieldWithStaticName($_) } }
    if (-not $fields) { continue }
    $n = 0
    foreach ($it in (Get-Items $list)) {
      $dirty = $false
      foreach ($f in $fields) {
        $v = [string]$it[$f]
        if (-not $v) { continue }
        $nv = [regex]::Replace($v, $hostRx, $newBase)
        if ($nv -ne $v) { if ($apply) { $it[$f] = $nv }; $dirty = $true }
      }
      if (-not $dirty) { continue }
      $n++
      Write-Host "    $($def.title) #$($it.ID) $($it.Title)"
      if ($apply) {
        $before = if ($list.EnableModeration) { $it.ModerationInformation.Status } else { $null }
        $it.SystemUpdate($false)
        if ($null -ne $before) {
          $again = $list.GetItemById($it.ID)
          if ($again.ModerationInformation.Status -ne $before) {
            $again.ModerationInformation.Status = $before
            $again.ModerationInformation.Comment = 'Shastan migration'
            $again.Update()
          }
        }
      }
    }
    $total += $n
  }
  Write-Ok "$total آیتم $(if ($apply) { "اصلاح شد (→ $newBase)" } else { 'نیاز به اصلاح دارد' })"
}

# ---------------------------------------------------------------- ۴. سلامت داده
Write-Step 'سلامت داده‌ها (پوشه‌ی شرکت‌ها و ارجاع‌ها)'
$companiesList = $web.Lists.TryGetList('Companies')
$codeById = @{}
if ($companiesList) {
  foreach ($c in (Get-Items $companiesList)) { $codeById[$c.ID] = [string]$c['CompanyCode'] }
  Write-Host "    $($codeById.Count) شرکت"
}
$challengeIds = @{}
$challengesList = $web.Lists.TryGetList('TechChallenges')
if ($challengesList) { foreach ($c in (Get-Items $challengesList)) { $challengeIds[$c.ID] = $true } }

$issues = 0
foreach ($def in ($defs.lists | Where-Object { $_.scope -eq 'folder' })) {
  $list = $web.Lists.TryGetList($def.title)
  if (-not $list) { continue }
  $root = $list.RootFolder.Url.Trim('/')   # نسبت به سایت، مثل Lists/TechChallenges
  $companyField = @('Company', 'CompanyRef') | Where-Object { $list.Fields.ContainsFieldWithStaticName($_) } | Select-Object -First 1
  $hasChallenge = $list.Fields.ContainsFieldWithStaticName('Challenge')
  $rows = @()
  foreach ($it in (Get-Items $list)) {
    # $it.Url مثل Lists/TechChallenges/001/5_.000 (یا CompanyLogos/001/x.png)؛ بخش بعد از ریشه‌ی لیست = پوشه
    $rest = ([string]$it.Url).Trim('/')
    $rest = if ($rest.Length -gt $root.Length) { $rest.Substring($root.Length).Trim('/') } else { '' }
    $folderCode = if ($rest -match '/') { $rest.Split('/')[0] } else { '' }
    $label = "$($def.title) #$($it.ID) «$($it.Title)»"
    if (-not $folderCode) { $rows += "$label بیرون از پوشه‌ی شرکت‌ها است (مجوز اختصاصی شرکت ندارد)"; continue }
    if ($companyField) {
      $cid = Lookup-Id $it[$companyField]
      if ($cid -and -not $codeById.ContainsKey($cid)) { $rows += "$label به شرکت ناموجود (شناسه‌ی $cid) ارجاع دارد" }
      elseif ($cid -and $def.key -ne 'proposals' -and $codeById[$cid] -ine $folderCode) { $rows += "$label در پوشه‌ی $folderCode است ولی شرکت آن $($codeById[$cid]) است" }
    }
    if ($hasChallenge) {
      $chid = Lookup-Id $it['Challenge']
      if ($chid -and -not $challengeIds.ContainsKey($chid)) { $rows += "$label به مسئله‌ی ناموجود (شناسه‌ی $chid) ارجاع دارد" }
    }
  }
  if ($rows) { $issues += $rows.Count; $rows | ForEach-Object { Write-Note $_ } }
}
# هر پروفایل شرکت باید مجوز اختصاصی «Shastan Contributor» برای گروه AD همان شرکت داشته باشد
if ($companiesList) {
  foreach ($c in (Get-Items $companiesList)) {
    $ok = $c.HasUniqueRoleAssignments -and @($c.RoleAssignments | Where-Object { $_.RoleDefinitionBindings | Where-Object { $_.Name -eq 'Shastan Contributor' } }).Count
    if (-not $ok) { Write-Note "شرکت $($c['CompanyCode']) «$($c.Title)»: گروه AD کارشناسان آن مجوز ندارد (companies.csv ستون ADGroup، سپس Install-ShastanPortal.ps1)"; $issues++ }
  }
}
# محرمانه‌ها نباید Approved باشند (کاربر ناشناس نسخه‌ی تأییدشده را می‌بیند)
foreach ($def in ($defs.lists | Where-Object { $_.fields | Where-Object { $_.name -eq 'Confidential' } })) {
  $list = $web.Lists.TryGetList($def.title)
  if (-not $list -or -not $list.Fields.ContainsFieldWithStaticName('Confidential')) { continue }
  foreach ($it in (Get-Items $list)) {
    if ($it['Confidential'] -and $it.ModerationInformation -and $it.ModerationInformation.Status -eq [Microsoft.SharePoint.SPModerationStatusType]::Approved) {
      Write-Note "$($def.title) #$($it.ID) «$($it.Title)» محرمانه است ولی برای عموم منتشر شده؛ در پنل هلدینگ ← مدیریت محتوا یک‌بار «عمومی کردن» و دوباره «محرمانه کردن» را بزنید"
      $issues++
    }
  }
}
if ($issues) {
  Write-Note "$issues مورد پیدا شد. اگر ShareGate شناسه‌ی شرکت‌ها/مسائل را عوض کرده، Lookupها را در ShareGate با گزینه‌ی حفظ شناسه دوباره منتقل کنید یا آیتم را از پنل هلدینگ اصلاح کنید."
} else { Write-Ok 'همه‌ی آیتم‌ها در پوشه‌ی شرکت خودشان هستند، ارجاع‌ها و مجوز شرکت‌ها سالم است و محرمانه‌ای منتشر نشده' }

# ---------------------------------------------------------------- ۵. اعضای دامنه‌ی قدیم
if ($OldDomain) {
  Write-Step "اعضای دامنه‌ی قدیم ($($OldDomain -join ', ')) در گروه‌های SHN-*"
  $memberRx = '(?i)(^|\|)(?:' + (($OldDomain | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')\\'
  $found = 0
  foreach ($g in @($web.SiteGroups | Where-Object { $_.Name -like 'SHN-*' })) {
    foreach ($u in @($g.Users)) {
      if ($u.LoginName -match $memberRx -or $u.Name -match $memberRx) {
        $found++
        if ($RemoveOldMembers -and $apply) { $g.RemoveUser($u); Write-Ok "$($g.Name) ← حذف $($u.Name) ($($u.LoginName))" }
        else { Write-Note "$($g.Name) : $($u.Name) ($($u.LoginName))" }
      }
    }
  }
  if (-not $found) { Write-Ok 'عضوی از دامنه‌ی قدیم پیدا نشد' }
  elseif (-not $RemoveOldMembers) { Write-Note 'وقتی ورود با دامنه‌ی جدید آزمایش شد، برای حذف: -SkipFormsAuth -SkipInstall -SkipDeploy -RemoveOldMembers' }
}
$web.Dispose()

if ($WhatIfOnly) { Write-Host ''; Write-Note 'حالت WhatIfOnly: تغییری اعمال نشد.'; return }

# ---------------------------------------------------------------- ۶. فایل‌های سمت سرور، صفحات و آزمون
if (-not $SkipDeploy) {
  Write-Step 'Install-ShastanLayouts.ps1 (این سرور)'
  & (Join-Path $PSScriptRoot 'Install-ShastanLayouts.ps1')
  Write-Step 'Deploy-ShastanFiles.ps1'
  & (Join-Path $PSScriptRoot 'Deploy-ShastanFiles.ps1') -ConfigPath $ConfigPath
  Write-Step 'Test-ShastanAnonymous.ps1'
  try { & (Join-Path $PSScriptRoot 'Test-ShastanAnonymous.ps1') -ConfigPath $ConfigPath } catch { Write-Note "آزمون: $($_.Exception.Message)" }
}

Write-Host "`nراه‌اندازی سایت جدید کامل شد: $($config.SiteUrl)$(if ($config.PublicUrl) { "  ($($config.PublicUrl))" })" -ForegroundColor Green
Write-Host '  - Install-ShastanLayouts.ps1 را روی سایر سرورهای وب (WFE) هم اجرا کنید.' -ForegroundColor Yellow
Write-Host '  - روی سرورهای وب iisreset /noforce بزنید تا تنظیمات ورود و کش‌ها تازه شوند.' -ForegroundColor Yellow
Write-Host '  - آزمون با سه نوع کاربر: docs/06-migration-internal.md بخش ۱۰.' -ForegroundColor Yellow
