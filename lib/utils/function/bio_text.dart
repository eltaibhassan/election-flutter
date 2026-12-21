/// The web editor stores a biography as HTML (`<p>text</p>`), the mobile app
/// as plain text. This returns readable plain text for either, so a
/// biography written on the web is shown (and edited) without markup.
///
/// Only real tags are removed (`<p>`, `</p>`, `<br/>` ...); plain text such as
/// "a < b and c > d" is left alone.
String bioToPlainText(String value) {
  var text = value;
  final hasMarkup = RegExp(r'</?[a-zA-Z][^>]*>').hasMatch(text);
  if (hasMarkup) {
    text = text
        .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(
            r'</\s*(p|div|li|ul|ol|h[1-6]|blockquote|pre)\s*>',
            caseSensitive: false,
          ),
          '\n',
        )
        .replaceAll(RegExp(r'</?[a-zA-Z][^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&amp;', '&');
  }
  return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}
