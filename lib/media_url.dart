import 'package:election/env.dart';

String resolveMediaUrl(String value, {String? baseUrl}) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || value.trim().isEmpty || uri.userInfo.isNotEmpty) return '';
  final base = Uri.parse(baseUrl ?? Env.baseUrl);
  final resolved = base.resolveUri(uri);
  if (!{'http', 'https'}.contains(resolved.scheme)) return '';
  return resolved.toString();
}

bool isPrivateMedia(String url, {String? baseUrl}) {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.origin != Uri.parse(baseUrl ?? Env.baseUrl).origin ||
      !uri.path.startsWith('/api/storage/')) {
    return false;
  }
  final parts = uri.pathSegments;
  return parts.length > 2 &&
      !{
        'public',
        'logos',
        'photos',
        'advertises',
        'notifications',
      }.contains(parts[2]);
}
