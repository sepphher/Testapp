import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// ذخیره‌ی آفلاین کتاب‌ها.
/// هر PDF با AES-256 رمز می‌شود و کلیدش در Keystore اندروید می‌ماند.
/// فایل‌ها در فضای خصوصی اپ هستند و در گالری یا پوشه‌ی Downloads دیده نمی‌شوند.
class OfflineStore {
  static const _keyName = 'vihan_book_key_v1';
  static const _kLibrary = 'offline_library_v1';
  static const _kOnline = 'last_online_ms';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/lib_store');
    if (!await d.exists()) {
      await d.create(recursive: true);
    }
    return d;
  }

  Future<Key> _key() async {
    final existing = await _secure.read(key: _keyName);
    if (existing != null) {
      return Key.fromBase64(existing);
    }
    final k = Key.fromSecureRandom(32);
    await _secure.write(key: _keyName, value: k.base64);
    return k;
  }

  File _fileFor(Directory d, int id, int version) => File('${d.path}/$id-$version.bin');

  Future<bool> hasBook(int id, int version) async {
    final d = await _dir();
    return _fileFor(d, id, version).exists();
  }

  Future<void> saveBook(int id, int version, List<int> pdfBytes) async {
    final d = await _dir();
    final key = await _key();
    final iv = IV.fromSecureRandom(16);
    final enc = Encrypter(AES(key, mode: AESMode.sic));
    final encrypted = enc.encryptBytes(pdfBytes, iv: iv);
    final target = _fileFor(d, id, version);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(<int>[...iv.bytes, ...encrypted.bytes], flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    await tmp.rename(target.path);
    // نسخه‌های قدیمی همین کتاب (بعد از جایگزینی PDF) پاک می‌شوند
    await for (final e in d.list()) {
      if (e is File && e.path != target.path && e.uri.pathSegments.last.startsWith('$id-')) {
        await e.delete();
      }
    }
  }

  Future<Uint8List> loadBook(int id, int version) async {
    final d = await _dir();
    final all = await _fileFor(d, id, version).readAsBytes();
    final iv = IV(Uint8List.fromList(all.sublist(0, 16)));
    final enc = Encrypter(AES(await _key(), mode: AESMode.sic));
    final plain = enc.decryptBytes(Encrypted(Uint8List.fromList(all.sublist(16))), iv: iv);
    return Uint8List.fromList(plain);
  }

  /// فایل‌های کتابی را که دیگر در گنجینه نیست یا نسخه‌اش عوض شده پاک می‌کند.
  Future<void> pruneTo(List<Book> books) async {
    final d = await _dir();
    final keep = books.map((b) => '${b.id}-${b.version}.bin').toSet();
    await for (final e in d.list()) {
      if (e is File && !keep.contains(e.uri.pathSegments.last)) {
        await e.delete();
      }
    }
  }

  Future<void> saveLibrary(List<Book> books) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kLibrary, jsonEncode(books.map((b) => b.toJson()).toList()));
  }

  Future<List<Book>> loadLibrary() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kLibrary);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => Book.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> touchOnline() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kOnline, DateTime.now().millisecondsSinceEpoch);
  }

  Future<DateTime?> lastOnline() async {
    final p = await SharedPreferences.getInstance();
    final ms = p.getInt(_kOnline);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// با خروج از حساب، همه‌ی کتاب‌ها و فهرست ذخیره‌شده پاک می‌شوند.
  Future<void> clearAll() async {
    final d = await _dir();
    if (await d.exists()) {
      await d.delete(recursive: true);
    }
    final p = await SharedPreferences.getInstance();
    await p.remove(_kLibrary);
    await p.remove(_kOnline);
  }
}
