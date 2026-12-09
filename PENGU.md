# Xray با وصلهٔ «بستن اتصال کاربر حذف‌شده»

این شاخه (`pengu`) همان Xray-core نسخهٔ **v26.10.31** است، به‌اضافهٔ یک وصله.

## مشکل

پنل (PasarGuard) وقتی حجم یا زمان کاربر تمام می‌شود، کاربر را با `RemoveUser` از Xray حذف می‌کند. Xray اصلی بعد از این کار فقط جلوی اتصال‌های **جدید** را می‌گیرد. اتصال‌هایی که از قبل باز بوده‌اند، مثل یک دانلود در حال اجرا یا یک اتصال Mux، تا وقتی خود کلاینت ببندد کار می‌کنند. برای همین کاربر بیشتر از حجمش مصرف می‌کند.

همین باگ در جاهای دیگر هم گزارش شده است:
- ایشوی [PasarGuard/node#92](https://github.com/PasarGuard/node/issues/92)
- PRهای [XTLS/Xray-core#5844](https://github.com/XTLS/Xray-core/pull/5844)، [#7166](https://github.com/XTLS/Xray-core/pull/7166) و [#7246](https://github.com/XTLS/Xray-core/pull/7246)

هیچ‌کدام از این PRها در Xray رسمی ادغام نشده است.

## وصله

۱۱ کامیتِ [XTLS/Xray-core#7166](https://github.com/XTLS/Xray-core/pull/7166)، بدون هیچ تغییری روی v26.10.31.

- هر کاربر یک `context` دارد که `RemoveUser` آن را لغو می‌کند.
- هر اتصال کاربر با `context.AfterFunc` به این `context` بسته شده است. با لغو شدنش، اتصال بسته می‌شود.
- در مسیر خواندن و نوشتن داده چیزی اضافه نمی‌شود، پس سرعت کم نمی‌شود.
- پروتکل‌ها: VLESS (ساده، Mux، Vision و reverse)، VMess، Trojan، Shadowsocks، SS2022، Hysteria و WireGuard.
- با نود PasarGuard نسخهٔ 0.5.5 به بعد، فقط کاربری قطع می‌شود که واقعاً حذف شده است. تمدید یا افزایش حجم، کاربر را حذف و دوباره اضافه نمی‌کند ([PasarGuard/node#93](https://github.com/PasarGuard/node/pull/93)).

## تست‌ها

- تست‌های خود PR (`testing/scenarios/user_remove_test.go`) با وصله همه پاس می‌شوند. روی Xray اصلی همه با پیام «removed user's connection still works» رد می‌شوند.
- آزمایش واقعی روی نود uk-yotta (۹ آذر ۱۴۰۵): کاربر وسط دانلود غیرفعال شد.
  - **Xray اصلی:** دانلود بیش از ۶۰ ثانیه ادامه داشت.
  - **با وصله:** مصرفی که نود می‌شمرد از همان لحظه ثابت ماند و اتصال بسته شد.

## نصب خودکار روی نود PasarGuard (داکر)

روی سرور نود، با کاربر root:

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/Hugsyyyy/Xray-core/pengu/pengu-install.sh)
```

نصاب این کارها را خودش انجام می‌دهد:
- کانتینر نود، پوشهٔ آن و معماری سرور (amd64، arm64 یا arm32) را پیدا می‌کند.
- آخرین Release را دانلود و هش آن را بررسی می‌کند.
- Xray را در `/var/lib/pg-node/xray-pengu` می‌گذارد و `XRAY_EXECUTABLE_PATH` را در `.env` تنظیم می‌کند. از `.env` قبلی هم نسخهٔ پشتیبان می‌گیرد.
- نود را ری‌استارت می‌کند. کاربران همان نود چند ثانیه قطع و دوباره وصل می‌شوند.
- صبر می‌کند تا Xray جدید بالا بیاید. اگر تا ۱۲۰ ثانیه بالا نیامد، **خودش همه‌چیز را برمی‌گرداند**.

دستورهای دیگر (بعد از `pengu-install.sh` بنویسید):

| دستور | کار |
|---|---|
| `status` | وضعیت فعلی نود |
| `update` | رفتن به آخرین Release، اگر نسخهٔ جدید آمده باشد |
| `rollback` | برگشت به Xray خود ایمیج نود |
| `auto-update on` / `auto-update off` | به‌روزرسانی خودکار هر روز حدود ساعت ۵ صبح تهران |
| `--tag v26.10.31-pengu.1` | نصب یک نسخهٔ مشخص |
| `--yes` | بدون پرسیدن |

## به‌روزرسانی

وقتی Xray نسخهٔ جدیدی داد، شاخهٔ `pengu` را روی تگ جدید rebase کنید، تست‌ها را اجرا کنید و تگ تازه بزنید، مثلاً `v26.11.9-pengu.1`.

```sh
go test ./testing/scenarios/ -run Remove -v
```
