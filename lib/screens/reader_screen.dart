import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../data/offline_store.dart';
import '../data/shop_repository.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../widgets/watermark.dart';

const _readerBackground = Color(0xFF4A3032);

int? _parsePageNumber(String raw) {
  final normalized = raw.trim().replaceAllMapped(
    RegExp('[۰-۹٠-٩]'),
    (match) {
      final code = match.group(0)!.codeUnitAt(0);
      final digit = code >= 0x06F0 && code <= 0x06F9
          ? code - 0x06F0
          : code - 0x0660;
      return digit.toString();
    },
  );
  return int.tryParse(normalized);
}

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

/// PDF کامل از حافظه خصوصی اپ باز می‌شود؛ فایل خام روی دیسک نوشته نمی‌شود.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.book, required this.user, required this.repo, required this.store});
  final Book book;
  final AppUser user;
  final ApiShopRepository repo;
  final OfflineStore store;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  PdfControllerPinch? _controller;
  final TextEditingController _pageInput = TextEditingController(text: '1');
  String? _error;
  bool _loading = true;
  int _currentPage = 1;
  int _pagesCount = 0;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _controller?.dispose();
    _pageInput.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final book = widget.book;
    try {
      Uint8List bytes;
      if (await widget.store.hasBook(book.id, book.version)) {
        bytes = await widget.store.loadBook(book.id, book.version);
      } else {
        // دریافت مستقیم PDF؛ فقط در RAM و سپس ذخیره رمزگذاری‌شده.
        final raw = await widget.repo.downloadPdf(book.id);
        await widget.store.saveBook(book.id, book.version, raw);
        bytes = Uint8List.fromList(raw);
      }
      final document = PdfDocument.openData(bytes);
      final controller = PdfControllerPinch(document: document);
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
        _error = 'فایل رمزگذاری‌شده کتاب در دسترس نیست؛ برای دریافت اولیه به اینترنت وصل شوید.';
        _loading = false;
      });
    }
  }

  void _zoomBy(double factor) {
    final controller = _controller;
    if (controller == null) return;
    final matrix = controller.value.clone();
    final currentScale = matrix.getMaxScaleOnAxis();
    if (currentScale <= 0) return;
    final nextScale = (currentScale * factor).clamp(1.0, 5.0).toDouble();
    matrix.scale(nextScale / currentScale);
    controller.value = matrix;
  }

  void _goToPage() {
    final controller = _controller;
    if (controller == null || _pagesCount < 1) return;
    final requested = _parsePageNumber(_pageInput.text);
    if (requested == null || requested < 1 || requested > _pagesCount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('شماره صفحه باید بین ۱ تا ${toFa(_pagesCount)} باشد.')),
      );
      _pageInput.text = _currentPage.toString();
      return;
    }
    controller.jumpToPage(requested);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final mark = pageCode(widget.user.phone, widget.book.id);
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
      body = Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                PdfViewPinch(
                  controller: _controller!,
                  scrollDirection: Axis.horizontal,
                  minScale: 1.0,
                  maxScale: 5.0,
                  backgroundDecoration: const BoxDecoration(color: Color(0xFF2B2B2B)),
                  onDocumentLoaded: (document) {
                    if (!mounted) return;
                    setState(() {
                      _pagesCount = document.pagesCount;
                      _pageInput.text = _currentPage.toString();
                    });
                  },
                  onPageChanged: (page) {
                    if (!mounted) return;
                    setState(() {
                      _currentPage = page;
                      _pageInput.text = page.toString();
                    });
                  },
                ),
                IgnorePointer(child: Watermark(text: mark)),
              ],
            ),
          ),
          Container(
            color: _readerBackground,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'صفحه قبل',
                    onPressed: _currentPage > 1
                        ? () => _controller?.jumpToPage(_currentPage - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left, color: Colors.white),
                  ),
                  SizedBox(
                    width: 66,
                    child: TextField(
                      controller: _pageInput,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 5),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white54)),
                        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white)),
                      ),
                      onSubmitted: (_) => _goToPage(),
                    ),
                  ),
                  Text(' / ${toFa(_pagesCount)}', style: const TextStyle(color: Colors.white)),
                  IconButton(
                    tooltip: 'رفتن به صفحه',
                    onPressed: _goToPage,
                    icon: const Icon(Icons.search, color: Colors.white),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'کوچک‌نمایی',
                    onPressed: () => _zoomBy(0.8),
                    icon: const Icon(Icons.zoom_out, color: Colors.white),
                  ),
                  IconButton(
                    tooltip: 'بزرگ‌نمایی',
                    onPressed: () => _zoomBy(1.25),
                    icon: const Icon(Icons.zoom_in, color: Colors.white),
                  ),
                  IconButton(
                    tooltip: 'صفحه بعد',
                    onPressed: _currentPage < _pagesCount
                        ? () => _controller?.jumpToPage(_currentPage + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right, color: Colors.white),
                  ),
                ],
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
        title: Text(widget.book.title, style: const TextStyle(fontSize: 16, color: Colors.white)),
        actions: const [
          Padding(
            padding: EdgeInsetsDirectional.only(end: 12),
            child: Center(
              child: Text('زوم با دو انگشت یا دکمه‌ها', style: TextStyle(fontSize: 11, color: Colors.white70)),
            ),
          ),
        ],
      ),
      body: body,
    );
  }
}
