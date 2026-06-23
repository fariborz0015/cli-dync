/// The decrypted payload exchanged between peers when the clipboard changes.
///
/// The [format] field is always "text" in v1 but is kept so images/files can
/// be added later without breaking the wire format.
class ClipMessage {
  final String format;
  final String data;
  final String hash;
  final int ts;

  ClipMessage({
    required this.format,
    required this.data,
    required this.hash,
    required this.ts,
  });

  Map<String, dynamic> toJson() => {
        'format': format,
        'data': data,
        'hash': hash,
        'ts': ts,
      };

  factory ClipMessage.fromJson(Map<String, dynamic> json) => ClipMessage(
        format: json['format'] as String? ?? 'text',
        data: json['data'] as String? ?? '',
        hash: json['hash'] as String? ?? '',
        ts: json['ts'] as int? ?? 0,
      );
}
