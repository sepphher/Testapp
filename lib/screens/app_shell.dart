import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/offline_store.dart';
import '../data/shop_repository.dart';
import '../models/models.dart';
import 'reader_screen.dart';

/// پوسته‌ی اپ: ویترین عمومی نسخه‌های دیجیتال، ورود و گنجینه در WebView محلی اجرا می‌شوند.
/// فراداده‌ی ویترین و گنجینه از سرور مشترک سایت دریافت می‌شوند.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _maxOfflineDays = 30;

  final ApiShopRepository _repo = ApiShopRepository();
  final OfflineStore _store = OfflineStore();
  late final WebViewController _web;
  AppUser? _user;
  List<Book> _library = [];
  bool _restoreChecked = false;
  final Map<int, Future<void>> _bookDownloads = {};
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFDF9F9))
      ..addJavaScriptChannel('VihanBridge', onMessageReceived: _onMessage)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => _restoreSession(),
      ))
      ..loadFlutterAsset('assets/web/index.html');
  }

  void _onMessage(JavaScriptMessage message) {
    final data = jsonDecode(message.message) as Map<String, dynamic>;
    final action = data['action'];
    if (action == 'login') {
      _login(data['mobile'] as String, data['password'] as String);
    } else if (action == 'logout') {
      _logout();
    } else if (action == 'open') {
      _open(data['id'] as int);
    } else if (action == 'refresh') {
      _refreshLibrary();
    } else if (action == 'catalog') {
      _loadCatalog();
    }
  }

  /// فقط یک بار در هر بار باز شدن اپ.
  Future<void> _restoreSession() async {
    if (_restoreChecked) return;
    _restoreChecked = true;
    await _loadCatalog();
    final saved = await _repo.restoreSession();
    if (saved == null) return;

    final last = await _store.lastOnline();
    if (last == null || DateTime.now().difference(last).inDays >= _maxOfflineDays) {
      // بیش از ۳۰ روز بدون اتصال: دوباره ورود لازم است
      await _repo.logout();
      await _store.clearAll();
      return;
    }

    try {
      final library = await _repo.getLibrary();
      await _applyLibrary(saved, library);
      await _pushLibrary(library, auto: true);
    } on ShopException catch (e) {
      if (e.expired) {
        await _store.clearAll();
        return;
      }
      await _useCachedLibrary(saved);
    } catch (_) {
      await _useCachedLibrary(saved);
    }
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog = await _repo.getCatalog();
      if (!mounted) return;
      await _web.runJavaScript('VihanApp.setCatalog(${jsonEncode(catalog)})');
    } catch (e) {
      if (!mounted) return;
      await _web.runJavaScript('VihanApp.catalogError(${jsonEncode(e.toString())})');
    }
  }

  Future<void> _useCachedLibrary(AppUser user) async {
    final cached = await _store.loadLibrary();
    if (cached.isEmpty) return;
    _user = user;
    _library = cached;
    await _pushLibrary(cached, auto: true);
  }

  Future<void> _applyLibrary(AppUser user, List<Book> library) async {
    _user = user;
    _library = library;
    await _store.saveLibrary(library);
    await _store.touchOnline();
    await _store.pruneTo(library);
    // دریافت خودکار و بی‌صدای PDF کامل در پس‌زمینه؛ بدون دکمه یا اعلان برای کاربر.
    _syncDownloads(library);
  }

  Future<void> _pushLibrary(List<Book> library, {bool auto = false}) async {
    final payload = jsonEncode(library.map(_bookJson).toList());
    if (auto) {
      await _web.runJavaScript('VihanApp.autoLogin($payload)');
    } else {
      await _web.runJavaScript('VihanApp.setLibrary($payload)');
    }
  }

  Future<void> _login(String mobile, String password) async {
    try {
      final user = await _repo.login(mobile, password);
      final library = await _repo.getLibrary();
      await _applyLibrary(user, library);
      await _web.runJavaScript('VihanApp.loginResult(true, "")');
      await _pushLibrary(library);
    } on ShopException catch (e) {
      await _web.runJavaScript('VihanApp.loginResult(false, ${jsonEncode(e.message)})');
    } catch (_) {
      await _web.runJavaScript('VihanApp.loginResult(false, "خطای غیرمنتظره؛ دوباره تلاش کنید.")');
    }
  }

  Future<void> _refreshLibrary() async {
    if (!_repo.isLoggedIn || _user == null) return;
    try {
      final library = await _repo.getLibrary();
      await _applyLibrary(_user!, library);
      await _pushLibrary(library);
    } on ShopException catch (e) {
      if (e.expired) {
        _user = null;
        _library = [];
        await _store.clearAll();
        await _web.runJavaScript('VihanApp.sessionExpired(${jsonEncode(e.message)})');
      }
      // اگر فقط اینترنت نبود، فهرست ذخیره‌شده همان‌طور می‌ماند
    } catch (_) {}
  }

  /// دریافت PDF کامل کتاب‌ها به‌صورت خودکار و بی‌صدا در پس‌زمینه.
  /// هر کتاب فقط یک بار دریافت و در فضای خصوصی اپ رمزگذاری می‌شود.
  Future<void> _syncDownloads(List<Book> library) async {
    if (_syncing) return;
    _syncing = true;
    try {
      for (final book in library) {
        try {
          await _downloadBookSilently(book);
        } catch (_) {
          // در صورت نبود اینترنت، در اجرای بعدی اپ دوباره تلاش می‌شود.
        }
      }
    } finally {
      _syncing = false;
    }
  }

  Future<void> _downloadBookSilently(Book book) {
    final existing = _bookDownloads[book.id];
    if (existing != null) return existing;
    final job = () async {
      if (await _store.hasBook(book.id, book.version)) return;
      final bytes = await _repo.downloadPdf(book.id);
      await _store.saveBook(book.id, book.version, bytes);
    }();
    _bookDownloads[book.id] = job;
    return job.whenComplete(() { _bookDownloads.remove(book.id); });
  }

  Future<void> _logout() async {
    _user = null;
    _library = [];
    await _repo.logout();
    await _store.clearAll();
  }

  Future<void> _open(int id) async {
    final user = _user;
    if (user == null) return;
    for (final book in _library) {
      if (book.id == id) {
        try { await _downloadBookSilently(book); } catch (_) {}
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ReaderScreen(book: book, user: user, repo: _repo, store: _store),
          ),
        );
        return;
      }
    }
  }

  String _coverUrl(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    final parsed = Uri.tryParse(value);
    if (parsed != null && (parsed.scheme == 'http' || parsed.scheme == 'https')) {
      return value;
    }
    // مقدار img در دیتابیس ممکن است uploads/x.jpg یا /uploads/x.jpg باشد.
    final path = value.startsWith('/') ? value : '/$value';
    return Uri.parse(kServerUrl).resolve(path).toString();
  }

  Map<String, Object> _bookJson(Book b) => {
        'id': b.id,
        'title': b.title,
        'author': b.author,
        'pages': b.pages,
        'cover': _coverUrl(b.img),
        'color': '#${(b.coverColor & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
        'color2': '#${(b.coverColor2 & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
        'pattern': b.coverPattern.clamp(0, 4),
        'icon': b.icon,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF9F9),
      body: SafeArea(child: WebViewWidget(controller: _web)),
    );
  }
}
