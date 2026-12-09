# Xray-core · pengu

<div dir="rtl">

نسخه‌ای از Xray برای نودهای PasarGuard که **اتصال کاربرِ حذف‌شده را می‌بندد**. وقتی حجم یا زمان کاربر تمام می‌شود، دیگر نمی‌تواند با اتصال‌هایی که از قبل باز بوده به مصرف ادامه دهد.

این نسخه بر پایهٔ Xray نسخهٔ **v26.10.31** است. نسخهٔ فعلی: [v26.10.31-pengu.2](https://github.com/Hugsyyyy/Xray-core/releases/latest)

## نصب روی نود

روی سرور نود، با کاربر root:

</div>

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/Hugsyyyy/Xray-core/pengu/pengu-install.sh)
```

<div dir="rtl">

نصاب این کارها را خودش انجام می‌دهد:

1. کانتینر نود، پوشهٔ آن و نوع پردازنده (amd64، arm64 یا arm32) را پیدا می‌کند.
2. آخرین Release را دانلود و هش آن را بررسی می‌کند.
3. فایل Xray را در <code dir="ltr">/var/lib/pg-node/xray-pengu</code> می‌گذارد و <code dir="ltr">XRAY_EXECUTABLE_PATH</code> را در <code dir="ltr">.env</code> تنظیم می‌کند. از <code dir="ltr">.env</code> قبلی هم نسخهٔ پشتیبان می‌گیرد.
4. نود را ری‌استارت می‌کند. **کاربران همان نود چند ثانیه قطع و دوباره وصل می‌شوند.**
5. صبر می‌کند تا Xray جدید بالا بیاید. اگر تا ۱۲۰ ثانیه بالا نیامد، **خودش همه‌چیز را برمی‌گرداند**.

### دستورها

این‌ها را بعد از همان خط نصب بنویسید، یا مستقیم با اسکریپت اجرا کنید: <code dir="ltr">bash pengu-install.sh status</code>

| دستور | کار |
|---|---|
| <code dir="ltr">status</code> | نشان می‌دهد نود کدام Xray را اجرا می‌کند |
| <code dir="ltr">update</code> | اگر Release جدیدی آمده باشد، نود را به آن می‌برد |
| <code dir="ltr">rollback</code> | برمی‌گرداند به Xray خود ایمیج نود |
| <code dir="ltr">auto-update on</code> | هر روز حدود ساعت ۵ صبح تهران، اگر Release جدیدی باشد خودکار نصب می‌کند |
| <code dir="ltr">auto-update off</code> | به‌روزرسانی خودکار را خاموش می‌کند |
| <code dir="ltr">--tag v26.10.31-pengu.1</code> | به‌جای آخرین Release، یک نسخهٔ مشخص را نصب می‌کند |
| <code dir="ltr">--yes</code> | بدون پرسیدن ری‌استارت می‌کند |
| <code dir="ltr">bridge on</code> / <code dir="ltr">bridge off</code> | پل پنل را روشن یا خاموش می‌کند (پایین‌تر توضیح داده شده) |

اگر ایمیج نود از داشبورد پنل به‌روز شود، تنظیم <code dir="ltr">.env</code> سر جایش می‌ماند و نود همچنان همین Xray را اجرا می‌کند.

## نصب از خود پنل

در فورک پنل ما ([Hugsyyyy/pasarguard-panel](https://github.com/Hugsyyyy/pasarguard-panel))، دیالوگ «آپدیت Xray» هر نود، Releaseهای این ریپو را هم در فهرستی جدا نشان می‌دهد.

برای این کار، نصاب یک «پل» کوچک در <code dir="ltr">/usr/local/sbin/pg-node</code> می‌گذارد. سرویس نود (<code dir="ltr">pg-node-service</code>) این مسیر را قبل از <code dir="ltr">pg-node</code> اصلی پیدا می‌کند.

- سرویس نود فقط نسخه‌ای به شکل <code dir="ltr">vX.Y.Z</code> را قبول می‌کند. برای همین پنل نسخهٔ ما را به شکل <code dir="ltr">vX.Y.(Z×1000+N)</code> می‌فرستد. مثلاً <code dir="ltr">v26.10.31002</code> یعنی <code dir="ltr">v26.10.31-pengu.2</code>.
- خود Xray ما هم در خروجی <code dir="ltr">xray version</code> همین عدد را گزارش می‌کند. پنل از روی آن می‌فهمد کدام نود روی Xray ماست.
- اگر از پنل یک نسخهٔ **رسمی** انتخاب شود، پل اول تنظیم ما را برمی‌دارد و بعد کار را به <code dir="ltr">pg-node</code> اصلی می‌سپارد.
- در نصب از پنل، نصاب منتظر بالا آمدن Xray نمی‌ماند، چون پنل بعد از جواب نود را دوباره وصل می‌کند. بررسی و برگرداندن خودکار در پس‌زمینه انجام می‌شود و گزارشش در <code dir="ltr">/var/log/pengu-xray-watchdog.log</code> است.

پل فقط یک بار و با اجرای نصاب روی هر نود نصب می‌شود. بعد از آن، نصب و تعویض نسخه از پنل انجام می‌شود.

## مشکلی که حل می‌کند

پنل وقتی حجم یا زمان کاربر تمام می‌شود، او را با <code dir="ltr">RemoveUser</code> از Xray حذف می‌کند. Xray اصلی بعد از این فقط جلوی اتصال‌های **جدید** را می‌گیرد. اتصال‌هایی که از قبل باز بوده‌اند، مثل یک دانلود در حال اجرا یا یک اتصال Mux، تا وقتی خود کلاینت ببندد کار می‌کنند.

نتیجه این است که کاربر بیشتر از حجمش مصرف می‌کند. مثلاً کاربرهای تست ۱۰۰ مگی تا ۵۰۰ مگ مصرف کرده بودند.

همین باگ در جاهای دیگر هم گزارش شده است:
- ایشوی [PasarGuard/node#92](https://github.com/PasarGuard/node/issues/92)
- همچنین PRهای [#5844](https://github.com/XTLS/Xray-core/pull/5844)، [#7166](https://github.com/XTLS/Xray-core/pull/7166) و [#7246](https://github.com/XTLS/Xray-core/pull/7246) در Xray

هیچ‌کدام از این PRها در Xray رسمی ادغام نشده است.

## تغییر

۱۱ کامیتِ [XTLS/Xray-core#7166](https://github.com/XTLS/Xray-core/pull/7166)، بدون هیچ تغییری روی v26.10.31:

- هر کاربر یک <code dir="ltr">context</code> دارد که <code dir="ltr">RemoveUser</code> آن را لغو می‌کند.
- هر اتصال کاربر با <code dir="ltr">context.AfterFunc</code> به این <code dir="ltr">context</code> بسته شده است. با لغو شدنش، اتصال بسته می‌شود.
- در مسیر خواندن و نوشتن داده چیزی اضافه نمی‌شود، پس سرعت کم نمی‌شود.
- پروتکل‌ها: VLESS (ساده، Mux، Vision و reverse)، VMess، Trojan، Shadowsocks، SS2022، Hysteria و WireGuard.
- با نود PasarGuard نسخهٔ 0.5.5 به بعد، فقط کاربری قطع می‌شود که واقعاً حذف شده است. تمدید یا افزایش حجم، کاربر را حذف و دوباره اضافه نمی‌کند ([PasarGuard/node#93](https://github.com/PasarGuard/node/pull/93)).

## تست‌ها

- تست‌های خود PR (<code dir="ltr">testing/scenarios/user_remove_test.go</code>) با این وصله همه پاس می‌شوند. روی Xray اصلی همه با پیام «removed user's connection still works» رد می‌شوند.
- آزمایش واقعی روی یکی از نودها: کاربر وسط دانلود غیرفعال شد.

| | نسخهٔ اصلی Xray | با وصله |
|---|---|---|
| بعد از غیرفعال شدن | دانلود بیش از ۶۰ ثانیه ادامه داشت | اتصال بسته شد |
| مصرفی که نود بعد از قطع شمرد | دائماً بالا می‌رفت | صفر |

## ساختن نسخهٔ جدید (وقتی Xray نسخهٔ تازه داد)

1. شاخهٔ <code dir="ltr">pengu</code> را روی تگ جدید Xray سوار کنید. عدد <code dir="ltr">PenguRelease</code> را در <code dir="ltr">core/pengu.go</code> با شمارهٔ تگ یکی کنید (برای نسخهٔ پایهٔ جدید از ۱ شروع کنید). README.md اگر تداخل داد، نسخهٔ خودمان را نگه دارید.
2. تست‌های حذف کاربر را اجرا کنید. همه باید پاس شوند.
3. تگ بزنید و Release بسازید. ورک‌فلوی <code dir="ltr">Build and Release</code> فایل‌های همهٔ پلتفرم‌ها را خودش می‌سازد و پیوست می‌کند.
4. روی نودها <code dir="ltr">update</code> بزنید، یا اگر <code dir="ltr">auto-update</code> روشن است، صبر کنید.

</div>

```sh
git remote add upstream https://github.com/XTLS/Xray-core.git   # once
git fetch upstream --tags
git checkout pengu
git rebase --onto v26.11.9 v26.10.31 pengu       # new tag, old base
go test ./testing/scenarios/ -run Remove -v
git push --force-with-lease origin pengu
git tag -a v26.11.9-pengu.1 -m "Xray v26.11.9 + close a removed user's connections"
git push origin v26.11.9-pengu.1
gh release create v26.11.9-pengu.1 --verify-tag --notes-file notes.md
```

<div dir="rtl">

نسخهٔ 1.27 زبان Go از ایران دانلود نمی‌شود (۴۰۳ می‌دهد). برای همین تست‌ها را روی یک سرور خارج اجرا کنید، یا به ورک‌فلوی <code dir="ltr">Tests and Checkings</code> گیت‌هاب بسپارید.

---

راهنمای خود Xray: [XTLS/Xray-core](https://github.com/XTLS/Xray-core) · مجوز: MPL-2.0 (مثل Xray)

</div>
