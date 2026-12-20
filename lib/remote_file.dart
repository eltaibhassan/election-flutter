import 'dart:io';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/env.dart';
import 'package:election/media_url.dart';
import 'package:open_filex/open_filex.dart';

/// Private attachments stay in the application's temporary sandbox. Tokens
/// are sent only to the configured origin, and files are removed on logout.
class RemoteFile {
  static final _directories = <Directory>[];
  static Future<void> clear() async {
    final previous = List.of(_directories);
    _directories.clear();
    for (final dir in previous) {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  }

  static Future<void> open(String value) async {
    final url = resolveMediaUrl(value);
    if (url.isEmpty) throw ApiException('unable_to_open_file');
    final epoch = SessionEpoch.value;
    final uri = Uri.parse(url);
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 60),
        followRedirects: false,
      ),
    );
    try {
      final headers = <String, String>{};
      if (uri.origin == Uri.parse(Env.baseUrl).origin) {
        final token = await AuthenController.instance.refreshTokenIfNeeded();
        if (token.isNotEmpty) headers['Authorization'] = 'Bearer $token';
      }
      if (epoch != SessionEpoch.value) return;
      final response = await client.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes, headers: headers),
      );
      if (epoch != SessionEpoch.value) return;
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw ApiException('INVALID_RESPONSE');
      }
      final dir = await Directory.systemTemp.createTemp('intikhab-attachment-');
      _directories.add(dir);
      if (epoch != SessionEpoch.value) {
        _directories.remove(dir);
        await dir.delete(recursive: true);
        return;
      }
      final extension =
          RegExp(r'\.(pdf|png|jpg|jpeg|webp)$')
              .firstMatch(uri.path.toLowerCase())
              ?.group(1) ??
          'pdf';
      final file = File('${dir.path}/attachment.$extension');
      await file.writeAsBytes(bytes, flush: true);
      if (epoch != SessionEpoch.value) {
        _directories.remove(dir);
        await dir.delete(recursive: true);
        return;
      }
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) {
        throw ApiException('unable_to_open_file');
      }
    } catch (e) {
      throw Api.toApiException(e);
    } finally {
      client.close(force: true);
    }
  }
}
