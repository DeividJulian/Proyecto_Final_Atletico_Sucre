import 'package:flutter/material.dart';

import '../../core/links.dart';
import '../../ui/tokens.dart';

/// Asks for a reason (reject an enrollment or a payment). Null when cancelled.
Future<String?> askReason(BuildContext context, {required String title, String label = 'Motivo', int minLength = 5}) {
  final controller = TextEditingController();
  final form = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Form(
        key: form,
        child: TextFormField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(labelText: label),
          validator: (v) => (v ?? '').trim().length < minLength ? 'Escribe al menos $minLength caracteres.' : null,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        TextButton(
          onPressed: () {
            if (form.currentState?.validate() ?? false) Navigator.pop(context, controller.text.trim());
          },
          child: const Text('Confirmar'),
        ),
      ],
    ),
  );
}

Future<bool> confirmAction(BuildContext context, {required String title, required String message, String ok = 'Confirmar'}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(ok)),
      ],
    ),
  );
  return answer ?? false;
}

/// Opens a wa.me link built by the API; shows a message if WhatsApp could not open.
Future<void> openWhatsApp(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  final opened = await Links.open(Uri.parse(url));
  if (!opened) messenger.showSnackBar(const SnackBar(content: Text('No pudimos abrir WhatsApp.')));
}

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Number with its label (dashboard).
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label, this.highlight = false});

  final String value;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: highlight ? scheme.secondaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: text.headlineMedium?.copyWith(color: highlight ? scheme.onSecondaryContainer : scheme.primary)),
            Text(label, style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}
