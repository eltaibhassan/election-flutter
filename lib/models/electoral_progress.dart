/// Presentation only: no election setting or participation rule is changed.
class ElectoralProgressValue {
  final int used;
  final int max;
  const ElectoralProgressValue._(this.used, this.max);

  static ElectoralProgressValue? fromCounts(num? used, num? max) {
    if (used == null ||
        max == null ||
        !used.isFinite ||
        !max.isFinite ||
        used < 0 ||
        max <= 0 ||
        used % 1 != 0 ||
        max % 1 != 0) {
      return null;
    }
    return ElectoralProgressValue._(used.toInt(), max.toInt());
  }

  double get fraction => (used / max).clamp(0.0, 1.0).toDouble();
  bool get complete => used >= max;
}

String progressNumber(int count, String language) {
  final text = count.toString();
  if (!language.startsWith('ar')) return text;
  const digits = '٠١٢٣٤٥٦٧٨٩';
  return text.replaceAllMapped(
    RegExp(r'[0-9]'),
    (m) => digits[int.parse(m[0]!)],
  );
}
