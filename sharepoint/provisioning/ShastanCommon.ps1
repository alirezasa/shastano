<#
  توابع مشترک اسکریپت‌های سکوی نوآوری (با dot-source بارگذاری می‌شود).
#>

# SiteUrl هنوز نمونه است؟ (مثلاً <PORT> یا <HOST>)
function Assert-ShastanConfig($config) {
  $u = [string]$config.SiteUrl
  if (-not $u -or $u -match '[<>]' -or -not [Uri]::IsWellFormedUriString($u, [UriKind]::Absolute)) {
    throw "SiteUrl در shastan.config.json تکمیل نشده است: «$u» — نشانی داخلی وب‌اپلیکیشن جدید را بنویسید (مثلاً https://noavar.shastan.ir)."
  }
  $p = [string]$config.PublicUrl
  if ($p -and ($p -match '[<>]' -or -not [Uri]::IsWellFormedUriString($p, [UriKind]::Absolute))) {
    throw "PublicUrl در shastan.config.json نامعتبر است: «$p»"
  }
}

# Zone مربوط به یک نشانی از روی Alternate Access Mapping
function Find-ShastanZone($webApp, [string]$url) {
  $u = [Uri]$url
  $hostOnly = $null
  foreach ($a in $webApp.AlternateUrls) {
    if (-not $a.Uri) { continue }
    if ($a.Uri.Host -ieq $u.Host) {
      if ($a.Uri.Scheme -ieq $u.Scheme -and $a.Uri.Port -eq $u.Port) { return $a.UrlZone }
      if (-not $hostOnly) { $hostOnly = $a.UrlZone }
    }
  }
  return $hostOnly
}

# Zoneهایی که کاربران از آن‌ها وارد می‌شوند:
#   Zone = Auto (یا خالی) → Zone نشانی داخلی (SiteUrl) و Zone نشانی عمومی (PublicUrl) طبق AAM
#   Zone = Default / Internet / ... → فقط همان Zone
# اگر نشانی فقط در AAM یک Zone آمده ولی آن Zone گسترش (Extend) داده نشده است — مثلاً
# Intranet = https://noavar.shastan.ir روی همان سایت IIS پیش‌فرض — شیرپوینت تنظیمات احراز هویت و ناشناس
# Zone Default را برای آن به کار می‌برد؛ پس همان Default تنظیم می‌شود.
function Resolve-ShastanZones($webApp, $config) {
  $default = [Microsoft.SharePoint.Administration.SPUrlZone]::Default
  $name = [string]$config.Zone
  $found = @()
  if ($name -and $name -ne 'Auto') { $found = @([Microsoft.SharePoint.Administration.SPUrlZone]$name) }
  else {
    foreach ($url in @([string]$config.SiteUrl, [string]$config.PublicUrl)) {
      if (-not $url) { continue }
      $z = Find-ShastanZone $webApp $url
      if ($null -eq $z) { Write-Host "    [!] نشانی $url در Alternate Access Mapping وب‌اپلیکیشن $($webApp.Url) پیدا نشد" -ForegroundColor Yellow; continue }
      $found += $z
    }
  }
  $zones = @()
  foreach ($z in $found) {
    if (-not $webApp.IisSettings.ContainsKey($z)) {
      Write-Host "    [i] Zone $z فقط در AAM است (گسترش داده نشده)؛ تنظیمات Zone Default برای آن اعمال می‌شود" -ForegroundColor DarkCyan
      $z = $default
    }
    if ($zones -notcontains $z) { $zones += $z }
  }
  if (-not $zones) { $zones = @($default) }
  return $zones
}

function Show-ShastanAlternateUrls($webApp) {
  foreach ($a in ($webApp.AlternateUrls | Sort-Object { [int]$_.UrlZone })) {
    Write-Host ("    {0,-10} {1}" -f $a.UrlZone, $a.IncomingUrl)
  }
}

# حالت ورود: Windows (پیش‌فرض، مثل قبل) | Forms (فقط صفحه‌ی ورود LDAP) | Both (هر دو؛ پیشنهادی)
function Get-ShastanAuth($config) {
  $a = $config.Authentication
  $mode = if ($a -and $a.Mode) { [string]$a.Mode } else { 'Windows' }
  if ($mode -notin @('Windows', 'Forms', 'Both')) { throw "Authentication.Mode باید Windows، Forms یا Both باشد (نه «$mode»)." }
  [pscustomobject]@{
    Mode = $mode
    Windows = $mode -in @('Windows', 'Both')
    Forms = $mode -in @('Forms', 'Both')
    MembershipProvider = if ($a -and $a.MembershipProvider) { [string]$a.MembershipProvider } else { 'ShastanLdapMember' }
    RoleProvider = if ($a -and $a.RoleProvider) { [string]$a.RoleProvider } else { 'ShastanLdapRole' }
    SignInPage = if ($a -and $a.SignInPage) { [string]$a.SignInPage } else { '/_layouts/15/Shastan/login.aspx' }
  }
}

# DOMAIN\name → دامنه‌ی جدید طبق DomainMap (مثلاً AD.SHASTANGROUP.IR → SHASTAN)؛
# اگر نام کامل دامنه‌ی خود سرور آمده باشد، به نام کوتاه (NetBIOS) تبدیل می‌شود.
function Convert-ShastanLogin([string]$login, $config) {
  $login = $login.Trim()
  if ($login -notmatch '^([^\\|:]+)\\(.+)$') { return $login }
  $domain = $Matches[1]; $name = $Matches[2]
  if ($config.DomainMap) {
    foreach ($p in $config.DomainMap.PSObject.Properties) {
      if ($p.Name -ieq $domain) { $domain = [string]$p.Value; break }
    }
  }
  if ($env:USERDNSDOMAIN -and $env:USERDOMAIN -and $domain -ieq $env:USERDNSDOMAIN) { $domain = $env:USERDOMAIN }
  return "$domain\$name"
}

# هویت‌هایی که برای یک عضو (DOMAIN\Group یا Claim) به گروه شیرپوینت اضافه می‌شوند:
#   Windows → SHASTAN\Group      Forms → Role Claim گروه AD در LDAP: c:0-.f|shastanldaprole|group
function Get-ShastanMemberClaims([string]$raw, $config) {
  if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
  $raw = $raw.Trim()
  if ($raw -match '^[ci]:0') { return @($raw) }
  $auth = Get-ShastanAuth $config
  $login = Convert-ShastanLogin $raw $config
  $out = @()
  if ($auth.Windows) { $out += $login }
  if ($auth.Forms -and $login -match '\\') { $out += "c:0-.f|$($auth.RoleProvider.ToLower())|$($login.Split('\')[-1].ToLower())" }
  return $out
}
