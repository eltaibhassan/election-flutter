/// Client-side checks for the delegation request form. They only give quick,
/// clear feedback: the server normalizes and validates everything again.
library;

const delegationImageMaxBytes = 5 * 1024 * 1024;
const delegationImageExtensions = {'jpg', 'jpeg', 'png', 'webp'};

String _latinDigits(String input) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final out = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    final a = arabic.indexOf(ch);
    final p = persian.indexOf(ch);
    out.write(a >= 0 ? '$a' : (p >= 0 ? '$p' : ch));
  }
  return out.toString();
}

/// Letters and symbols are rejected rather than silently stripped.
bool isPlausibleDelegationPhone(String? raw) {
  final latin = _latinDigits((raw ?? '').trim());
  if (latin.isEmpty || RegExp(r'[^\d+\s\-().]').hasMatch(latin)) return false;
  return RegExp(r'^\+?\d{6,15}$')
      .hasMatch(latin.replaceAll(RegExp(r'[^\d+]'), ''));
}

/// Returns a translation key, or null when the phone is acceptable.
String? delegationPhoneError(String? raw) {
  if ((raw ?? '').trim().isEmpty) return 'delegation_phone_required';
  return isPlausibleDelegationPhone(raw) ? null : 'delegation_phone_invalid';
}

/// Returns a translation key, or null when the image is acceptable.
String? delegationImageError({String? path, int? bytes}) {
  if (path == null || path.isEmpty) return 'delegation_document_required';
  final dot = path.lastIndexOf('.');
  final ext = dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
  if (!delegationImageExtensions.contains(ext)) {
    return 'delegation_image_invalid';
  }
  if (bytes != null && bytes > delegationImageMaxBytes) {
    return 'delegation_image_too_large';
  }
  return null;
}
