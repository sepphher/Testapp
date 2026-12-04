import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/shop_repository.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../widgets/watermark.dart';

const _readerBackground = Color(0xFF4A3032);
const _mutedText = Color(0xFF9C7F82);

/// کد ناشناس خریدار برای واترمارک. از شماره‌ی موبایل و شناسه‌ی کتاب ساخته می‌شود،
/// پس روی صفحه نام و شماره دیده نمی‌شود، ولی فروشنده می‌تواند با همین روش آن را به خریدار برگرداند.
String pageCode(String phone, int bookId) {
  const offset = 0x811c9dc5;
  const prime = 0x01000193;
  var h = offset;
  for (final c in utf8.encode('$phone:$bookId')) {
    h ^= c;
    h = (h * prime) & 0xffffffff;
  }
  return 'VP-${h.toRadixString(16).toUpperCase().padLeft(8, '0')}';
}

/// نمایشگر کتاب: صفحه‌های PDF کامل از سرور می‌آیند؛ خود فایل PDF به گوشی نمی‌رسد.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.book, required this.user, required this.repo});

  final Book book;
  final AppUser user;
  final ApiShopRepository repo;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  // شمارنده‌ی صفحه جدا از بقیه‌ی صفحه نگه داشته می‌شود تا ورق زدن کل لیست را دوباره نسازد.
  final ValueNotifier<int> _page = ValueNotifier<int>(1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetch(1));
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  String _pageUrl(int n) =>
      '${widget.repo.baseUrl}/app-api/page/${widget.book.id}/$n.jpg?v=${widget.book.version}';

  void _prefetch(int page) {
    final cookie = widget.repo.cookieHeader;
    for (final n in [page + 1, page + 2]) {
      if (n <= widget.book.pages) {
        precacheImage(NetworkImage(_pageUrl(n), headers: {'Cookie': cookie}), context)
            .catchError((_) {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final mark = pageCode(widget.user.phone, book.id);
    final cookie = widget.repo.cookieHeader;

    return Scaffold(
      backgroundColor: _readerBackground,
      appBar: AppBar(
        backgroundColor: _readerBackground,
        foregroundColor: Colors.white,
        title: Text(book.title, style: const TextStyle(fontSize: 16, color: Colors.white)),
      ),
      body: book.pages == 0
          ? const Center(child: Text('صفحه‌ای برای این کتاب پیدا نشد.', style: TextStyle(color: Colors.white)))
          : Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    itemCount: book.pages,
                    onPageChanged: (i) {
                      _page.value = i + 1;
                      _prefetch(i + 1);
                    },
                    itemBuilder: (context, i) => _PageSheet(
                      url: _pageUrl(i + 1),
                      cookie: cookie,
                      mark: mark,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 14),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _page,
                    builder: (context, p, _) => Text(
                      'صفحه ${toFa(p)} از ${toFa(book.pages)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _PageSheet extends StatelessWidget {
  const _PageSheet({required this.url, required this.cookie, required this.mark});

  final String url;
  final String cookie;
  final String mark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Container(
        color: Colors.white,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              url,
              headers: {'Cookie': cookie},
              fit: BoxFit.contain,
              gaplessPlayback: true,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : const Center(child: CircularProgressIndicator()),
              errorBuilder: (context, error, stack) => const Center(
                child: Text('این صفحه بارگذاری نشد.', style: TextStyle(color: _mutedText)),
              ),
            ),
            Watermark(text: mark),
          ],
        ),
      ),
    );
  }
}
