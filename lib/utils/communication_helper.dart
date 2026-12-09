// lib/utils/communication_helper.dart

import 'package:share_plus/share_plus.dart';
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
    await Share.share(text, subject: subject);
  }

  static String _normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('+')) return digits.substring(1);
    // Default to India country code when 10 digits are provided.
    if (digits.length == 10) return '91$digits';
    return digits;
  }
}
