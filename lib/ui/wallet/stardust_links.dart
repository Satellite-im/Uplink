/// Stardust on the chain, for anyone to look at (Matt, 2026-12-09: "add buttons to view transactions on chain and view
/// the contract and such in app"): a transaction just sent, the Stardust that came and went from your wallet, the token's
/// contract and the bridge's, each a row that opens its page on the chain's explorer (Monadscan) in the browser.
///
/// Shown wherever Stardust meets the chain: Settings › Wallet's Uplink wallet, the Withdraw and Deposit pages, and the
/// Earn Stardust guide (as buttons there). With another wallet connected, Settings › Wallet shows it too, headed by how
/// much Stardust the wallet linked to the account holds (Matt, 2026-12-10: "Show stardust in wallet setting page with
/// link to block explorer").
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../sms.dart' show Sms;
import '../../stardust/stardust_chain.dart';
import '../souls.dart' show stardustGold;

/// Opens [url] in the browser: the app's own way unless a test says.
typedef OpenUrl = Future<bool> Function(String url);

/// `0x1234…abcd`, for a hint under a row.
String shortHex(String hex) => hex.length <= 14 ? hex : '${hex.substring(0, 6)}…${hex.substring(hex.length - 4)}';

/// The section: [held] (what [address] holds, if given), [tx] (the last transaction this page sent, if any), [address]
/// (the person's wallet, if any), then the token and the bridge.
class StardustChainLinks extends StatelessWidget {
  const StardustChainLinks({super.key, this.chain = StardustChain.monadTestnet, this.address, this.tx, this.held, this.open});
  final StardustChain chain;
  final String? address, tx;

  /// How much Stardust [address] holds, as said (`900 SDUST`): a row of its own, opening the wallet's Stardust.
  final String? held;
  final OpenUrl? open;

  void _go(String url) => unawaited((open ?? Sms.instance.openLink)(url));

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final mono = pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), mono: true);
    // Hashes and addresses read left to right in every language.
    Widget hex(String s) => Directionality(textDirection: TextDirection.ltr, child: Text(shortHex(s), style: mono));
    final link = AppIcon(Lucide.externalLink, size: 16, color: t.color('app-ink-3'));
    final tokenPage = chain.tokenPage, holdings = address == null ? null : chain.holdingsPage(address!);
    return PaneSection(
      key: const ValueKey('stardust-links'),
      title: 'Stardust on {network}'.tf({'network': chain.name}),
      footer: Text('Each opens {explorer} in your browser.'.tf({'explorer': chain.explorerName})),
      children: [
        if (held != null && holdings != null)
          SettingRow(
            key: const ValueKey('stardust-link-held'),
            icon: AppIcon(Lucide.sparkles, size: 18, color: stardustGold(t)),
            label: 'Stardust',
            hint: hex(address!),
            value: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(held!, key: const ValueKey('stardust-link-held-n'), style: pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink-2'))),
              SizedBox(width: t.space(2)),
              link,
            ]),
            onPress: () => _go(holdings),
          ),
        if (tx != null)
          SettingRow(
            key: const ValueKey('stardust-link-tx'),
            icon: AppIcon(LucideMore.receipt, size: 18),
            label: 'View this transaction',
            hint: hex(tx!),
            value: link,
            onPress: () => _go(chain.txPage(tx!)),
          ),
        if (holdings != null)
          SettingRow(
            key: const ValueKey('stardust-link-mine'),
            icon: AppIcon(LucideMore.wallet, size: 18),
            label: 'Your Stardust transactions',
            hint: const Tr('Every Stardust transfer to and from your Uplink wallet.'),
            value: link,
            onPress: () => _go(holdings),
          ),
        if (tokenPage != null)
          SettingRow(
            key: const ValueKey('stardust-link-token'),
            icon: AppIcon(Lucide.sparkles, size: 18),
            label: 'Stardust token contract',
            hint: hex(chain.token!),
            value: link,
            onPress: () => _go(tokenPage),
          ),
        if (chain.bridge != null)
          SettingRow(
            key: const ValueKey('stardust-link-bridge'),
            icon: AppIcon(LucideMore.landmark, size: 18),
            label: 'Stardust bridge contract',
            hint: const Tr('Mints Stardust against the vouchers Uplink signs when you withdraw.'),
            value: link,
            onPress: () => _go(chain.addressPage(chain.bridge!)),
          ),
      ],
    );
  }
}
