import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/l10n.dart';
import '../app_constants.dart';

/// About the app and its developer: name, profession and an email address
/// for feedback.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _email = 'babul.pust@gmail.com';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appShellAbout)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: scheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet,
                    size: 44,
                    color: scheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppConstants.appName,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                        Text(
                          l10n.appShellAboutVersion(
                            AppConstants.version,
                            AppConstants.buildNumber,
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.appShellAboutTagline,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const CircleAvatar(radius: 30, child: Text('BA')),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Md. Babul Akter',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.appShellAboutRole,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle(l10n.appShellAboutFeatures, theme),
          for (final (icon, text) in [
            (Icons.wifi_off, l10n.appShellAboutFeature1),
            (Icons.phone_android, l10n.appShellAboutFeature2),
            (Icons.lock_outline, l10n.appShellAboutFeature3),
            (Icons.tune, l10n.appShellAboutFeature4),
            (Icons.people_outline, l10n.appShellAboutFeature5),
            (Icons.notifications_active_outlined, l10n.appShellAboutFeature6),
            (Icons.payments_outlined, l10n.appShellAboutFeature7),
            (Icons.backup_outlined, l10n.appShellAboutFeature8),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 22, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(text)),
                ],
              ),
            ),
          const SizedBox(height: 16),
          _SectionTitle(l10n.appShellAboutHelp, theme),
          _LinkTile(
            icon: Icons.menu_book_outlined,
            label: l10n.appShellAboutManual,
            url: AppConstants.manualUrl(
              Localizations.localeOf(context).languageCode,
            ),
          ),
          _LinkTile(
            icon: Icons.privacy_tip_outlined,
            label: l10n.appShellAboutPrivacy,
            url: AppConstants.privacyUrl,
          ),
          const SizedBox(height: 16),
          _SectionTitle(l10n.appShellAboutContact, theme),
          Text(l10n.appShellAboutFeedback),
          const SizedBox(height: 8),
          _CopyTile(
            icon: Icons.email_outlined,
            label: l10n.appShellAboutEmail,
            value: _email,
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              l10n.appShellAboutTapToCopy,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, this.theme);
  final String title;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
      const Divider(),
    ],
  );
}

/// Opens a web page in the browser; copies the address if nothing can open it.
class _LinkTile extends StatelessWidget {
  const _LinkTile({required this.icon, required this.label, required this.url});
  final IconData icon;
  final String label;
  final String url;

  Future<void> _open(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException {
      opened = false;
    }
    if (opened) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.appShellAboutCopied(label))),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(label),
    trailing: const Icon(Icons.open_in_new, size: 18),
    onTap: () => _open(context),
  );
}

/// Tap to copy.
class _CopyTile extends StatelessWidget {
  const _CopyTile({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(label),
    subtitle: Text(value),
    trailing: const Icon(Icons.copy, size: 18),
    onTap: () async {
      await Clipboard.setData(ClipboardData(text: value));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.appShellAboutCopied(label))),
        );
      }
    },
  );
}
