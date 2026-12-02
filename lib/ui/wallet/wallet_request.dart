/// Asking a friend for an amount, from a chat with them (Matt, 2026-11-28: a wallet in the chat bar with "send request
/// etc"). What is asked for is said with its network, as everywhere ("25 USDC on Monad"), and carries this account's
/// own address on that network from the connected wallet, so the friend's app has everything it needs to pay with a
/// press (lib/wallet/pay_card.dart, [WalletRequest]). Nothing is sent or signed here: it is a message.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextCapitalization, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../analytics/analytics.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../kit/settings_kit.dart';
import '../../l10n/words.dart';
import '../../wallet/chains.dart';
import '../../wallet/pay_card.dart';
import '../../wallet/payments.dart';
import '../../wallet/wallet.dart';
import '../common.dart';
import 'coin_icon.dart';
import 'wallet_screen.dart';

class RequestCoinsScreen extends StatefulWidget implements UsagePage {
  const RequestCoinsScreen({super.key, required this.name, required this.write, this.wallet});

  /// What the friend is called here, and how words are sent into the chat with them.
  final String name;
  final Future<bool> Function(String words) write;

  /// For a test; the app's own otherwise.
  final Wallet? wallet;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'wallet/request';

  @override
  State<RequestCoinsScreen> createState() => _RequestCoinsScreenState();
}

class _RequestCoinsScreenState extends State<RequestCoinsScreen> with WidgetsBindingObserver, WalletAttending<RequestCoinsScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  WalletAsset? _chosen;
  bool _asking = false;
  String? _problem;

  @override
  Wallet get wallet => widget.wallet ?? Wallet.instance;

  @override
  void initState() {
    super.initState();
    _amount.addListener(walletChanged);
    attendWallet();
  }

  @override
  void dispose() {
    leaveWallet();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<WalletAsset> get _assets => [for (final c in wallet.chains) ...WalletAsset.on(c)];

  WalletAsset? get _asset {
    final all = _assets;
    return all.contains(_chosen) ? _chosen : all.firstOrNull;
  }

  BigInt? get _value {
    final a = _asset;
    return a == null ? null : parseCoins(_amount.text, places: a.places);
  }

  String? get _why {
    final v = _value;
    if (_asset == null) return 'Choose what to ask for.';
    if (_amount.text.trim().isEmpty) return 'Say how much to ask for.';
    if (v == null) return 'That isn\'t an amount.';
    if (v <= BigInt.zero) return 'Say how much to ask for.';
    return null;
  }

  Future<void> _ask() async {
    final asset = _asset, v = _value;
    final to = asset == null ? null : wallet.addressOn(asset.chain);
    if (_why != null || asset == null || v == null || to == null || _asking) return;
    setState(() {
      _asking = true;
      _problem = null;
    });
    final request = WalletRequest(asset: asset, value: v, to: to, id: WalletRequest.newId(), note: WalletPayment.tidyNote(_note.text));
    var sent = false;
    try {
      sent = await widget.write(request.words);
    } catch (_) {}
    if (!mounted) return;
    if (!sent) {
      setState(() {
        _asking = false;
        _problem = 'Couldn\'t send the request. Check your connection and try again.';
      });
      return;
    }
    WalletBook.instance.shared(to);
    toast(context, 'Asked ${widget.name} for ${request.label}');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final gap = SizedBox(height: t.space(5));
    final asset = _asset, v = _value, why = _why;
    return GhostPage(
      title: 'Request coins',
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: LayoutBuilder(builder: (context, box) {
          final side = math.max(t.space(4), (box.maxWidth - 640) / 2);
          return ListView(padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(8) + MediaQuery.paddingOf(context).bottom), children: [
            if (!wallet.loaded)
              const SizedBox.shrink()
            else if (wallet.session == null)
              PaneSection(title: 'First, a wallet', description: Text('A request names your address, from your own wallet, for ${widget.name} to send to.'), children: [
                SettingRow(
                  key: const ValueKey('request-coins-connect'),
                  icon: AppIcon(LucideMore.wallet, size: 18),
                  label: 'Connect a wallet',
                  onPress: () => push<void>(context, (_) => WalletScreen(wallet: widget.wallet)),
                ),
              ])
            else ...[
              for (final c in wallet.chains) ...[
                PaneSection(title: 'On ${c.name}', children: [
                  for (final a in WalletAsset.on(c))
                    SettingRow(
                      key: ValueKey('request-coins-asset-${a.id}'),
                      icon: CoinIcon(a, size: 22),
                      label: a.native ? a.symbol : a.label,
                      hint: Text(a.native ? '${c.name}\'s own coin' : '${a.name} on ${c.name}. ${widget.name} sends it on ${c.name}, to your address there.'),
                      control: Pick(checked: a == asset, label: 'Ask for ${a.label}', disabled: _asking, onPress: () => setState(() => _chosen = a)),
                    ),
                ]),
                SizedBox(height: t.space(3)),
              ],
              SizedBox(height: t.space(2)),
              PaneSection(
                title: 'How much ${asset?.label ?? ''}',
                footer: Text(asset == null ? '' : 'Paid to your address on ${asset.chain.name}: ${wallet.addressOn(asset.chain)}', key: const ValueKey('request-coins-to')),
                children: [
                  SettingRowBox(
                    child: GlacierInput(
                      key: const ValueKey('request-coins-amount'),
                      controller: _amount,
                      placeholder: asset == null || asset.native ? '0.05' : '25',
                      ariaLabel: 'How much ${asset?.label ?? ''}',
                      autoFocus: true,
                      inputMode: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
                      maxLength: 40,
                      disabled: _asking,
                    ),
                  ),
                ],
              ),
              gap,
              PaneSection(title: 'What it\'s for, if you like', children: [
                SettingRowBox(
                  child: GlacierInput(
                    key: const ValueKey('request-coins-note'),
                    controller: _note,
                    placeholder: 'Concert tickets'.t,
                    ariaLabel: 'What it\'s for',
                    autoCapitalize: TextCapitalization.sentences,
                    maxLength: walletNoteMost,
                    disabled: _asking,
                  ),
                ),
              ]),
              gap,
              PaneSection(children: [
                SettingRow(
                  key: const ValueKey('request-coins-send'),
                  icon: AppIcon(Lucide.send, size: 18),
                  label: _asking ? 'Sending…' : (why == null && v != null && asset != null ? 'Ask ${widget.name} for ${asset.amount(v)}' : 'Ask'),
                  hint: Text(_problem ?? why ?? 'A card in the chat. ${widget.name} pays it with a press, and their wallet asks them first.', key: const ValueKey('request-coins-hint')),
                  disabled: why != null || _asking,
                  onPress: why == null && !_asking ? () => unawaited(_ask()) : null,
                ),
              ]),
            ],
          ]);
        }),
      ),
    );
  }
}
