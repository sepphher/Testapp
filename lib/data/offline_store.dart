import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:encrypt/encrypt.dart' as legacy;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// فایل PDF فقط در حافظه دریافت و سپس با AES-256-GCM رمزگذاری می‌شود.
/// کلید در Android Keystore-backed secure storage نگهداری می‌شود.
/// نام فایل محلی نیز HMAC است و شناسه/نسخه کتاب را آشکار نمی‌کند.
class OfflineStore {
  static const _keyName = 'vihan_book_key_v2';
  static const _legacyKeyName = 'vihan_book_key_v1';
  static const _kLibrary = 'offline_library_v1';
  static const _kOnline = 'last_online_ms';
  static const _magic = <int>[0x56, 0x48, 0x4E, 0x32]; // VHN2

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  final AesGcm _aes = AesGcm.with256bits();

  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/lib_store');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<Uint8List> _keyBytes() async {
    var encoded = await _secure.read(key: _keyName);
    if (encoded == null) {
      final key = await _aes.newSecretKey();
      final bytes = await key.extractBytes();
      encoded = base64Encode(bytes);
      await _secure.write(key: _keyName, value: encoded);
    }
    return Uint8List.fromList(base64Decode(encoded));
  }

  Future<String> _opaqueName(int id, int version) async {
    final key = await _keyBytes();
    final mac = crypto.Hmac(crypto.sha256, key).convert(utf8.encode('$id:$version'));
    return '${base64Url.encode(mac.bytes).replaceAll('=', '')}.vhn';
  }

  Future<File> _fileFor(Directory d, int id, int version) async =>
      File('${d.path}/${await _opaqueName(id, version)}');

  File _legacyFileFor(Directory d, int id, int version) =>
      File('${d.path}/$id-$version.bin');

  Future<bool> hasBook(int id, int version) async {
    final d = await _dir();
    final current = await _fileFor(d, id, version);
    if (await current.exists()) return true;
    return _legacyFileFor(d, id, version).exists();
  }

  Future<void> saveBook(int id, int version, List<int> pdfBytes) async {
    final d = await _dir();
    final keyBytes = await _keyBytes();
    final nonce = _aes.newNonce();
    final box = await _aes.encrypt(
      pdfBytes,
      secretKey: SecretKey(keyBytes),
      nonce: nonce,
    );
    final target = await _fileFor(d, id, version);
    final tmp = File('${target.path}.part');
    final packed = <int>[..._magic, ...box.nonce, ...box.mac.bytes, ...box.cipherText];
    try {
      await tmp.writeAsBytes(packed, flush: true);
      if (await target.exists()) await target.delete();
      await tmp.rename(target.path);
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
    // نسخه‌ها و فایل‌های صفحه‌ای قدیمی همان کتاب پاک می‌شوند.
    await for (final e in d.list()) {
      if (e is! File || e.path == target.path) continue;
      final name = e.uri.pathSegments.last;
      if (name == '$id-$version.bin' ||
          name.startsWith('$id-') ||
          name.startsWith('$id-$version-page-')) {
        await e.delete();
      }
    }
  }

  Future<Uint8List> loadBook(int id, int version) async {
    final d = await _dir();
    final file = await _fileFor(d, id, version);
    if (await file.exists()) {
      final all = await file.readAsBytes();
      // magic(4) + nonce(12) + tag(16) + حداقل یک بایت ciphertext
      if (all.length < 33 || !_startsWith(all, _magic)) {
        throw StateError('فایل رمزگذاری‌شده ناقص یا نامعتبر است.');
      }
      final nonce = all.sublist(4, 16);
      final tag = all.sublist(16, 32);
      final cipherText = all.sublist(32);
      final plain = await _aes.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(tag)),
        secretKey: SecretKey(await _keyBytes()),
      );
      return Uint8List.fromList(plain);
    }

    // مهاجرت خودکار فایل‌های نسخه ۱ (AES-SIC) به قالب احرازشده AES-GCM.
    final old = _legacyFileFor(d, id, version);
    if (await old.exists()) {
      final oldKey = await _secure.read(key: _legacyKeyName);
      if (oldKey == null) throw StateError('کلید نسخه قدیمی پیدا نشد.');
      final all = await old.readAsBytes();
      if (all.length <= 16) throw StateError('فایل قدیمی ناقص است.');
      final iv = legacy.IV(Uint8List.fromList(all.sublist(0, 16)));
      final cipher = legacy.Encrypter(legacy.AES(legacy.Key.fromBase64(oldKey), mode: legacy.AESMode.sic));
      final plain = cipher.decryptBytes(
        legacy.Encrypted(Uint8List.fromList(all.sublist(16))),
        iv: iv,
      );
      await saveBook(id, version, plain);
      return Uint8List.fromList(plain);
    }
    throw FileSystemException('کتاب روی دستگاه ذخیره نشده است.');
  }

  bool _startsWith(List<int> data, List<int> prefix) {
    if (data.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (data[i] != prefix[i]) return false;
    }
    return true;
  }

  /// فقط فایل‌های متعلق به کتاب‌های فعلی نگه داشته می‌شوند.
  Future<void> pruneTo(List<Book> books) async {
    final d = await _dir();
    final keep = <String>{};
    final legacyKeep = <String>{};
    for (final b in books) {
      keep.add(await _opaqueName(b.id, b.version));
      legacyKeep.add('${b.id}-${b.version}.bin');
    }
    await for (final e in d.list()) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (name.endsWith('.part') || (!keep.contains(name) && !legacyKeep.contains(name))) {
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
    } catch (_) { return []; }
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

  /// با خروج از حساب، فایل‌ها، فهرست و کلیدهای محلی پاک می‌شوند.
  Future<void> clearAll() async {
    final d = await _dir();
    if (await d.exists()) await d.delete(recursive: true);
    final p = await SharedPreferences.getInstance();
    await p.remove(_kLibrary);
    await p.remove(_kOnline);
    await _secure.delete(key: _keyName);
    await _secure.delete(key: _legacyKeyName);
  }
}
