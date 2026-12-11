import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';

bool get lanSyncEnabled => kIsWeb && const bool.fromEnvironment('LAN_SYNC');

Future<Map<String, dynamic>> lanRequest(
  String endpoint, {
  String? token,
  Map<String, dynamic>? data,
}) async {
  final uri = Uri.base.resolve('/api/$endpoint');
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
    throw const ApiException('LAN server unavailable');
  }
}
