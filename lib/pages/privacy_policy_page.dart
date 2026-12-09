import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_haptics.dart';
import '../widgets/app_copy_button.dart';

/// Displays VT Index Ltd's Privacy Policy with structured legal sections,
/// security safeguards, regulatory links, and Data Protection Office contacts.
class BrokerPrivacyPolicyPage extends StatefulWidget {
  const BrokerPrivacyPolicyPage({super.key, this.onLaunchUrl});

  /// Optional URL launcher override (primarily for widget testing).
  final Future<bool> Function(Uri uri)? onLaunchUrl;

  @override
  State<BrokerPrivacyPolicyPage> createState() =>
      _BrokerPrivacyPolicyPageState();
}

class _BrokerPrivacyPolicyPageState extends State<BrokerPrivacyPolicyPage> {
  static const _websiteUrl = 'https://vtindex.com';
  static const _websiteDisplayUrl = 'https://\u2060vtindex.com';
  static const _policyUrl = 'https://vtindex.com/privacy-policy';
  static const _regulatoryUrl = 'https://vtindex.com/regulatory-information';
  static const _fscLicenseNo = 'GB25205095';
  static const _registeredAddress =
      'Office 133, Ebene Junction, Rue de la Democratie, Ebene, Mauritius';
  static const _supportEmail = 'support@vtindex.com';
  static const _supportPhone = '+971544064001';

  static const _gold = Color(0xFFD6AD55);
  static const _goldBright = Color(0xFFFFC533);

  late final TapGestureRecognizer _websiteRecognizer;
  late final TapGestureRecognizer _regulatoryRecognizer;

  static const _securityMeasures = <({
    IconData icon,
    String title,
    String description,
  })>[
    (
      icon: LucideIcons.keyRound,
      title: 'Secure Authentication',
      description:
          'Account access is controlled through multi-factor authentication, encrypted credentials, and individual user identifiers.',
    ),
    (
      icon: LucideIcons.server,
      title: 'Tier-1 Server Architecture',
      description:
          'Personal data is stored on protected enterprise servers safeguarded by next-generation firewalls and real-time threat detection.',
    ),
    (
      icon: LucideIcons.shieldCheck,
      title: 'Encrypted Financial Transactions',
      description:
          'Payment gateways and financial processing use 256-bit SSL/TLS encryption protocols.',
    ),
    (
      icon: LucideIcons.lockKeyhole,
      title: 'Cryptographic Key Management',
      description:
          'Cryptographic keys safeguarding sensitive stored data are maintained in secure hardware security modules (HSM).',
    ),
    (
      icon: LucideIcons.users,
      title: 'Segregation of Client Information',
      description:
          'Role-based access limits data exposure to authorized personnel involved in account servicing and regulatory compliance.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _websiteRecognizer = TapGestureRecognizer()
      ..onTap = () => _openUrl(_websiteUrl);
    _regulatoryRecognizer = TapGestureRecognizer()
      ..onTap = () => _openUrl(_regulatoryUrl);
  }

  @override
  void dispose() {
    _websiteRecognizer.dispose();
    _regulatoryRecognizer.dispose();
    super.dispose();
  }

  Future<void> _openUrl(String value) async {
    AppHaptics.selectionClick();
    final uri = Uri.parse(value);
    try {
      final opened = widget.onLaunchUrl != null
          ? await widget.onLaunchUrl!(uri)
          : await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this link.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this link.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final textColor = scheme.onSurface;
    final bodyColor = textColor.withValues(alpha: dark ? 0.88 : 0.86);
    final muted = scheme.onSurfaceVariant;
    final linkColor = scheme.primary;
    final cardSurface = scheme.surface;
    final subtleSurface = dark
        ? const Color(0xFF101C30)
        : const Color(0xFFF6F9FE);
    final borderColor = theme.dividerColor.withValues(alpha: dark ? 0.72 : 0.85);

    final bodyStyle = (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      color: bodyColor,
      fontSize: 13.5,
      height: 1.58,
      fontWeight: FontWeight.w400,
    );
    final strongBodyStyle = bodyStyle.copyWith(
      color: textColor,
      fontWeight: FontWeight.w700,
    );
    final inlineLinkStyle = bodyStyle.copyWith(
      color: linkColor,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: linkColor.withValues(alpha: 0.7),
    );

    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          28 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                  _PolicyHeroCard(
                    dark: dark,
                    onViewDetails: () => _openUrl(_policyUrl),
                  ),
                  const SizedBox(height: 14),
                  _PolicySectionCard(
                    icon: LucideIcons.fileText,
                    eyebrow: 'SCOPE',
                    title: 'About This Policy',
                    surface: cardSurface,
                    borderColor: borderColor,
                    accentColor: linkColor,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            style: bodyStyle,
                            children: [
                              const TextSpan(
                                text:
                                    'The purpose of this Privacy Policy is to provide comprehensive details on how ',
                              ),
                              TextSpan(
                                text: 'VT Index Ltd',
                                style: strongBodyStyle,
                              ),
                              const TextSpan(
                                text:
                                    ' ("VTIndex", "we", "us", or "our") collects, processes, and protects personal information supplied through our official website at ',
                              ),
                              TextSpan(
                                text: _websiteDisplayUrl,
                                style: inlineLinkStyle,
                                recognizer: _websiteRecognizer,
                              ),
                              const TextSpan(
                                text:
                                    ', the MetaTrader 5 trading infrastructure, client portal, or via telephone, chat, or email communications.',
                              ),
                            ],
                          ),
                          textAlign: TextAlign.justify,
                        ),
                        const SizedBox(height: 12),
                        Divider(
                          height: 1,
                          color: borderColor.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'This policy applies to visitors, applicants, current and former clients, authorized representatives, beneficial owners, directors, partners, introducers, and other individuals whose personal data is processed through these activities.',
                          style: bodyStyle,
                          textAlign: TextAlign.justify,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _PolicySectionCard(
                    icon: LucideIcons.scale,
                    eyebrow: 'COMPLIANCE',
                    title: 'Protection of Personal Data',
                    surface: cardSurface,
                    borderColor: borderColor,
                    accentColor: _gold,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            style: bodyStyle,
                            children: [
                              TextSpan(
                                text: 'VT Index Ltd',
                                style: strongBodyStyle,
                              ),
                              const TextSpan(
                                text:
                                    ' acts in accordance with applicable international data privacy standards and statutory regulations governed by the Mauritius Financial Services Commission (FSC License No. $_fscLicenseNo). For licensing credentials and verification guidelines, review our ',
                              ),
                              TextSpan(
                                text: 'Regulatory Information',
                                style: inlineLinkStyle,
                                recognizer: _regulatoryRecognizer,
                              ),
                              const TextSpan(
                                text:
                                    ' page. We understand the importance of maintaining strict confidentiality over personal and financial details. We use technical, physical, and administrative measures to protect the integrity, confidentiality, and availability of client data.',
                              ),
                            ],
                          ),
                          textAlign: TextAlign.justify,
                        ),
                        const SizedBox(height: 14),
                        Material(
                          color: subtleSurface,
                          borderRadius: BorderRadius.circular(13),
                          child: InkWell(
                            onTap: () => _openUrl(_regulatoryUrl),
                            borderRadius: BorderRadius.circular(13),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(color: borderColor),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: _gold.withValues(
                                        alpha: dark ? 0.16 : 0.14,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      LucideIcons.badgeCheck,
                                      size: 17,
                                      color: dark
                                          ? _goldBright
                                          : const Color(0xFF9F7312),
                                    ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'FSC Mauritius · License $_fscLicenseNo',
                                          style: TextStyle(
                                            color: textColor,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Open Regulatory Information',
                                          style: TextStyle(
                                            color: linkColor,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    LucideIcons.arrowUpRight,
                                    size: 16,
                                    color: linkColor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _PolicySectionCard(
                    icon: LucideIcons.lock,
                    eyebrow: 'SECURITY',
                    title: 'How We Safeguard Your Information',
                    surface: cardSurface,
                    borderColor: borderColor,
                    accentColor: linkColor,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'The following security measures are used to safeguard your personal and account data:',
                          style: bodyStyle.copyWith(color: muted),
                          textAlign: TextAlign.justify,
                        ),
                        const SizedBox(height: 12),
                        for (var i = 0; i < _securityMeasures.length; i++) ...[
                          _SecurityMeasureTile(
                            icon: _securityMeasures[i].icon,
                            title: _securityMeasures[i].title,
                            description: _securityMeasures[i].description,
                            surface: subtleSurface,
                            borderColor: borderColor,
                            accentColor: linkColor,
                            titleColor: textColor,
                            descriptionStyle: bodyStyle.copyWith(
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                          if (i < _securityMeasures.length - 1)
                            const SizedBox(height: 9),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _PolicySectionCard(
                    icon: LucideIcons.landmark,
                    eyebrow: 'CONTACT',
                    title: 'Data Controller & Contact Inquiries',
                    surface: cardSurface,
                    borderColor: borderColor,
                    accentColor: linkColor,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            style: bodyStyle,
                            children: [
                              const TextSpan(
                                text:
                                    'When you submit personal information or open a live or demo account, ',
                              ),
                              TextSpan(
                                text: 'VT Index Ltd',
                                style: strongBodyStyle,
                              ),
                              const TextSpan(
                                text:
                                    ' operates as the primary data controller. For inquiries regarding your personal data, data deletion requests, or regulatory rights, contact our Data Protection Office.',
                              ),
                            ],
                          ),
                          textAlign: TextAlign.justify,
                        ),
                        const SizedBox(height: 14),
                        Container(
                          decoration: BoxDecoration(
                            color: subtleSurface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            children: [
                              _ContactInfoRow(
                                icon: LucideIcons.mapPin,
                                label: 'Registered Address',
                                value: _registeredAddress,
                                copyLabel: 'Registered address',
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(14),
                                ),
                              ),
                              Divider(height: 1, color: borderColor),
                              _ContactInfoRow(
                                icon: LucideIcons.mail,
                                label: 'Support Email',
                                value: _supportEmail,
                                copyLabel: 'Support email',
                                isLink: true,
                                onTap: () => _openUrl('mailto:$_supportEmail'),
                              ),
                              Divider(height: 1, color: borderColor),
                              _ContactInfoRow(
                                icon: LucideIcons.phone,
                                label: 'Customer Support Line',
                                value: _supportPhone,
                                copyLabel: 'Customer support line',
                                isLink: true,
                                onTap: () => _openUrl('tel:$_supportPhone'),
                                borderRadius: const BorderRadius.vertical(
                                  bottom: Radius.circular(14),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'For the latest version of this policy, view the full document online.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: () => _openUrl(_policyUrl),
                            icon: const Icon(
                              LucideIcons.externalLink,
                              size: 16,
                            ),
                            label: const Text(
                              'View More Details',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: linkColor,
                              side: BorderSide(
                                color: linkColor.withValues(alpha: 0.45),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PolicyHeroCard extends StatelessWidget {
  const _PolicyHeroCard({
    required this.dark,
    required this.onViewDetails,
  });

  final bool dark;
  final VoidCallback onViewDetails;

  static const _goldBright = Color(0xFFFFC533);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: dark
              ? const [Color(0xFF183B5E), Color(0xFF102540)]
              : const [Color(0xFF174A8B), Color(0xFF102A4C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF6D91B3).withValues(alpha: 0.30),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.18 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _goldBright.withValues(alpha: 0.35),
                  ),
                ),
                child: const Icon(
                  LucideIcons.shieldCheck,
                  color: _goldBright,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LEGAL & DATA PROTECTION',
                      style: TextStyle(
                        color: _goldBright,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.25,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Privacy Policy',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Transparency and strict confidentiality for your personal, financial, and trading information across VT Index Ltd platforms.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12.5,
              height: 1.5,
            ),
            textAlign: TextAlign.justify,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.badgeCheck,
                  size: 14,
                  color: _goldBright,
                ),
                SizedBox(width: 6),
                Text(
                  'FSC License · GB25205095',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: FilledButton.icon(
              onPressed: onViewDetails,
              icon: const Icon(LucideIcons.externalLink, size: 16),
              label: const Text(
                'View More Details',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _goldBright,
                foregroundColor: const Color(0xFF102540),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicySectionCard extends StatelessWidget {
  const _PolicySectionCard({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.surface,
    required this.borderColor,
    required this.accentColor,
    required this.child,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final Color surface;
  final Color borderColor;
  final Color accentColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.22),
                  ),
                ),
                child: Icon(icon, size: 18, color: accentColor),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eyebrow,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _SecurityMeasureTile extends StatelessWidget {
  const _SecurityMeasureTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.surface,
    required this.borderColor,
    required this.accentColor,
    required this.titleColor,
    required this.descriptionStyle,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color surface;
  final Color borderColor;
  final Color accentColor;
  final Color titleColor;
  final TextStyle descriptionStyle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: borderColor.withValues(alpha: 0.85)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: accentColor),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: descriptionStyle,
                  textAlign: TextAlign.justify,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactInfoRow extends StatelessWidget {
  const _ContactInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.copyLabel,
    this.isLink = false,
    this.onTap,
    this.borderRadius,
  });

  final IconData icon;
  final String label;
  final String value;
  final String copyLabel;
  final bool isLink;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final valueColor = isLink ? scheme.primary : scheme.onSurface;
    return Material(
      color: Colors.transparent,
      borderRadius: borderRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 11, 6, 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 15, color: scheme.primary),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        color: valueColor,
                        fontSize: 13,
                        fontWeight: isLink ? FontWeight.w700 : FontWeight.w500,
                        height: 1.4,
                        decoration: isLink ? TextDecoration.underline : null,
                        decorationColor: valueColor.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
              AppCopyButton(
                value: value,
                label: copyLabel,
                size: 15,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
