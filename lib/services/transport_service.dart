import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// A TCP connection that exchanges length-prefixed binary frames:
/// `[4-byte big-endian length][payload]`. Incoming complete payloads are
/// surfaced on [frames].
class FramedConnection {
  final Socket socket;
  final StreamController<Uint8List> _frames = StreamController<Uint8List>();
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  int _expected = -1;

  late final StreamSubscription<Uint8List> _sub;

  FramedConnection(this.socket) {
    _sub = socket.listen(
      _onData,
      onError: (_) => close(),
      onDone: close,
      cancelOnError: true,
    );
  }

  String get remoteHost => socket.remoteAddress.address;

  Stream<Uint8List> get frames => _frames.stream;

  void _onData(Uint8List data) {
    _buffer.add(data);
    _drain();
  }

  void _drain() {
    var bytes = _buffer.toBytes();
    _buffer.clear();
    var offset = 0;
    while (true) {
      if (_expected < 0) {
        if (bytes.length - offset < 4) break;
        _expected = (bytes[offset] << 24) |
            (bytes[offset + 1] << 16) |
            (bytes[offset + 2] << 8) |
            bytes[offset + 3];
        offset += 4;
      }
      if (_expected < 0 || _expected > 64 * 1024 * 1024) {
        // Malformed/oversized frame: drop the connection.
        close();
        return;
      }
      if (bytes.length - offset < _expected) break;
      final payload =
          Uint8List.fromList(bytes.sublist(offset, offset + _expected));
      offset += _expected;
      _expected = -1;
      if (!_frames.isClosed) _frames.add(payload);
    }
    if (offset < bytes.length) {
      _buffer.add(bytes.sublist(offset));
    }
  }

  void send(List<int> payload) {
    final len = payload.length;
    final header = Uint8List(4)
      ..[0] = (len >> 24) & 0xff
      ..[1] = (len >> 16) & 0xff
      ..[2] = (len >> 8) & 0xff
      ..[3] = len & 0xff;
    socket.add(header);
    socket.add(payload);
  }

  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    _sub.cancel();
    if (!_frames.isClosed) _frames.close();
    socket.destroy();
  }
}

/// Owns the listening [ServerSocket] and creates outbound connections.
class TransportService {
  ServerSocket? _server;
  final StreamController<FramedConnection> _connections =
      StreamController<FramedConnection>.broadcast();

  Stream<FramedConnection> get onConnection => _connections.stream;

  int get port => _server?.port ?? 0;

  Future<int> startServer(int requestedPort) async {
    try {
      _server =
          await ServerSocket.bind(InternetAddress.anyIPv4, requestedPort);
    } on SocketException {
      // Requested port unavailable: let the OS choose a free one.
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen((socket) {
      _connections.add(FramedConnection(socket));
    });
    return _server!.port;
  }

  Future<FramedConnection> connect(String host, int port) async {
    final socket = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 5),
    );
    return FramedConnection(socket);
  }

  Future<void> dispose() async {
    await _server?.close();
    await _connections.close();
  }
}
