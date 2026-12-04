import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:flutter/material.dart';

/// Displays the investor terminal password sheet and returns the entered password.
Future<String?> showInvestMamPasswordDialog(
  BuildContext context, {
  required AvailableMamPool pool,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.62),
    builder: (_) => InvestMamPasswordSheet(pool: pool),
  );
}

/// Password confirmation sheet for the MAM create-investment endpoint.
///
/// The backend creates the MT5 investor account and does not take a deposit
/// amount, source account, allocation method, or drawdown guard in this call.
class InvestMamPasswordSheet extends StatefulWidget {
  const InvestMamPasswordSheet({super.key, required this.pool});

  final AvailableMamPool pool;

  @override
  State<InvestMamPasswordSheet> createState() => _InvestMamPasswordSheetState();
}

class _InvestMamPasswordSheetState extends State<InvestMamPasswordSheet> {
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _hidePassword = true;
  bool _hideConfirmPassword = true;
  String? _validationError;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  InputDecoration _passwordDecoration({
    required MamColors c,
    required String hint,
    required bool hidden,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: MamType.mono(
        context,
        color: c.muted,
        size: 12,
        weight: FontWeight.w600,
      ),
      prefixIcon: Icon(Icons.key_outlined, color: c.blue, size: 18),
      suffixIcon: IconButton(
        onPressed: onToggle,
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          color: c.muted,
          size: 18,
        ),
      ),
      filled: true,
      fillColor: c.subCard,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: c.blue, width: 1.3),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: c.red),
      ),
    );
  }

  Widget _label(MamColors c, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Text(
      value.toUpperCase(),
      style: MamType.label(
        context,
        color: c.text,
        size: 10.5,
        weight: FontWeight.w800,
        letterSpacing: .35,
      ),
    ),
  );

  Widget _summaryMetric(
    MamColors c,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 11),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            Text(
              label.toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.muted,
                fontSize: 8.2,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value.isEmpty ? '—' : value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MamType.figure(
                context,
                color: valueColor ?? c.text,
                size: 11,
                weight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    final password = _passwordController.text;
    final confirmation = _confirmPasswordController.text;
    if (password.isEmpty || confirmation.isEmpty) {
      AppHaptics.lightImpact();
      setState(
        () => _validationError = 'Enter and confirm your investor password.',
      );
      return;
    }
    if (password.length < 8) {
      AppHaptics.lightImpact();
      setState(
        () => _validationError = 'Password must be at least 8 characters long.',
      );
      return;
    }
    if (password != confirmation) {
      AppHaptics.lightImpact();
      setState(() => _validationError = 'Investor passwords do not match.');
      return;
    }
    AppHaptics.mediumImpact();
    Navigator.of(context).pop(password);
  }

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final pool = widget.pool;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(17, 13, 17, 18 + bottomInset),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: c.border),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: c.muted.withValues(alpha: .35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: c.blue,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Invest in ${pool.id}',
                    style: MamType.heading(
                      context,
                      color: c.text,
                      size: 16,
                      weight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    AppHaptics.lightImpact();
                    Navigator.pop(context);
                  },
                  icon: Icon(Icons.close, color: c.muted),
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: c.blueLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.blueBorder),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: c.blue.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.person_outline,
                          color: c.blue,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pool.name.isEmpty ? 'MAM Manager' : pool.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MamType.body(
                                context,
                                color: c.text,
                                size: 12,
                                weight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'ID: ${pool.id}',
                              style: MamType.mono(
                                context,
                                color: c.muted,
                                size: 9.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: c.green.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: c.greenBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, color: c.green, size: 6),
                            const SizedBox(width: 5),
                            Text(
                              'ACTIVE MAM',
                              style: TextStyle(
                                color: c.green,
                                fontSize: 8.3,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _summaryMetric(
                        c,
                        'Performance Fee',
                        '${pool.profitSharingPercentage.toStringAsFixed(0)}%',
                        valueColor: c.blue,
                      ),
                      const SizedBox(width: 7),
                      _summaryMetric(
                        c,
                        'Risk Profile',
                        pool.riskScore,
                        valueColor: c.gold,
                      ),
                      const SizedBox(width: 7),
                      _summaryMetric(c, 'Leverage', pool.leverage),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 19),
            _label(c, 'Investor Terminal Password *'),
            TextField(
              controller: _passwordController,
              obscureText: _hidePassword,
              autocorrect: false,
              enableSuggestions: false,
              style: MamType.mono(
                context,
                color: c.text,
                size: 12.5,
                weight: FontWeight.w600,
              ),
              decoration: _passwordDecoration(
                c: c,
                hint: 'Set investment terminal password',
                hidden: _hidePassword,
                onToggle: () => setState(() => _hidePassword = !_hidePassword),
              ),
            ),
            const SizedBox(height: 14),
            _label(c, 'Confirm Investor Password *'),
            TextField(
              controller: _confirmPasswordController,
              obscureText: _hideConfirmPassword,
              autocorrect: false,
              enableSuggestions: false,
              style: MamType.mono(
                context,
                color: c.text,
                size: 12.5,
                weight: FontWeight.w600,
              ),
              decoration: _passwordDecoration(
                c: c,
                hint: 'Re-enter investment password',
                hidden: _hideConfirmPassword,
                onToggle: () => setState(
                  () => _hideConfirmPassword = !_hideConfirmPassword,
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 9),
              Text(
                _validationError!,
                style: TextStyle(color: c.red, fontSize: 11),
              ),
            ],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.blueLight,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: c.blueBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: c.blue, size: 18),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Your investment trading account will be created under this MAM manager. Keep your terminal password secure.',
                      style: MamType.body(
                        context,
                        color: c.text,
                        size: 10.5,
                        height: 1.45,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 17),
            SizedBox(
              width: double.infinity,
              height: 49,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.arrow_forward, size: 17),
                label: const Text('CONFIRM & CREATE'),
                style: FilledButton.styleFrom(
                  backgroundColor: c.blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                  textStyle: MamType.body(
                    context,
                    size: 12.5,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: TextButton(
                onPressed: () {
                  AppHaptics.lightImpact();
                  Navigator.pop(context);
                },
                style: TextButton.styleFrom(
                  foregroundColor: c.muted,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
