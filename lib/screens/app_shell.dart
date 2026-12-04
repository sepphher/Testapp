import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/shop_repository.dart';
import '../models/models.dart';
import 'reader_screen.dart';

/// پوسته‌ی اپ: صفحه‌ی ورود و گنجینه از HTML/CSS/JS سایت هستند.
/// داده‌ها از سرور سایت گرفته می‌شوند و از طریق پل VihanBridge به صفحه برمی‌گردند.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final ApiShopRepository _repo = ApiShopRepository();
  late final WebViewController _web;
  AppUser? _user;
  List<Book> _library = [];
  bool _restoreChecked = false;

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
    }
  }

  /// فقط یک بار در هر بار باز شدن اپ: اگر نشست ذخیره‌شده باشد و هنوز معتبر باشد، گنجینه نشان داده می‌شود.
  Future<void> _restoreSession() async {
    if (_restoreChecked) return;
    _restoreChecked = true;
    final saved = await _repo.restoreSession();
    if (saved == null) return;
    try {
      final library = await _repo.getLibrary();
      _user = saved;
      _library = library;
      await _web.runJavaScript('VihanApp.autoLogin(${jsonEncode(library.map(_bookJson).toList())})');
    } catch (_) {
      // نشست منقضی شده یا سرور روشن نیست؛ صفحه‌ی ورود همان‌طور باقی می‌ماند.
    }
  }

  Future<void> _login(String mobile, String password) async {
    try {
      final user = await _repo.login(mobile, password);
      final library = await _repo.getLibrary();
      _user = user;
      _library = library;
      await _web.runJavaScript('VihanApp.loginResult(true, "")');
      await _web.runJavaScript('VihanApp.setLibrary(${jsonEncode(library.map(_bookJson).toList())})');
    } on ShopException catch (e) {
      await _web.runJavaScript('VihanApp.loginResult(false, ${jsonEncode(e.message)})');
    } catch (_) {
      await _web.runJavaScript('VihanApp.loginResult(false, "خطای غیرمنتظره؛ دوباره تلاش کنید.")');
    }
  }

  Future<void> _refreshLibrary() async {
    if (!_repo.isLoggedIn) return;
    try {
      final library = await _repo.getLibrary();
      _library = library;
      await _web.runJavaScript('VihanApp.setLibrary(${jsonEncode(library.map(_bookJson).toList())})');
    } on ShopException catch (e) {
      if (e.expired) {
        _user = null;
        _library = [];
        await _web.runJavaScript('VihanApp.sessionExpired(${jsonEncode(e.message)})');
      }
    } catch (_) {}
  }

  Future<void> _logout() async {
    _user = null;
    _library = [];
    await _repo.logout();
  }

  void _open(int id) {
    final user = _user;
    if (user == null) return;
    for (final book in _library) {
      if (book.id == id) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ReaderScreen(book: book, user: user, repo: _repo)),
        );
        return;
      }
    }
  }

  Map<String, Object> _bookJson(Book b) => {
        'id': b.id,
        'title': b.title,
        'author': b.author,
        'pages': b.pages,
        'cover': b.img.isEmpty ? '' : '$kServerUrl${b.img}',
        'color': '#${(b.coverColor & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF9F9),
      body: SafeArea(child: WebViewWidget(controller: _web)),
    );
  }
}
