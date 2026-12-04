import 'dart:typed_data';

abstract class FileTransferPlatform {
  static Future<void> downloadBytes({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    throw UnsupportedError('Platform not supported');
  }

  static Future<String?> pickTextFile({String accept = '.json'}) async {
    throw UnsupportedError('Platform not supported');
  }
}
