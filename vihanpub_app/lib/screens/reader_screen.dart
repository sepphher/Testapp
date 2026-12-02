import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import '../data/shop_repository.dart';
import '../models/models.dart';

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.book, required this.user, required this.repository});
  final Book book;
  final AppUser user;
  final ApiShopRepository repository;
  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  PdfControllerPinch? _controller;
  String? _error;
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final bytes = await widget.repository.getBookPdf(widget.book);
      final doc = await PdfDocument.openData(bytes);
      if (!mounted) { await doc.close(); return; }
      setState(() { _controller = PdfControllerPinch(document: Future.value(doc)); _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  void dispose() { _controller?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.book.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
      : PdfViewPinch(controller: _controller!),
  );
}
