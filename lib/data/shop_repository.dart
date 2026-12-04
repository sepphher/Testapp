import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';

/// آدرس سرور. برای تست با ترموکس همین است.
/// اگر آدرس عمومی (مثلاً ngrok) گرفتی، فقط همین خط را عوض کن.
const String kServerUrl = 'http://127.0.0.1:8080';

class ShopException implements Exception {
  ShopException(this.message, {this.expired = false});

  final String message;
  final bool expired;

  @override
  String toString() => message;
}

/// اتصال به همان سرور سایت (server.js).
class ApiShopRepository {
  ApiShopRepository({this.baseUrl = kServerUrl});

  final String baseUrl;
  String? _cookie;
  String? _csrf;

  static const _timeout = Duration(seconds: 15);
  static const _palette = [0xFFC62828, 0xFF4A3032, 0xFFB15D63, 0xFF8C1C1C, 0xFF6B3A3E, 0xFF9F2029];

  bool get isLoggedIn => _cookie != null;
  String get cookieHeader => _cookie ?? '';

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        // سرور برای ورود، Origin را با Host مقایسه می‌کند؛ پس باید برابر آدرس سرور باشد.
        'Origin': baseUrl,
        if (_cookie != null) 'Cookie': _cookie!,
      };

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } catch (_) {
      throw ShopException('به سرور وصل نشد. بررسی کنید سرور در ترموکس روشن باشد.');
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
    return AppUser(name: (user['name'] ?? '').toString(), phone: mobile);
  }

  /// گنجینه‌ی همین حساب را از سرور می‌گیرد؛ هر بار که صدا زده شود، داده‌ی تازه می‌گیرد.
  Future<List<Book>> getLibrary() async {
    final res = await _send(() => http.get(
          Uri.parse('$baseUrl/app-api/library'),
          headers: _headers,
        ));
    if (res.statusCode == 401) {
      forget();
      throw ShopException('نشست شما تمام شده. دوباره وارد شوید.', expired: true);
    }
    if (res.statusCode != 200) {
      throw ShopException('گنجینه دریافت نشد. سرور را بررسی کنید.');
    }
    final list = (_json(res)['full'] as List?) ?? const [];
    return [
      for (var i = 0; i < list.length; i++)
        Book(
          id: (list[i]['id'] as num).toInt(),
          title: (list[i]['title'] ?? '').toString(),
          author: (list[i]['author'] ?? '').toString(),
          pages: (list[i]['pages'] as num?)?.toInt() ?? 0,
          coverColor: _palette[i % _palette.length],
          img: (list[i]['img'] ?? '').toString(),
          version: (list[i]['version'] as num?)?.toInt() ?? 0,
        ),
    ];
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
  }
}
