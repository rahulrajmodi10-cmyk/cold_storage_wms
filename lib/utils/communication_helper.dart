// lib/utils/communication_helper.dart

import 'dart:io';

import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class CommunicationHelper {
  static Future<bool> openWhatsApp({required String phone, String message = ''}) async {
    final normalized = _normalizePhone(phone);
    final uri = Uri.parse(
      'https://wa.me/$normalized?text=${Uri.encodeComponent(message)}',
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<bool> sendEmail({
    required String to,
    String subject = '',
    String body = '',
  }) async {
    final uri = Uri(
      scheme: 'mailto',
      path: to,
      queryParameters: {
        if (subject.isNotEmpty) 'subject': subject,
        if (body.isNotEmpty) 'body': body,
      },
    );
    return launchUrl(uri);
  }

  static Future<void> shareText(String text, {String? subject}) async {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  }

  static Future<void> openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Sends email via configured SMTP if present; otherwise falls back to mailto compose.
  static Future<bool> sendEmailAuto({
    required String to,
    String subject = '',
    String body = '',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final host = prefs.getString('smtp_host') ?? '';
    final user = prefs.getString('smtp_user') ?? '';
    final pass = prefs.getString('smtp_pass') ?? '';
    final from = prefs.getString('smtp_from') ?? user;
    if (host.isNotEmpty && user.isNotEmpty && pass.isNotEmpty && from.isNotEmpty) {
      try {
        final server = SmtpServer(host, username: user, password: pass, port: 587, ssl: false);
        final message = Message()
          ..from = Address(from)
          ..recipients.add(to)
          ..subject = subject
          ..text = body;
        await send(message, server);
        return true;
      } catch (_) {
        // fall back to mailto
      }
    }
    return sendEmail(to: to, subject: subject, body: body);
  }

  /// Sends WhatsApp via configured Business API endpoint if present; otherwise opens wa.me deep link.
  /// Endpoint is called as POST JSON: { "to": "<phone>", "message": "<text>" } with Bearer token when provided.
  static Future<bool> sendWhatsAppAuto({required String phone, String message = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    final endpoint = prefs.getString('wa_endpoint') ?? '';
    final token = prefs.getString('wa_token') ?? '';
    final normalized = _normalizePhone(phone);
    if (endpoint.isNotEmpty) {
      try {
        final client = HttpClient();
        final req = await client.postUrl(Uri.parse(endpoint));
        req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        if (token.isNotEmpty) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        req.write('{"to":"$normalized","message":${_jsonString(message)}}');
        final resp = await req.close();
        client.close(force: true);
        if (resp.statusCode >= 200 && resp.statusCode < 300) return true;
      } catch (_) {
        // fall back to deep link
      }
    }
    return openWhatsApp(phone: normalized, message: message);
  }

  static String _jsonString(String s) => '"${s.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n')}"';

  static String _normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('+')) return digits.substring(1);
    // Default to India country code when 10 digits are provided.
    if (digits.length == 10) return '91$digits';
    return digits;
  }
}
