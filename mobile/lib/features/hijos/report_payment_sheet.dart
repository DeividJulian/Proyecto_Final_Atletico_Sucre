import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../core/media.dart';
import '../../core/options.dart';
import '../../data/models/player.dart';
import '../../data/models/registration.dart';
import '../../data/models/tracking.dart';
import '../../data/repositories/family_repository.dart';
import '../../ui/components.dart';
import '../../ui/form_fields.dart';
import '../../ui/tokens.dart';
import 'children_providers.dart';

/// Opens the form to report a payment with the photo of its receipt (the alternative to sending it by WhatsApp).
Future<void> showReportPaymentSheet(BuildContext context, Player player, AccountStatus account, ClubInfo? club) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true, // grows with the keyboard instead of being covered by it
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ReportPaymentSheet(player: player, account: account, club: club),
  );
}

class ReportPaymentSheet extends ConsumerStatefulWidget {
  const ReportPaymentSheet({super.key, required this.player, required this.account, this.club, this.today});

  final Player player;
  final AccountStatus account;
  final ClubInfo? club;
  final DateTime? today;

  @override
  ConsumerState<ReportPaymentSheet> createState() => _ReportPaymentSheetState();
}

class _ReportPaymentSheetState extends ConsumerState<ReportPaymentSheet> {
  final _form = GlobalKey<FormState>();
  late String _concept;
  late int _month;
  late int _year;
  late String _amount;
  String _method = 'nequi';
  late DateTime _paidOn;
  String _reference = '';
  String? _receipt;
  bool _sending = false;
  String? _error;

  DateTime get _now => widget.today ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    final pending = widget.account.months.where((m) => m.isPending).toList();
    _concept = !widget.account.enrollmentPaid ? 'enrollment' : 'monthly';
    _month = pending.isNotEmpty ? pending.first.month : _now.month;
    _year = pending.isNotEmpty ? pending.first.year : _now.year;
    _amount = '${_concept == 'enrollment' ? (widget.club?.enrollmentFee ?? 0) : widget.player.monthlyFee}';
    _paidOn = DateTime(_now.year, _now.month, _now.day);
  }

  Future<void> _pickReceipt() async {
    final path = await ref.read(mediaPickerProvider).pick(context);
    if (path != null && mounted) setState(() => _receipt = path);
  }

  Future<void> _send() async {
    if (!(_form.currentState?.validate() ?? false) || _sending) return;
    if (_method == 'nequi' && _receipt == null) {
      setState(() => _error = 'Adjunta la foto del comprobante de Nequi.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(familyRepositoryProvider).reportPayment(
        widget.player.id,
        {
          'concept': _concept,
          if (_concept == 'monthly') 'period_year': '$_year',
          if (_concept == 'monthly') 'period_month': '$_month',
          'amount': _amount.replaceAll(RegExp(r'\D'), ''),
          'method': _method,
          'paid_on': PlayerData.isoDate(_paidOn),
          if (_reference.trim().isNotEmpty) 'reference_number': _reference.trim(),
        },
        receiptPath: _receipt,
      );
      ref.invalidate(accountProvider(widget.player.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pago reportado. El club revisará el comprobante.')),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final insets = MediaQuery.viewInsetsOf(context).bottom; // keyboard
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + insets),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Reportar un pago', style: text.titleLarge),
              Text(widget.player.fullName, style: text.bodySmall),
              const SizedBox(height: AppSpace.md),
              if (_error != null) ...[NoticeBox(message: _error!), const SizedBox(height: AppSpace.md)],
              ChoiceField(
                label: 'Concepto',
                options: [
                  if (!widget.account.enrollmentPaid) const Option('enrollment', 'Inscripción'),
                  if (widget.player.isApproved) const Option('monthly', 'Mensualidad'),
                ],
                value: _concept,
                onChanged: (v) => setState(() {
                  _concept = v;
                  _amount = '${v == 'enrollment' ? (widget.club?.enrollmentFee ?? 0) : widget.player.monthlyFee}';
                }),
              ),
              if (_concept == 'monthly') ...[
                const SizedBox(height: AppSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: SelectField<int>(
                        label: 'Mes',
                        items: [
                          for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(Options.months[m - 1])),
                        ],
                        value: _month,
                        onChanged: (v) => setState(() => _month = v ?? _month),
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: SelectField<int>(
                        label: 'Año',
                        items: [for (final y in [_now.year - 1, _now.year, _now.year + 1]) DropdownMenuItem(value: y, child: Text('$y'))],
                        value: _year,
                        onChanged: (v) => setState(() => _year = v ?? _year),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.md),
              TextFormField(
                key: ValueKey('amount-$_concept'),
                initialValue: _amount,
                keyboardType: TextInputType.number,
                onChanged: (v) => _amount = v,
                validator: (v) => (int.tryParse((v ?? '').replaceAll(RegExp(r'\D'), '')) ?? 0) > 0 ? null : 'Escribe el valor pagado.',
                decoration: const InputDecoration(labelText: 'Valor pagado (COP)', prefixText: r'$ '),
              ),
              const SizedBox(height: AppSpace.md),
              ChoiceField(label: 'Método', options: Options.paymentMethods, value: _method, onChanged: (v) => setState(() => _method = v)),
              const SizedBox(height: AppSpace.md),
              DateField(
                label: 'Fecha del pago',
                value: _paidOn,
                firstDate: DateTime(_now.year - 1),
                lastDate: _now,
                onChanged: (v) => setState(() => _paidOn = v),
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(
                onChanged: (v) => _reference = v,
                decoration: const InputDecoration(labelText: 'Referencia de Nequi (opcional)'),
              ),
              const SizedBox(height: AppSpace.md),
              if (_receipt != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Image.file(File(_receipt!), height: 160, fit: BoxFit.cover, cacheHeight: 320),
                ),
              SecondaryButton(
                label: _receipt == null ? 'Adjuntar foto del comprobante' : 'Cambiar la foto',
                icon: Icons.photo_camera_outlined,
                onPressed: _pickReceipt,
              ),
              const SizedBox(height: AppSpace.lg),
              PrimaryButton(label: _sending ? 'Enviando…' : 'Enviar pago', busy: _sending, onPressed: _send),
              const SizedBox(height: AppSpace.xs),
              Text('El valor sugerido es ${Formats.cop(int.tryParse(_amount) ?? 0)}.', style: text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
