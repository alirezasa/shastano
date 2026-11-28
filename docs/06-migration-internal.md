# انتقال سکوی نوآوری به سیستم داخلی (وب‌اپلیکیشن جدید، دامنه‌ی shastan.local)

| | |
|--|--|
| سایت فعلی (مبدأ) | `http://srv-shp-web:8080` — دامنه‌ی `AD.SHASTANGROUP.IR` |
| نشانی سایت | **`https://noavar.shastan.ir`** — وب‌اپلیکیشن `SharePoint - noavar` (`http://srv-shpfront:2029`) |
| دامنه‌ی کاربران | `shastan.local` (NetBIOS معمولاً `SHASTAN`) |
| ورود | **صفحه‌ی ورود اختصاصی (FBA + LDAP)** برای کاربران هلدینگ و کارشناسان شرکت‌ها + پیوند «ورود خودکار با حساب ویندوز» برای شبکه‌ی داخلی |
| ثبت‌نام | **ندارد** — هیچ صفحه یا دکمه‌ی ثبت‌نامی نیست؛ فقط حساب‌های AD که عضو گروه‌های سکو هستند وارد پنل می‌شوند |
| کاربر عمومی | بدون ورود، محتوای **منتشرشده و غیرمحرمانه** را می‌بیند و برای مسائل باز پیشنهاد می‌فرستد |

## نقش‌ها: چهار گروه شیرپوینت

| گروه شیرپوینت | گروه AD (در `shastan.config.json`) | چه کاری می‌کند |
|---------------|-----------------------------------|----------------|
| `SHN-Admins` — **ادمین** | `SHASTAN\SHN-Admins` (`AdminsMembers`) | Full Control سایت، مدیریت لیست‌ها، همه‌ی کارهای پنل |
| `SHN-Operators` — **مدیر بهره‌بردار** | `SHASTAN\SHN-Operators` (`OperatorsMembers`) | کارتابل: تأیید / برگشت / رد؛ ثبت و ویرایش رویدادها و انتشارات؛ بایگانی و بازگردانی؛ وضعیت فراخوان؛ محرمانه/عمومی کردن |
| `SHN-Reviewers` — **کارشناس بررسی‌کننده** | `SHASTAN\SHN-Reviewers` (`ReviewersMembers`) | کارتابل: تأیید / برگشت / رد، محرمانه/عمومی کردن، پیشنهادها و پیام‌ها؛ رویدادها و انتشارات فقط خواندن |
| `SHN-Company-Experts` — **کارشناسان شرکت** | همه‌ی گروه‌های ستون `ADGroup` در `companies.csv` | پنل شرکت: ثبت و ویرایش اطلاعات **فقط شرکت خودش** |

- تفکیک شرکت‌ها: گروه AD هر شرکت (مثلاً `SHASTAN\SHN-BUPC`) مستقیماً روی **پوشه‌ی همان شرکت** در هر لیست و روی پروفایل شرکت
  مجوز «Shastan Contributor» می‌گیرد؛ کارشناس شرکت الف پیش‌نویس‌ها و نماینده‌ی شرکت ب را نمی‌بیند.
- گروه‌های قدیمی `SHN-Holding-Admins` و `SHN-Holding-Reviewers` به `SHN-Admins` و `SHN-Reviewers` تغییر نام می‌دهند؛
  `SHN-Visitors` و `SHN-Company-<کد>` بعد از دادن مجوزهای جدید **حذف** می‌شوند (`"RemoveLegacyGroups": false` برای نگه داشتن).
- «همه‌ی کاربران واردشده» بدون گروه جداگانه مستقیماً روی سایت «خواندن» می‌گیرند (برای دیدن صفحات بعد از ورود).
- عضویت فقط در AD مدیریت می‌شود؛ تغییر نقش پس از بستن مرورگر (نقش ۱۰ دقیقه Cache می‌شود) اثر می‌کند.

## محتوای محرمانه

مسائل فناورانه، طرح‌های R&D، محصولات، قراردادها، طرح‌های توسعه، اختراعات و تفاهم‌نامه‌ها گزینه‌ی
**«محرمانه — قابل انتشار عمومی نیست»** دارند.

| | چه کسی می‌بیند |
|--|----------------|
| مورد عمومی و تأییدشده | همه، حتی بدون ورود |
| مورد **محرمانه** (حتی تأییدشده) | فقط ادمین، مدیر بهره‌بردار، کارشناس بررسی‌کننده و **شرکت صاحب آن** |
| پیش‌نویس / در انتظار / برگشتی / ردشده | فقط هلدینگ و شرکت صاحب آن |

- شرکت هنگام ثبت می‌تواند گزینه را بزند؛ هلدینگ هنگام تأیید (چک‌باکس پایین پنجره‌ی بررسی) یا بعداً در
  «مدیریت محتوا» (دکمه‌ی قفل) تصمیم نهایی را می‌گیرد.
- اجرای فنی: مورد محرمانه در شیرپوینت **هیچ‌وقت Approved نمی‌شود** (وضعیت Pending)؛ چون لیست‌ها Content Approval و
  «Draft Item Security = فقط کاربران دارای حق ویرایش» دارند، کاربر ناشناس و شرکت‌های دیگر آن را نه در صفحات و نه از REST نمی‌بینند.
- محرمانه کردن موردی که **قبلاً عمومی منتشر شده**: چون شیرپوینت آخرین نسخه‌ی تأییدشده را به عموم نشان می‌دهد، سامانه
  آن را با همان مقادیر و پیوست‌ها در همان پوشه **با شناسه‌ی جدید** می‌سازد، سابقه و پیشنهادهای مرتبط را منتقل و نسخه‌ی قبلی را
  به سطل بازیافت می‌فرستد (کد رهگیری ثابت می‌ماند؛ «ایجادکننده» هلدینگ ثبت می‌شود).
- محرمانه را فقط برای کل آن مورد می‌توان زد؛ شیرپوینت امنیت ستونی ندارد، پس در موارد عمومی اطلاعات محرمانه ننویسید.

روش کار مثل پایگاه دانش است: **داده‌ها** (لیست‌ها و کتابخانه‌ها) با **ShareGate** منتقل می‌شوند؛ صفحات، مستر پیج،
فایل‌های سمت سرور، گروه‌ها، مجوزها و تنظیمات ورود را `Initialize-ShastanMigratedSite.ps1` می‌سازد.
سایت قدیم دست نمی‌خورد و تا پایان آزمون راه برگشت است.

---

## ۰. خلاصه‌ی گام‌ها

| گام | کجا | کار |
|-----|-----|-----|
| ۱ | Central Admin / IIS / DNS | وب‌اپلیکیشن، Site Collection، AAM، گواهی SSL |
| ۲ | Active Directory (`shastan.local`) | گروه‌های هلدینگ و شرکت‌ها + حساب سرویس LDAP |
| ۳ | همه‌ی سرورهای شیرپوینت | ثبت Providerهای LDAP در سه web.config |
| ۴ | سایت قدیم | فقط‌خواندنی کردن (قبل از انتقال نهایی) |
| ۵ | ShareGate | انتقال لیست‌ها و کتابخانه‌ها |
| ۶ | سیستم توسعه | `npm run build` → پوشه‌ی `dist/sharepoint` |
| ۷ | سرور شیرپوینت | تکمیل `shastan.config.json` |
| ۸ | سرور شیرپوینت | `Initialize-ShastanMigratedSite.ps1 -WhatIfOnly` و سپس اجرای واقعی |
| ۹ | سایر سرورهای وب | `Install-ShastanLayouts.ps1` و `iisreset /noforce` |
| ۱۰ | مرورگر | آزمون با سه نوع کاربر |
| ۱۱ | IIS سایت قدیم | Redirect دائمی به نشانی جدید، حذف اعضای دامنه‌ی قدیم |

---

## ۱. وب‌اپلیکیشن و سایت مقصد

- [ ] Central Admin → Manage web applications → **New** روی `srv-shpfront`: Host header `noavar.shastan.ir`، پورت 443، SSL،
      احراز هویت **Windows (NTLM)**؛ Application Pool با همان حساب سرویس وب‌اپلیکیشن‌های دیگر.
- [ ] **Site Collection در ریشه** (`https://noavar.shastan.ir/`) با قالب **Team Site** (کلاسیک).
      Site Collection Administrator = حسابی که اسکریپت‌ها را اجرا می‌کند.
- [ ] Alternate Access Mapping (پیکربندی فعلی):

  | Zone | نشانی |
  |------|-------|
  | Default | `http://srv-shpfront:2029` |
  | Intranet | `https://noavar.shastan.ir` |

  لازم نیست Zone Intranet را Extend کنید: وقتی Zone فقط در AAM است، شیرپوینت تنظیمات Zone Default را برای آن به کار می‌برد و
  اسکریپت‌ها هم دسترسی ناشناس و صفحه‌ی ورود را روی Default تنظیم می‌کنند (پیام «فقط در AAM است» در خروجی طبیعی است).
- [ ] رکورد DNS `noavar.shastan.ir` در **DNS داخلی هم** (سرورهای شیرپوینت اسکریپت‌ها و آزمون را با همین نشانی اجرا می‌کنند)
      و **گواهی SSL** معتبر روی Binding پورت 443 سایت IIS (ورود با فرم فقط روی HTTPS).
- [ ] از روی سرور شیرپوینت: `Invoke-WebRequest https://noavar.shastan.ir -UseDefaultCredentials` بدون خطای گواهی پاسخ بدهد.
- [ ] Outgoing E-mail برای این وب‌اپلیکیشن (Central Admin → System Settings → Configure outgoing e-mail settings).
- [ ] سرورهای شیرپوینت دامنه‌ی `shastan.local` را می‌شناسند:
  ```powershell
  nltest /dsgetdc:shastan.local
  (Get-ADDomain shastan.local).NetBIOSName     # نام کوتاه دامنه برای DomainMap و HoldingAdminsMembers
  ```

## ۲. گروه‌ها و حساب سرویس در `shastan.local`

| گروه AD (Security) | نقش |
|--------------------|-----|
| `SHN-Admins` | ادمین سامانه |
| `SHN-Operators` | مدیر بهره‌بردار |
| `SHN-Reviewers` | کارشناسان بررسی‌کننده‌ی هلدینگ |
| یک گروه برای هر شرکت (همان نام ستون `ADGroup` در `companies.csv`، مثلاً `SHN-BUPC`) | کارشناسان آن شرکت |

- نام گروه‌ها را **همان نام قبلی** بگذارید تا `companies.csv` تغییر نکند (اسکریپت فقط نام دامنه را عوض می‌کند).
- هر کاربر فقط عضو **یک** گروه شرکت باشد؛ کاربران هلدینگ عضو گروه شرکت‌ها نشوند.
- گروه‌ها در OU تعریف‌شده در `groupContainer` (Provider نقش‌ها) باشند، وگرنه ورود LDAP عضویت را نمی‌بیند.
- حساب سرویس فقط‌خواندنی برای LDAP (مثلاً `SHASTAN\svc-sp-ldap`)، اتصال با **LDAPS (636)**.

## ۳. Providerهای LDAP در web.config (روی همه‌ی سرورهای شیرپوینت)

دقیقاً طبق [`02-authentication-fba-ldap.md`](02-authentication-fba-ldap.md) بخش ۳ و ۴، با مقادیر دامنه‌ی جدید:
`server="<DC در shastan.local>"`، `userContainer` / `groupContainer` با `DC=shastan,DC=local`، حساب `SHASTAN\svc-sp-ldap`.
نام Providerها باید `ShastanLdapMember` و `ShastanLdapRole` بماند (یا در `shastan.config.json` → `Authentication` عوض شود).

| فایل | چه چیزی |
|------|---------|
| web.config سایت IIS وب‌اپلیکیشن جدید (هر Zone که گسترش داده‌اید) | دو Provider داخل `<membership>` و `<roleManager>` موجود (پیش‌فرض‌ها را عوض نکنید) |
| `…\16\WebServices\SecurityToken\web.config` | دو Provider |
| web.config سایت Central Administration | دو Provider (برای People Picker) |

قبل از ویرایش نسخه‌ی پشتیبان بگیرید. `Set-ShastanFormsAuth.ps1` وجود Providerها را روی همین سرور بررسی می‌کند و
اگر نباشند **هیچ تغییری نمی‌دهد**.

## ۴. فقط‌خواندنی کردن سایت قدیم (قبل از انتقال نهایی)

تا ثبت‌ها (پیشنهاد، پیام تماس، ویرایش شرکت‌ها) بین انتقال و راه‌اندازی گم نشوند:
```powershell
Set-SPSite -Identity http://srv-shp-web:8080 -LockState ReadOnly     # برگشت: -LockState Unlock
```
پیشنهاد: یک انتقال آزمایشی بدون قفل انجام دهید، همه‌ی گام‌ها را تمرین کنید، و برای انتقال نهایی سایت را قفل کنید.

## ۵. انتقال با ShareGate

| منتقل کنید (به همین ترتیب؛ به‌خاطر Lookupها) | منتقل نکنید (اسکریپت می‌سازد) |
|-----------------------------------------------|-------------------------------|
| ۱) `TechDomains`، `CompanyCategories`، `SiteSettings` | `SitePages`، `SiteAssets`، `PanelPages` |
| ۲) `Companies`، `CompanyLogos` | مستر پیج `shastan.master` |
| ۳) `TechChallenges`، `RDProjects`، `Products`، `Contracts`، `DevelopmentPlans`، `Patents`، `MoUs`، `Events`، `Publications`، `CompanyContacts` | گروه‌های `SHN-*` و مجوزهای سایت |
| ۴) `Proposals`، `ContactMessages`، `AuditLog` | |

تنظیمات ShareGate:
- **Copy content** در سایت خالی (قبل از اجرای اسکریپت)، تا **شناسه‌ی آیتم‌ها (ID)** حفظ شوند؛ Lookupها (شرکت، حوزه، مسئله) به شناسه وابسته‌اند.
- حفظ **Created / Modified / Author / Editor**، **نسخه‌ها** و **وضعیت تأیید (Content Approval)** — وگرنه همه‌ی موارد منتشرشده
  «در انتظار تأیید» می‌شوند و برای عموم دیده نمی‌شوند.
- **پیوست‌ها** (مسائل و پیشنهادها) و **پوشه‌های شرکت‌ها** (`001`، `002`، …) حتماً منتقل شوند.
- مجوزها را منتقل **نکنید** (Permissions: off). اسکریپت مجوز اختصاصی هر پوشه و پروفایل شرکت را با گروه‌های جدید دوباره می‌سازد.
- **User & Group Mapping**: `AD\x` (یا `AD.SHASTANGROUP.IR\x`) ← `SHASTAN\x` برای ستون‌های کاربر (بررسی‌کننده، ایجادکننده).

> ترتیب درست: **اول ShareGate، بعد اسکریپت.** اگر اسکریپت قبل از انتقال اجرا شود، ShareGate ستون‌ها را دوباره کنار ستون‌های
> موجود می‌سازد و داده در ستون‌هایی می‌نشیند که سامانه نمی‌خواند. اسکریپت این حالت را تشخیص می‌دهد و می‌پرسد.

## ۶. ساخت بسته (روی سیستم توسعه)

```bash
git pull
npm install
npm run build
```
پوشه‌ی `dist/sharepoint` را روی سرور شیرپوینت کپی کنید: **`C:\Deploy\shastan`** و اسکریپت‌ها را از
`C:\Deploy\shastan\sharepoint\provisioning` اجرا کنید.

> ⚠️ پوشه‌ی سکوی نوآوری را با پوشه‌ی پایگاه دانش (`C:\Deploy\kb`) یکی نکنید؛ `Deploy-ShastanFiles.ps1` مستر پیج و صفحات را از
> پوشه‌های کنار `provisioning` بارگذاری می‌کند و فایل‌های دو سامانه نباید قاطی شوند.
اگر سایت در ریشه‌ی وب‌اپلیکیشن نیست (مثلاً `/sites/innovation`)، پیش از build: `$env:SHN_SP_SITE="/sites/innovation"`.

## ۷. shastan.config.json

```json
{
  "SiteUrl": "https://noavar.shastan.ir",
  "PublicUrl": "https://noavar.shastan.ir",
  "WebApplicationName": "",
  "Zone": "Auto",
  "EnableAnonymousOnWebApplication": true,
  "Authentication": { "Mode": "Both", "MembershipProvider": "ShastanLdapMember", "RoleProvider": "ShastanLdapRole",
                      "SignInPage": "/_layouts/15/Shastan/login.aspx" },
  "DomainMap": { "AD.SHASTANGROUP.IR": "SHASTAN", "AD": "SHASTAN" },
  "LegacyHosts": ["srv-shp-web", "noavar.shastan.ir"],
  "AdminsMembers": ["SHASTAN\\SHN-Admins"],
  "OperatorsMembers": ["SHASTAN\\SHN-Operators"],
  "ReviewersMembers": ["SHASTAN\\SHN-Reviewers"],
  "VisitorsMembers": ["c:0(.s|true"],
  "RemoveLegacyGroups": true,
  ...
}
```

| کلید | توضیح |
|------|-------|
| `SiteUrl` | نشانی‌ای که اسکریپت‌ها روی سرور با آن کار می‌کنند: `https://noavar.shastan.ir` |
| `PublicUrl` | نشانی عمومی؛ نشانی‌های قدیمی داخل داده‌ها (مثلاً نشانی لوگوی شرکت‌ها) به این تبدیل می‌شوند |
| `WebApplicationName` | اختیاری؛ اگر نام وب‌اپلیکیشن را بنویسید و `SiteUrl` به وب‌اپلیکیشن دیگری اشاره کند هشدار می‌دهد |
| `Zone: "Auto"` | دسترسی ناشناس و صفحه‌ی ورود روی Zone نشانی داخلی و Zone نشانی عمومی (از AAM) |
| `Authentication.Mode` | `Both` (پیشنهادی) = صفحه‌ی ورود LDAP + ورود با حساب ویندوز؛ `Forms` = فقط صفحه‌ی ورود (Zone Default برای Crawl همچنان Windows دارد)؛ `Windows` = بدون صفحه‌ی ورود اختصاصی |
| `DomainMap` | نام دامنه‌ی قدیم در `companies.csv` و همین فایل به دامنه‌ی جدید تبدیل می‌شود؛ پس `companies.csv` را لازم نیست عوض کنید |
| `LegacyHosts` | نام میزبان‌های قدیم که داخل داده‌ها با نشانی جدید جایگزین می‌شوند |
| `AdminsMembers` / `OperatorsMembers` / `ReviewersMembers` | گروه‌های AD (نه کاربر تکی) برای سه گروه هلدینگ. در حالت Forms/Both برای هر گروه هم گروه ویندوز و هم Role Claim LDAP (`c:0-.f|shastanldaprole|<نام گروه>`) اضافه می‌شود. کلیدهای قدیمی `HoldingAdminsMembers` / `HoldingReviewersMembers` هم خوانده می‌شوند |
| `RemoveLegacyGroups` | `true` = حذف `SHN-Visitors` و `SHN-Company-<کد>` بعد از دادن مجوزهای جدید |

> هویت ورود با فرم (`i:0#.f|shastanldapmember|ali`) و هویت ویندوز همان شخص (`i:0#.w|shastan\ali`) از دید شیرپوینت دو کاربر
> جدا هستند؛ چون مجوزها به **گروه‌ها** داده می‌شود، هر دو روش ورود همان نقش (شرکت / هلدینگ) را می‌گیرند.

## ۸. اجرای اسکریپت

در **SharePoint Management Shell** (Run as administrator)، با حسابی که Farm Admin و Site Collection Admin است:

```powershell
cd C:\Deploy\shastan\provisioning
Set-ExecutionPolicy -Scope Process Bypass

.\Initialize-ShastanMigratedSite.ps1 -WhatIfOnly     # ۱) فقط گزارش؛ هیچ تغییری نمی‌دهد
.\Initialize-ShastanMigratedSite.ps1                 # ۲) اجرای واقعی
```

خروجی `-WhatIfOnly` را بخوانید: AAM، Zoneها، نشانی‌های قدیمی، آیتم‌هایی که نشانی‌شان اصلاح می‌شود و مشکلات داده.

اسکریپت به‌ترتیب:
1. `Set-ShastanFormsAuth.ps1` — بررسی Providerها، Windows + Forms روی Zoneها، صفحه‌ی ورود `/_layouts/15/Shastan/login.aspx`
2. `Install-ShastanPortal.ps1` — ستون‌ها، سطوح دسترسی، گروه‌های `SHN-*` با اعضای دامنه‌ی جدید (و Role Claim LDAP)،
   مجوز پوشه‌ی هر شرکت و پروفایل شرکت، دسترسی ناشناس، خاموش کردن Lockdown، صفحه‌ی خانه
3. تبدیل نشانی‌های مطلق قدیمی (`http://srv-shp-web:8080/...`) در ستون‌های متنی همه‌ی لیست‌ها (بدون تغییر وضعیت تأیید)
4. بررسی سلامت: آیتم بیرون از پوشه‌ی شرکت، آیتم در پوشه‌ی شرکت دیگر، ارجاع به شرکت/مسئله‌ی ناموجود، گروه شرکت بدون عضو
5. گزارش اعضای دامنه‌ی قدیم در گروه‌های `SHN-*`
6. `Install-ShastanLayouts.ps1` + `Deploy-ShastanFiles.ps1` + `Test-ShastanAnonymous.ps1`

| پارامتر | کار |
|---------|-----|
| `-WhatIfOnly` | فقط گزارش |
| `-OldHosts` | نام میزبان‌های قدیم (پیش‌فرض: `LegacyHosts`) |
| `-OldDomain` | دامنه‌های قدیم برای گزارش/حذف اعضا (پیش‌فرض: کلیدهای `DomainMap`) |
| `-RemoveOldMembers` | حذف اعضای دامنه‌ی قدیم از گروه‌های `SHN-*` (بعد از آزمون موفق) |
| `-AllowEmpty` | اجرا بدون پرسش وقتی لیست شرکت‌ها خالی است (نصب تازه بدون انتقال داده) |
| `-SkipFormsAuth` / `-SkipInstall` / `-SkipDeploy` | اجرا نکردن گام ۱ / گام ۲ / گام ۶ |

اسکریپت‌ها را می‌توان جداگانه هم اجرا کرد (`Set-ShastanFormsAuth.ps1 -WhatIfOnly`، `Install-ShastanPortal.ps1`، ...).
اجرای دوباره بی‌خطر است.

## ۹. سایر سرورهای وب

روی **هر** سرور وب (WFE) فارم:
```powershell
cd C:\Deploy\shastan\provisioning
.\Install-ShastanLayouts.ps1
iisreset /noforce
```
(web.config همه‌ی سرورها باید Providerهای بخش ۳ را داشته باشد.)

برای ورود بی‌صدا با «حساب ویندوز» روی رایانه‌های دامنه، با Group Policy نشانی‌ها را در **Local Intranet** بگذارید:
`Administrative Templates > Windows Components > Internet Explorer > Internet Control Panel > Security Page > Site to Zone Assignment List`
— `https://noavar.shastan.ir` = `1`.

## ۱۰. آزمون

**الف) کاربر عمومی** — پنجره‌ی InPrivate روی رایانه‌ی بیرون از دامنه، `https://noavar.shastan.ir`
- [ ] صفحه‌ی خانه بدون پرسیدن نام کاربری؛ حوزه‌ها، شرکت‌ها، مسائل، رویدادها و انتشارات منتقل‌شده دیده می‌شوند.
- [ ] لوگوی شرکت‌ها و پیوست مسائل باز می‌شوند (نشانی قدیم در آن‌ها نیست).
- [ ] `…/Lists/TechChallenges` و `…/PanelPages/admin.aspx` باز نمی‌شوند / به صفحه‌ی ورود می‌روند.
- [ ] ارسال پیشنهاد با فایل و فرم تماس با کپچا → کد رهگیری؛ ایمیل به `HoldingNotifyEmails`.

**ب) هلدینگ** — «ورود» → صفحه‌ی ورود اختصاصی → نام کاربری `shastan.local` (بدون دامنه) و رمز؛ با یک کاربر از هر گروه
- [ ] «کارتابل» باز می‌شود و زیر نام کاربر نقش او نوشته شده است (ادمین سامانه / مدیر بهره‌بردار / کارشناس بررسی‌کننده).
- [ ] ادمین و مدیر بهره‌بردار: «رویداد جدید» و بایگانی دیده می‌شود؛ کارشناس بررسی‌کننده: فقط بررسی و تأیید.
- [ ] با «ورود خودکار با حساب ویندوز» روی رایانه‌ی دامنه هم همان نقش را دارد.

**محرمانه**
- [ ] یک مسئله را هنگام تأیید «محرمانه» کنید → در پنجره‌ی InPrivate نه در فهرست، نه با نشانی مستقیم
      (`/SitePages/challenge.aspx?id=…`) و نه از `/_api/web/lists/getbytitle('TechChallenges')/items` دیده نمی‌شود.
- [ ] کارشناس شرکت صاحب آن مورد را در پنل خودش با نشان «محرمانه» می‌بیند؛ کارشناس شرکت دیگر نمی‌بیند.
- [ ] یک مورد منتشرشده را از «مدیریت محتوا» محرمانه کنید → از سایت عمومی حذف می‌شود و پیوست‌هایش همراهش می‌ماند.
- [ ] همان را «عمومی» کنید → دوباره برای همه دیده می‌شود.

**ج) شرکت** — کاربر عضو گروه AD یک شرکت
- [ ] «پنل شرکت» با نام همان شرکت؛ مسائل و طرح‌های قبلی شرکت دیده می‌شوند.
- [ ] ویرایش یک مورد → ارسال → در کارتابل هلدینگ → تأیید → در پنجره‌ی InPrivate دیده می‌شود.
- [ ] **کلیدی:** کاربر شرکت دیگر پیش‌نویس‌ها و نماینده‌ی این شرکت را نمی‌بیند.

## ۱۱. پس از راه‌اندازی

- روی سایت IIS نشانی قدیم (`srv-shp-web:8080`) یک **HTTP Redirect دائمی (301)** به `https://noavar.shastan.ir` بگذارید.
- سایت قدیم را فقط‌خواندنی نگه دارید (راه برگشت)؛ پس از یک دوره‌ی اطمینان، بایگانی/حذف.
- حذف اعضای دامنه‌ی قدیم از گروه‌ها:
  ```powershell
  .\Initialize-ShastanMigratedSite.ps1 -SkipFormsAuth -SkipInstall -SkipDeploy -RemoveOldMembers
  ```
- افزودن/حذف کارشناس شرکت یا هلدینگ از این پس فقط در گروه‌های AD دامنه‌ی `shastan.local` انجام می‌شود.

**برگشت (Rollback):** تا وقتی سایت قدیم دست نخورده است: `Set-SPSite http://srv-shp-web:8080 -LockState Unlock` و برداشتن Redirect.

## ۱۲. رفع اشکال

| نشانه | علت / راه |
|-------|-----------|
| خطای گواهی یا «remote name could not be resolved» در آزمون | `noavar.shastan.ir` در DNS داخلی نیست یا گواهی SSL روی سرور معتبر نیست |
| مورد محرمانه در سایت عمومی دیده می‌شود | اسکریپت را با `-WhatIfOnly` اجرا کنید (بخش سلامت داده) و از پنل «عمومی کردن» و دوباره «محرمانه کردن» بزنید؛ Cache مرورگر (۵ دقیقه) |
| کارشناس بررسی دکمه‌ی ثبت رویداد/انتشارات را نمی‌بیند | طبیعی است؛ این کار با ادمین و مدیر بهره‌بردار است |
| `Cannot find an SPSite object` | `SiteUrl` در AAM نیست یا Site Collection ریشه ساخته نشده |
| «Provider … در web.config ثبت نشده است» | بخش ۳؛ روی همین سرور و Zone همان سایت IIS |
| صفحه‌ی ورود: «نام کاربری یا رمز عبور نادرست است» با رمز درست | `userContainer` / `userFilter` / حساب سرویس LDAP؛ اتصال LDAPS از سرور (`ldp.exe`) |
| ورود موفق ولی «دسترسی ندارید» یا نقش «عمومی» | گروه AD در `groupContainer` نیست، یا نام گروه (cn) با `companies.csv` فرق دارد؛ خروجی «افزودن … ناموفق بود» در Install را ببینید؛ مرورگر را ببندید (نقش ۱۰ دقیقه Cache می‌شود) |
| کاربر عمومی پنجره‌ی نام کاربری می‌بیند | دسترسی ناشناس روی Zone نشانی عمومی خاموش است: `Install-ShastanPortal.ps1` (با `Zone: Auto`) |
| موارد منتشرشده برای عموم دیده نمی‌شوند | ShareGate وضعیت تأیید را حفظ نکرده: از کارتابل هلدینگ دوباره تأیید کنید یا انتقال را با حفظ Approval تکرار کنید |
| «… در پوشه‌ی X است ولی شرکت آن Y است» | آیتم را در ShareGate به پوشه‌ی درست منتقل کنید یا از پنل هلدینگ اصلاح کنید؛ مجوزها بر اساس پوشه است |
| «… به شرکت/مسئله‌ی ناموجود ارجاع دارد» | ShareGate شناسه‌ها را عوض کرده؛ لیست‌های پایه را قبل از وابسته‌ها و در سایت خالی منتقل کنید (بخش ۵) |
| پیوند «ورود با حساب ویندوز» دیده نمی‌شود | `Authentication.Mode` روی `Forms` است یا Windows روی آن Zone فعال نیست |
| تنظیمات جدید دیده نمی‌شود | `iisreset /noforce` روی همه‌ی سرورهای وب |
