# VihanPub App v24 – targeted connectivity fix

این بسته فقط اصلاحات مرتبط با اتصال اپ به سرور، دریافت PDF خریداری‌شده و جلد کتاب را دارد.

## تغییر اپ
- آدرس API از localhost به https://vihanpub.ir تغییر کرده است.
- سایر فایل‌ها و قابلیت‌های اپ بدون تغییر نگه داشته شده‌اند.

## تغییر لازم روی سرور
فایل `server-patch/app-api.js` جایگزین فایل زیر شود:
`/var/www/vihan/vihanpub/lib/app-api.js`

این نسخه مسیر `GET /app-api/file/:id` را اضافه می‌کند. مسیر فقط پس از احراز هویت مشتری و بررسی مالکیت کتاب، PDF را از پوشه خصوصی کتاب‌ها به‌صورت stream می‌فرستد. مسیرهای قبلی کتابخانه و صفحات تصویری حفظ شده‌اند.

### نصب امن روی سرور
ابتدا از فایل فعلی نسخه پشتیبان بگیرید:
```bash
cd /var/www/vihan/vihanpub
cp -a lib/app-api.js /root/app-api.js.before-app-v24-fix
```
سپس فایل `app-api.js` داخل پوشه `server-patch` را به مسیر `lib/app-api.js` منتقل کنید و اجرا کنید:
```bash
node --check lib/app-api.js
```
اگر بررسی بدون خطا بود:
```bash
systemctl restart vihan
systemctl is-active vihan
```

## تست پس از نصب
- بدون ورود: `GET /app-api/file/BOOK_ID` باید `401` بدهد.
- با نشست معتبر مالک کتاب: باید `200` و `Content-Type: application/pdf` بدهد.
- با نشست معتبر ولی کتابی که مشتری مالک آن نیست: باید `403` بدهد.
- اپ باید با `https://vihanpub.ir` وارد شود، گنجینه را بگیرد، جلدها را بارگذاری کند و PDF را در فضای خصوصی رمزگذاری‌شده ذخیره کند.

نکته: برای تست واقعی اپ، APK باید از سورس اصلاح‌شده build شود. فایل APK آماده در این بسته ساخته نشده است.
