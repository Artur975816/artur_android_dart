import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

bool get canShare => web.window.navigator.has('share');

Future<bool> shareProduct(String title, String url) async {
  await web.window.navigator
      .share(web.ShareData(title: title, url: url))
      .toDart;
  return true;
}

Future<bool> copyLink(String url) async {
  // HTTP connections to a LAN IP usually have no Clipboard API.
  final input = web.HTMLTextAreaElement()..value = url;
  input.style.cssText = 'position:fixed;top:0;left:0;opacity:0';
  web.document.body!.appendChild(input);
  try {
    input.select();
    if (web.document.execCommand('copy')) return true;
  } catch (_) {
    // Try the async clipboard in a secure context.
  } finally {
    input.remove();
  }
  await web.window.navigator.clipboard.writeText(url).toDart;
  return true;
}
