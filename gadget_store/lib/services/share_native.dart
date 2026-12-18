import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool get canShare => defaultTargetPlatform == TargetPlatform.android;

Future<bool> shareProduct(String title, String url) async =>
    await const MethodChannel('store/share')
        .invokeMethod<bool>('share', {'text': '$title\n$url'}) ??
    false;

Future<bool> copyLink(String url) async {
  await Clipboard.setData(ClipboardData(text: url));
  return true;
}
