/// وسوم [Hero] يجب أن تكون فريدة داخل نفس الـ route. عندما يكون [id] فارغًا
/// من الـ API، كان يظهر tag مثل `voter-avatar-` لعدة عناصر في القائمة.
String voterAvatarHeroTag(String id, int listIndex) {
  final safe = id.trim().isEmpty ? 'noid' : id.trim();
  return 'voter-avatar-$listIndex-$safe';
}
