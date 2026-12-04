import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

class FileTransferPlatform {
  static Future<void> downloadBytes({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    final blobParts = [bytes.toJS].toJS;
    final options = JSObject()..['type'] = mimeType.toJS;
    final blobCtor = globalContext['Blob'] as JSFunction;
    final blob = blobCtor.callAsConstructor<JSObject>(blobParts, options);
    final urlObj = globalContext['URL'] as JSObject;
    final url = urlObj.callMethod<JSString>('createObjectURL'.toJS, blob);

    final doc = globalContext['document'] as JSObject;
    final anchor = doc.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
    anchor['href'] = url;
    anchor['download'] = fileName.toJS;
    final style = anchor['style'] as JSObject;
    style['display'] = 'none'.toJS;

    final body = doc['body'] as JSObject?;
    body?.callMethod('appendChild'.toJS, anchor);
    anchor.callMethod('click'.toJS);
    anchor.callMethod('remove'.toJS);
    urlObj.callMethod('revokeObjectURL'.toJS, url);
  }

  static Future<String?> pickTextFile({String accept = '.json'}) async {
    final completer = Completer<String?>();
    final doc = globalContext['document'] as JSObject;
    final input = doc.callMethod<JSObject>('createElement'.toJS, 'input'.toJS);
    input['type'] = 'file'.toJS;
    input['accept'] = accept.toJS;
    final style = input['style'] as JSObject;
    style['display'] = 'none'.toJS;

    void cleanup() {
      input.callMethod('remove'.toJS);
    }

    input['onchange'] = ((JSAny? _) {
      final files = input['files'] as JSObject?;
      final length = (files?['length'] as JSNumber?)?.toDartInt ?? 0;
      if (files == null || length == 0) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final file = files.callMethod<JSObject?>('item'.toJS, 0.toJS);
      if (file == null) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final readerCtor = globalContext['FileReader'] as JSFunction;
      final reader = readerCtor.callAsConstructor<JSObject>();
      reader['onloadend'] = ((JSAny? _) {
        cleanup();
        if (!completer.isCompleted) {
          final res = reader['result'];
          completer.complete(res.isA<JSString>() ? (res as JSString).toDart : null);
        }
      }).toJS;
      reader['onerror'] = ((JSAny? _) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
      }).toJS;
      reader.callMethod('readAsText'.toJS, file);
    }).toJS;

    final body = doc['body'] as JSObject?;
    body?.callMethod('appendChild'.toJS, input);
    input.callMethod('click'.toJS);
    return completer.future;
  }
}
