# سکوی نوآوری و فناوری شستان

پورتال تبادل فناوری هلدینگ شستان روی **SharePoint Server 2019 (On-Premises)** با سه نوع کاربر:

1. **کاربر عمومی** — بدون ورود، محتوای منتشرشده را می‌بیند و برای مسائل فناورانه پیشنهاد می‌فرستد.
2. **کاربر شرکت تابعه** — اطلاعات شرکت را ثبت می‌کند؛ پس از تأیید هلدینگ منتشر می‌شود.
3. **کاربر هلدینگ** — کارتابل بررسی، تأیید/برگشت/رد و مدیریت همه‌ی اطلاعات.

## مستندات

| سند | محتوا |
|-----|-------|
| [`docs/01-review-and-scenario.md`](docs/01-review-and-scenario.md) | بررسی قالب اولیه، معماری، نقش‌ها و مجوزها، طراحی لیست‌ها، گردش‌کار، تصمیم‌های نهایی، نقشه‌ی راه |
| [`docs/02-authentication-fba-ldap.md`](docs/02-authentication-fba-ldap.md) | ورود با صفحه‌ی اختصاصی: FBA + LDAP روی Active Directory |
| [`docs/03-phase1-frontend.md`](docs/03-phase1-frontend.md) | فاز ۱: صفحات، ساختار کد، اجرا و تست |
| [`docs/04-sharepoint-deployment.md`](docs/04-sharepoint-deployment.md) | **راهنمای گام‌به‌گام استقرار روی شیرپوینت**: لیست‌ها، کتابخانه‌ها، اسکریپت‌ها، تست |
| [`docs/05-security-assessment-form.md`](docs/05-security-assessment-form.md) | پاسخ فرم درخواست ارزیابی امنیتی (افتا) + [شمای معماری هدف ارزیابی](docs/img/architecture-toe.png) |
| [`docs/06-migration-internal.md`](docs/06-migration-internal.md) | **انتقال به سیستم داخلی** (وب‌اپلیکیشن جدید روی `srv-shpfront`، `innovation.shastan.ir`، دامنه‌ی `shastan.local`، صفحه‌ی ورود LDAP) بعد از ShareGate با `Initialize-ShastanMigratedSite.ps1` |

## اجرای سریع

```bash
npm install
npm run build
npm run serve   # http://localhost:8080
```

خروجی `npm run build` در پوشه‌ی `dist/` ساخته می‌شود. این پوشه **در Git نیست** (فایل‌های تولیدی باعث کانفلیکت می‌شوند)؛
بعد از هر `git pull` دوباره `npm run build` بگیرید و خروجی را commit نکنید.

- `dist/` — نسخه‌ی پیش‌نمایش محلی (با داده‌ی نمایشی؛ فقط برای توسعه)
- `dist/sharepoint/` — **بسته‌ی استقرار شیرپوینت** (مستر پیج، صفحات، فایل‌های قالب، هندلرها و اسکریپت‌های PowerShell؛ بدون داده‌ی نمایشی)

قالب اولیه برای مقایسه در `_original/` نگهداری شده است.

## انتقال به سیستم داخلی (خلاصه)

بعد از انتقال داده‌ها با ShareGate، `shastan.config.json` را تکمیل کنید (`SiteUrl` با پورت واقعی) و روی سرور شیرپوینت:

```powershell
cd C:\Deploy\shastan\provisioning
Set-ExecutionPolicy -Scope Process Bypass
.\Initialize-ShastanMigratedSite.ps1 -WhatIfOnly
.\Initialize-ShastanMigratedSite.ps1
```
گام‌به‌گام کامل: [`docs/06-migration-internal.md`](docs/06-migration-internal.md).
