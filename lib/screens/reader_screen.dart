import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../data/offline_store.dart';
import '../data/shop_repository.dart';
import '../models/models.dart';
import '../widgets/watermark.dart';
import '../utils/format.dart';

const _readerBackground = Color(0xFF4A3032);

/// کد ناشناس خریدار برای واترمارک؛ روی صفحه نام و شماره دیده نمی‌شود.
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

/// نمایشگر کتاب. PDF از روی گوشی (رمزگذاری‌شده) خوانده می‌شود؛ اگر هنوز نیست، یک بار دانلود می‌شود.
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
  final OfflineStore store;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  PdfController? _controller;
  String? _error;
  bool _loading = true;
  int _currentPage = 1;
  int _totalPages = 1;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final book = widget.book;
    try {
      Uint8List bytes;
      if (await widget.store.hasBook(book.id, book.version)) {
        bytes = await widget.store.loadBook(book.id, book.version);
      } else {
        final raw = await widget.repo.downloadPdf(book.id);
        await widget.store.saveBook(book.id, book.version, raw);
        bytes = Uint8List.fromList(raw);
      }

      final document = await PdfDocument.openData(bytes);
      final controller = PdfController(
        document: Future<PdfDocument>.value(document),
        initialPage: 1,
      );
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _totalPages = document.pagesCount;
        _currentPage = 1;
        _loading = false;
      });
    } on ShopException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.expired ? 'نشست شما تمام شده. دوباره وارد شوید.' : e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'این کتاب هنوز روی گوشی ذخیره نشده و اینترنت هم در دسترس نیست.';
        _loading = false;
      });
    }
  }

  void _goToPage(double value) {
    final page = value.round().clamp(1, _totalPages).toInt();
    _controller?.jumpToPage(page);
    setState(() => _currentPage = page);
  }

  void _changePage(int delta) {
    final page = (_currentPage + delta).clamp(1, _totalPages).toInt();
    if (page == _currentPage) return;
    _controller?.jumpToPage(page);
    setState(() => _currentPage = page);
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final mark = pageCode(widget.user.phone, book.id);

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator(color: Colors.white));
    } else if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
        ),
      );
    } else {
      body = Stack(
        fit: StackFit.expand,
        children: [
          PdfView(
            controller: _controller!,
            scrollDirection: Axis.horizontal,
            onPageChanged: (page) {
              if (mounted && page != _currentPage) {
                setState(() => _currentPage = page);
              }
            },
            backgroundDecoration: const BoxDecoration(color: Color(0xFF2B2B2B)),
          ),
          Watermark(text: mark),
        ],
      );
    }

    return Scaffold(
      backgroundColor: _readerBackground,
      appBar: AppBar(
        backgroundColor: _readerBackground,
        foregroundColor: Colors.white,
        title: Text(book.title, style: const TextStyle(fontSize: 16, color: Colors.white)),
      ),
      body: body,
      bottomNavigationBar: (!_loading && _error == null)
          ? SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF382629),
                  border: Border(top: BorderSide(color: Color(0xFF76575B), width: 0.6)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'صفحه قبل',
                          onPressed: _currentPage > 1 ? () => _changePage(-1) : null,
                          color: Colors.white,
                          disabledColor: Colors.white30,
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                        Expanded(
                          child: Slider(
                            value: _currentPage.clamp(1, _totalPages).toDouble(),
                            min: 1,
                            max: (_totalPages > 1 ? _totalPages : 2).toDouble(),
                            onChanged: _totalPages > 1
                                ? (value) => setState(() => _currentPage = value.round())
                                : null,
                            onChangeEnd: _totalPages > 1 ? _goToPage : null,
                            activeColor: const Color(0xFFE7A0A5),
                            inactiveColor: const Color(0xFF795B60),
                          ),
                        ),
                        IconButton(
                          tooltip: 'صفحه بعد',
                          onPressed: _currentPage < _totalPages ? () => _changePage(1) : null,
                          color: Colors.white,
                          disabledColor: Colors.white30,
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                      ],
                    ),
                    Text(
                      'صفحه ${toFa(_currentPage)} از ${toFa(_totalPages)}',
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
