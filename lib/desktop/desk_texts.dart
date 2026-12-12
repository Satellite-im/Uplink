import 'dart:async';

import 'package:flutter/foundation.dart';

import '../account/account.dart';
import '../net/net.dart';
import '../sms.dart';
import '../standalone/chats.dart';
import '../standalone/standalone.dart';
import 'link/link.dart' show PhoneLink;
import 'remote.dart';

/// A computer of its own with a phone linked for its texts (Matt, 2026-12-11: "Rework the app so that desktop stands on
/// it's own by default linking a phone should be a secondary optional step that you can do just to sync things over the
/// network and sync SMS").
///
/// Everything the computer is stays its own ([own]): who it is, its Uplink account, friends by username and the
/// conversations with them, circles, its choices. Linking a phone takes none of that over, and moves nothing: it only
/// lays the phone's texts beside the computer's own conversations, asked across the link ([link]). Being the same
/// person on both is the account's to do (both signed in to one Uplink account), not the link's.
///
/// What is asked goes to one side or the other:
/// - a conversation or message kept here, or an `@` address (a friend by username, Notes to self): [own];
/// - a phone conversation (one [own] does not keep), a phone number, or a call only the phone answers: [link];
/// - the lists (conversations, the archived count, search, where encryption stands): both, together.
///
/// Before this, linking a phone made the computer the phone's (lib/desktop/own_calls.dart, which a computer linked that
/// way keeps).
class DeskTexts implements SmsCalls, CapableCalls, OwnNetworkCalls {
  DeskTexts(this.own, this.link);

  /// The computer's own: everything but the texts.
  final StandaloneCalls own;

  /// The link to the phone (LinkCalls): its texts, and what only it does.
  final SmsCalls link;

  /// What the phone does for a computer: its texts, pictures, stickers and the like ([Sms.can]).
  @override
  Set<String> get caps => link is CapableCalls ? (link as CapableCalls).caps : const {};

  /// The calls the computer answers itself (StandaloneCalls), whatever the phone could say: who this is, its account,
  /// friends and their conversations, its choices, its microphone. One about a phone conversation or number is the
  /// phone's even so ([_phones]).
  static const ownCalls = {
    'archive', 'archivedCount', 'blockedNumbers', 'buddiesKeep', 'buddiesKept', 'callNote', 'computers', 'contact', //
    'conversation', 'conversations', 'conversationsPage', 'deleteMessage', 'deleteThread', 'deleteThreads', 'deskList',
    'draft', 'friendSet', 'groups', 'identityExport', 'identityImport', 'identityForget', 'markRead', 'messages',
    'netHistory', 'netHistoryKeep', 'netIdentity', 'netPeers', 'netReadKeep', 'netReadMarks', 'netSign',
    'netSmsAvailable', 'netSmsDrain', 'netTextDrop', 'netTextIn', 'netTextOut', 'netTextState', 'openLink', 'ownNumber',
    'people', 'photo', 'pickImages', 'prefs', 'restartApp', 'searchContacts', 'secretKeep', 'secretRead', 'send',
    'setDraft', 'setOpenThread', 'setPref', 'status', 'threadFlag', 'threadFor', 'voiceCancel', 'voiceFinish',
    'voiceLength', 'voiceLevel', 'voiceStart', 'wipeHere',
  };

  /// Of [ownCalls], those that are the phone's where they are about one of its conversations, a number, or its
  /// account of the phone's own things (its number, its groups, the numbers it blocks).
  static const phoneOnly = {'ownNumber', 'groups', 'blockedNumbers'};

  bool _isName(Object? address) => address is String && UsernameChats.isUsername(address);

  /// Whether [a] is about something of the phone's: a conversation the computer doesn't keep, a message it doesn't
  /// keep, or a phone number.
  bool _phones(String method, Map a) {
    final thread = (a['thread'] as num?)?.toInt();
    if (thread != null) return !own.chats.ownsThread(thread);
    if (method == 'deleteMessage') {
      final row = (a['id'] as num?)?.toInt();
      return row != null && !own.chats.ownsRow(row);
    }
    final address = a['address'];
    if (address is String) return !_isName(address);
    final addresses = a['addresses'];
    if (addresses is List && addresses.isNotEmpty) return !addresses.every(_isName);
    return false;
  }

  @override
  Future<T?> invokeMethod<T>(String method, [dynamic arguments]) async {
    final a = arguments is Map ? arguments : const {};
    return (await _answer(method, a, arguments)) as T?;
  }

  Future<Object?> _phone(String method, Object? arguments) => link.invokeMethod<Object?>(method, arguments);

  /// The phone's answer, or [fallback] where it can't be reached or refuses: a list goes on without its texts.
  Future<Object?> _phoneOr(String method, Object? arguments, Object? fallback) async {
    try {
      return await _phone(method, arguments) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  Future<Object?> _answer(String method, Map a, Object? arguments) async {
    switch (method) {
      // The lists: the phone's texts with the computer's own conversations.
      case 'conversations':
        return [...?(await _phoneOr('conversations', arguments, const []) as List?), ...?(await own.invokeMethod<List>('conversations', arguments))];
      case 'conversationsPage':
        final page = Map<String, Object?>.from((await _phoneOr('conversationsPage', arguments, const {'items': [], 'next': null}) as Map?) ?? const {});
        // The computer's own on the first lot: they are few, and the list sorts them in by date.
        if (((a['offset'] as num?)?.toInt() ?? 0) == 0) {
          page['items'] = [...((page['items'] as List?) ?? const []), for (final t in own.chats.sorted(archived: a['archived'] == true)) own.chats.conversation(t)];
        }
        return page;
      case 'archivedCount':
        return (((await _phoneOr('archivedCount', arguments, 0)) as num?)?.toInt() ?? 0) + (((await own.invokeMethod('archivedCount', arguments)) as num?)?.toInt() ?? 0);
      case 'searchContacts':
        return [...?(await _phoneOr('searchContacts', arguments, const []) as List?), ...?(await own.invokeMethod<List>('searchContacts', arguments))];
      case 'e2eList':
        return [...UsernameChats.phoneRecords(await _phoneOr('e2eList', arguments, const []) as List?), ...?(await own.invokeMethod<List>('e2eList', arguments))];
      // Several conversations at once: each to the side that keeps it.
      case 'deleteThreads':
        final ids = [for (final id in (a['threads'] as List? ?? const [])) (id as num).toInt()];
        final mine = ids.where(own.chats.ownsThread).toList(), theirs = ids.where((id) => !own.chats.ownsThread(id)).toList();
        if (mine.isNotEmpty) await own.invokeMethod('deleteThreads', {...a, 'threads': mine});
        if (theirs.isNotEmpty) await _phone('deleteThreads', {...a, 'threads': theirs});
        return null;
      // The conversation open on the screen: both are told, each for its own.
      case 'setOpenThread':
        await own.invokeMethod('setOpenThread', arguments);
        unawaited(_phoneOr('setOpenThread', arguments, null));
        return null;
      // Where it stands: the computer's own, with texts, which the phone has.
      case 'status':
        final mine = Map<String, Object?>.from((await own.invokeMethod<Map>('status', arguments)) ?? const {});
        return {...mine, 'phone': true, 'sms': true};
      // Friends by username still go over the internet, not as texts from the phone.
      case 'netSmsAvailable':
        return false;
      case 'netSmsDrain':
        return const [];
    }
    if (phoneOnly.contains(method)) return _phone(method, arguments);
    // A call about one of the computer's own conversations, an @ address, or one only the computer answers.
    if (ownCalls.contains(method)) return _phones(method, a) ? _phone(method, arguments) : own.invokeMethod<Object?>(method, arguments);
    // Not a call the computer answers: about one of its own conversations, nothing (as before a phone was linked);
    // anything else (texts' pictures and stickers, Google Messages here, the app's updates) is the link's.
    final thread = (a['thread'] as num?)?.toInt();
    if ((thread != null && own.chats.ownsThread(thread)) || _isName(a['address'])) return own.invokeMethod<Object?>(method, arguments);
    return _phone(method, arguments);
  }
}

/// Which Uplink account the linked phone is on, as it last said, beside this computer's own (Settings › Your phone):
/// one account on both is what keeps chats, friends and circles the same on each (Matt, 2026-12-11: same account on
/// both). Asked of the phone read-only each time the link comes up: a handover of its friends' list alone, with none of
/// this computer's sent, changes nothing on the phone (lib/friends/handover.dart).
class DeskPhoneAccount {
  DeskPhoneAccount._();

  /// The phone's username and account address (empty where it is in none), and whether it is this computer's account
  /// too; null until the phone has said, or where it is from before it could.
  static final state = ValueNotifier<({String username, String address, bool same})?>(null);

  /// Asks the phone whenever [link] comes up.
  static void watch(PhoneLink link, LinkCalls calls) {
    var busy = false;
    Future<void> ask() async {
      if (busy || !link.online || !calls.caps.contains('handover')) return;
      busy = true;
      try {
        final r = await calls.invokeMethod<Map>('handover', const {'only': 'buddies'});
        final me = r?['me'], account = r?['account'];
        final id = me is Map ? '${me['id'] ?? ''}' : '';
        final address = account is Map ? '${account['a'] ?? ''}' : '';
        final username = account is Map && '${account['u'] ?? ''}'.isNotEmpty ? '${account['u']}' : (me is Map ? '${me['u'] ?? ''}' : '');
        final same = (id.isNotEmpty && id == Net.instance.id) || (address.isNotEmpty && address == Account.instance.address);
        state.value = (username: username, address: address, same: same);
      } catch (_) {
        // Asked again as the link comes back.
      } finally {
        busy = false;
      }
    }

    link.addListener(() => unawaited(ask()));
    unawaited(ask());
  }
}
