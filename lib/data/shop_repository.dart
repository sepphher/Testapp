import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// آدرس سرور. برای تست با ترموکس همین است.
/// اگر آدرس عمومی (مثلاً ngrok یا دامنه) گرفتی، فقط همین خط را عوض کن.
const String kServerUrl = 'https://vihanpub.ir';

class ShopException implements Exception {
  ShopException(this.message, {this.expired = false});

  final String message;
  final bool expired;

  @override
  String toString() => message;
}

/// اتصال به همان سرور سایت (server.js).
/// نشست مشتری ذخیره می‌شود تا تا ۳۰ روز لازم نباشد دوباره وارد شوی.
class ApiShopRepository {
  ApiShopRepository({this.baseUrl = kServerUrl});

  final String baseUrl;
  String? _cookie;
  String? _csrf;

  static const _timeout = Duration(seconds: 15);
  static const _downloadTimeout = Duration(seconds: 180);
  static const _palette = [0xFFC62828, 0xFF4A3032, 0xFFB15D63, 0xFF8C1C1C, 0xFF6B3A3E, 0xFF9F2029];

  int _coverColor(dynamic raw, int fallback) {
    if (raw is num) return raw.toInt();
    final value = (raw ?? '').toString().trim().replaceFirst('#', '');
    if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) {
      return 0xFF000000 | int.parse(value, radix: 16);
    }
    if (RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(value)) {
      return int.parse(value, radix: 16);
    }
    return fallback;
  }

  static const _kCookie = 'session_cookie';
  static const _kCsrf = 'session_csrf';
  static const _kName = 'user_name';
  static const _kPhone = 'user_phone';

  bool get isLoggedIn => _cookie != null;
  String get cookieHeader => _cookie ?? '';

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        // سرور برای ورود، Origin را با Host مقایسه می‌کند؛ پس باید برابر آدرس سرور باشد.
        'Origin': baseUrl,
        if (_cookie != null) 'Cookie': _cookie!,
      };

  Future<http.Response> _send(Future<http.Response> Function() call, {Duration? timeout}) async {
    try {
      return await call().timeout(timeout ?? _timeout);
    } catch (_) {
      throw ShopException('به سرور وصل نشد. اینترنت یا سرور را بررسی کنید.');
    }
  }

  void _keepCookie(http.Response res) {
    final raw = res.headers['set-cookie'];
    if (raw == null) return;
    final m = RegExp(r'vihan_c=([^;]*)').firstMatch(raw);
    if (m == null) return;
    final value = m.group(1) ?? '';
    _cookie = value.isEmpty ? null : 'vihan_c=$value';
  }

  Map<String, dynamic> _json(http.Response res) {
    try {
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveSession(String name, String phone) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kCookie, _cookie ?? '');
    await p.setString(_kCsrf, _csrf ?? '');
    await p.setString(_kName, name);
    await p.setString(_kPhone, phone);
  }

  Future<void> _clearSession() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kCookie);
    await p.remove(_kCsrf);
    await p.remove(_kName);
    await p.remove(_kPhone);
  }

  /// اگر نشست قبلی ذخیره شده باشد، کاربرش را برمی‌گرداند. اعتبارش بعداً با گرفتن گنجینه بررسی می‌شود.
  Future<AppUser?> restoreSession() async {
    final p = await SharedPreferences.getInstance();
    final cookie = p.getString(_kCookie) ?? '';
    if (cookie.isEmpty) return null;
    _cookie = cookie;
    _csrf = p.getString(_kCsrf);
    return AppUser(name: p.getString(_kName) ?? '', phone: p.getString(_kPhone) ?? '');
  }

  void forget() {
    _cookie = null;
    _csrf = null;
  }

  Future<AppUser> login(String mobile, String password) async {
    final res = await _send(() => http.post(
          Uri.parse('$baseUrl/api/public/login'),
          headers: _headers,
          body: jsonEncode({'mobile': mobile, 'password': password}),
        ));
    if (res.statusCode == 429) {
      throw ShopException('تلاش‌های زیاد؛ کمی بعد دوباره امتحان کنید.');
    }
    if (res.statusCode == 403) {
      throw ShopException('درخواست رد شد. آدرس سرور در اپ را بررسی کنید.');
    }
    if (res.statusCode != 200) {
      throw ShopException('شماره موبایل یا رمز عبور درست نیست.');
    }
    _keepCookie(res);
    final data = _json(res);
    _csrf = data['csrf'] as String?;
    final user = data['user'] as Map<String, dynamic>? ?? {};
    final name = (user['name'] ?? '').toString();
    await _saveSession(name, mobile);
    return AppUser(name: name, phone: mobile);
  }

  /// کاتالوگ عمومی نسخه‌های دیجیتال؛ این مسیر بدون ورود قابل خواندن است.
  Future<Map<String, dynamic>> getCatalog() async {
    final res = await _send(() => http.get(
          Uri.parse('$baseUrl/app-api/catalog'),
          headers: {'Accept': 'application/json'},
        ));
    if (res.statusCode != 200) {
      throw ShopException('فهرست فروشگاه دریافت نشد (کد ${res.statusCode}).');
    }
    final data = _json(res);
    final products = data['products'];
    if (products is! List) throw ShopException('پاسخ فروشگاه معتبر نیست.');
    return {
      'products': products.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      'categories': (data['categories'] is List)
          ? (data['categories'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList()
          : <Map<String, dynamic>>[],
    };
  }

  /// گنجینه‌ی همین حساب را از سرور می‌گیرد.
  Future<List<Book>> getLibrary() async {
    final res = await _send(() => http.get(
          Uri.parse('$baseUrl/app-api/library'),
          headers: _headers,
        ));
    if (res.statusCode == 401) {
      forget();
      await _clearSession();
      throw ShopException('نشست شما تمام شده. دوباره وارد شوید.', expired: true);
    }
    if (res.statusCode != 200) {
      throw ShopException('گنجینه دریافت نشد (کد ${res.statusCode}). آدرس: $baseUrl/app-api/library');
    }
    final list = (_json(res)['full'] as List?) ?? const [];
    return [
      for (var i = 0; i < list.length; i++)
        Book(
          id: (list[i]['id'] as num).toInt(),
          title: (list[i]['title'] ?? '').toString(),
          author: (list[i]['author'] ?? '').toString(),
          pages: (list[i]['pages'] as num?)?.toInt() ?? 0,
          coverColor: _coverColor(list[i]['c1'], _palette[i % _palette.length]),
          coverColor2: _coverColor(list[i]['c2'], 0xFF8FCC1A),
          coverPattern: (list[i]['p'] as num?)?.toInt() ?? 0,
          icon: (list[i]['icon'] ?? '').toString(),
          img: (list[i]['img'] ?? '').toString(),
          version: (list[i]['version'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  /// دریافت تصویر صفحه (برای سازگاری با API صفحه‌ای قدیمی).
  Future<Uint8List> getPage(int id, int page) async {
    final res = await _send(() => http.get(
          Uri.parse('$baseUrl/app-api/page/$id/$page.jpg'),
          headers: _headers,
        ), timeout: _downloadTimeout);
    if (res.statusCode == 401) {
      forget();
      await _clearSession();
      throw ShopException('نشست شما تمام شده. دوباره وارد شوید.', expired: true);
    }
    if (res.statusCode == 403) {
      throw ShopException('این کتاب در گنجینه‌ی حساب شما نیست.');
    }
    if (res.statusCode == 404) {
      throw ShopException('صفحه یا فایل کتاب روی سرور پیدا نشد.');
    }
    if (res.statusCode != 200) {
      final detail = utf8.decode(res.bodyBytes, allowMalformed: true);
      throw ShopException(detail.isNotEmpty && detail.length < 240
          ? detail
          : 'دریافت صفحه از سرور انجام نشد (کد ${res.statusCode}).');
    }
    final type = (res.headers['content-type'] ?? '').toLowerCase();
    if (!type.contains('image/jpeg') && !type.contains('image/jpg')) {
      throw ShopException('سرور به‌جای تصویر صفحه، پاسخ نامعتبر فرستاد.');
    }
    return Uint8List.fromList(res.bodyBytes);
  }

  /// PDF کامل کتاب خریداری‌شده را برای ذخیره‌ی رمزگذاری‌شده در فضای خصوصی اپ می‌گیرد.
  Future<List<int>> downloadPdf(int id) async {
    final res = await _send(() => http.get(
          Uri.parse('$baseUrl/app-api/file/$id'),
          headers: _headers,
        ), timeout: _downloadTimeout);
    if (res.statusCode == 401) {
      forget();
      await _clearSession();
      throw ShopException('نشست شما تمام شده. دوباره وارد شوید.', expired: true);
    }
    if (res.statusCode == 403) {
      throw ShopException('این کتاب در گنجینه‌ی حساب شما نیست.');
    }
    if (res.statusCode != 200) {
      throw ShopException('دریافت فایل کتاب انجام نشد (کد ${res.statusCode}).');
    }
    final type = (res.headers['content-type'] ?? '').toLowerCase();
    if (!type.contains('application/pdf')) {
      throw ShopException('سرور فایل PDF معتبر ارسال نکرد.');
    }
    return res.bodyBytes;
  }

  Future<void> logout() async {
    final csrf = _csrf;
    if (_cookie != null && csrf != null) {
      try {
        await _send(() => http.post(
              Uri.parse('$baseUrl/api/public/logout'),
              headers: {..._headers, 'X-CSRF-Token': csrf},
            ));
      } catch (_) {}
    }
    forget();
    await _clearSession();
  }
}
