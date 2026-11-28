# راهنمای گام‌به‌گام استقرار روی SharePoint Server 2019

> آدرس فعلی: `http://srv-shp-web:8080` — در آینده دامنه (بخش ۹).
> همه‌ی لیست‌ها، کتابخانه‌ها، ستون‌ها، گروه‌ها و مجوزها **با اسکریپت** ساخته می‌شوند؛ ساخت دستی لازم نیست
> و اجرای مجدد اسکریپت‌ها بی‌خطر است (موارد موجود حذف یا بازنویسی نمی‌شوند).
> نسخه‌ی شیرپوینت **هیچ داده‌ی نمایشی ندارد**؛ فقط ۷ حوزه‌ی فناورانه، دسته‌بندی‌ها و شرکت‌هایی که خودتان وارد می‌کنید.

---

## ۰. خلاصه

| گام | کجا | کار |
|-----|-----|-----|
| ۱ | Active Directory | ساخت گروه‌های AD |
| ۲ | سیستم توسعه | `npm run build` → پوشه‌ی `dist/sharepoint` |
| ۳ | سرور شیرپوینت | تکمیل `shastan.config.json` و `companies.csv` |
| ۴ | سرور شیرپوینت | `Install-ShastanPortal.ps1` — لیست‌ها، گروه‌ها، مجوزها |
| ۵ | **همه‌ی** سرورهای وب | `Install-ShastanLayouts.ps1` — هندلر فرم‌های عمومی و کپچا |
| ۶ | سرور شیرپوینت | `Deploy-ShastanFiles.ps1` — مستر پیج، صفحات، CSS/JS |
| ۷ | مرورگر | تست با سه نوع کاربر |

---

## ۱. آنچه لازم است (از شما)

| مورد | مقدار فعلی / توضیح |
|------|-------------------|
| آدرس Site Collection | `http://srv-shp-web:8080` — اگر سکو در ریشه نیست (مثلاً `/sites/innovation`) در گام ۲ اعلام شود |
| حساب اجرا | Farm Administrator + Site Collection Administrator، روی سرور شیرپوینت |
| نام دامنه‌ی AD | `AD.SHASTANGROUP.IR` (اسکریپت آن را خودکار به نام کوتاه NetBIOS دامنه‌ی سرور تبدیل می‌کند) |
| فهرست شرکت‌های تابعه | کد (لاتین، مثل `001`)، نام، دسته‌بندی، گروه AD |
| دسته‌بندی شرکت‌ها | مثلاً پتروشیمی، نفت و گاز، … |
| ایمیل اطلاع‌رسانی هلدینگ | برای پیشنهادها، پیام‌ها و درخواست‌های جدید |
| Outgoing E-mail | در Central Admin → System Settings → Configure outgoing e-mail settings (برای ارسال ایمیل) |
| Node.js 18+ | فقط روی سیستمی که `npm run build` اجرا می‌شود (نه روی سرور) |

## ۲. گروه‌های Active Directory

> **ساختار فعلی چهار گروه است** (`SHN-Admins`، `SHN-Operators`، `SHN-Reviewers`، `SHN-Company-Experts`) و گروه AD هر شرکت
> مستقیماً روی پوشه‌ی همان شرکت مجوز می‌گیرد؛ جدول زیر ساختار قبلی است. جزئیات: [`06-migration-internal.md`](06-migration-internal.md) بخش «نقش‌ها».

| گروه AD (پیشنهادی) | اعضا | نقش در سکو |
|--------------------|------|-----------|
| `SHN-Holding-Admins` | مدیران سامانه در هلدینگ | کارتابل + مدیریت لیست‌ها |
| `SHN-Holding-Reviewers` | کارشناسان بررسی هلدینگ | کارتابل: تأیید / برگشت / رد |
| `SHN-Company-001` ، `SHN-Company-002` ، … | کارشناسان هر شرکت | پنل همان شرکت |

> یک کاربر فقط باید عضو **یکی** از گروه‌های شرکت باشد. کاربران هلدینگ عضو گروه شرکت‌ها نشوند.
> افزودن/حذف کاربر بعدها فقط در AD انجام می‌شود (بدون تغییر در شیرپوینت).

## ۳. ساخت بسته (روی سیستم توسعه)

```bash
git pull
npm install
npm run build
# اگر سکو در ریشه‌ی http://srv-shp-web:8080 نیست:
#   Windows (PowerShell):  $env:SHN_SP_SITE="/sites/innovation"; npm run build
```

خروجی: `dist/sharepoint/` — کل این پوشه را روی سرور شیرپوینت کپی کنید (مثلاً `C:\Deploy\shastan`):

```
dist/sharepoint/
  provisioning/   اسکریپت‌ها + shastan.config.json + companies.sample.csv + lists.json
  masterpage/     shastan.master
  SitePages/      صفحات عمومی (index, challenges, challenge, companies, company, catalog, contact)
  PanelPages/     پنل شرکت و کارتابل هلدینگ
  SiteAssets/     CSS، JS، فونت، آیکن
  layouts/        فایل‌های سمت سرور (LAYOUTS\Shastan)
```

## ۴. تکمیل تنظیمات (روی سرور)

> `shastan.config.json` مخزن اکنون برای سیستم داخلی جدید تنظیم شده است (`Zone: Auto`، `Authentication`، `DomainMap`)؛
> توضیح کلیدهای جدید در [`06-migration-internal.md`](06-migration-internal.md) بخش ۷.

**`provisioning\shastan.config.json`**
```json
{
  "SiteUrl": "http://srv-shp-web:8080",
  "Zone": "Default",
  "EnableAnonymousOnWebApplication": true,
  "CompaniesCsv": "companies.csv",
  "Categories": ["پتروشیمی", "نفت و گاز", "پالایش و روانکار", "خدمات مهندسی", "سرمایه‌گذاری"],
  "HoldingAdminsMembers": ["AD.SHASTANGROUP.IR\\SHN-Holding-Admins"],
  "HoldingReviewersMembers": ["AD.SHASTANGROUP.IR\\SHN-Holding-Reviewers"],
  "VisitorsMembers": ["c:0(.s|true"],
  "HoldingNotifyEmails": "innovation@shastan.ir"
}
```
- `EnableAnonymousOnWebApplication`: دسترسی ناشناس را روی Zone Web Application روشن می‌کند (برای کاربران عمومی بدون ورود لازم است).
- `c:0(.s|true` یعنی «همه‌ی کاربران واردشده‌ی Windows»؛ فقط حق خواندن صفحات و محتوای عمومی را می‌گیرند.

**`provisioning\companies.csv`** — فهرست فعلی در مخزن آمده است؛ شرکت‌های دیگر را اضافه کنید. جداکننده می‌تواند
**Tab** (کپی مستقیم از Excel)، کاما یا `;` باشد؛ فایل با کدگذاری **UTF-8** ذخیره شود:
```
CompanyCode	Title	Category	Icon	ADGroup
001	شرکت پتروشیمی بوشهر	پتروشیمی	fa-flask	AD.SHASTANGROUP.IR\SHN-BUPC
002	شرکت پتروشیمی مرجان	پتروشیمی	fa-flask	AD.SHASTANGROUP.IR\SHN-MARJ
```
اسکریپت قبل از هر تغییری فایل را بررسی می‌کند (کد تکراری، نام خالی، گروه AD بدون `\`) و در صورت اشکال متوقف می‌شود.
- `CompanyCode`: فقط حروف لاتین/عدد؛ نام پوشه‌ی شرکت در لیست‌ها می‌شود و **بعداً تغییر ندهید**.
- `Category`: باید یکی از `Categories` بالا باشد.
- `Icon`: نام آیکن [FontAwesome 6](https://fontawesome.com/search?o=r&m=free&s=solid) (تا زمانی که لوگو بارگذاری شود).
- `ADGroup`: گروه AD کاربران آن شرکت به شکل `DOMAIN\Group` (چند گروه با `|`). نام گروه آزاد است؛ گروه شیرپوینت متناظر همیشه `SHN-Company-<کد>` نام می‌گیرد.

## ۵. نصب لیست‌ها، گروه‌ها و مجوزها

در **SharePoint Management Shell** (Run as administrator):
```powershell
cd C:\Deploy\shastan\provisioning
Set-ExecutionPolicy -Scope Process Bypass
.\Install-ShastanPortal.ps1 -WhatIfOnly   # فقط بررسی ورودی‌ها
.\Install-ShastanPortal.ps1
```

### آنچه ساخته می‌شود

**لیست‌ها**

| لیست (نام فنی) | محتوا | دسترسی ناشناس | شرکت | هلدینگ |
|----------------|-------|:-------------:|------|--------|
| `TechDomains` | حوزه‌های ۷گانه (پر می‌شود) | خواندن | خواندن | ویرایش |
| `CompanyCategories` | دسته‌بندی شرکت‌ها (از config) | خواندن | خواندن | ویرایش |
| `Companies` | پروفایل شرکت‌ها (از CSV) | خواندن نسخه‌ی تأییدشده | ویرایش آیتم خودش | تأیید |
| `CompanyContacts` | نماینده‌ی فناوری | ✖ | پوشه‌ی خودش | تأیید |
| `TechChallenges` | مسائل فناورانه (RFP) + پیوست | خواندن تأییدشده | پوشه‌ی خودش | تأیید |
| `RDProjects` | طرح‌های R&D | خواندن تأییدشده | پوشه‌ی خودش | تأیید |
| `Products` | محصولات دانش‌بنیان | خواندن تأییدشده | پوشه‌ی خودش | تأیید |
| `Contracts` | قراردادهای رفع نیاز | خواندن تأییدشده | پوشه‌ی خودش | تأیید |
| `DevelopmentPlans` | طرح‌های توسعه‌ای | خواندن تأییدشده | پوشه‌ی خودش | تأیید |
| `Patents` | اختراعات | خواندن تأییدشده | پوشه‌ی خودش | تأیید |
| `MoUs` | تفاهم‌نامه‌ها | خواندن تأییدشده | پوشه‌ی خودش | تأیید |
| `Events` | رویدادها و نمایشگاه‌ها | خواندن | خواندن | ثبت و انتشار |
| `Proposals` | پیشنهادهای دانش‌بنیان‌ها + فایل | ✖ (فقط از طریق هندلر) | خواندن پیشنهادهای مسائل خودش | ارزیابی |
| `ContactMessages` | پیام‌های تماس | ✖ (فقط از طریق هندلر) | ✖ | مدیریت |
| `AuditLog` | سابقه‌ی عملیات و نظرات | ✖ | پوشه‌ی خودش | همه |
| `SiteSettings` | تنظیمات (ایمیل اطلاع‌رسانی) | ✖ | خواندن | ویرایش |

**کتابخانه‌های اسناد**

| کتابخانه | محتوا | دسترسی ناشناس |
|----------|-------|:-------------:|
| `Publications` | انتشارات و گزارش‌ها (هر فایل = یک سند با عنوان، نوع، تاریخ، خلاصه) | خواندن تأییدشده |
| `CompanyLogos` | لوگوی شرکت‌ها؛ نشانی فایل در پروفایل شرکت (ستون «نشانی تصویر لوگو») درج می‌شود | خواندن |
| `SitePages` | صفحات عمومی سکو | خواندن |
| `PanelPages` | صفحات پنل‌ها (باز کردن آن = درخواست ورود) | ✖ |
| `SiteAssets` | CSS، JS، فونت | خواندن |

> **چرا اسناد مسائل و پیشنهادها «پیوست» هستند نه کتابخانه‌ی جدا؟** پیوست دقیقاً همان مجوز آیتم را دارد: پیوست پیش‌نویس
> یک مسئله برای عموم و شرکت‌های دیگر دیده نمی‌شود و پس از تأیید همراه با مسئله منتشر می‌شود. کتابخانه‌ی جدا یعنی
> مدیریت موازی مجوزها و خطر انتشار زودهنگام فایل.

**تنظیمات هر لیست داده**: Versioning (۵۰ نسخه)، Content Approval، Draft Item Security = «فقط کاربرانی که حق ویرایش دارند»،
ستون‌ها با نام فنی انگلیسی و عنوان فارسی، ایندکس روی شرکت/حوزه/وضعیت.

**گروه‌ها و سطوح دسترسی**: `SHN-Holding-Admins` (Shastan Admin)، `SHN-Holding-Reviewers` (Shastan Reviewer)،
`SHN-Visitors`، `SHN-Company-<کد>` (Shastan Contributor = ثبت و ویرایش بدون حذف).

**سایر**: خاموش شدن MDS، **خاموش شدن Lockdown Mode** (این قابلیت مجوز «Use Remote Interfaces» را از کاربر ناشناس می‌گیرد و صفحات عمومی داده‌ای نمایش نمی‌دهند)، مجوز Use Remote Interfaces برای ناشناس در سطح سایت، صفحه‌ی خانه = `SitePages/index.aspx`.
لیست‌های غیرعمومی (`CompanyContacts`، `Proposals`، `ContactMessages`، `AuditLog`، `SiteSettings`، `PanelPages`) دسترسی ناشناس ندارند، پس خاموش بودن Lockdown آن‌ها را باز نمی‌کند.

### بررسی دسترسی کاربر ناشناس
```powershell
.\Test-ShastanAnonymous.ps1
```
درخواست‌ها را بدون ورود (مثل مرورگر کاربر عمومی) ارسال می‌کند و برای صفحه، CSS، REST حوزه‌ها/شرکت‌ها/مسائل، لیست‌های محرمانه و کپچا نتیجه را با مقدار مورد انتظار مقایسه می‌کند.

## ۶. نصب فایل‌های سمت سرور (روی همه‌ی سرورهای وب)

```powershell
cd C:\Deploy\shastan\provisioning
.\Install-ShastanLayouts.ps1
```
→ `…\16\TEMPLATE\LAYOUTS\Shastan\` شامل `PublicSubmit.ashx` (ذخیره‌ی پیشنهاد و پیام با کپچا، محدودیت ۵ درخواست در ۱۰ دقیقه برای هر IP، حداکثر ۳ فایل ۱۰ مگابایتی)، `Captcha.ashx` و `login.aspx` (برای زمان دامنه).
این فایل‌ها Visual Studio یا WSP نمی‌خواهند؛ ASP.NET آن‌ها را در اولین درخواست کامپایل می‌کند.

## ۷. استقرار قالب و صفحات

```powershell
.\Deploy-ShastanFiles.ps1
```
بعد از هر تغییر در قالب یا کد: `npm run build` → کپی `dist/sharepoint` → همین اسکریپت (و اگر `layouts` تغییر کرده، گام ۶).

## ۸. تست

**الف) کاربر عمومی** — پنجره‌ی Private/InPrivate مرورگر، آدرس `http://srv-shp-web:8080`
- [ ] صفحه‌ی اصلی بدون درخواست نام کاربری باز می‌شود و ۷ حوزه و شرکت‌ها دیده می‌شوند.
- [ ] `http://srv-shp-web:8080/Lists/TechChallenges` و `/_layouts/15/viewlsts.aspx` برای ناشناس **باز نمی‌شود**.
- [ ] `…/PanelPages/admin.aspx` درخواست ورود می‌دهد.

**ب) کاربر هلدینگ** — ورود → «کارتابل»
- [ ] ثبت یک رویداد در «مدیریت محتوا → رویدادها» و دیدن آن در صفحه‌ی عمومی.
- [ ] بارگذاری یک گزارش در «انتشارات» و دانلود آن از صفحه‌ی عمومی.

**ج) کاربر شرکت** — ورود → «پنل شرکت» (نام شرکت در هدر نمایش داده شود)
- [ ] تکمیل پروفایل شرکت و نماینده → ارسال → در کارتابل هلدینگ دیده شود.
- [ ] ثبت یک مسئله با پیوست → ارسال → هلدینگ «برگشت جهت اصلاح» با دلیل → شرکت نظر را ببیند → اصلاح → هلدینگ تأیید.
- [ ] **کلیدی:** مسئله‌ی تأییدشده در پنجره‌ی Private (ناشناس) دیده شود. آیتم داخل پوشه‌ی شرکت است و پوشه مجوز اختصاصی دارد؛ اگر برای ناشناس دیده نشد، اسکریپت نصب را یک‌بار دیگر اجرا و موضوع را گزارش کنید.
- [ ] کاربر شرکت دیگر، پیش‌نویس شرکت اول را نمی‌بیند.

**د) فرم‌های عمومی** (ناشناس)
- [ ] ارسال پیشنهاد برای مسئله‌ی باز با فایل PDF → کد رهگیری → در «پیشنهادهای دریافتی» هلدینگ و شرکت صاحب مسئله.
- [ ] فرم تماس → کد پیگیری → «پیام‌های تماس» هلدینگ؛ ایمیل به `HoldingNotifyEmails`.
- [ ] کد امنیتی اشتباه → پیام خطا.

## ۹. انتقال به دامنه (آینده)

> **انتقال به سیستم داخلی جدید (`https://noavar.shastan.ir`، `shastan.local`) با ShareGate:**
> راهنمای گام‌به‌گام و اسکریپت خودکار در [`06-migration-internal.md`](06-migration-internal.md). مراحل زیر روش دستی قبلی است.

1. رکورد DNS و گواهی SSL برای دامنه (مثلاً `innovation.shastan.ir`).
2. Central Admin → **Alternate Access Mappings** و گسترش Web Application به Zone **Internet** با HTTPS، دسترسی ناشناس و **FBA (LDAP)** + صفحه‌ی ورود `/_layouts/15/Shastan/login.aspx` — جزئیات کامل در [`02-authentication-fba-ldap.md`](02-authentication-fba-ldap.md).
3. به گروه‌های شیرپوینت، معادل FBA گروه‌های AD را اضافه کنید (Role Claim)، و به `SHN-Visitors` مقدار `c:0(.s|forms:shastanldapmember`.
4. در `shastan.config.json` مقدار `Zone` را `Internet` کنید و `Install-ShastanPortal.ps1` را دوباره اجرا کنید.
5. **نیازی به build یا استقرار مجدد صفحات نیست**؛ همه‌ی لینک‌ها نسبی (`/SitePages/...`) هستند.

## ۱۰. رفع اشکال

| نشانه | علت محتمل |
|-------|-----------|
| کاربر عمومی پنجره‌ی نام کاربری می‌بیند | دسترسی ناشناس روی Zone یا روی کتابخانه‌های `SitePages` / `SiteAssets` خاموش است؛ `Install-ShastanPortal.ps1` را دوباره اجرا کنید |
| صفحه بدون ظاهر (بدون CSS) | `SiteAssets/shastan` بارگذاری نشده یا برای ناشناس قابل خواندن نیست |
| «sp.js در صفحه بارگذاری نشده است» هنگام ذخیره | مستر پیج قدیمی در Cache مرورگر؛ Ctrl+F5 |
| نام شرکت در پنل نمایش داده نمی‌شود / «دسترسی ندارید» | کاربر عضو گروه AD شرکت نیست، یا گروه AD در `SHN-Company-<کد>` نیست؛ Session مرورگر را ببندید (نقش ۱۰ دقیقه Cache می‌شود) |
| خطای ۵۰۰ در ارسال پیشنهاد | لاگ ULS با دسته‌ی `Shastan` را ببینید؛ معمولاً نام لیست/ستون یا Outgoing e-mail |
| ایمیل ارسال نمی‌شود | Outgoing E-mail تنظیم نیست، یا گیرنده کاربر سایت نیست (برای `SendEmail` سمت کاربر) |

## ۱۱. تنظیمات پیشنهادی سایت

- Site Settings → Regional settings: Time zone = `(UTC+03:30) Tehran`، Locale = فارسی.
- صفحات سکو تاریخ را خودشان شمسی نمایش می‌دهند؛ این تنظیم برای نمای لیست‌ها در محیط شیرپوینت است.
- اگر Language Pack فارسی نصب است، منوهای خود شیرپوینت (تنظیمات، لیست‌ها) هم فارسی خواهند بود.
