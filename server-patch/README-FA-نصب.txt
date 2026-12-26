# وصله API نسخه آزمایشی اپ ویهان 1.0.9

این فایل دو مسیر عمومی/خصوصی اپ را مدیریت می‌کند:
- `GET /app-api/catalog`: کاتالوگ عمومی نسخه‌های دیجیتال؛ فقط فراداده محصولات فعال و منتشرشده.
- `GET /app-api/library`: گنجینه مشتری واردشده.
- `GET /app-api/file/:id`: PDF کامل فقط برای مالک کتاب.
- `GET /app-api/page/:id/:page.jpg`: تصویر صفحه فقط برای مالک کتاب.

## نصب
ابتدا پشتیبان بگیرید:
```bash
cd /var/www/vihan/vihanpub
cp -a lib/app-api.js /root/app-api.js.before-vihan-app-1.0.9
```
فایل حاضر را جایگزین `lib/app-api.js` کنید:
```bash
node --check lib/app-api.js
systemctl restart vihan
systemctl is-active vihan
```

## تست
کاتالوگ عمومی:
```bash
curl -i https://vihanpub.ir/app-api/catalog
```
باید `200` بدهد و فقط کتاب‌های دیجیتال فعال و منتشرشده را نشان دهد. مسیر و نام فایل‌های PDF خصوصی در پاسخ وجود ندارد.

فایل بدون ورود:
```bash
curl -i https://vihanpub.ir/app-api/file/1
```
باید `401` بدهد. مسیر فایل و صفحه همچنان نیازمند ورود و مالکیت کتاب هستند.

در صورت خطا، فایل پشتیبان را برگردانید و لاگ سرویس را بررسی کنید. این وصله را بدون تست روی نسخه پشتیبان مستقر نکنید.
