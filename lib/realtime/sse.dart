class SseMessage {
  const SseMessage(this.event, this.data, this.id);
  final String event;
  final String data;
  final String id;
}

/// Incremental SSE framing after streaming UTF-8 decoding. Business logic belongs to the dispatcher.
class SseParser {
  SseParser(this.receive);
  final void Function(SseMessage) receive;
  String _buffer = '';
  final List<String> _data = [];
  String _event = '';
  String _id = '';
  int _size = 0;

  void add(String chunk) {
    _buffer += chunk;
    if (_buffer.length + _size > 65536) {
      throw const FormatException('SSE message too large');
    }
    while (true) {
      final match = RegExp(r'[\r\n]').firstMatch(_buffer);
      if (match == null) return;
      final index = match.start;
      if (_buffer[index] == '\r' && index == _buffer.length - 1) return;
      final line = _buffer.substring(0, index);
      final width = _buffer[index] == '\r' && _buffer[index + 1] == '\n'
          ? 2
          : 1;
      _buffer = _buffer.substring(index + width);
      if (line.isEmpty) {
        if (_data.isNotEmpty) {
          receive(
            SseMessage(
              _event.isEmpty ? 'message' : _event,
              _data.join('\n'),
              _id,
            ),
          );
        }
        _data.clear();
        _event = '';
        _size = 0;
      } else if (!line.startsWith(':')) {
        final colon = line.indexOf(':');
        final field = colon < 0 ? line : line.substring(0, colon);
        var value = colon < 0 ? '' : line.substring(colon + 1);
        if (value.startsWith(' ')) value = value.substring(1);
        if (field == 'data') {
          _data.add(value);
          _size += value.length;
        }
        if (field == 'event') _event = value;
        if (field == 'id' && !value.contains('\u0000')) _id = value;
      }
    }
  }
}
