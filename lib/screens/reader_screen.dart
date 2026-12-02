import 'package:flutter/material.dart';

import '../data/shop_repository.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../widgets/watermark.dart';

const _readerBackground = Color(0xFF4A3032);
const _mutedText = Color(0xFF9C7F82);

/// نمایشگر کتاب: صفحه‌های PDF کامل از سرور می‌آیند؛ خود فایل PDF به گوشی نمی‌رسد.
/// صفحه‌ی فعلی و دو صفحه‌ی بعد از قبل بارگذاری می‌شوند تا ورق زدن سریع باشد.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.book, required this.user, required this.repo});

  final Book book;
  final AppUser user;
  final ApiShopRepository repo;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  int _page = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetch(1));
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
    final mark = '${widget.user.name} • ${toFa(widget.user.phone)}';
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
                      setState(() => _page = i + 1);
                      _prefetch(i + 1);
                    },
                    itemBuilder: (context, i) => Padding(
                      padding: const EdgeInsets.all(8),
                      child: Container(
                        color: Colors.white,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(
                              _pageUrl(i + 1),
                              headers: {'Cookie': cookie},
                              fit: BoxFit.contain,
                              loadingBuilder: (context, child, progress) =>
                                  progress == null ? child : const Center(child: CircularProgressIndicator()),
                              errorBuilder: (context, error, stack) => const Center(
                                child: Text('این صفحه بارگذاری نشد.', style: TextStyle(color: _mutedText)),
                              ),
                            ),
                            Positioned.fill(child: Watermark(text: mark)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 14),
                  child: Text(
                    'صفحه ${toFa(_page)} از ${toFa(book.pages)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ],
            ),
    );
  }
}
