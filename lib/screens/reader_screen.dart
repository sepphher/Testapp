import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../data/offline_store.dart';
import '../data/shop_repository.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../widgets/watermark.dart';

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

/// نمایشگر کتاب: PDF از روی گوشی (رمزگذاری‌شده) خوانده می‌شود؛ اگر هنوز نیست، یک بار دانلود می‌شود.
/// پرش به صفحه از منوی سه‌نقطه، و اسلایدر عمودی سمت راست برای جابه‌جایی سریع.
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
  int _page = 1;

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

  int get _pageCount => widget.book.pages > 0 ? widget.book.pages : 1;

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
      final controller = PdfController(document: PdfDocument.openData(bytes));
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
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

  void _goTo(int page) {
    final c = _controller;
    if (c == null) return;
    final target = page.clamp(1, _pageCount);
    c.jumpToPage(target);
    setState(() => _page = target);
  }

  Future<void> _askPage() async {
    final input = TextEditingController();
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) {
        String? err;
        return StatefulBuilder(
          builder: (ctx, setD) => AlertDialog(
            title: const Text('برو به صفحه'),
            content: TextField(
              controller: input,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: '۱ تا ${toFa(_pageCount)}',
                errorText: err,
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
              FilledButton(
                onPressed: () {
                  final n = int.tryParse(input.text.trim());
                  if (n == null || n < 1 || n > _pageCount) {
                    setD(() => err = 'شماره‌ی صفحه بین ۱ و ${toFa(_pageCount)} باشد');
                    return;
                  }
                  Navigator.pop(ctx, n);
                },
                child: const Text('برو'),
              ),
            ],
          ),
        );
      },
    );
    input.dispose();
    if (result != null) _goTo(result);
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final mark = pageCode(widget.user.phone, book.id);

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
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
            backgroundDecoration: const BoxDecoration(color: Color(0xFF2B2B2B)),
            onPageChanged: (page) {
              if (mounted && page != _page) setState(() => _page = page);
            },
          ),
          Watermark(text: mark),
          Positioned(
            top: 12,
            bottom: 44,
            right: 0,
            width: 44,
            child: RotatedBox(
              quarterTurns: 1,
              child: Slider(
                min: 1,
                max: _pageCount.toDouble(),
                divisions: _pageCount > 1 ? _pageCount - 1 : null,
                value: _page.clamp(1, _pageCount).toDouble(),
                activeColor: const Color(0xFFE0A0A4),
                inactiveColor: Colors.white24,
                onChanged: (v) => setState(() => _page = v.round()),
                onChangeEnd: (v) => _goTo(v.round()),
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: _readerBackground,
      appBar: AppBar(
        backgroundColor: _readerBackground,
        foregroundColor: Colors.white,
        title: Text(book.title, style: const TextStyle(fontSize: 16, color: Colors.white)),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (v) {
              if (v == 'goto') _askPage();
            },
            itemBuilder: (_) => const [
              PopupMenuItem<String>(value: 'goto', child: Text('برو به صفحه')),
            ],
          ),
        ],
      ),
      body: body,
      bottomNavigationBar: _loading || _error != null
          ? null
          : Container(
              color: _readerBackground,
              padding: const EdgeInsets.only(bottom: 10, top: 4),
              alignment: Alignment.center,
              child: Text(
                'صفحه ${toFa(_page)} از ${toFa(_pageCount)}',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
    );
  }
}
