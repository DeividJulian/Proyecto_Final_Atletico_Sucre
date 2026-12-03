import 'package:url_launcher/url_launcher.dart';

import 'config.dart';
import 'labels.dart';

/// WhatsApp and web links. The club talks to the families only by WhatsApp (wa.me, no paid API).
class Links {
  /// wa.me link to a Colombian number ("57…", "+57…" or 10 digits) with the text ready to send.
  static Uri whatsapp(String number, String text) {
    var digits = number.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) digits = '57$digits';
    return Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(text)}');
  }

  /// Message for the club with the receipt: "Comprobante de [niño] – [mes] – $[valor]".
  static String receiptText(String childName, String period, int amount) =>
      'Comprobante de $childName – $period – ${Formats.cop(amount)}';

  static Uri web(String path) => Uri.parse('${AppConfig.webUrl}$path');

  /// wa.me without a number: WhatsApp asks which chat or group (e.g. the category group).
  static Uri share(String text) => Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');

  /// Phone call to a Colombian number (emergency contact, guardian).
  static Uri call(String number) {
    var digits = number.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) digits = '57$digits';
    return Uri(scheme: 'tel', path: '+$digits');
  }

  /// Opens WhatsApp or the browser. Returns false if nothing could open it.
  static Future<bool> open(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
}
