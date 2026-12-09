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

## نصب روی نود PasarGuard (داکر)

```sh
# 1. binary (from this repo's Release: Xray-linux-64.zip)
mkdir -p /tmp/x && cd /tmp/x && unzip -o Xray-linux-64.zip xray
install -m 755 xray /var/lib/pg-node/xray-closeuser

# 2. point the node at it and recreate the container
cd /opt/pg-node && cp .env .env.before-closeuser
echo 'XRAY_EXECUTABLE_PATH = /var/lib/pg-node/xray-closeuser' >> .env
docker compose up -d
```

با `docker compose up -d` کاربران همان نود چند ثانیه قطع و دوباره وصل می‌شوند.

**برگرداندن:** خط `XRAY_EXECUTABLE_PATH` را از `.env` پاک کنید و دوباره `docker compose up -d` بزنید.

## به‌روزرسانی

وقتی Xray نسخهٔ جدیدی داد، شاخهٔ `pengu` را روی تگ جدید rebase کنید، تست‌ها را اجرا کنید و تگ تازه بزنید، مثلاً `v26.11.9-pengu.1`.

```sh
go test ./testing/scenarios/ -run Remove -v
```
