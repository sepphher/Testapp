import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/shop_repository.dart';
import '../models/models.dart';
import '../widgets/watermark.dart';
import '../utils/format.dart';

const _readerBackground = Color(0xFF4A3032);

String pageCode(String phone, int bookId) {
  const offset = 0x811c9dc5;
  const prime = 0x01000193;
  var h = offset;
  for (final c in '$phone:$bookId'.codeUnits) {
    h ^= c;
    h = (h * prime) & 0xffffffff;
  }
  return 'VP-${h.toRadixString(16).toUpperCase().padLeft(8, '0')}';
}

/// نمایش کتاب با تصویر صفحه‌هایی که API امن ویهان ارائه می‌کند.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.book,
    required this.user,
    required this.repo,
    required this.store,
  });

  final Book book;
  final AppUser user;
  final ApiShopRepository repo;
  // نگه داشته شده تا سازگاری با محل فراخوانی قبلی حفظ شود.
  final Object store;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  Uint8List? _pageBytes;
  String? _error;
  bool _loading = true;
  int _currentPage = 1;
  int _requestToken = 0;

  // حافظهٔ موقت چند صفحهٔ نزدیک؛ با ورق زدن به صفحهٔ کش‌شده تقریباً فوری می‌رسیم.
  final Map<int, Uint8List> _pageCache = <int, Uint8List>{};
  final Map<int, Future<Uint8List>> _inFlight = <int, Future<Uint8List>>{};
  static const int _maxCachedPages = 5;

  int get _totalPages => widget.book.pages > 0 ? widget.book.pages : 1;

  Future<Uint8List> _fetchPage(int page) {
    final cached = _pageCache[page];
    if (cached != null) return Future<Uint8List>.value(cached);

    final pending = _inFlight[page];
    if (pending != null) return pending;

    final request = widget.repo.getPage(widget.book.id, page).then((bytes) {
      _pageCache[page] = bytes;
      while (_pageCache.length > _maxCachedPages) {
        final removable = _pageCache.keys.firstWhere(
          (key) => key != _currentPage && key != page,
          orElse: () => _pageCache.keys.first,
        );
        _pageCache.remove(removable);
      }
      return bytes;
    }).whenComplete(() {
      _inFlight.remove(page);
    });

    _inFlight[page] = request;
    return request;
  }

  void _prefetchNearby(int page) {
    // فقط صفحهٔ بعدی را پیش‌دریافت می‌کنیم تا مصرف اینترنت و حافظه کنترل شود.
    final next = page + 1;
    if (next <= _totalPages && !_pageCache.containsKey(next) && !_inFlight.containsKey(next)) {
      _fetchPage(next).catchError((_) => Uint8List(0));
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPage(1);
  }

  Future<void> _loadPage(int page) async {
    final safePage = page.clamp(1, _totalPages).toInt();
    final token = ++_requestToken;
    setState(() {
      _currentPage = safePage;
      _loading = true;
      _error = null;
    });
    // اگر صفحه قبلاً دریافت شده باشد، بدون درخواست شبکه نمایش داده می‌شود.
    final cached = _pageCache[safePage];
    if (cached != null) {
      if (!mounted || token != _requestToken) return;
      setState(() {
        _pageBytes = cached;
        _loading = false;
      });
      _prefetchNearby(safePage);
      return;
    }

    try {
      final bytes = await _fetchPage(safePage);
      if (!mounted || token != _requestToken) return;
      setState(() {
        _pageBytes = bytes;
        _loading = false;
      });
      _prefetchNearby(safePage);
    } on ShopException catch (e) {
      if (!mounted || token != _requestToken) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || token != _requestToken) return;
      setState(() {
        _error = 'دریافت تصویر صفحه ناموفق بود. اتصال اینترنت را بررسی کنید.';
        _loading = false;
      });
    }
  }

  void _changePage(int delta) {
    final next = (_currentPage + delta).clamp(1, _totalPages).toInt();
    if (next != _currentPage) _loadPage(next);
  }

  @override
  Widget build(BuildContext context) {
    final mark = pageCode(widget.user.phone, widget.book.id);
    return Scaffold(
      backgroundColor: _readerBackground,
      appBar: AppBar(
        backgroundColor: _readerBackground,
        foregroundColor: Colors.white,
        title: Text(widget.book.title,
            style: const TextStyle(fontSize: 16, color: Colors.white)),
      ),
      body: ColoredBox(
        color: const Color(0xFF292526),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_pageBytes != null)
              InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: RepaintBoundary(
                    child: Image.memory(
                    _pageBytes!,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, __, ___) => const Center(
                      child: Text('تصویر این صفحه قابل نمایش نیست.',
                          style: TextStyle(color: Colors.white)),
                    ),
                    ),
                  ),
                ),
              ),
            if (_loading)
              Align(
                alignment: Alignment.topCenter,
                child: LinearProgressIndicator(
                  minHeight: 2,
                  backgroundColor: Colors.white12,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFE7A0A5)),
                ),
              ),
            if (_loading && _pageBytes == null)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined,
                          color: Colors.white70, size: 38),
                      const SizedBox(height: 12),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white)),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _loadPage(_currentPage),
                        icon: const Icon(Icons.refresh),
                        label: const Text('تلاش دوباره'),
                        style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            if (_pageBytes != null && _error == null)
              Watermark(text: mark),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
          decoration: const BoxDecoration(
            color: Color(0xFF382629),
            border: Border(
                top: BorderSide(color: Color(0xFF76575B), width: 0.6)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'صفحه قبل',
                    onPressed: _currentPage > 1 && !_loading
                        ? () => _changePage(-1)
                        : null,
                    color: Colors.white,
                    disabledColor: Colors.white30,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  Expanded(
                    child: Slider(
                      value: _currentPage.toDouble(),
                      min: 1,
                      max: (_totalPages > 1 ? _totalPages : 2).toDouble(),
                      onChanged: _totalPages > 1
                          ? (v) => setState(() => _currentPage = v.round())
                          : null,
                      onChangeEnd: _totalPages > 1
                          ? (v) => _loadPage(v.round())
                          : null,
                      activeColor: const Color(0xFFE7A0A5),
                      inactiveColor: const Color(0xFF795B60),
                    ),
                  ),
                  IconButton(
                    tooltip: 'صفحه بعد',
                    onPressed: _currentPage < _totalPages && !_loading
                        ? () => _changePage(1)
                        : null,
                    color: Colors.white,
                    disabledColor: Colors.white30,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ],
              ),
              Text(
                'صفحه ${toFa(_currentPage)} از ${toFa(_totalPages)}',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
