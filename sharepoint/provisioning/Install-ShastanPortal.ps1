<#
.SYNOPSIS
  نصب و پیکربندی سکوی نوآوری و فناوری شستان روی SharePoint Server 2019 (سمت سرور).

.DESCRIPTION
  روی یکی از سرورهای شیرپوینت با «SharePoint Management Shell» (Run as Administrator) و با حسابی که
  Farm Admin و Site Collection Admin است اجرا شود. اسکریپت idempotent است: اجرای مجدد، موارد موجود را
  حذف نمی‌کند و فقط موارد جاافتاده را اضافه/اصلاح می‌کند.

  کارها:
    1. تنظیمات Web Application (دسترسی ناشناس در Zone، اجازه‌ی خواندن REST برای ناشناس)
    2. Featureها (خاموش کردن MDS، روشن کردن Lockdown Mode)
    3. سطوح دسترسی سفارشی و گروه‌ها
    4. لیست‌ها و کتابخانه‌ها با ستون‌ها، Content Approval، Versioning و مجوزها (از lists.json)
    5. داده‌های پایه‌ی واقعی: ۷ حوزه، دسته‌بندی‌ها، شرکت‌ها (از companies.csv)، تنظیمات
    6. پوشه‌ی اختصاصی هر شرکت با مجوز مجزا
    7. صفحه‌ی خانه‌ی سایت

.EXAMPLE
  .\Install-ShastanPortal.ps1
  .\Install-ShastanPortal.ps1 -ConfigPath .\shastan.config.json -WhatIfOnly
#>
[CmdletBinding()]
param(
  [string]$ConfigPath = (Join-Path $PSScriptRoot 'shastan.config.json'),
  # فقط بررسی پیش‌نیازها و نمایش برنامه، بدون تغییر
  [switch]$WhatIfOnly
)

$ErrorActionPreference = 'Stop'
if (-not (Get-PSSnapin Microsoft.SharePoint.PowerShell -ErrorAction SilentlyContinue)) {
  Add-PSSnapin Microsoft.SharePoint.PowerShell
}

function Write-Step([string]$m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Write-Ok([string]$m) { Write-Host "    [OK] $m" -ForegroundColor Green }
function Write-Note([string]$m) { Write-Host "    [!] $m" -ForegroundColor Yellow }
. (Join-Path $PSScriptRoot 'ShastanCommon.ps1')

# ---------------------------------------------------------------- ورودی‌ها
$config = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-ShastanConfig $config
$auth = Get-ShastanAuth $config
$defs = Get-Content (Join-Path $PSScriptRoot 'lists.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$csvPath = Join-Path $PSScriptRoot $config.CompaniesCsv
if (-not (Test-Path $csvPath)) {
  throw "فایل شرکت‌ها یافت نشد: $csvPath`nاز روی companies.sample.csv یک فایل companies.csv بسازید و اطلاعات واقعی شرکت‌ها را وارد کنید."
}
# جداکننده خودکار: Tab (کپی از Excel)، کاما، یا ; (Excel فارسی/اروپایی)
$header = (Get-Content $csvPath -Encoding UTF8 -TotalCount 1)
$delimiter = if ($header -match "`t") { "`t" } elseif ($header -match ';' -and $header -notmatch ',') { ';' } else { ',' }
$companies = @(Import-Csv $csvPath -Encoding UTF8 -Delimiter $delimiter | Where-Object { $_.CompanyCode -and $_.CompanyCode.Trim() })
foreach ($c in $companies) { foreach ($p in $c.PSObject.Properties) { if ($p.Value -is [string]) { $p.Value = $p.Value.Trim() } } }

# اعتبارسنجی قبل از هر تغییری در شیرپوینت
$problems = @()
foreach ($c in $companies) {
  if ($c.CompanyCode -notmatch '^[A-Za-z0-9_-]{1,20}$') { $problems += "کد شرکت نامعتبر: '$($c.CompanyCode)' (فقط حروف لاتین، عدد، - و _)" }
  if (-not $c.Title) { $problems += "نام شرکت $($c.CompanyCode) خالی است" }
  foreach ($g in ($c.ADGroup -split '[;|]')) {
    $g = $g.Trim()
    if ($g -and $g -notmatch '^[^\\]+\\[^\\]+$' -and $g -notmatch '^c:0') {
      $problems += "گروه AD شرکت $($c.CompanyCode) نامعتبر است: '$g' — شکل درست: DOMAIN\GroupName (بک‌اسلش بین دامنه و نام گروه جا افتاده؟)"
    }
  }
}
$dup = $companies | Group-Object CompanyCode | Where-Object Count -gt 1
if ($dup) { $problems += "کد شرکت تکراری: $(($dup | ForEach-Object Name) -join ', ')" }
if (-not $companies.Count) { $problems += 'هیچ شرکتی در companies.csv نیست (ستون‌ها: CompanyCode, Title, Category, Icon, ADGroup)' }
if ($problems) { throw ("اشکال در companies.csv:`n - " + ($problems -join "`n - ")) }

$site = Get-SPSite $config.SiteUrl
$web = $site.RootWeb
$webApp = $site.WebApplication
$zones = @(Resolve-ShastanZones $webApp $config)
Write-Host "سایت: $($web.Url)   |   Web Application: $($webApp.Name) ($($webApp.Url))   |   Zone: $($zones -join ', ')   |   ورود: $($auth.Mode)   |   شرکت‌ها: $($companies.Count)"
# ---------------------------------------------------------------- بررسی مجوز حساب اجراکننده
# Farm Admin بودن برای تغییر محتوای سایت کافی نیست؛ حساب باید Site Collection Admin باشد یا
# در User Policy مربوط به Web Application دسترسی Full Control داشته باشد.
$runAs = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$hasFull = $false
try { $hasFull = $web.DoesUserHavePermissions([Microsoft.SharePoint.SPBasePermissions]::FullMask) } catch { }
if (-not $hasFull) {
  $claim = "i:0#.w|$($runAs.ToLower())"
  throw @"
حساب «$runAs» روی سایت $($web.Url) دسترسی Full Control ندارد (Access denied).
یکی از دو راه زیر را در همین SharePoint Management Shell اجرا کنید و سپس اسکریپت را دوباره اجرا کنید:

  # راه ۱ (پیشنهادی): Full Control از طریق User Policy وب اپلیکیشن
  `$wa = Get-SPWebApplication "$($web.Site.WebApplication.Url)"
  `$p = `$wa.Policies.Add("$claim", "Shastan Installer")
  `$p.PolicyRoleBindings.Add(`$wa.PolicyRoles.GetSpecialRole("FullControl"))
  `$wa.Update()

  # راه ۲: مدیر دوم Site Collection
  Set-SPSite -Identity "$($web.Site.Url)" -SecondaryOwnerAlias "$runAs"
"@
}
Write-Host "حساب اجرا: $runAs (Full Control ✔)"
if ($WhatIfOnly) { Write-Note 'حالت WhatIfOnly: تغییری اعمال نشد.'; return }

# ---------------------------------------------------------------- ۱. Web Application
Write-Step 'تنظیمات Web Application'
$changedZones = @()
foreach ($z in $zones) {
  $iis = $webApp.IisSettings[$z]
  if (-not $iis) { Write-Note "Zone $z در این Web Application گسترش داده نشده است"; continue }
  if ($iis.AllowAnonymous) { Write-Ok "دسترسی ناشناس Zone $z فعال است"; continue }
  if ($config.EnableAnonymousOnWebApplication) { $iis.AllowAnonymous = $true; $changedZones += $z }
  else { Write-Note "دسترسی ناشناس روی Zone $z خاموش است؛ کاربران عمومی بدون ورود صفحات را نخواهند دید." }
}
if ($changedZones) {
  $webApp.Update()
  $webApp.ProvisionGlobally()
  Write-Ok "دسترسی ناشناس روی Zone $($changedZones -join ', ') فعال شد"
}

# REST: اجازه‌ی خواندن آیتم‌های لیست برای کاربر ناشناس (پیش‌فرض SP 2013+ مسدود است)
try {
  [void]$webApp.ClientCallableSettings.AnonymousRestrictedTypes.Remove([Microsoft.SharePoint.SPList], 'GetItems')
  $webApp.Update()
  Write-Ok 'GetItems برای ناشناس مجاز شد'
} catch { Write-Note "حذف محدودیت GetItems ناموفق بود: $($_.Exception.Message)" }

if (-not $webApp.OutboundMailServiceInstance) {
  Write-Note 'Outgoing E-mail برای این Web Application تنظیم نشده؛ ایمیل‌های اطلاع‌رسانی ارسال نمی‌شوند (Central Admin > System Settings > Outgoing e-mail).'
}

# ---------------------------------------------------------------- ۲. Featureها
Write-Step 'Featureها'
if (Get-SPFeature -Web $web.Url -Identity MDSFeature -ErrorAction SilentlyContinue) {
  Disable-SPFeature -Identity MDSFeature -Url $web.Url -Confirm:$false
  Write-Ok 'Minimal Download Strategy خاموش شد'
}
# Lockdown Mode مجوز «Use Remote Interfaces» را از کاربر ناشناس می‌گیرد و REST (که صفحات عمومی با آن داده
# می‌خوانند) برای ناشناس کار نمی‌کند؛ پس خاموش می‌شود. لیست‌های غیرعمومی با AnonymousPermMask خالی محافظت می‌شوند.
$lockdown = Get-SPFeature -Site $site.Url -Identity ViewFormPagesLockDown -ErrorAction SilentlyContinue
if ($config.KeepLockdownMode) {
  if (-not $lockdown) { Enable-SPFeature -Identity ViewFormPagesLockDown -Url $site.Url }
  Write-Note 'Lockdown mode روشن نگه داشته شد (KeepLockdownMode)؛ کاربران ناشناس ممکن است داده‌ها را نبینند.'
} elseif ($lockdown) {
  Disable-SPFeature -Identity ViewFormPagesLockDown -Url $site.Url -Confirm:$false
  Write-Ok 'Lockdown mode خاموش شد (لازم برای خواندن REST توسط کاربر ناشناس)'
} else { Write-Ok 'Lockdown mode خاموش است' }

# ---------------------------------------------------------------- ۳. سطوح دسترسی و گروه‌ها
Write-Step 'سطوح دسترسی و گروه‌ها'
$basic = 'ViewListItems, OpenItems, ViewVersions, ViewFormPages, Open, ViewPages, BrowseUserInfo, UseRemoteAPIs, UseClientIntegration'
$permContributor = [Microsoft.SharePoint.SPBasePermissions]"$basic, AddListItems, EditListItems"
$permReviewer = [Microsoft.SharePoint.SPBasePermissions]"$basic, AddListItems, EditListItems, DeleteListItems, ApproveItems, CancelCheckout, DeleteVersions, CreateAlerts"
$permAdmin = [Microsoft.SharePoint.SPBasePermissions]"$basic, AddListItems, EditListItems, DeleteListItems, ApproveItems, CancelCheckout, DeleteVersions, CreateAlerts, ManageLists"

function Ensure-RoleDefinition([string]$name, [string]$description, $perms) {
  $rd = $web.RoleDefinitions | Where-Object { $_.Name -eq $name }
  if (-not $rd) {
    $rd = New-Object Microsoft.SharePoint.SPRoleDefinition
    $rd.Name = $name; $rd.Description = $description; $rd.BasePermissions = $perms
    $web.RoleDefinitions.Add($rd)
  } else { $rd.BasePermissions = $perms; $rd.Update() }
  return $web.RoleDefinitions[$name]
}
# CancelCheckout = «Override List Behaviors»: هلدینگ همه‌ی آیتم‌ها را صرف‌نظر از تنظیمات سطح آیتم می‌بیند
$roleContributor = Ensure-RoleDefinition 'Shastan Contributor' 'شرکت تابعه: مشاهده، ثبت و ویرایش (بدون حذف)' $permContributor
$roleReviewer = Ensure-RoleDefinition 'Shastan Reviewer' 'کارشناس بررسی‌کننده‌ی هلدینگ: بررسی و تأیید' $permReviewer
$roleOperator = Ensure-RoleDefinition 'Shastan Operator' 'مدیر بهره‌بردار: بررسی، تأیید و مدیریت محتوای هلدینگ (بدون مدیریت لیست‌ها)' $permReviewer
$roleAdmin = Ensure-RoleDefinition 'Shastan Admin' 'ادمین سامانه: تأیید و مدیریت لیست‌ها' $permAdmin
$roleRead = $web.RoleDefinitions.GetByType([Microsoft.SharePoint.SPRoleType]::Reader)
$roleFull = $web.RoleDefinitions.GetByType([Microsoft.SharePoint.SPRoleType]::Administrator)
Write-Ok 'Shastan Contributor / Reviewer / Operator / Admin'

function Ensure-Group([string]$name, [string]$description) {
  $g = $web.SiteGroups | Where-Object { $_.Name -eq $name }
  if (-not $g) {
    $owner = if ($web.AssociatedOwnerGroup) { $web.AssociatedOwnerGroup } else { $web.Site.Owner }
    $web.SiteGroups.Add($name, $owner, $null, $description)
    $g = $web.SiteGroups[$name]
  }
  return $g
}
function Add-Members($group, $logins) {
  foreach ($raw in @($logins)) {
    if ([string]::IsNullOrWhiteSpace($raw)) { continue }
    foreach ($login in (Get-ShastanMemberClaims $raw $config)) {
      try { $group.AddUser($web.EnsureUser($login)); Write-Ok "$login → $($group.Name)" }
      catch {
        Write-Note "افزودن $login به $($group.Name) ناموفق بود: $($_.Exception.Message)"
        if ($login -like 'c:0-.f|*') {
          Write-Note "  → Providerهای $($auth.MembershipProvider)/$($auth.RoleProvider) در web.config ثبت و Set-ShastanFormsAuth.ps1 اجرا شده است؟ نام گروه همان cn گروه در AD است؟"
        } else {
          Write-Note "  → گروه در AD وجود دارد و از نوع Security است؟ بررسی: net group `"$($login.Split('\')[-1])`" /domain  — پس از ساخت گروه، اسکریپت را دوباره اجرا کنید."
        }
      }
    }
  }
}
function Grant($securable, $principal, $roleDef) {
  $ra = New-Object Microsoft.SharePoint.SPRoleAssignment($principal)
  $ra.RoleDefinitionBindings.Add($roleDef)
  $securable.RoleAssignments.Add($ra)
}
function Revoke($securable, $principal) {
  if ($principal) { try { $securable.RoleAssignments.Remove($principal) } catch { } }
}
# مجوز دقیق: نقش‌های قبلی همان principal حذف و فقط این نقش داده می‌شود (اجرای دوباره نقش اضافه جمع نمی‌کند)
function Set-Role($securable, $principal, $roleDef) {
  if (-not $principal) { return }
  Revoke $securable $principal
  Grant $securable $principal $roleDef
}
# هویت‌های شیرپوینت یک فهرست عضو (گروه ویندوز و/یا Role Claim LDAP)
function Resolve-Principals($logins, [string]$label) {
  $out = @()
  foreach ($raw in @($logins)) {
    if ([string]::IsNullOrWhiteSpace($raw)) { continue }
    foreach ($login in (Get-ShastanMemberClaims $raw $config)) {
      try { $out += $web.EnsureUser($login) }
      catch { Write-Note "$label : «$login» پیدا نشد ($($_.Exception.Message))" }
    }
  }
  return $out
}
function Rename-Group([string]$old, [string]$new) {
  $g = $web.SiteGroups | Where-Object { $_.Name -eq $old }
  if ($g -and -not ($web.SiteGroups | Where-Object { $_.Name -eq $new })) { $g.Name = $new; $g.Update(); Write-Ok "گروه $old → $new" }
}
function Config-Members([string[]]$keys) {
  foreach ($k in $keys) { if ($config.PSObject.Properties[$k] -and $config.$k) { return @($config.$k) } }
  return @()
}

# چهار گروه سکو (نام گروه‌های قبلی SHN-Holding-* حفظ مجوزها با تغییر نام)
#   SHN-Admins            ادمین سامانه — Full Control سایت + مدیریت لیست‌ها
#   SHN-Operators         مدیر بهره‌بردار — بررسی و تأیید + مدیریت محتوای هلدینگ (رویدادها، انتشارات، لوگوها، دسته‌ها، تنظیمات)
#   SHN-Reviewers         کارشناس بررسی‌کننده — بررسی و تأیید اطلاعات شرکت‌ها؛ محتوای هلدینگ فقط خواندن
#   SHN-Company-Experts   کارشناسان شرکت — همه‌ی گروه‌های AD شرکت‌ها؛ تفکیک شرکت‌ها با مجوز مستقیم گروه AD هر شرکت روی پوشه‌ی خودش
Rename-Group 'SHN-Holding-Admins' 'SHN-Admins'
Rename-Group 'SHN-Holding-Reviewers' 'SHN-Reviewers'
$gAdmins = Ensure-Group 'SHN-Admins' 'ادمین سامانه‌ی نوآوری'
$gOperators = Ensure-Group 'SHN-Operators' 'مدیر بهره‌بردار: مدیریت محتوا و تأیید'
$gReviewers = Ensure-Group 'SHN-Reviewers' 'کارشناسان بررسی‌کننده‌ی هلدینگ'
$gExperts = Ensure-Group 'SHN-Company-Experts' 'کارشناسان شرکت‌های تابعه (همه‌ی شرکت‌ها)'
Add-Members $gAdmins (Config-Members @('AdminsMembers', 'HoldingAdminsMembers'))
Add-Members $gOperators (Config-Members @('OperatorsMembers'))
Add-Members $gReviewers (Config-Members @('ReviewersMembers', 'HoldingReviewersMembers'))

# گروه AD هر شرکت: عضو SHN-Company-Experts و مجوز مستقیم روی پوشه و پروفایل همان شرکت
$companyPrincipals = @{}
foreach ($c in $companies) {
  $logins = $c.ADGroup -split '[;|]'
  Add-Members $gExperts $logins
  $companyPrincipals[$c.CompanyCode] = @(Resolve-Principals $logins "شرکت $($c.CompanyCode)")
  if (-not $companyPrincipals[$c.CompanyCode].Count) { Write-Note "شرکت $($c.CompanyCode) هیچ گروه AD معتبری ندارد؛ کارشناسان آن پنل شرکت را نمی‌بینند (ستون ADGroup)" }
}
$allCompanyPrincipals = @($companyPrincipals.Values | ForEach-Object { $_ })

# همه‌ی کاربران واردشده (ویندوز و صفحه‌ی ورود): «خواندن» سایت بدون گروه جداگانه
$everyoneLogins = @(Config-Members @('VisitorsMembers'))
if (-not $everyoneLogins) { $everyoneLogins = @('c:0(.s|true') }
if ($auth.Forms) { $everyoneLogins += "c:0(.s|forms:$($auth.MembershipProvider.ToLower())" }
$everyone = @(Resolve-Principals $everyoneLogins 'همه‌ی کاربران')

# دسترسی سطح سایت: ادمین Full Control؛ بقیه فقط «خواندن»؛ دسترسی واقعی روی لیست/پوشه داده می‌شود
if (-not $web.HasUniqueRoleAssignments) { $web.BreakRoleInheritance($true) }
Set-Role $web $gAdmins $roleFull
foreach ($g in @($gOperators, $gReviewers, $gExperts) + $everyone) { Set-Role $web $g $roleRead }
$web.AnonymousState = [Microsoft.SharePoint.SPWeb+WebAnonymousState]::Enabled   # «Lists and libraries»
$web.Update()
# REST برای ناشناس به «Use Remote Interfaces» در سطح سایت نیاز دارد (بدون دادن حق خواندن همه‌ی لیست‌ها)
$webAnon = [Microsoft.SharePoint.SPBasePermissions]'Open, ViewPages, UseRemoteAPIs, UseClientIntegration'
$web.AnonymousPermMask64 = [Microsoft.SharePoint.SPBasePermissions]([UInt64]$web.AnonymousPermMask64 -bor [UInt64]$webAnon)
$web.Update()
Write-Ok 'مجوزهای سطح سایت و دسترسی ناشناس «فقط لیست‌ها و کتابخانه‌های مشخص»'

# ---------------------------------------------------------------- ۴. لیست‌ها
Write-Step 'لیست‌ها و کتابخانه‌ها'
# بدون ViewVersions: کاربر ناشناس تاریخچه‌ی نسخه‌ها را نمی‌خواند
$anonView = [Microsoft.SharePoint.SPBasePermissions]'ViewListItems, OpenItems, Open, ViewPages, UseRemoteAPIs, UseClientIntegration'

function Get-FieldXml($f) {
  $n = $f.name
  $common = "Name='$n' StaticName='$n' DisplayName='$n'"
  switch ($f.type) {
    'Text' { return "<Field Type='Text' $common MaxLength='$($f.max)' />" }
    'Note' { return "<Field Type='Note' $common NumLines='6' RichText='FALSE' UnlimitedLengthInDocumentLibrary='TRUE' />" }
    'Choice' {
      $choices = ($f.choices | ForEach-Object { "<CHOICE>$([Security.SecurityElement]::Escape([string]$_))</CHOICE>" }) -join ''
      $default = if ($f.default) { "<Default>$([Security.SecurityElement]::Escape([string]$f.default))</Default>" } else { '' }
      return "<Field Type='Choice' $common Format='Dropdown' FillInChoice='FALSE'><CHOICES>$choices</CHOICES>$default</Field>"
    }
    'DateOnly' { return "<Field Type='DateTime' $common Format='DateOnly' />" }
    'DateTime' { return "<Field Type='DateTime' $common Format='DateTime' />" }
    'Number' {
      $range = ''
      if ($null -ne $f.min) { $range += " Min='$($f.min)'" }
      if ($null -ne $f.maxValue) { $range += " Max='$($f.maxValue)'" }
      return "<Field Type='Number' $common Decimals='0'$range />"
    }
    'Boolean' { $d = if ($f.default) { '1' } else { '0' }; return "<Field Type='Boolean' $common><Default>$d</Default></Field>" }
    'User' { return "<Field Type='User' $common UserSelectionMode='PeopleOnly' />" }
    'Lookup' {
      $target = $web.Lists.TryGetList($f.lookupList)
      if (-not $target) { throw "لیست مقصد Lookup یافت نشد: $($f.lookupList)" }
      return "<Field Type='Lookup' $common List='{$($target.ID)}' ShowField='Title' />"
    }
  }
  throw "نوع ستون ناشناخته: $($f.type)"
}

function Ensure-Field($list, $f) {
  if ($f.name -eq 'Title') {
    $t = $list.Fields.GetFieldByInternalName('Title'); $t.Title = $f.label; $t.Update(); return
  }
  if (-not $list.Fields.ContainsFieldWithStaticName($f.name)) {
    [void]$list.Fields.AddFieldAsXml((Get-FieldXml $f), $false, [Microsoft.SharePoint.SPAddFieldOptions]::AddFieldInternalNameHint)
  }
  $field = $list.Fields.GetFieldByInternalName($f.name)
  $field.Title = $f.label
  # در SP 2019 ویژگی Indexed ستون Lookup فقط‌نوشتنی است؛ پس بدون خواندن، مستقیم تنظیم می‌شود
  if ($f.indexed) {
    try { $field.Indexed = $true } catch { Write-Note "ایندکس ستون $($f.name) در $($list.Title) تنظیم نشد: $($_.Exception.Message)" }
  }
  $field.Update()
  $view = $list.DefaultView
  if ($f.type -ne 'Note' -and -not $view.ViewFields.Exists($f.name)) { $view.ViewFields.Add($field); $view.Update() }
}

function Ensure-List($def) {
  $list = $web.Lists.TryGetList($def.title)
  if (-not $list) {
    $tpl = if ($def.template -eq 'DocumentLibrary') { [Microsoft.SharePoint.SPListTemplateType]::DocumentLibrary } else { [Microsoft.SharePoint.SPListTemplateType]::GenericList }
    [void]$web.Lists.Add($def.title, $def.description, $tpl)
    $list = $web.Lists[$def.title]
    Write-Ok "ایجاد شد: $($def.title)"
  }
  $list.Description = $def.description
  $list.OnQuickLaunch = $false
  $list.EnableVersioning = $true
  $list.MajorVersionLimit = 50
  if ($def.template -eq 'DocumentLibrary') { $list.EnableMinorVersions = $false; $list.ForceCheckout = $false }
  else { $list.EnableAttachments = [bool]$def.attachments }
  $list.EnableFolderCreation = ($def.scope -eq 'folder')
  $list.EnableModeration = [bool]$def.moderated
  if ($def.moderated) { $list.DraftVersionVisibility = [Microsoft.SharePoint.DraftVisibilityType]::Author } # «کاربرانی که حق ویرایش دارند»
  $list.Update()
  foreach ($f in $def.fields) { Ensure-Field $list $f }
  return $web.Lists[$def.title]
}

function Set-ListSecurity($list, $def) {
  if (-not $list.HasUniqueRoleAssignments) { $list.BreakRoleInheritance($true) }
  # گروه Members پیش‌فرض سایت (سطح Edit) نباید روی داده‌ها دسترسی داشته باشد
  Revoke $list $web.AssociatedMemberGroup
  switch ($def.access) {
    'public' { $list.AnonymousPermMask64 = $anonView }
    'authenticated' { $list.AnonymousPermMask64 = [Microsoft.SharePoint.SPBasePermissions]::EmptyMask }
    'holding' {
      $list.AnonymousPermMask64 = [Microsoft.SharePoint.SPBasePermissions]::EmptyMask
      foreach ($p in $everyone) { Revoke $list $p }
      Revoke $list $gExperts
      Revoke $list $web.AssociatedVisitorGroup
      foreach ($p in $allCompanyPrincipals) { Revoke $list $p }
    }
  }
  # محتوای هلدینگ: کارشناس بررسی فقط خواندن؛ بقیه‌ی لیست‌ها: بررسی و تأیید
  $holdingContent = $def.key -in @('events', 'publications', 'logos', 'categories', 'domains', 'settings')
  Set-Role $list $gReviewers $(if ($holdingContent) { $roleRead } else { $roleReviewer })
  Set-Role $list $gOperators $roleOperator
  Set-Role $list $gAdmins $roleAdmin
  $list.Update()
}

$lists = @{}
foreach ($def in $defs.lists) {
  $list = Ensure-List $def
  Set-ListSecurity $list $def
  $lists[$def.key] = $list
}

# کتابخانه‌های سیستمی: صفحات عمومی، فایل‌های قالب، مستر پیج
function Get-LibraryByUrl([string]$leaf, [string]$title) {
  $url = ($web.ServerRelativeUrl.TrimEnd('/')) + '/' + $leaf
  try { return $web.GetList($url) } catch {
    [void]$web.Lists.Add($leaf, $title, [Microsoft.SharePoint.SPListTemplateType]::DocumentLibrary)
    $l = $web.Lists[$leaf]; $l.Title = $title; $l.Update(); return $l
  }
}
foreach ($lib in @(@('SitePages', 'Site Pages'), @('SiteAssets', 'Site Assets'))) {
  $l = Get-LibraryByUrl $lib[0] $lib[1]
  if (-not $l.HasUniqueRoleAssignments) { $l.BreakRoleInheritance($true) }
  Revoke $l $web.AssociatedMemberGroup
  $l.AnonymousPermMask64 = $anonView
  Set-Role $l $gAdmins $roleAdmin
  $l.Update()
  Write-Ok "$($lib[0]): عمومی (فقط مشاهده)"
}
$mpg = $site.GetCatalog([Microsoft.SharePoint.SPListTemplateType]::MasterPageCatalog)
if (-not $mpg.HasUniqueRoleAssignments) { $mpg.BreakRoleInheritance($true) }
$mpg.AnonymousPermMask64 = $anonView
$mpg.Update()
Write-Ok 'Master Page Gallery: قابل خواندن برای ناشناس'

# ---------------------------------------------------------------- ۵. داده‌های پایه
Write-Step 'داده‌های پایه'
function Approve-Item($item) {
  $item.ModerationInformation.Status = [Microsoft.SharePoint.SPModerationStatusType]::Approved
  $item.ModerationInformation.Comment = 'Shastan installer'
  $item.Update()
}
function Find-Item($list, [string]$field, [string]$value) {
  $q = New-Object Microsoft.SharePoint.SPQuery
  $q.Query = "<Where><Eq><FieldRef Name='$field' /><Value Type='Text'>$([Security.SecurityElement]::Escape($value))</Value></Eq></Where>"
  $q.ViewAttributes = "Scope='RecursiveAll'"
  $q.RowLimit = 1
  $r = $list.GetItems($q)
  if ($r.Count) { return $r[0] } else { return $null }
}

$i = 0
foreach ($d in $defs.seed.domains) {
  $i++
  if (-not (Find-Item $lists.domains 'DomainKey' $d.DomainKey)) {
    $it = $lists.domains.AddItem()
    $it['Title'] = $d.Title; $it['DomainKey'] = $d.DomainKey; $it['Icon'] = $d.Icon; $it['Tone'] = $d.Tone
    $it['Description'] = $d.Description; $it['SortOrder'] = $i; $it['IsActive'] = $true
    $it.Update()
  }
}
Write-Ok 'حوزه‌های ۷گانه'

$i = 0
foreach ($cat in $config.Categories) {
  $i++
  if (-not (Find-Item $lists.categories 'Title' $cat)) {
    $it = $lists.categories.AddItem(); $it['Title'] = $cat; $it['SortOrder'] = $i; $it.Update()
  }
}
Write-Ok 'دسته‌بندی شرکت‌ها'

$settings = @{ 'HoldingNotifyEmails' = $config.HoldingNotifyEmails }
foreach ($k in $settings.Keys) {
  $it = Find-Item $lists.settings 'Title' $k
  if (-not $it) { $it = $lists.settings.AddItem(); $it['Title'] = $k }
  $it['Value'] = $settings[$k]; $it.Update()
}
Write-Ok 'تنظیمات (HoldingNotifyEmails)'

# شرکت‌ها
$now = [DateTime]::Now
$sort = 0
foreach ($c in $companies) {
  $sort++
  $it = Find-Item $lists.companies 'CompanyCode' $c.CompanyCode
  if (-not $it) {
    # فقط هنگام ایجاد مقداردهی و تأیید می‌شود؛ در اجرای مجدد، ویرایش‌های در انتظار شرکت دست نمی‌خورد
    $it = $lists.companies.AddItem()
    $it['CompanyCode'] = $c.CompanyCode
    $it['ItemCode'] = $c.CompanyCode
    $it['Title'] = $c.Title
    if ($c.Icon) { $it['Icon'] = $c.Icon }
    $it['SortOrder'] = $sort
    $it['IsActive'] = $true
    $it['WorkflowStatus'] = 'Published'
    $it['PublishedOn'] = $now
    $cat = Find-Item $lists.categories 'Title' $c.Category
    if ($cat) { $it['Category'] = New-Object Microsoft.SharePoint.SPFieldLookupValue($cat.ID, $cat.Title) }
    elseif ($c.Category) { Write-Note "دسته‌بندی «$($c.Category)» برای شرکت $($c.CompanyCode) در Categories تعریف نشده" }
    $it.Update()
    Approve-Item $it
    Write-Ok "شرکت $($c.CompanyCode) - $($c.Title)"
  }
  # فقط گروه همین شرکت روی آیتم پروفایلش حق ویرایش دارد
  if (-not $it.HasUniqueRoleAssignments) { $it.BreakRoleInheritance($true) }
  foreach ($p in $companyPrincipals[$c.CompanyCode]) { Set-Role $it $p $roleContributor }
}
Write-Ok "$($companies.Count) شرکت"

# ---------------------------------------------------------------- ۶. پوشه‌ی هر شرکت
Write-Step 'پوشه‌ی اختصاصی شرکت‌ها'
function Ensure-CompanyFolder($list, [string]$code) {
  $rootUrl = $list.RootFolder.ServerRelativeUrl
  $folder = $web.GetFolder("$rootUrl/$code")
  if (-not $folder.Exists) {
    $item = $list.AddItem($rootUrl, [Microsoft.SharePoint.SPFileSystemObjectType]::Folder, $code)
    $item['Title'] = $code
    $item.Update()
    if ($list.EnableModeration) { Approve-Item $item }
    $folder = $web.GetFolder("$rootUrl/$code")
  }
  return $folder.Item
}
foreach ($def in ($defs.lists | Where-Object { $_.scope -eq 'folder' })) {
  $list = $lists[$def.key]
  $role = if ($def.companyRole -eq 'Read') { $roleRead } else { $roleContributor }
  foreach ($c in $companies) {
    $fi = Ensure-CompanyFolder $list $c.CompanyCode
    # نکته: مجوزهای لیست (از جمله دسترسی ناشناس) هنگام شکستن ارث‌بری کپی می‌شوند؛ پس لیست باید قبلاً تنظیم شده باشد
    if (-not $fi.HasUniqueRoleAssignments) { $fi.BreakRoleInheritance($true) }
    foreach ($p in $companyPrincipals[$c.CompanyCode]) { Set-Role $fi $p $role }
  }
  Write-Ok "$($def.title): $($companies.Count) پوشه"
}

# ---------------------------------------------------------------- گروه‌های قدیمی
# SHN-Visitors و SHN-Company-<کد> جای خود را به مجوز مستقیم «همه‌ی کاربران» و گروه AD هر شرکت داده‌اند.
# حذف گروه، همه‌ی مجوزهای آن (سایت، لیست، پوشه و آیتم) را هم حذف می‌کند؛ پس فقط بعد از مجوزهای جدید انجام می‌شود.
$legacy = @($web.SiteGroups | Where-Object { $_.Name -eq 'SHN-Visitors' -or ($_.Name -like 'SHN-Company-*' -and $_.Name -ne 'SHN-Company-Experts') })
if ($legacy) {
  if ($config.RemoveLegacyGroups -eq $false) {
    $legacy | ForEach-Object { Write-Note "گروه قدیمی $($_.Name) باقی ماند (RemoveLegacyGroups = false)" }
  } else {
    Write-Step 'حذف گروه‌های قدیمی'
    foreach ($g in $legacy) { $name = $g.Name; $web.SiteGroups.Remove($name); Write-Ok "حذف شد: $name" }
  }
}

# ---------------------------------------------------------------- ۷. صفحه‌ی خانه
Write-Step 'صفحه‌ی خانه'
$rootFolder = $web.RootFolder
$rootFolder.WelcomePage = 'SitePages/index.aspx'
$rootFolder.Update()
Write-Ok 'Welcome Page = SitePages/index.aspx'

$web.Dispose(); $site.Dispose()
Write-Host "`nنصب کامل شد. گام بعد: .\Deploy-ShastanFiles.ps1" -ForegroundColor Green
