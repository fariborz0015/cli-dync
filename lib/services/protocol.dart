import 'dart:convert';
import 'dart:typed_data';

/// JSON message envelope used on the wire. Frames carry one JSON object whose
/// `t` field identifies the message type.
abstract final class Msg {
  static const String hello = 'hello'; // pairing request (initiator -> responder)
  static const String helloAck = 'hello_ack'; // pairing reply (responder -> initiator)
  static const String ident = 'ident'; // identify on a sync connection
  static const String clip = 'clip'; // encrypted clipboard payload
  static const String unpair = 'unpair'; // notify a peer it has been unpaired

  static Uint8List encode(Map<String, dynamic> map) =>
      Uint8List.fromList(utf8.encode(jsonEncode(map)));

  static Map<String, dynamic> decode(List<int> bytes) =>
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
}
