import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';

/// Termux and APK run on the same Android device.
const String kServerUrl = 'http://127.0.0.1:8080';

class ShopException implements Exception {
  ShopException(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class ShopRepository {
  Future<AppUser> login(String mobile, String password);
  Future<List<Book>> getLibrary();
  Future<List<int>> getBookPdf(Book book);
  Future<void> logout();
}

class ApiShopRepository implements ShopRepository {
  ApiShopRepository({this.baseUrl = kServerUrl});
  final String baseUrl;
  String? _cookie;
  String? _csrf;
  static const _timeout = Duration(seconds: 25);
  static const _palette = [0xFFC62828, 0xFF4A3032, 0xFFB15D63, 0xFF8C1C1C, 0xFF6B3A3E, 0xFF9F2029];

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Origin': baseUrl,
    if (_cookie != null) 'Cookie': _cookie!,
  };

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try { return await call().timeout(_timeout); }
    on ShopException { rethrow; }
    catch (_) { throw ShopException('به سرور ویهان وصل نشد؛ Termux و پورت ۸۰۸۰ را بررسی کنید.'); }
  }

  void _keepCookie(http.Response res) {
    final raw = res.headers['set-cookie'];
    if (raw == null) return;
    final m = RegExp(r'vihan_c=([^;]*)').firstMatch(raw);
    if (m != null) { final v = m.group(1) ?? ''; _cookie = v.isEmpty ? null : 'vihan_c=$v'; }
  }

  Map<String, dynamic> _json(http.Response res) {
    try { return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>; }
    catch (_) { return {}; }
  }

  @override
  Future<AppUser> login(String mobile, String password) async {
    final res = await _send(() => http.post(Uri.parse('$baseUrl/api/public/login'),
      headers: _headers, body: jsonEncode({'mobile': mobile, 'password': password})));
    if (res.statusCode == 429) throw ShopException('تلاش‌های زیاد؛ کمی بعد دوباره امتحان کنید.');
    if (res.statusCode == 403) throw ShopException('درخواست رد شد؛ آدرس سرور را بررسی کنید.');
    if (res.statusCode != 200) throw ShopException('شماره موبایل یا رمز عبور درست نیست.');
    _keepCookie(res);
    final data = _json(res); _csrf = data['csrf'] as String?;
    final user = data['user'] as Map<String, dynamic>? ?? {};
    return AppUser(name: (user['name'] ?? '').toString(), phone: mobile);
  }

  @override
  Future<List<Book>> getLibrary() async {
    final res = await _send(() => http.get(Uri.parse('$baseUrl/api/public/library'), headers: _headers));
    if (res.statusCode == 401) throw ShopException('نشست شما تمام شده. دوباره وارد شوید.');
    if (res.statusCode != 200) throw ShopException('گنجینه دریافت نشد.');
    final data = _json(res);
    final list = [...((data['full'] as List?) ?? const []), ...((data['samples'] as List?) ?? const [])];
    return [for (var i = 0; i < list.length; i++)
      Book(id: (list[i]['id'] as num).toInt(),
        title: (list[i]['title'] ?? '').toString(),
        author: (list[i]['author'] ?? '').toString(),
        pages: (list[i]['pages'] as num?)?.toInt() ?? 0,
        coverColor: _palette[i % _palette.length],
        coverUrl: (list[i]['img'] ?? '').toString(),
        kind: (list[i]['kind'] ?? 'full').toString())];
  }

  @override
  Future<List<int>> getBookPdf(Book book) async {
    final uri = Uri.parse('$baseUrl/reader-pdf/${book.kind}/${book.id}');
    final res = await _send(() => http.get(uri, headers: {if (_cookie != null) 'Cookie': _cookie!}));
    if (res.statusCode == 403) throw ShopException('دسترسی به نسخه کامل این کتاب تأیید نشده است.');
    if (res.statusCode != 200) throw ShopException('فایل PDF کتاب دریافت نشد (${res.statusCode}).');
    return res.bodyBytes;
  }

  @override
  Future<void> logout() async {
    final csrf = _csrf;
    if (_cookie != null && csrf != null) {
      try { await _send(() => http.post(Uri.parse('$baseUrl/api/public/logout'),
        headers: {..._headers, 'X-CSRF-Token': csrf})); } catch (_) {}
    }
    _cookie = null; _csrf = null;
  }
}
