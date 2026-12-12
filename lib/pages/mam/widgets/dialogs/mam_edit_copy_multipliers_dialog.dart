import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Displays the modal bottom sheet for editing copy multipliers and cloning.
Future<void> showEditCopyMultipliersModal(
  BuildContext context, {
  String accountId = '3511',
  String initialMethod = 'BALANCE RATIO',
  double initialFactor = 1.00,
  bool initialOrderCloning = false,
  int initialCloneCount = 1,
  required Future<void> Function(
    String method,
    double factor,
    bool orderCloning,
    int cloneCount,
  )
  onDeploy,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: true,
    backgroundColor: Colors.transparent,
    builder: (_) => EditCopyMultipliersModal(
      accountId: accountId,
      initialMethod: initialMethod,
      initialFactor: initialFactor,
      initialOrderCloning: initialOrderCloning,
      initialCloneCount: initialCloneCount,
      onDeploy: onDeploy,
    ),
  );
}

/// Modal bottom sheet for configuring copy scaling methodology and order cloning.
class EditCopyMultipliersModal extends StatefulWidget {
  const EditCopyMultipliersModal({
    super.key,
    this.accountId = '3511',
    this.initialMethod = 'BALANCE RATIO',
    this.initialFactor = 1.00,
    this.initialOrderCloning = false,
    this.initialCloneCount = 1,
    this.onDeploy,
  });

  final String accountId;
  final String initialMethod;
  final double initialFactor;
  final bool initialOrderCloning;
  final int initialCloneCount;
  final Future<void> Function(
    String method,
    double factor,
    bool orderCloning,
    int cloneCount,
  )?
  onDeploy;

  @override
  State<EditCopyMultipliersModal> createState() =>
      _EditCopyMultipliersModalState();
}

class _EditCopyMultipliersModalState extends State<EditCopyMultipliersModal> {
  late String _method;
  late double _factor;
  late bool _orderCloning;
  int _cloneCount = 1;
  bool _isDeploying = false;
  late final TextEditingController _factorController;

  static const List<double> _presets = [0.50, 1.00, 1.50, 2.00, 3.00];

  @override
  void initState() {
    super.initState();
    _method = widget.initialMethod;
    _factor = widget.initialFactor;
    _orderCloning = widget.initialOrderCloning;
    _cloneCount = widget.initialCloneCount < 1
        ? 1
        : widget.initialCloneCount > 5
        ? 5
        : widget.initialCloneCount;
    _factorController = TextEditingController(text: _factor.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _factorController.dispose();
    super.dispose();
  }

  void _closeSheet() {
    if (_isDeploying) return;
    AppHaptics.lightImpact();
    Navigator.pop(context);
  }

  Future<void> _deploy() async {
    if (_isDeploying) return;
    final parsedFactor = double.tryParse(_factorController.text.trim());
    if (_method == 'FIXED RATIO') {
      if (parsedFactor == null || !parsedFactor.isFinite || parsedFactor <= 0) {
        AppHaptics.lightImpact();
        showMamMessage(
          context,
          'Please enter a valid copy multiplier greater than 0.',
          isError: true,
        );
        return;
      }
      _factor = parsedFactor;
    } else {
      _factor =
          (parsedFactor != null && parsedFactor.isFinite && parsedFactor > 0)
          ? parsedFactor
          : 1.0;
    }

    AppHaptics.mediumImpact();
    setState(() => _isDeploying = true);
    try {
      await widget.onDeploy?.call(_method, _factor, _orderCloning, _cloneCount);
      if (!mounted) return;
      AppHaptics.lightImpact();
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        AppHaptics.heavyImpact();
        setState(() => _isDeploying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final keyboardBottom = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: !_isDeploying,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _isDeploying ? null : _closeSheet,
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            heightFactor: 1,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: 560,
                maxHeight: MediaQuery.sizeOf(context).height * 0.90,
              ),
              padding: EdgeInsets.only(bottom: keyboardBottom),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border.all(color: c.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.muted.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Header: Icon + Title + Close button
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: c.blue.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: c.blue.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Icon(
                                  LucideIcons.shieldCheck,
                                  size: 18,
                                  color: c.blue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Coefficient & Scaling Configuration',
                                  style: MamType.heading(
                                    context,
                                    size: 15.5,
                                    weight: FontWeight.w800,
                                    color: c.text,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(LucideIcons.x, color: c.muted, size: 20),
                          onPressed: _isDeploying ? null : _closeSheet,
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Target Account Banner
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: MamDecorations.subCard(context),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: c.card,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(color: c.border),
                                        ),
                                        child: Icon(
                                          LucideIcons.sliders,
                                          size: 16,
                                          color: c.muted,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'TARGET ACCOUNT',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: MamType.label(
                                                context,
                                                size: 10,
                                                color: c.muted,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              widget.accountId,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: MamType.figure(
                                                context,
                                                size: 14,
                                                weight: FontWeight.w800,
                                                color: c.text,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.gold.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: c.gold.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Text(
                                    'STP RISK ENGINE',
                                    style: MamType.label(
                                      context,
                                      size: 10,
                                      weight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                      color: c.gold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          Text(
                            'SCALING METHODOLOGY',
                            style: MamType.label(
                              context,
                              size: 11,
                              color: c.muted,
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Segmented Switcher Pill
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: MamDecorations.subCard(
                              context,
                              radius: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: _isDeploying
                                        ? null
                                        : () {
                                            AppHaptics.selectionClick();
                                            setState(() {
                                              _method = 'BALANCE RATIO';
                                            });
                                          },
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        minHeight: 44,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _method == 'BALANCE RATIO'
                                            ? MamColors.brandBlue
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        'BALANCE RATIO',
                                        style: MamType.body(
                                          context,
                                          size: 12,
                                          weight: FontWeight.w700,
                                          color: _method == 'BALANCE RATIO'
                                              ? Colors.white
                                              : c.muted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: InkWell(
                                    onTap: _isDeploying
                                        ? null
                                        : () {
                                            AppHaptics.selectionClick();
                                            setState(() {
                                              _method = 'FIXED RATIO';
                                            });
                                          },
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        minHeight: 44,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _method == 'FIXED RATIO'
                                            ? MamColors.brandBlue
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        'FIXED RATIO',
                                        style: MamType.body(
                                          context,
                                          size: 12,
                                          weight: FontWeight.w700,
                                          color: _method == 'FIXED RATIO'
                                              ? Colors.white
                                              : c.muted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Dynamic Subtext Box Directly Below Switcher
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: MamDecorations.subCard(
                              context,
                              radius: 10,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(LucideIcons.info, size: 16, color: c.blue),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _method == 'BALANCE RATIO'
                                        ? 'Trade sizes scale proportionally relative to your balance vs the manager\'s balance.'
                                        : 'Executes fixed multiple of manager\'s lot size (e.g. 1.50 = 1.5x lot volume).',
                                    style: MamType.body(
                                      context,
                                      color: c.text,
                                      size: 11.5,
                                      height: 1.4,
                                      weight: FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Multiplication Factor Section (Rendered when FIXED RATIO is selected)
                          if (_method == 'FIXED RATIO') ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: MamDecorations.subCard(context),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          'MULTIPLICATION FACTOR',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: MamType.label(
                                            context,
                                            size: 11,
                                            weight: FontWeight.w800,
                                            color: c.muted,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Default: 1.00x',
                                        style: MamType.body(
                                          context,
                                          size: 11,
                                          weight: FontWeight.w600,
                                          color: c.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c.isDark
                                          ? const Color(0xFF0C1625)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: c.border),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _factorController,
                                            enabled: !_isDeploying,
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: true,
                                                ),
                                            style: MamType.figure(
                                              context,
                                              size: 15,
                                              weight: FontWeight.w800,
                                              color: c.text,
                                            ),
                                            decoration: const InputDecoration(
                                              isDense: true,
                                              border: InputBorder.none,
                                              contentPadding: EdgeInsets.zero,
                                            ),
                                            onChanged: (val) {
                                              final parsed = double.tryParse(
                                                val,
                                              );
                                              if (parsed != null &&
                                                  parsed > 0) {
                                                setState(() {
                                                  _factor = parsed;
                                                });
                                              }
                                            },
                                          ),
                                        ),
                                        Text(
                                          'Multiple',
                                          style: MamType.body(
                                            context,
                                            size: 12,
                                            weight: FontWeight.w700,
                                            color: c.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: _presets.map((f) {
                                      final isSel = (_factor - f).abs() < 0.01;
                                      return Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 2.5,
                                          ),
                                          child: InkWell(
                                            onTap: _isDeploying
                                                ? null
                                                : () {
                                                    AppHaptics.selectionClick();
                                                    setState(() {
                                                      _factor = f;
                                                      _factorController.text = f
                                                          .toStringAsFixed(2);
                                                    });
                                                  },
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            child: Container(
                                              constraints: const BoxConstraints(
                                                minHeight: 44,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isSel
                                                    ? MamColors.brandBlue
                                                    : c.card,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: isSel
                                                      ? MamColors.brandBlue
                                                      : c.border,
                                                ),
                                              ),
                                              alignment: Alignment.center,
                                              child: Text(
                                                '${f.toStringAsFixed(2)}x',
                                                style: MamType.figure(
                                                  context,
                                                  size: 11.5,
                                                  weight: FontWeight.w700,
                                                  color: isSel
                                                      ? Colors.white
                                                      : c.text,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Order Cloning (Multi-Execution) Tile
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: MamDecorations.subCard(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Order Cloning (Multi-Execution)',
                                            style: MamType.body(
                                              context,
                                              color: c.text,
                                              size: 13,
                                              weight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Clone each executed position into multiple distinct tickets',
                                            style: MamType.body(
                                              context,
                                              color: c.muted,
                                              size: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: _orderCloning,
                                      activeThumbColor: c.blue,
                                      onChanged: _isDeploying
                                          ? null
                                          : (val) {
                                              AppHaptics.selectionClick();
                                              setState(() {
                                                _orderCloning = val;
                                              });
                                            },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'POSITION CLONE COUNT',
                                  style: MamType.label(
                                    context,
                                    color: c.muted,
                                    size: 10,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Opacity(
                                  opacity: _orderCloning ? 1 : 0.55,
                                  child: Row(
                                    children: [
                                      for (
                                        var count = 1;
                                        count <= 5;
                                        count++
                                      ) ...[
                                        if (count > 1) const SizedBox(width: 8),
                                        Expanded(
                                          child: SizedBox(
                                            height: 44,
                                            child: OutlinedButton(
                                              onPressed:
                                                  (_orderCloning &&
                                                      !_isDeploying)
                                                  ? () {
                                                      AppHaptics.selectionClick();
                                                      setState(
                                                        () =>
                                                            _cloneCount = count,
                                                      );
                                                    }
                                                  : null,
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor:
                                                    _cloneCount == count
                                                    ? MamColors.brandBlue
                                                    : c.card,
                                                foregroundColor:
                                                    _cloneCount == count
                                                    ? Colors.white
                                                    : c.text,
                                                side: BorderSide(
                                                  color: _cloneCount == count
                                                      ? MamColors.brandBlue
                                                      : c.border,
                                                ),
                                                padding: EdgeInsets.zero,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                              ),
                                              child: Text(
                                                '${count}x',
                                                style: MamType.figure(
                                                  context,
                                                  size: 12,
                                                  weight: FontWeight.w700,
                                                  color: _cloneCount == count
                                                      ? Colors.white
                                                      : c.text,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Footer Action Buttons
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 48,
                                  child: OutlinedButton(
                                    onPressed: _isDeploying
                                        ? null
                                        : _closeSheet,
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: c.border),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: Text(
                                      'DISMISS',
                                      style: MamType.body(
                                        context,
                                        color: c.muted,
                                        size: 12,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 3,
                                child: SizedBox(
                                  height: 48,
                                  child: FilledButton.icon(
                                    onPressed: _isDeploying ? null : _deploy,
                                    icon: _isDeploying
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(LucideIcons.zap, size: 16),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        _isDeploying
                                            ? 'SAVING...'
                                            : 'DEPLOY CONFIGURATION',
                                        style: MamType.body(
                                          context,
                                          size: 12,
                                          weight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: MamColors.brandBlue,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
