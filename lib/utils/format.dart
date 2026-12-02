const _latinDigits = '0123456789';
const _persianDigits = '۰۱۲۳۴۵۶۷۸۹';

/// عدد یا متن لاتین را به ارقام فارسی تبدیل می‌کند.
String toFa(Object value) {
  return value.toString().split('').map((c) {
    final i = _latinDigits.indexOf(c);
    return i == -1 ? c : _persianDigits[i];
  }).join();
}
