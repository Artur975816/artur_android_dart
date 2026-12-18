import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

const _serverKey = 'lan_server_address';
String lanServerAddress = const String.fromEnvironment('LAN_SERVER');
const lanSyncEnabled = bool.fromEnvironment('LAN_SYNC');

Future<void> restoreLanServer() async {
  if (!lanSyncEnabled || kIsWeb) return;
  final prefs = await SharedPreferences.getInstance();
  lanServerAddress = prefs.getString(_serverKey) ?? lanServerAddress;
}

Future<bool> saveLanServer(String address) async {
  final input = address.trim();
  final uri = Uri.tryParse(input.contains('://') ? input : 'http://$input');
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return false;
  }
  try {
    final server = uri.hasPort || input.contains('://')
        ? uri
        : uri.replace(port: 8082);
    final response = await http
        .get(server.resolve('/api/catalog'))
        .timeout(const Duration(seconds: 4));
    if (response.statusCode != 200 ||
        jsonDecode(response.body)['products'] is! List) {
      return false;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_serverKey, server.origin)) return false;
    lanServerAddress = server.origin;
    return true;
  } catch (_) {
    return false;
  }
}

Future<Map<String, dynamic>> lanRequest(
  String endpoint, {
  String? token,
  Map<String, dynamic>? data,
}) async {
  final base = kIsWeb ? Uri.base : Uri.parse(lanServerAddress);
  final uri = base.resolve('/api/$endpoint');
  final headers = {
    if (token != null) 'Authorization': 'Bearer $token',
    if (data != null) 'Content-Type': 'application/json',
  };
  try {
    final response =
        await (data == null
                ? http.get(uri, headers: headers)
                : http.post(uri, headers: headers, body: jsonEncode(data)))
            .timeout(const Duration(seconds: 8));
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 400) {
      throw ApiException(
        body['error'] as String,
        statusCode: response.statusCode,
      );
    }
    return body;
  } on ApiException {
    rethrow;
  } catch (_) {
    throw ApiException(
      'Нет связи с ${base.host}. Проверьте сервер и общую сеть.',
    );
  }
}
