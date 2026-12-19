import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:firebase_core/firebase_core.dart';

import 'models/message.dart' as live;
import 'services/chat_repository.dart';
import 'services/presence_service.dart';
import 'services/profile_store.dart';

/// ============================================================================
/// MOCHI UNIFIED APP v49 — SOFT FLUID ATTACHMENT & EMOJI SHEETS · ULTRA-FINE ROUND SPOILER DUST · LIQUID-GLASS CHATS PROFILE RINGS
/// · PROFILE AVATAR SHAPE-TRANSFORM CHAT · SMOOTH CALL ICON SHAPE-TRANSFORM
/// · SQUISHY GLASS & MOCHI SETTINGS PROFILE AVATAR PICKER (6 CUSTOM AVATARS)
/// - Dual App Theme Switcher inside Settings: Glass Theme (v26) & Mochi Theme (v11 Creamy Pillow)
/// - 100% Feature & Animation Parity across BOTH Themes!
/// - Light / Dark / Auto Mode + Silky Mochi / Extra Squishy Spring Feel inside Settings
/// - Draggable Liquid-Glass Switches for Contacts Filters, Bottom Nav, Settings & Shared Shelf
/// - 120Hz SpringSimulation Screen Transition between Contacts & Chat
/// - Pure Flutter (Zero External Packages Required)
/// ============================================================================

extension _MochiIterableFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

enum MochiAppThemeStyle { glass, mochi }
enum MochiGlassVariant { classic, softFluid }
enum MochiColorModePref { light, dark, auto }
enum MochiSpringFeel { silky, extraSquishy }
enum MochiFriendPulseState { online, weakSignal, lowBattery }
enum MochiAudioRoute { speaker, earpiece, bluetooth, wired }
enum MochiChatMode { contact, downloader, savedMessages }
enum _HomeContactFilter { all, online, groups, calls }
enum _FolderFilterType { all, unread, online, members }

class _ChatFolder {
  final String id;
  final String name;
  final String shortName;
  final _FolderFilterType filterType;
  final bool pinned;
  final Set<String> memberIds;

  _ChatFolder({
    required this.id,
    required this.name,
    String? shortName,
    required this.filterType,
    this.pinned = false,
    Set<String>? memberIds,
  })  : shortName = shortName ?? name,
        memberIds = memberIds ?? <String>{};
}

class _MochiThemeScope extends InheritedWidget {
  final MochiAppThemeStyle appStyle;
  final MochiGlassVariant glassVariant;
  final MochiSpringFeel springFeel;
  final bool bgFloatMotion;

  const _MochiThemeScope({
    required this.appStyle,
    this.glassVariant = MochiGlassVariant.classic,
    required this.springFeel,
    required this.bgFloatMotion,
    required super.child,
  });

  static _MochiThemeScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MochiThemeScope>();

  static bool isMochi(BuildContext context) =>
      maybeOf(context)?.appStyle == MochiAppThemeStyle.mochi;

  static bool isSoftFluid(BuildContext context) {
    final s = maybeOf(context);
    return s != null && s.appStyle == MochiAppThemeStyle.glass && s.glassVariant == MochiGlassVariant.softFluid;
  }

  static bool isBouncy(BuildContext context) =>
      maybeOf(context)?.springFeel == MochiSpringFeel.extraSquishy;

  @override
  bool updateShouldNotify(covariant _MochiThemeScope oldWidget) =>
      oldWidget.appStyle != appStyle ||
      oldWidget.glassVariant != glassVariant ||
      oldWidget.springFeel != springFeel ||
      oldWidget.bgFloatMotion != bgFloatMotion;
}

// ───────────── Live chat helpers ─────────────
String _partnerLabel() {
  final n = ProfileStore.profile.partnerName.trim();
  return n.isEmpty ? 'Partner' : n;
}

String _avatarKeyForPartner(String a) => switch (a) {
      'peach' => 'cocoa',
      'teal' => 'minty',
      'pink' => 'cherry',
      'lime' => 'dreamer',
      _ => 'mochi_friend',
    };

String _clockLabel(DateTime d) {
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final mm = d.minute.toString().padLeft(2, '0');
  return '$h12:$mm ${d.hour >= 12 ? 'PM' : 'AM'}';
}

String _listTimeLabel(DateTime d) {
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) return _clockLabel(d);
  final diff = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (diff == 1) return 'Yesterday';
  const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  if (diff < 7) return wd[d.weekday - 1];
  return '${d.day}/${d.month}/${d.year % 100}';
}

String _sizeLabel(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

final RegExp _kStickerTokenRe = RegExp(r'^(?::[a-z0-9_]+:\s*){1,3}$');

List<String> _stickerIdsOf(String text) {
  if (!_kStickerTokenRe.hasMatch(text.trim())) return const [];
  final ids = RegExp(r':([a-z0-9_]+):').allMatches(text).map((m) => m.group(1)!).toList();
  if (ids.isEmpty || !ids.every(_kMochiMap.containsKey)) return const [];
  return ids;
}

String _previewOfLive(live.ChatMessage m, String myPhone, {bool withYou = true}) {
  final mine = m.fromPhone == myPhone;
  String body;
  switch (m.type) {
    case live.MsgType.text:
      body = _stickerIdsOf(m.text).isNotEmpty ? '🙂 Sticker' : m.text.replaceAll('\n', ' ');
      break;
    case live.MsgType.image:
      body = '🖼 Photo';
      break;
    case live.MsgType.video:
      body = '🎬 Video';
      break;
    case live.MsgType.file:
      body = '📎 ${m.text}';
      break;
  }
  return (mine && withYou) ? 'You: $body' : body;
}

_ChatMessage _uiFromLive(live.ChatMessage m, String myPhone, {bool animate = false}) {
  final mine = m.fromPhone == myPhone;
  final time = _clockLabel(DateTime.fromMillisecondsSinceEpoch(m.ts));
  switch (m.type) {
    case live.MsgType.text:
      final ids = _stickerIdsOf(m.text);
      if (ids.isNotEmpty) {
        return _ChatMessage(id: m.id, isMe: mine, kind: _MsgKind.sticker, mochiIds: ids, time: time, animateIn: animate);
      }
      return _ChatMessage(id: m.id, isMe: mine, kind: _MsgKind.text, text: m.text, time: time, animateIn: animate);
    case live.MsgType.image:
      return _ChatMessage(id: m.id, isMe: mine, kind: _MsgKind.photo, fileName: m.text, fileSize: _sizeLabel(m.size), time: time, animateIn: animate);
    case live.MsgType.video:
      return _ChatMessage(id: m.id, isMe: mine, kind: _MsgKind.video, fileName: m.text, fileSize: _sizeLabel(m.size), time: time, animateIn: animate);
    case live.MsgType.file:
      return _ChatMessage(id: m.id, isMe: mine, kind: _MsgKind.file, fileName: m.text, fileSize: _sizeLabel(m.size), time: time, animateIn: animate);
  }
}

class _ContactEntry {
  final String id;
  final String name;
  String subtitle;
  String time;
  final String avatarKey;
  bool isOnline;
  MochiFriendPulseState? pulse;
  int unread;

  _ContactEntry({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.time,
    required this.avatarKey,
    this.isOnline = false,
    this.pulse,
    this.unread = 0,
  });
}

/// Drop-in Unified Root Screen: Combines Contacts, Discover, Settings & Full Chat Screen!
class MochiUnifiedApp extends StatefulWidget {
  final MochiAppThemeStyle initialAppStyle;
  final MochiColorModePref initialColorMode;
  final MochiSpringFeel initialSpringFeel;
  final Future<void> Function(String fileName, bool isVideo)? onSaveToGallery;
  final Future<void> Function()? onOpenBridgeSetup;

  const MochiUnifiedApp({
    super.key,
    this.initialAppStyle = MochiAppThemeStyle.glass,
    this.initialColorMode = MochiColorModePref.light,
    this.initialSpringFeel = MochiSpringFeel.silky,
    this.onSaveToGallery,
    this.onOpenBridgeSetup,
  });

  @override
  State<MochiUnifiedApp> createState() => _MochiUnifiedAppState();
}

class _MochiUnifiedAppState extends State<MochiUnifiedApp>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late MochiAppThemeStyle _appStyle = widget.initialAppStyle;
  MochiGlassVariant _glassVariant = MochiGlassVariant.classic;
  // V44 Custom In-App Notification Banner State
  _ContactEntry? _notiContact;
  String _notiBody = '';
  bool _notiVisible = false;
  bool _notiExpanded = false;
  Timer? _notiTimer;
  final TextEditingController _notiReplyCtrl = TextEditingController();
  late MochiColorModePref _colorMode = widget.initialColorMode;
  late MochiSpringFeel _springFeel = widget.initialSpringFeel;
  bool _bgFloatMotion = true;
  MochiFriendPulseState _friendPulse = MochiFriendPulseState.online;
  double _chatTextSize = 15.0;
  double _chatCorners = 26.0;
  bool _storageCleared = false;
  bool _recUnreadAvailable = true;
  bool _recOnlineAvailable = true;
  String _activeFolderId = 'cf_all';
  final Set<String> _pinnedChatIds = {};
  String? _editingFolderId;
  bool _folderComposerOpen = false;
  final TextEditingController _newFolderCtrl = TextEditingController();
  final Set<String> _newFolderPickedIds = {};
  final List<_ChatFolder> _chatFolders = [
    _ChatFolder(id: 'cf_all', name: 'All Chats', shortName: 'All', filterType: _FolderFilterType.all, pinned: true),
  ];

  int _activeTab = 0; // 0: Chats, 1: Contacts, 2: Discover, 3: Settings
  _HomeContactFilter _contactFilter = _HomeContactFilter.all;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  late final AnimationController _chatSlideSpring;
  bool _chatOpen = false;
  MochiChatMode _activeChatMode = MochiChatMode.contact;
  _ContactEntry _activeContact = _savedEntry;
  final Map<String, List<_ChatMessage>> _chatHistory = {};
  final GlobalKey _rootStackKey = GlobalKey();
  final Map<String, GlobalKey> _contactAvatarKeys = {};
  final GlobalKey _discDownloaderKey = GlobalKey();
  final GlobalKey _discSavedKey = GlobalKey();
  final GlobalKey _discShelfKey = GlobalKey();
  final GlobalKey _discAudioKey = GlobalKey();
  final GlobalKey _discPackKey = GlobalKey();
  final GlobalKey _hdrSavedOrbKey = GlobalKey();
  Rect _chatOriginRect = const Rect.fromLTWH(24, 240, 52, 52);
  bool _chatOriginIsSquircle = false;
  int? _selectedUserAvatarIdx; // null = default Mochi, 0..5 = Profile Avatar Pack

  GlobalKey _avatarKeyFor(String id) => _contactAvatarKeys.putIfAbsent(id, () => GlobalKey());

  void _captureChatOrigin(GlobalKey? key, {bool isSquircle = false}) {
    final stackBox = _rootStackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemBox = key?.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox != null && itemBox != null && itemBox.hasSize) {
      final topLeft = itemBox.localToGlobal(Offset.zero, ancestor: stackBox);
      _chatOriginRect = Rect.fromLTWH(topLeft.dx, topLeft.dy, itemBox.size.width, itemBox.size.height);
      _chatOriginIsSquircle = isSquircle;
    }
  }

  static final _ContactEntry _downloaderEntry = _ContactEntry(
    id: '__downloader__',
    name: 'Mochi Downloader',
    subtitle: 'FB · TikTok · IG · YT · Threads · Pin',
    time: 'Now',
    avatarKey: 'downloader',
  );
  static final _ContactEntry _savedEntry = _ContactEntry(
    id: '__saved__',
    name: 'Saved Messages',
    subtitle: 'Personal cloud · Notes & Media',
    time: 'Now',
    avatarKey: 'saved',
  );

  final List<_ContactEntry> _contacts = [];

  final List<_ContactEntry> _groups = [];

  final List<_ContactEntry> _calls = [];

  @override
  void initState() {
    super.initState();
    _chatSlideSpring = AnimationController.unbounded(vsync: this, value: 0.0);
    _LiquidGlassShaderHost.ensureLoaded();
    WidgetsBinding.instance.addObserver(this);
    _syncPartner();
    _startLive();
  }

  // ───────────── Live (real) chat wiring ─────────────
  final List<live.ChatMessage> _liveMsgs = <live.ChatMessage>[];
  final StreamController<List<live.ChatMessage>> _liveCtl = StreamController<List<live.ChatMessage>>.broadcast();
  StreamSubscription<List<live.ChatMessage>>? _liveSub;
  StreamSubscription<PartnerStatus>? _presenceSub;
  bool _liveFirst = true;
  int _lastNotifiedTs = 0;
  _ContactEntry? _partner;

  bool get _cloudReady {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void _syncPartner() {
    final p = ProfileStore.profile;
    if (p.partnerPhone.trim().isEmpty) {
      _partner = null;
      _contacts.clear();
      if (_activeContact.id == 'partner') _activeContact = _savedEntry;
      return;
    }
    final name = p.partnerName.trim().isEmpty ? 'Partner' : p.partnerName.trim();
    final key = _avatarKeyForPartner(p.partnerAvatar);
    final old = _partner;
    if (old == null || old.name != name || old.avatarKey != key) {
      _partner = _ContactEntry(
        id: 'partner',
        name: name,
        subtitle: old?.subtitle ?? 'Say hi 👋',
        time: old?.time ?? '',
        avatarKey: key,
        isOnline: old?.isOnline ?? false,
        pulse: old?.pulse ?? MochiFriendPulseState.weakSignal,
        unread: old?.unread ?? 0,
      );
    }
    _contacts
      ..clear()
      ..add(_partner!);
    if (_activeContact.id == 'partner') _activeContact = _partner!;
  }

  void _startLive() {
    _liveSub?.cancel();
    _presenceSub?.cancel();
    _liveSub = null;
    _presenceSub = null;
    _liveFirst = true;
    final p = ProfileStore.profile;
    if (!p.isComplete || !_cloudReady) return;
    try {
      _liveSub = ChatRepository.instance.watch().listen(_onLiveMessages, onError: (Object _) {});
      _presenceSub = PresenceService.instance.watchPartner().listen(_onPartnerStatus, onError: (Object _) {});
      ChatRepository.instance.startSmsListener();
    } catch (_) {}
  }

  void _onLiveMessages(List<live.ChatMessage> list) {
    if (!mounted) return;
    final me = ProfileStore.profile.myPhone;
    _liveMsgs
      ..clear()
      ..addAll(list);
    if (!_liveCtl.isClosed) _liveCtl.add(List<live.ChatMessage>.unmodifiable(_liveMsgs));
    final partner = _partner;
    if (partner == null) return;
    final chatId = ChatRepository.instance.chatId;
    final lastRead = ProfileStore.lastRead(chatId);
    final incoming = list.where((m) => m.fromPhone != me).toList();
    final viewing = _chatOpen && _activeChatMode == MochiChatMode.contact && _activeContact.id == 'partner';
    live.ChatMessage? fresh;
    if (!_liveFirst) {
      for (final m in incoming) {
        if (m.ts > _lastNotifiedTs) fresh = m;
      }
    }
    if (incoming.isNotEmpty) _lastNotifiedTs = math.max(_lastNotifiedTs, incoming.last.ts);
    _liveFirst = false;
    if (viewing && list.isNotEmpty) ProfileStore.setLastRead(chatId, list.last.ts);
    final unread = viewing ? 0 : incoming.where((m) => m.ts > lastRead).length;
    setState(() {
      if (list.isNotEmpty) {
        partner.subtitle = _previewOfLive(list.last, me);
        partner.time = _listTimeLabel(DateTime.fromMillisecondsSinceEpoch(list.last.ts));
      }
      partner.unread = unread;
    });
    if (fresh != null && !viewing) _showInAppNotification(partner, _previewOfLive(fresh, me, withYou: false));
  }

  void _onPartnerStatus(PartnerStatus st) {
    final partner = _partner;
    if (partner == null || !mounted) return;
    setState(() {
      partner.isOnline = st.online;
      partner.pulse = st.online ? MochiFriendPulseState.online : MochiFriendPulseState.weakSignal;
      if (_activeContact.id == 'partner') _friendPulse = partner.pulse!;
    });
  }

  void _markPartnerRead() {
    final partner = _partner;
    if (partner == null) return;
    partner.unread = 0;
    if (_liveMsgs.isNotEmpty) ProfileStore.setLastRead(ChatRepository.instance.chatId, _liveMsgs.last.ts);
  }

  Future<void> _openPartnerSetup() async {
    final cb = widget.onOpenBridgeSetup;
    if (cb == null) return;
    await cb();
    if (!mounted) return;
    setState(_syncPartner);
    _startLive();
    if (_cloudReady && ProfileStore.profile.isComplete) {
      try {
        PresenceService.instance.start();
      } catch (_) {}
    }
  }

  void _openPartnerChat({GlobalKey? originKey, bool isSquircle = false}) {
    final partner = _partner;
    if (partner == null) {
      _openPartnerSetup();
      return;
    }
    _openChat(partner, originKey: originKey, isSquircle: isSquircle);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_cloudReady || !ProfileStore.profile.isComplete) return;
    try {
      PresenceService.instance.setForeground(state == AppLifecycleState.resumed);
      if (state == AppLifecycleState.resumed) ChatRepository.instance.drainSmsInbox();
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _newFolderCtrl.dispose();
    _notiTimer?.cancel();
    _notiReplyCtrl.dispose();
    _chatSlideSpring.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _liveSub?.cancel();
    _presenceSub?.cancel();
    _liveCtl.close();
    super.dispose();
  }

  SpringDescription get _navSlideDesc => SpringDescription(
        mass: 1.0,
        stiffness: _springFeel == MochiSpringFeel.extraSquishy ? 285.0 : 340.0,
        damping: _springFeel == MochiSpringFeel.extraSquishy ? 23.5 : 33.5,
      );

  void _showInAppNotification(_ContactEntry contact, String body) {
    _notiTimer?.cancel();
    setState(() {
      _notiContact = contact;
      _notiBody = body;
      _notiExpanded = false;
      _notiVisible = true;
    });
    _notiTimer = Timer(const Duration(milliseconds: 5200), () {
      if (mounted && _notiVisible && !_notiExpanded) {
        setState(() => _notiVisible = false);
      }
    });
  }

  void _dismissInAppNotification() {
    _notiTimer?.cancel();
    setState(() {
      _notiVisible = false;
      _notiExpanded = false;
    });
  }

  void _openChat(_ContactEntry item, {MochiChatMode mode = MochiChatMode.contact, GlobalKey? originKey, bool isSquircle = false}) {
    _captureChatOrigin(originKey ?? _contactAvatarKeys[item.id], isSquircle: isSquircle);
    if (item.id == 'partner') _markPartnerRead();
    setState(() {
      item.unread = 0;
      _activeContact = item;
      _activeChatMode = mode;
      if (item.pulse != null) _friendPulse = item.pulse!;
      _chatOpen = true;
    });
    _chatSlideSpring.animateWith(SpringSimulation(_navSlideDesc, _chatSlideSpring.value, 1.0, 1.4));
  }

  void _openDownloaderChat({GlobalKey? originKey, bool isSquircle = true}) =>
      _openChat(_downloaderEntry, mode: MochiChatMode.downloader, originKey: originKey ?? _discDownloaderKey, isSquircle: isSquircle);
  void _openSavedMessagesChat({GlobalKey? originKey, bool isSquircle = false}) =>
      _openChat(_savedEntry, mode: MochiChatMode.savedMessages, originKey: originKey ?? (_activeTab == 2 ? _discSavedKey : _hdrSavedOrbKey), isSquircle: isSquircle);

  List<_ChatMessage> _defaultMsgsFor(String chatId, MochiChatMode mode) {
    if (_chatHistory.containsKey(chatId)) return List<_ChatMessage>.from(_chatHistory[chatId]!);
    if (mode == MochiChatMode.downloader) {
      return const [
        _ChatMessage(
          id: 'dl_welcome',
          isMe: false,
          kind: _MsgKind.text,
          text: 'Paste any link from Facebook, TikTok, Threads, Instagram, YouTube, or Pinterest — or tap a quick chip below! :starry:',
          time: '9:41 AM',
        ),
      ];
    }
    if (mode == MochiChatMode.savedMessages) {
      return const [
        _ChatMessage(
          id: 'sv_welcome',
          isMe: true,
          kind: _MsgKind.text,
          text: 'Personal Saved Messages vault — Keep notes, links, photos, videos & forwarded downloads here! :happy:',
          time: '9:41 AM',
        ),
      ];
    }
    if (mode == MochiChatMode.contact) return <_ChatMessage>[];
    return [
      _ChatMessage(
        id: 'init_$chatId',
        isMe: false,
        kind: _MsgKind.text,
        text: '${_activeContact.subtitle} :happy:',
        time: _activeContact.time,
      ),
    ];
  }

  void _handleForwardMessage(String targetId, _ChatMessage msg) {
    final targetMode = targetId == '__saved__'
        ? MochiChatMode.savedMessages
        : (targetId == '__downloader__' ? MochiChatMode.downloader : MochiChatMode.contact);
    if (targetMode == MochiChatMode.contact) {
      // Real chat: only text / stickers can travel to the partner right now.
      final body = msg.kind == _MsgKind.sticker ? msg.mochiIds.map((e) => ':$e:').join(' ') : (msg.kind == _MsgKind.text ? msg.text : '');
      if (body.trim().isNotEmpty && _cloudReady) {
        ChatRepository.instance.sendText(body);
      }
      return;
    }
    final list = _chatHistory.putIfAbsent(targetId, () => _defaultMsgsFor(targetId, targetMode));
    final forwarded = _ChatMessage(
      id: 'fwd_${DateTime.now().microsecondsSinceEpoch}',
      isMe: true,
      kind: msg.kind,
      text: msg.text,
      mochiIds: msg.mochiIds,
      fileName: msg.fileName,
      fileSize: msg.fileSize,
      duration: msg.duration,
      thumbColorA: msg.thumbColorA,
      thumbColorB: msg.thumbColorB,
      time: msg.time,
      animateIn: true,
      isSpoiler: msg.isSpoiler,
      platform: msg.platform,
      quality: msg.quality,
      totalMb: msg.totalMb,
      isAudioDownload: msg.isAudioDownload,
      downloadDone: true,
      forwardedFrom: _activeContact.name,
    );
    setState(() {
      list.add(forwarded);
    });
  }

  void _closeChat() {
    setState(() => _chatOpen = false);
    _chatSlideSpring.animateWith(SpringSimulation(_navSlideDesc, _chatSlideSpring.value, 0.0, -1.6));
  }

  bool _resolveIsDark(BuildContext context) {
    return switch (_colorMode) {
      MochiColorModePref.light => false,
      MochiColorModePref.dark => true,
      MochiColorModePref.auto => MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
  }

  List<_ContactEntry> get _allFolderPool => [..._contacts, ..._groups];

  List<_ContactEntry> _chatsForFolder(_ChatFolder folder) {
    return switch (folder.filterType) {
      _FolderFilterType.all => _contacts,
      _FolderFilterType.unread => _allFolderPool.where((c) => c.unread > 0).toList(),
      _FolderFilterType.online => _allFolderPool.where((c) => c.isOnline).toList(),
      _FolderFilterType.members => _allFolderPool.where((c) => folder.memberIds.contains(c.id)).toList(),
    };
  }

  String _folderSubText(_ChatFolder f) {
    final n = _chatsForFolder(f).length;
    return switch (f.filterType) {
      _FolderFilterType.all => '$n chats · Default pinned',
      _FolderFilterType.unread => '$n unread chat${n == 1 ? '' : 's'} · Live filter',
      _FolderFilterType.online => '$n online right now · Live filter',
      _FolderFilterType.members => '$n chat${n == 1 ? '' : 's'} · Tap to pick chats',
    };
  }

  List<_ContactEntry> get _visibleContacts {
    final List<_ContactEntry> src;
    if (_activeTab == 0 && _chatFolders.isNotEmpty) {
      final folder = _chatFolders.firstWhere(
        (f) => f.id == _activeFolderId,
        orElse: () => _chatFolders.first,
      );
      src = _chatsForFolder(folder);
    } else {
      src = switch (_contactFilter) {
        _HomeContactFilter.all => _contacts,
        _HomeContactFilter.online => _contacts.where((c) => c.isOnline).toList(),
        _HomeContactFilter.groups => _groups,
        _HomeContactFilter.calls => _calls,
      };
    }
    final q = _searchQuery.trim().toLowerCase();
    final list = q.isEmpty
        ? List<_ContactEntry>.from(src)
        : src.where((it) => it.name.toLowerCase().contains(q) || it.subtitle.toLowerCase().contains(q)).toList();
    if (_activeTab == 0) {
      list.sort((a, b) => (_pinnedChatIds.contains(b.id) ? 1 : 0) - (_pinnedChatIds.contains(a.id) ? 1 : 0));
    }
    return list;
  }


  void _showChatRowActionsSheet(_ContactEntry item, bool isDark) {
    final titleCol = isDark ? Colors.white : const Color(0xFF140D28);
    final subCol = isDark ? Colors.white70 : const Color(0xC238265C);
    final accentCol = isDark ? const Color(0xFFD8C2FF) : const Color(0xFF5424DA);
    final newFolderCtrl = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isPinned = _pinnedChatIds.contains(item.id);
          final isUnread = item.unread > 0;
          final customFolders = _chatFolders.where((f) => f.filterType == _FolderFilterType.members).toList();
          final curFolder = _activeTab == 0
              ? _chatFolders.where((f) => f.id == _activeFolderId && f.filterType == _FolderFilterType.members).firstOrNull
              : null;
          final inCurFolder = curFolder != null && curFolder.memberIds.contains(item.id);

          return Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.of(ctx).viewInsets.bottom + 16),
            child: _LiquidGlassSurface(
              isDark: isDark,
              borderRadius: BorderRadius.circular(28),
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Selected Chat Header
                    Row(
                      children: [
                        SizedBox(width: 44, height: 44, child: ClipOval(child: _ContactAvatar(avatarKey: item.avatarKey))),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: titleCol, fontSize: 15.6, fontWeight: FontWeight.w700)),
                                  ),
                                  if (isPinned) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: const Color(0x2E925CFC)),
                                      child: Text('Pinned', style: TextStyle(color: accentCol, fontSize: 10.2, fontWeight: FontWeight.w700)),
                                    ),
                                  ],
                                ],
                              ),
                              Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: subCol, fontSize: 12.0)),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x24925CFC)),
                            child: Icon(Icons.close_rounded, size: 17, color: titleCol),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),

                    // Quick Action Tiles: Pin/Unpin + Mark Read/Unread
                    Row(
                      children: [
                        Expanded(
                          child: _SquishyTap(
                            onTap: () {
                              setState(() {
                                if (isPinned) {
                                  _pinnedChatIds.remove(item.id);
                                } else {
                                  _pinnedChatIds.add(item.id);
                                }
                              });
                              setSheetState(() {});
                            },
                            child: _LiquidGlassSurface(
                              isDark: isDark,
                              borderRadius: BorderRadius.circular(20),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                              blurSigma: 18.0,
                              tintOpacity: isDark ? 0.56 : 0.42,
                              tintGradient: isPinned ? const LinearGradient(colors: [Color(0xBD925CFC), Color(0xBD5CAEFE)]) : null,
                              child: Row(
                                children: [
                                  Icon(Icons.push_pin_rounded, size: 18, color: isPinned ? Colors.white : accentCol),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(isPinned ? 'Unpin Chat' : 'Pin to Top', style: TextStyle(color: isPinned ? Colors.white : titleCol, fontSize: 12.8, fontWeight: FontWeight.w700)),
                                        Text(isPinned ? 'Remove from top' : 'Keep at top', style: TextStyle(color: isPinned ? Colors.white70 : subCol, fontSize: 10.6)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SquishyTap(
                            onTap: () {
                              setState(() => item.unread = isUnread ? 0 : 1);
                              setSheetState(() {});
                            },
                            child: _LiquidGlassSurface(
                              isDark: isDark,
                              borderRadius: BorderRadius.circular(20),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                              blurSigma: 18.0,
                              tintOpacity: isDark ? 0.56 : 0.42,
                              tintGradient: isUnread ? const LinearGradient(colors: [Color(0xBD925CFC), Color(0xBD5CAEFE)]) : null,
                              child: Row(
                                children: [
                                  Icon(isUnread ? Icons.mark_chat_read_outlined : Icons.mark_chat_unread_outlined, size: 18, color: isUnread ? Colors.white : accentCol),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(isUnread ? 'Mark Read' : 'Mark Unread', style: TextStyle(color: isUnread ? Colors.white : titleCol, fontSize: 12.8, fontWeight: FontWeight.w700)),
                                        Text(isUnread ? '${item.unread} unread' : 'Flag unread', style: TextStyle(color: isUnread ? Colors.white70 : subCol, fontSize: 10.6)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),

                    // Direct Chat Folders Membership Toggle List
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('CHAT FOLDERS (TAP TO ADD / REMOVE)', style: TextStyle(color: subCol, fontSize: 10.8, fontWeight: FontWeight.w800, letterSpacing: 0.65)),
                        GestureDetector(
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _activeTab = 3);
                          },
                          child: Text('Manage ›', style: TextStyle(color: accentCol, fontSize: 11.6, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    for (final f in customFolders)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _SquishyTap(
                          onTap: () {
                            setState(() {
                              if (f.memberIds.contains(item.id)) {
                                f.memberIds.remove(item.id);
                              } else {
                                f.memberIds.add(item.id);
                              }
                            });
                            setSheetState(() {});
                          },
                          child: _LiquidGlassSurface(
                            isDark: isDark,
                            borderRadius: BorderRadius.circular(18),
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                            blurSigma: 18.0,
                            tintOpacity: isDark ? 0.56 : 0.42,
                            tintGradient: f.memberIds.contains(item.id)
                                ? const LinearGradient(colors: [Color(0xB3925CFC), Color(0xB35CAEFE)])
                                : null,
                            child: Row(
                              children: [
                                Icon(Icons.folder_outlined, size: 17, color: f.memberIds.contains(item.id) ? Colors.white : accentCol),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(f.name, style: TextStyle(color: f.memberIds.contains(item.id) ? Colors.white : titleCol, fontSize: 13.4, fontWeight: FontWeight.w700)),
                                      Text('${f.memberIds.length} chat${f.memberIds.length == 1 ? '' : 's'}', style: TextStyle(color: f.memberIds.contains(item.id) ? Colors.white70 : subCol, fontSize: 11.0)),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: f.memberIds.contains(item.id) ? Colors.white.withOpacity(0.24) : const Color(0x24925CFC),
                                  ),
                                  child: Text(
                                    f.memberIds.contains(item.id) ? '✓ Added' : '+ Add',
                                    style: TextStyle(color: f.memberIds.contains(item.id) ? Colors.white : accentCol, fontSize: 11.0, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // Quick Create New Folder Containing This Chat
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: _LiquidGlassSurface(
                            isDark: isDark,
                            borderRadius: BorderRadius.circular(16),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                            blurSigma: 14.0,
                            tintOpacity: isDark ? 0.56 : 0.38,
                            child: TextField(
                              controller: newFolderCtrl,
                              style: TextStyle(color: titleCol, fontSize: 12.8, fontWeight: FontWeight.w600),
                              decoration: InputDecoration(
                                hintText: 'New folder with ${item.name}...',
                                hintStyle: TextStyle(color: subCol, fontSize: 12.0),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        _SquishyTap(
                          onTap: () {
                            final name = newFolderCtrl.text.trim();
                            if (name.isEmpty) return;
                            setState(() {
                              _chatFolders.add(_ChatFolder(
                                id: 'cf_${DateTime.now().millisecondsSinceEpoch}',
                                name: name,
                                shortName: name.length > 10 ? '${name.substring(0, 9)}…' : name,
                                filterType: _FolderFilterType.members,
                                memberIds: {item.id},
                              ));
                            });
                            newFolderCtrl.clear();
                            setSheetState(() {});
                          },
                          child: _LiquidGlassSurface(
                            isDark: isDark,
                            borderRadius: BorderRadius.circular(999),
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                            blurSigma: 14.0,
                            tintGradient: const LinearGradient(colors: [Color(0xC2925CFC), Color(0xC25CAEFE)]),
                            child: const Text('+ Add', style: TextStyle(color: Colors.white, fontSize: 12.0, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),

                    if (inCurFolder) ...[
                      const SizedBox(height: 9),
                      _SquishyTap(
                        onTap: () {
                          setState(() => curFolder.memberIds.remove(item.id));
                          Navigator.pop(ctx);
                        },
                        child: _LiquidGlassSurface(
                          isDark: isDark,
                          borderRadius: BorderRadius.circular(999),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          blurSigma: 16.0,
                          tintGradient: const LinearGradient(colors: [Color(0xC7FF4C6C), Color(0xBDFF2A52), Color(0xC7E2143E)]),
                          child: Center(
                            child: Text('Remove from "${curFolder.name}"', style: const TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => newFolderCtrl.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _resolveIsDark(context);
    final brightnessOverride = isDark ? Brightness.dark : Brightness.light;

    return _MochiThemeScope(
      appStyle: _appStyle,
      glassVariant: _glassVariant,
      springFeel: _springFeel,
      bgFloatMotion: _bgFloatMotion,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screenW = constraints.maxWidth;
          final screenH = constraints.maxHeight;
          final fullRect = Rect.fromLTWH(0, 0, screenW, screenH);
          final homeChild = RepaintBoundary(child: _buildHomeScaffold(context, isDark));
          final chatChild = RepaintBoundary(
            child: MochiChatScreen(
                              key: ValueKey('chat_${_activeContact.id}'),
                              brightnessOverride: brightnessOverride,
                              contactName: _activeContact.name,
                              avatarKey: _activeContact.avatarKey,
                              chatMode: _activeChatMode,
                              initialMessages: _defaultMsgsFor(_activeContact.id, _activeChatMode),
                              isLive: _activeChatMode == MochiChatMode.contact && _activeContact.id == 'partner',
                              liveInitial: List<live.ChatMessage>.unmodifiable(_liveMsgs),
                              liveStream: _liveCtl.stream,
                              cloudReady: _cloudReady,
                              onMessagesChanged: (list) => _chatHistory[_activeContact.id] = List<_ChatMessage>.from(list),
                              forwardTargets: [
                                ('__saved__', 'Saved Messages', 'saved'),
                                ..._contacts.map((c) => (c.id, c.name, c.avatarKey)),
                              ],
                              onForwardMessage: _handleForwardMessage,
                              initialPulse: _friendPulse,
                              autoReplyEnabled: false,
                              onBack: _closeChat,
                              onPulseChanged: (st) => setState(() => _friendPulse = st),
              onSaveToGallery: widget.onSaveToGallery,
            ),
          );
          return AnimatedBuilder(
            animation: _chatSlideSpring,
            builder: (context, _) {
              final p = _chatSlideSpring.value;
              final clamped = p.clamp(0.0, 1.0);
              final gp = p.clamp(0.0, 1.03);
              final originCenter = _chatOriginRect.center;
              final curW = math.max(_chatOriginRect.width, ui.lerpDouble(_chatOriginRect.width, screenW, gp)!);
              final curH = math.max(_chatOriginRect.height, ui.lerpDouble(_chatOriginRect.height, screenH, gp)!);
              final curCenter = Offset.lerp(originCenter, fullRect.center, clamped)!;
              final morphRect = Rect.fromCenter(center: curCenter, width: curW, height: curH);
              final startRad = _chatOriginIsSquircle ? 15.0 : math.min(_chatOriginRect.width, _chatOriginRect.height) * 0.5;
              final morphRadius = ui.lerpDouble(startRad, 0.0, clamped)!;
              final contentScale = (curW / math.max(1.0, screenW)).clamp(0.10, 1.03);
              return Stack(
                key: _rootStackKey,
                children: [
                  // 1. Unified Home Screen (Cached RepaintBoundary GPU Texture + Smooth Depth Scale)
                  TickerMode(
                    enabled: !(_chatOpen && clamped >= 0.995),
                    child: Offstage(
                      offstage: _chatOpen && clamped >= 0.995,
                      child: Transform.scale(
                        scale: 1.0 - 0.05 * clamped,
                        child: homeChild,
                      ),
                    ),
                  ),
                  if (clamped > 0.003 && clamped < 0.995)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: (clamped * 1.15).clamp(0.0, 1.0),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 16.0, sigmaY: 16.0),
                            child: const ColoredBox(color: Color(0x3D100A26)),
                          ),
                        ),
                      ),
                    ),
                  // 2. 120Hz Butter Container Shape-Transform from Tapped Profile Avatar!
                  if (clamped > 0.003 || _chatOpen)
                    Positioned.fromRect(
                      rect: morphRect,
                      child: IgnorePointer(
                        ignoring: !_chatOpen && clamped < 0.02,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(morphRadius),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Opacity(
                                opacity: (clamped * 3.6).clamp(0.0, 1.0),
                                child: OverflowBox(
                                  alignment: Alignment.center,
                                  minWidth: screenW,
                                  maxWidth: screenW,
                                  minHeight: screenH,
                                  maxHeight: screenH,
                                  child: Transform.scale(
                                    scale: contentScale,
                                    child: chatChild,
                                  ),
                                ),
                              ),
                              if (clamped > 0.02 && clamped < 0.98)
                                IgnorePointer(
                                  child: Opacity(
                                    opacity: (math.sin(clamped * math.pi) * 0.65).clamp(0.0, 1.0),
                                    child: BackdropFilter(
                                      filter: ui.ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
                                      child: ColoredBox(color: isDark ? const Color(0x22120C28) : const Color(0x16FFFFFF)),
                                    ),
                                  ),
                                ),
                              if (clamped < 0.24)
                                IgnorePointer(
                                  child: Opacity(
                                    opacity: math.pow((1.0 - clamped / 0.24).clamp(0.0, 1.0), 1.5).toDouble(),
                                    child: _ContactAvatar(avatarKey: _activeContact.avatarKey),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  // 3. V44 Custom Theme-Adaptive In-App Notification Banner (Liquid Glass / Soft Fluid / Mochi Theme)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 8,
                    left: 12,
                    right: 12,
                    child: IgnorePointer(
                      ignoring: !_notiVisible,
                      child: AnimatedSlide(
                        duration: Duration(milliseconds: _springFeel == MochiSpringFeel.extraSquishy ? 440 : 340),
                        curve: Curves.easeOutBack,
                        offset: _notiVisible ? Offset.zero : const Offset(0, -1.45),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 220),
                          opacity: _notiVisible ? 1.0 : 0.0,
                          child: _notiContact == null
                              ? const SizedBox.shrink()
                              : _MochiInAppNotificationBanner(
                                  contact: _notiContact!,
                                  body: _notiBody,
                                  isDark: isDark,
                                  expanded: _notiExpanded,
                                  replyCtrl: _notiReplyCtrl,
                                  onTapBanner: () {
                                    final c = _notiContact!;
                                    _dismissInAppNotification();
                                    _openChat(c);
                                  },
                                  onDismiss: _dismissInAppNotification,
                                  onToggleExpand: () {
                                    _notiTimer?.cancel();
                                    setState(() => _notiExpanded = !_notiExpanded);
                                  },
                                  onQuickReact: (mochiId) {
                                    if (_cloudReady) ChatRepository.instance.sendText(':$mochiId:');
                                    _dismissInAppNotification();
                                  },
                                  onQuickReply: (txt) {
                                    if (_cloudReady) ChatRepository.instance.sendText(txt);
                                    _notiReplyCtrl.clear();
                                    _dismissInAppNotification();
                                  },
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openProfileAvatarPicker(bool isDark) async {
    final isMochi = _appStyle == MochiAppThemeStyle.mochi;
    final picked = await showModalBottomSheet<int?>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x6B0E0A20),
      isScrollControlled: true,
      builder: (ctx) => _MochiProfileAvatarPickerSheet(
        isDark: isDark,
        isMochi: isMochi,
        initialIndex: _selectedUserAvatarIdx,
      ),
    );
    if (!mounted) return;
    if (picked == -1) {
      setState(() => _selectedUserAvatarIdx = null);
    } else if (picked != null && picked >= 0 && picked < _UserAvatarPackV35.count) {
      setState(() => _selectedUserAvatarIdx = picked);
    }
  }

  Widget _buildHomeScaffold(BuildContext context, bool isDark) {
    final isMochi = _appStyle == MochiAppThemeStyle.mochi;
    const tabTitles = ['Chats', 'Contacts', 'Discover', 'Settings'];
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: isMochi
          ? (isDark ? const Color(0xFF14121D) : const Color(0xFFF9F9FB))
          : (isDark ? const Color(0xFF07021A) : const Color(0xFF3E0790)),
      body: Stack(
        children: [
          // Dreamy Contacts Background (Flat Clean Lavender/Obsidian in Mochi Theme)
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: RepaintBoundary(
                key: ValueKey('cbg_${isDark}_$isMochi'),
                child: CustomPaint(
                  painter: _ContactsBgPainter(isDark: isDark, isMochi: isMochi),
                  size: Size.infinite,
                ),
              ),
            ),
          ),

          // Active Tab Content (Scrolls seamlessly behind Floating Top Header & Floating Bottom Nav!)
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              child: switch (_activeTab) {
                2 => _buildDiscoverPane(isDark, topPad),
                3 => _buildSettingsPane(isDark, topPad),
                _ => _buildContactsPane(isDark, topPad),
              },
            ),
          ),

          // Floating Frosted Top Header (Matches Chat UI Chrome!)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 13, sigmaY: 13),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isMochi
                          ? (isDark
                              ? const [Color(0xFF14121D), Color(0xFF14121D), Color(0xFF14121D)]
                              : const [Color(0xFFF9F9FB), Color(0xFFF9F9FB), Color(0xFFF9F9FB)])
                          : (isDark
                              ? const [Color(0x9E0A061C), Color(0x70120C2A), Color(0x42161030)]
                              : const [Color(0x705418BA), Color(0x47702ED4), Color(0x298A4EE8)]),
                    ),
                    border: Border(
                      bottom: BorderSide(
                        color: isMochi
                            ? (isDark ? const Color(0xFF2B263C) : const Color(0xFFEAE5F7))
                            : Colors.white.withOpacity(isDark ? 0.16 : 0.28),
                        width: 1.0,
                      ),
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 6, 16, 10),
                      child: Row(
                        children: [
                          Text(
                            tabTitles[_activeTab],
                            style: TextStyle(
                              color: isMochi
                                  ? (isDark ? const Color(0xFFF5F3FA) : const Color(0xFF1A1526))
                                  : Colors.white,
                              fontSize: 27,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const Spacer(),
                          if (_activeTab == 0 || _activeTab == 1) ...[
                            _SquishyTap(
                              onTap: () => _openSavedMessagesChat(originKey: _hdrSavedOrbKey, isSquircle: false),
                              child: _LiquidGlassOrb(
                                key: _hdrSavedOrbKey,
                                size: 36,
                                isDark: isDark,
                                accentTinted: true,
                                child: const Icon(Icons.bookmark_border_rounded, color: Colors.white, size: 18),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _SquishyTap(
                              onTap: _openPartnerSetup,
                              child: _LiquidGlassOrb(
                                size: 36,
                                isDark: isDark,
                                child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _SquishyTap(
                              onTap: () => setState(() {
                                _searchCtrl.clear();
                                _searchQuery = '';
                                _contactFilter = _HomeContactFilter.all;
                              }),
                              child: _LiquidGlassOrb(
                                size: 36,
                                isDark: isDark,
                                child: const Icon(Icons.more_horiz_rounded, color: Colors.white, size: 20),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Floating Draggable Liquid-Glass Bottom Navigation Bar (Chats · Contacts · Discover · Settings)
          Positioned(
            left: 14,
            right: 14,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _DraggableLiquidGlassSwitch(
                  isDark: isDark,
                  selectedIndex: _activeTab,
                  verticalNav: true,
                  height: 54.0,
                  items: const [
                    ('Chats', Icons.chat_bubble_outline_rounded),
                    ('Contacts', Icons.people_outline_rounded),
                    ('Discover', Icons.explore_outlined),
                    ('Settings', Icons.settings_outlined),
                  ],
                  onChanged: (idx) => setState(() => _activeTab = idx),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactsPane(bool isDark, double topPad) {
    final items = _visibleContacts;
    return ListView(
      key: const ValueKey('pane_contacts'),
      padding: EdgeInsets.fromLTRB(14, topPad + 66, 14, 98),
      physics: const BouncingScrollPhysics(),
      children: [
        // Search Bar
        _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(999),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
          blurSigma: 14.0,
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 20, color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF5C36A3)),
              const SizedBox(width: 9),
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: TextStyle(color: isDark ? Colors.white : const Color(0xFF181030), fontSize: 14.5),
                  decoration: InputDecoration(
                    hintText: 'Search chats or contacts...',
                    hintStyle: TextStyle(color: isDark ? Colors.white60 : const Color(0xB8412472)),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              if (_searchQuery.isNotEmpty)
                GestureDetector(
                  onTap: () => setState(() {
                    _searchCtrl.clear();
                    _searchQuery = '';
                  }),
                  child: Icon(Icons.close_rounded, size: 18, color: isDark ? Colors.white70 : const Color(0xFF5C36A3)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 11),

        // V32 Live Synced Chat Folders Filter Switch on Chats Tab (and Directory Filter on Contacts Tab)
        if (_activeTab == 0)
          Builder(
            builder: (context) {
              final activeIdx = math.max(0, _chatFolders.indexWhere((f) => f.id == _activeFolderId));
              final folderItems = _chatFolders.map<(String, IconData?)>((f) {
                final unread = _chatsForFolder(f).fold<int>(0, (acc, c) => acc + c.unread);
                final lbl = (!f.pinned && unread > 0) ? '${f.shortName} ($unread)' : f.shortName;
                final ico = f.filterType == _FolderFilterType.online ? Icons.circle : null;
                return (lbl, ico);
              }).toList();
              final switchWidget = _DraggableLiquidGlassSwitch(
                isDark: isDark,
                selectedIndex: activeIdx.clamp(0, math.max(0, folderItems.length - 1)),
                height: 36.0,
                items: folderItems,
                onChanged: (idx) {
                  if (idx >= 0 && idx < _chatFolders.length) {
                    setState(() => _activeFolderId = _chatFolders[idx].id);
                  }
                },
              );
              if (folderItems.length > 4) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: SizedBox(width: folderItems.length * 88.0, child: switchWidget),
                );
              }
              return switchWidget;
            },
          )
        else
          _DraggableLiquidGlassSwitch(
            isDark: isDark,
            selectedIndex: _contactFilter.index,
            height: 36.0,
            items: const [
              ('All', null),
              ('Online', Icons.circle),
              ('Groups', null),
              ('Calls', null),
            ],
            onChanged: (idx) => setState(() => _contactFilter = _HomeContactFilter.values[idx]),
          ),
        const SizedBox(height: 10),

        // Contact Rows
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Column(
              children: [
                Text(
                  _searchQuery.trim().isNotEmpty
                      ? 'No matches for “$_searchQuery” ✨'
                      : (_partner == null ? 'No chats yet ✨\nAdd your partner to start chatting' : 'No chats in this folder yet ✨'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF5034AC), fontSize: 14),
                ),
                if (_partner == null && _searchQuery.trim().isEmpty) ...[
                  const SizedBox(height: 12),
                  _SquishyTap(
                    onTap: _openPartnerSetup,
                    child: _LiquidGlassSurface(
                      isDark: isDark,
                      borderRadius: BorderRadius.circular(999),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      blurSigma: 14.0,
                      tintGradient: const LinearGradient(colors: [Color(0xC2925CFC), Color(0xC25CAEFE)]),
                      child: const Text('+ Add partner', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ] else if (_activeTab == 0 && _searchQuery.trim().isEmpty) ...[
                  const SizedBox(height: 10),
                  _SquishyTap(
                    onTap: () => setState(() => _activeTab = 3),
                    child: _LiquidGlassSurface(
                      isDark: isDark,
                      borderRadius: BorderRadius.circular(999),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      blurSigma: 14.0,
                      tintGradient: const LinearGradient(colors: [Color(0xC2925CFC), Color(0xC25CAEFE)]),
                      child: const Text('+ Manage Folder Chats', style: TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          ...items.map((item) {
            final effPulse = item.pulse;
            final isPinned = _activeTab == 0 && _pinnedChatIds.contains(item.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _SquishyTap(
                onTap: () => _openChat(item, originKey: _avatarKeyFor(item.id)),
                onLongPress: () => _showChatRowActionsSheet(item, isDark),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(_appStyle == MochiAppThemeStyle.mochi ? 20 : 24),
                    color: _appStyle == MochiAppThemeStyle.mochi
                        ? (isDark ? const Color(0xFF1C1A28) : Colors.white)
                        : Colors.white.withOpacity(isDark ? (isPinned ? 0.08 : 0.04) : (isPinned ? 0.28 : 0.16)),
                    border: _appStyle == MochiAppThemeStyle.mochi
                        ? Border.all(color: isDark ? const Color(0xFF272438) : const Color(0xFFEFEBF8), width: 1.0)
                        : (isPinned
                            ? Border.all(color: Colors.white.withOpacity(isDark ? 0.14 : 0.42), width: 1.0)
                            : null),
                  ),
                  child: Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          _appStyle == MochiAppThemeStyle.mochi
                              ? Container(
                                  key: _avatarKeyFor(item.id),
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white.withOpacity(isDark ? 0.24 : 0.60), width: 1.5),
                                  ),
                                  child: ClipOval(child: _ContactAvatar(avatarKey: item.avatarKey)),
                                )
                              : SizedBox(
                                  key: _avatarKeyFor(item.id),
                                  width: 54,
                                  height: 54,
                                  child: _LiquidGlassSurface(
                                    isDark: isDark,
                                    borderRadius: BorderRadius.circular(999),
                                    padding: const EdgeInsets.all(3.2),
                                    blurSigma: 18.0,
                                    tintOpacity: isDark ? 0.14 : 0.22,
                                    child: ClipOval(child: _ContactAvatar(avatarKey: item.avatarKey)),
                                  ),
                                ),
                          if (effPulse != null)
                            Positioned(
                              right: effPulse == MochiFriendPulseState.lowBattery ? -4 : -1,
                              bottom: -1,
                              child: _ConnectionBatteryPulseBadge(state: effPulse, isDark: isDark),
                            ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isDark ? Colors.white : const Color(0xFF140D28),
                                fontSize: 15.6,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isDark ? Colors.white70 : const Color(0xC438265C),
                                fontSize: 13.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(item.time, style: TextStyle(color: isDark ? Colors.white60 : const Color(0xB838265C), fontSize: 12)),
                          const SizedBox(height: 5),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isPinned)
                                Container(
                                  width: 20,
                                  height: 20,
                                  margin: EdgeInsets.only(right: item.unread > 0 ? 5 : 0),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isDark ? const Color(0x38A87CFF) : const Color(0x2E925CFC),
                                  ),
                                  child: Icon(Icons.push_pin_rounded, size: 11.5, color: isDark ? const Color(0xFFDFCEFF) : const Color(0xFF5424DA)),
                                ),
                              if (item.unread > 0)
                                Container(
                                  constraints: const BoxConstraints(minWidth: 21),
                                  height: 21,
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    gradient: const LinearGradient(colors: [Color(0xFF9862FD), Color(0xFF6E36F5)]),
                                  ),
                                  child: Center(
                                    child: Text('${item.unread}', style: const TextStyle(color: Colors.white, fontSize: 11.4, fontWeight: FontWeight.w700)),
                                  ),
                                )
                              else if (!isPinned)
                                const SizedBox(height: 21),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildDiscoverPane(bool isDark, double topPad) {
    final isMochi = _appStyle == MochiAppThemeStyle.mochi;

    Widget iconBadge({
      Key? badgeKey,
      required Widget icon,
      required Color gradA,
      required Color gradB,
      required Color mochiBg,
      required Color mochiFg,
      double size = 44,
    }) {
      if (isMochi) {
        return Container(
          key: badgeKey,
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            color: isDark ? mochiBg.withOpacity(0.24) : mochiBg,
            border: Border.all(
              color: isDark ? const Color(0xFF342E48) : const Color(0x246F4CC3),
              width: 1.0,
            ),
          ),
          child: Center(child: IconTheme(data: IconThemeData(color: isDark ? const Color(0xFFCFBCF3) : mochiFg, size: 21), child: icon)),
        );
      }
      return SizedBox(
        key: badgeKey,
        width: size,
        height: size,
        child: _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(15),
          blurSigma: 20.0,
          tintGradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [gradA, gradB],
          ),
          child: Center(child: IconTheme(data: const IconThemeData(color: Colors.white, size: 21), child: icon)),
        ),
      );
    }

    Widget card({
      Key? badgeKey,
      required Widget icon,
      required String title,
      required String sub,
      required String tag,
      required Color gradA,
      required Color gradB,
      required Color mochiBg,
      required Color mochiFg,
      required VoidCallback onTap,
    }) {
      return _SquishyTap(
        onTap: onTap,
        child: _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  iconBadge(badgeKey: badgeKey, icon: icon, gradA: gradA, gradB: gradB, mochiBg: mochiBg, mochiFg: mochiFg),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: isMochi
                          ? (isDark ? const Color(0xFF272236) : const Color(0xFFF0ECFD))
                          : Colors.white.withOpacity(isDark ? 0.08 : 0.34),
                      border: Border.all(
                        color: isMochi
                            ? (isDark ? const Color(0xFF352F4A) : const Color(0xFFE3DCF8))
                            : Colors.white.withOpacity(isDark ? 0.14 : 0.45),
                      ),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        color: isDark ? const Color(0xFFD8CCFA) : const Color(0xFF6A47BD),
                        fontSize: 10.0,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(title, style: TextStyle(color: isDark ? Colors.white : const Color(0xFF140D28), fontSize: 14.6, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
              const SizedBox(height: 3),
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: isDark ? Colors.white70 : const Color(0xC238265C), fontSize: 11.6, height: 1.32)),
            ],
          ),
        ),
      );
    }

    return ListView(
      key: const ValueKey('pane_discover'),
      padding: EdgeInsets.fromLTRB(14, topPad + 66, 14, 98),
      physics: const BouncingScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text('MOCHI EXPERIENCES', style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF5034AC), fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.7)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 11),
          child: _SquishyTap(
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => _MochiWatchTogetherModal(isDark: isDark),
            ),
            child: _LiquidGlassSurface(
              isDark: isDark,
              borderRadius: BorderRadius.circular(26),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  iconBadge(
                    size: 48,
                    icon: const Icon(Icons.play_arrow_rounded, size: 25),
                    gradA: const Color(0xC7985CFE),
                    gradB: const Color(0xBD38BDF8),
                    mochiBg: const Color(0xFFEDE8FA),
                    mochiFg: const Color(0xFF6A47BD),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Watch Together', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF140D28), fontSize: 15.0, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text('Co-watch movies or screen share with live voice', style: TextStyle(color: isDark ? Colors.white70 : const Color(0xC238265C), fontSize: 11.8)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: const Color(0x2834D399),
                      border: Border.all(color: const Color(0x4834D399)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 6.5, height: 6.5, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF34D399))),
                        const SizedBox(width: 5),
                        Text('Live', style: TextStyle(color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF059669), fontSize: 11.0, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          crossAxisSpacing: 11,
          mainAxisSpacing: 11,
          childAspectRatio: 1.08,
          children: [
            card(
              badgeKey: _discDownloaderKey,
              icon: const Icon(Icons.download_rounded),
              title: 'Downloader',
              sub: 'FB, TikTok, IG, YT, Threads & Pin',
              tag: '6 Apps',
              gradA: const Color(0xC7607EFE),
              gradB: const Color(0xBD38C6FC),
              mochiBg: const Color(0xFFE6F2FE),
              mochiFg: const Color(0xFF2E72D8),
              onTap: () => _openDownloaderChat(originKey: _discDownloaderKey, isSquircle: true),
            ),
            card(
              badgeKey: _discSavedKey,
              icon: const Icon(Icons.bookmark_rounded),
              title: 'Saved Messages',
              sub: 'Private notes, links & media vault',
              tag: 'Vault',
              gradA: const Color(0xC7A466FE),
              gradB: const Color(0xC2725CFE),
              mochiBg: const Color(0xFFEFEAFD),
              mochiFg: const Color(0xFF6F4CC3),
              onTap: () => _openSavedMessagesChat(originKey: _discSavedKey, isSquircle: true),
            ),
            card(
              icon: _ShelfBinIcon(size: 19, color: isMochi ? (isDark ? const Color(0xFFF5A3CF) : const Color(0xFFC2458A)) : Colors.white),
              badgeKey: _discShelfKey,
              title: 'Shared Shelf',
              sub: 'Saved bubbles, photos & files',
              tag: 'Pinned',
              gradA: const Color(0xC7B262FE),
              gradB: const Color(0xB8F472B6),
              mochiBg: const Color(0xFFFCEBF4),
              mochiFg: const Color(0xFFC2458A),
              onTap: () => _openPartnerChat(originKey: _discShelfKey, isSquircle: true),
            ),
            card(
              badgeKey: _discAudioKey,
              icon: const Icon(Icons.headphones_rounded),
              title: 'Audio Island',
              sub: 'Flowing aurora mini player',
              tag: 'Hi-Res',
              gradA: const Color(0xC72ECEBC),
              gradB: const Color(0xC24A94FE),
              mochiBg: const Color(0xFFE4F8F4),
              mochiFg: const Color(0xFF168F7E),
              onTap: () => _openPartnerChat(originKey: _discAudioKey, isSquircle: true),
            ),
            card(
              icon: const Icon(Icons.contrast_rounded),
              title: 'Dual Themes',
              sub: 'Glass & Mochi theme studio',
              tag: 'Studio',
              gradA: const Color(0xC79262FE),
              gradB: const Color(0xB8FB92C4),
              mochiBg: const Color(0xFFF2ECFE),
              mochiFg: const Color(0xFF7C4CD6),
              onTap: () => setState(() => _activeTab = 3),
            ),
            card(
              badgeKey: _discPackKey,
              icon: const Icon(Icons.auto_awesome_rounded),
              title: 'Mochi Pack',
              sub: '25 animated jelly stickers',
              tag: '25 Pack',
              gradA: const Color(0xC2F472B6),
              gradB: const Color(0xC79A66FE),
              mochiBg: const Color(0xFFFDECF2),
              mochiFg: const Color(0xFFD14A82),
              onTap: () => _openPartnerChat(originKey: _discPackKey, isSquircle: true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSettingsPane(bool isDark, double topPad) {
    final titleCol = isDark ? Colors.white : const Color(0xFF140D28);
    final subCol = isDark ? Colors.white70 : const Color(0xC238265C);
    final secCol = isDark ? Colors.white70 : const Color(0xFF5034AC);

    // ignore: unused_local_variable
    final themeName = _appStyle == MochiAppThemeStyle.mochi ? 'Mochi Theme' : 'Glass Theme';
    // ignore: unused_local_variable
    final modeName = switch (_colorMode) {
      MochiColorModePref.light => 'Light',
      MochiColorModePref.dark => 'Dark',
      MochiColorModePref.auto => 'Auto',
    };
    // ignore: unused_local_variable
    final feelName = _springFeel == MochiSpringFeel.extraSquishy ? 'Extra Squishy' : 'Silky Mochi';

    Widget themePreviewCard({
      required MochiAppThemeStyle style,
      required String name,
      required String desc,
      required bool active,
    }) {
      final isMochiCard = style == MochiAppThemeStyle.mochi;
      return Expanded(
        child: _SquishyTap(
          onTap: () => setState(() => _appStyle = style),
          child: _LiquidGlassSurface(
            isDark: isDark,
            borderRadius: BorderRadius.circular(22),
            padding: const EdgeInsets.all(11),
            blurSigma: 20.0,
            tintOpacity: isDark ? 0.56 : 0.42,
            tintGradient: active
                ? LinearGradient(
                    colors: isDark
                        ? const [Color(0x9E8A4CF8), Color(0x946672FC), Color(0x9938BDF8)]
                        : const [Color(0xB8925CFC), Color(0xAD7486FE), Color(0xB85CAEFE)],
                  )
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 62,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isMochiCard
                          ? const [Color(0xFF6916C8), Color(0xFFD686FC), Color(0xFFE7F2FE)]
                          : const [Color(0xFF4B14A8), Color(0xFF895AF6), Color(0xFF5EB5FE)],
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: 72,
                          height: 15,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: Colors.white.withOpacity(isMochiCard ? 0.84 : 0.34),
                            border: Border.all(color: Colors.white.withOpacity(isMochiCard ? 0.98 : 0.65), width: 1.0),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          width: 64,
                          height: 15,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              colors: isMochiCard
                                  ? const [Color(0xFF9862FD), Color(0xFF7EB8FE)]
                                  : const [Color(0xB8925CFC), Color(0xB85CAEFE)],
                            ),
                            border: Border.all(color: Colors.white.withOpacity(0.55), width: 1.0),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(name, style: TextStyle(color: active ? Colors.white : titleCol, fontSize: 13.6, fontWeight: FontWeight.w700)),
                    Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: active ? const LinearGradient(colors: [Color(0xFF9F64FD), Color(0xFF58B8FE)]) : null,
                        border: active ? null : Border.all(color: const Color(0x739470E8), width: 1.6),
                      ),
                      child: active ? const Icon(Icons.check_rounded, size: 12, color: Colors.white) : null,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(desc, style: TextStyle(color: active ? Colors.white.withOpacity(0.88) : subCol, fontSize: 11.0, height: 1.3)),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      key: const ValueKey('pane_settings'),
      padding: EdgeInsets.fromLTRB(14, topPad + 66, 14, 98),
      physics: const BouncingScrollPhysics(),
      children: [
        // V34 Settings Profile Hero (Liquid-Glass Ring like Phone Call + Glass Camera Orb, Red-Marked Pills & Accounts Card Removed!)
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 16),
          child: Column(
            children: [
              _SquishyTap(
                onTap: () => _openProfileAvatarPicker(isDark),
                child: SizedBox(
                  width: 92,
                  height: 92,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _LiquidGlassSurface(
                        isDark: isDark,
                        borderRadius: BorderRadius.circular(999),
                        padding: const EdgeInsets.all(6),
                        blurSigma: 20.0,
                        tintOpacity: isDark ? 0.16 : 0.24,
                        child: ClipOval(
                          child: _selectedUserAvatarIdx != null
                              ? Image.memory(
                                  _UserAvatarPackV35.bytesAt(_selectedUserAvatarIdx!),
                                  fit: BoxFit.cover,
                                  width: 80,
                                  height: 80,
                                )
                              : const _ContactAvatar(avatarKey: 'mochi_friend'),
                        ),
                      ),
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: _SquishyTap(
                          onTap: () => _openProfileAvatarPicker(isDark),
                          child: _LiquidGlassSurface(
                            isDark: isDark,
                            borderRadius: BorderRadius.circular(999),
                            blurSigma: 16.0,
                            tintGradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0x75A472FF), Color(0x6B58B2FE)],
                            ),
                            child: const SizedBox(
                              width: 31,
                              height: 31,
                              child: Center(child: Icon(Icons.camera_alt_outlined, color: Colors.white, size: 15)),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text('Zen', style: TextStyle(color: titleCol, fontSize: 20.0, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
              const SizedBox(height: 2),
              Text('@zen_mochi · Online', style: TextStyle(color: subCol, fontSize: 12.6, fontWeight: FontWeight.w500)),
            ],
          ),
        ),

        _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              for (final (title, sub, c1, c2, ico) in const [
                ('Account', 'Number, Username, Bio', Color(0xFF54A8FE), Color(0xFF3E76FC), Icons.person_outline_rounded),
                ('Chat Settings', 'Glass & Mochi Theme, Night Mode, Animations', Color(0xFFA866FE), Color(0xFF7244FA), Icons.chat_bubble_outline_rounded),
                ('Privacy & Security', 'Last Seen, Passkeys, Secret Vault', Color(0xFF3AE0A4), Color(0xFF14B286), Icons.lock_outline_rounded),
                ('Notifications', 'Sounds, Calls, Badges', Color(0xFFFF5680), Color(0xFFE82A5C), Icons.notifications_none_rounded),
                ('Data and Storage', 'Media download settings, 1080P default', Color(0xFF767EFF), Color(0xFF524AF4), Icons.pie_chart_outline_rounded),
                ('Chat Folders', 'Sort chats into folders', Color(0xFF38C6FC), Color(0xFF2C8CF6), Icons.folder_outlined),
                ('Devices', 'Hybrid SMS & Cloud Bridge · Pairing', Color(0xFF30D4DA), Color(0xFF2098CE), Icons.devices_rounded),
              ])
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  leading: SizedBox(
                    width: 38,
                    height: 38,
                    child: _LiquidGlassSurface(
                      isDark: isDark,
                      borderRadius: BorderRadius.circular(13),
                      blurSigma: 12.0,
                      tintGradient: LinearGradient(colors: [c1.withOpacity(0.52), c2.withOpacity(0.44)]),
                      child: Center(child: Icon(ico, color: Colors.white, size: 19)),
                    ),
                  ),
                  title: Text(title, style: TextStyle(color: titleCol, fontSize: 14.4, fontWeight: FontWeight.w600)),
                  subtitle: Text(sub, style: TextStyle(color: subCol, fontSize: 11.6)),
                  trailing: Icon(Icons.chevron_right_rounded, color: subCol, size: 19),
                  onTap: () {
                    if (title == 'Account' || title == 'Devices') {
                      _openPartnerSetup();
                    }
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 1. APP THEME (Glass Theme vs Mochi Theme)
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 6),
          child: Text('APP THEME', style: TextStyle(color: secCol, fontSize: 11.4, fontWeight: FontWeight.w800, letterSpacing: 0.72)),
        ),
        _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  themePreviewCard(
                    style: MochiAppThemeStyle.glass,
                    name: 'Glass Theme',
                    desc: 'Liquid Glass & Soft Fluid designs',
                    active: _appStyle == MochiAppThemeStyle.glass,
                  ),
                  const SizedBox(width: 10),
                  themePreviewCard(
                    style: MochiAppThemeStyle.mochi,
                    name: 'Mochi Theme',
                    desc: 'Clean pastel pillow & jelly physics',
                    active: _appStyle == MochiAppThemeStyle.mochi,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Glass Optical Design', style: TextStyle(color: titleCol, fontSize: 12.2, fontWeight: FontWeight.w700)),
                  Text(
                    _glassVariant == MochiGlassVariant.softFluid ? 'Soft Fluid' : 'Liquid Glass',
                    style: TextStyle(color: secCol, fontSize: 11.2, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _DraggableLiquidGlassSwitch(
                isDark: isDark,
                selectedIndex: _glassVariant == MochiGlassVariant.softFluid ? 1 : 0,
                height: 38,
                items: const [
                  ('Liquid Glass', Icons.blur_on_rounded),
                  ('Soft Fluid', Icons.water_drop_outlined),
                ],
                onChanged: (idx) => setState(() {
                  _appStyle = MochiAppThemeStyle.glass;
                  _glassVariant = idx == 1 ? MochiGlassVariant.softFluid : MochiGlassVariant.classic;
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. APPEARANCE (Light / Dark / Auto)
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 6),
          child: Text('APPEARANCE', style: TextStyle(color: secCol, fontSize: 11.4, fontWeight: FontWeight.w800, letterSpacing: 0.72)),
        ),
        _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Light / Dark Mode', style: TextStyle(color: titleCol, fontSize: 14.2, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('Switch Light, Dark or System Auto', style: TextStyle(color: subCol, fontSize: 11.8)),
              const SizedBox(height: 10),
              _DraggableLiquidGlassSwitch(
                isDark: isDark,
                selectedIndex: _colorMode.index,
                height: 36.0,
                items: const [
                  ('Light', Icons.light_mode_outlined),
                  ('Dark', Icons.dark_mode_outlined),
                  ('Auto', Icons.auto_awesome_outlined),
                ],
                onChanged: (idx) => setState(() => _colorMode = MochiColorModePref.values[idx]),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. ANIMATION PHYSICS (Silky Mochi vs Extra Squishy)
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 6),
          child: Text('ANIMATION PHYSICS', style: TextStyle(color: secCol, fontSize: 11.4, fontWeight: FontWeight.w800, letterSpacing: 0.72)),
        ),
        _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Mochi Spring Feel', style: TextStyle(color: titleCol, fontSize: 14.2, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text('Silky velvet glide or Extra Squishy jelly', style: TextStyle(color: subCol, fontSize: 11.8)),
                      ],
                    ),
                  ),
                  _SquishyTap(
                    onTap: () {},
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: const LinearGradient(colors: [Color(0xFF9F64FD), Color(0xFF58B8FE)]),
                      ),
                      child: const Text('Test 🍡', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _DraggableLiquidGlassSwitch(
                isDark: isDark,
                selectedIndex: _springFeel.index,
                height: 36.0,
                items: const [
                  ('Silky Mochi', null),
                  ('Extra Squishy', null),
                ],
                onChanged: (idx) => setState(() => _springFeel = MochiSpringFeel.values[idx]),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. MOTION & PRESENCE
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 6),
          child: Text('MOTION & PRESENCE', style: TextStyle(color: secCol, fontSize: 11.4, fontWeight: FontWeight.w800, letterSpacing: 0.72)),
        ),
        _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Background Float Motion', style: TextStyle(color: titleCol, fontSize: 14.0, fontWeight: FontWeight.w600)),
                      Text('Gentle floating mochis & sparkles', style: TextStyle(color: subCol, fontSize: 11.6)),
                    ],
                  ),
                  Switch.adaptive(
                    value: _bgFloatMotion,
                    activeColor: const Color(0xFF8B5CF6),
                    onChanged: (v) => setState(() => _bgFloatMotion = v),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. V31 BUBBLE TYPOGRAPHY & SHAPE (Fixed Sliders, No Color Theme Palette)
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 6),
          child: Text('BUBBLE TYPOGRAPHY & SHAPE', style: TextStyle(color: secCol, fontSize: 11.4, fontWeight: FontWeight.w800, letterSpacing: 0.72)),
        ),
        _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: _LiquidGlassSurface(
                  isDark: isDark,
                  borderRadius: BorderRadius.circular(18),
                  padding: const EdgeInsets.fromLTRB(11, 10, 11, 6),
                  blurSigma: 18.0,
                  tintOpacity: isDark ? 0.56 : 0.40,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('TEXT SIZE', style: TextStyle(color: secCol, fontSize: 10.2, fontWeight: FontWeight.w800)),
                          Text('${_chatTextSize.round()}px', style: TextStyle(color: titleCol, fontSize: 11.5, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 6,
                          activeTrackColor: const Color(0xCC8E5CFC),
                          inactiveTrackColor: Colors.white.withOpacity(isDark ? 0.14 : 0.36),
                          thumbColor: Colors.white,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        ),
                        child: Slider(
                          value: _chatTextSize,
                          min: 12,
                          max: 20,
                          onChanged: (v) => setState(() => _chatTextSize = v),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _LiquidGlassSurface(
                  isDark: isDark,
                  borderRadius: BorderRadius.circular(18),
                  padding: const EdgeInsets.fromLTRB(11, 10, 11, 6),
                  blurSigma: 18.0,
                  tintOpacity: isDark ? 0.56 : 0.40,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('CORNERS', style: TextStyle(color: secCol, fontSize: 10.2, fontWeight: FontWeight.w800)),
                          Text('${_chatCorners.round()}px', style: TextStyle(color: titleCol, fontSize: 11.5, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 6,
                          activeTrackColor: const Color(0xCC5CAEFE),
                          inactiveTrackColor: Colors.white.withOpacity(isDark ? 0.14 : 0.36),
                          thumbColor: Colors.white,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        ),
                        child: Slider(
                          value: _chatCorners,
                          min: 12,
                          max: 30,
                          onChanged: (v) => setState(() => _chatCorners = v),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 6. V32 LIVE SYNCED CHAT FOLDERS STUDIO (Directly Drives Chats Screen Filter Switch!)
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 6),
          child: Text('CHAT FOLDERS (SYNCED WITH CHATS)', style: TextStyle(color: secCol, fontSize: 11.4, fontWeight: FontWeight.w800, letterSpacing: 0.72)),
        ),
        _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: _LiquidGlassSurface(
                      isDark: isDark,
                      borderRadius: BorderRadius.circular(15),
                      blurSigma: 14.0,
                      tintGradient: const LinearGradient(colors: [Color(0x88925CFC), Color(0x885CAEFE)]),
                      child: const Center(child: Icon(Icons.folder_copy_outlined, color: Colors.white, size: 22)),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Organize Your Chats', style: TextStyle(color: titleCol, fontSize: 14.2, fontWeight: FontWeight.w700)),
                        Text('Folders created here appear live on your Chats filter switch.', style: TextStyle(color: subCol, fontSize: 11.4)),
                      ],
                    ),
                  ),
                ],
              ),
              if (_recUnreadAvailable) ...[
                const SizedBox(height: 10),
                _LiquidGlassSurface(
                  isDark: isDark,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  blurSigma: 18.0,
                  tintOpacity: isDark ? 0.56 : 0.42,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Unread', style: TextStyle(color: titleCol, fontSize: 13.6, fontWeight: FontWeight.w700)),
                            Text('Recommended · New messages from all chats', style: TextStyle(color: subCol, fontSize: 11.2)),
                          ],
                        ),
                      ),
                      _SquishyTap(
                        onTap: () => setState(() {
                          _recUnreadAvailable = false;
                          _chatFolders.add(_ChatFolder(id: 'cf_unread_${DateTime.now().millisecondsSinceEpoch}', name: 'Unread', filterType: _FolderFilterType.unread));
                        }),
                        child: _LiquidGlassSurface(
                          isDark: isDark,
                          borderRadius: BorderRadius.circular(999),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          blurSigma: 14.0,
                          tintGradient: const LinearGradient(colors: [Color(0xC2925CFC), Color(0xC25CAEFE)]),
                          child: const Text('Add', style: TextStyle(color: Colors.white, fontSize: 12.0, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_recOnlineAvailable) ...[
                const SizedBox(height: 7),
                _LiquidGlassSurface(
                  isDark: isDark,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  blurSigma: 18.0,
                  tintOpacity: isDark ? 0.56 : 0.42,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Online', style: TextStyle(color: titleCol, fontSize: 13.6, fontWeight: FontWeight.w700)),
                            Text('Recommended · Friends currently online', style: TextStyle(color: subCol, fontSize: 11.2)),
                          ],
                        ),
                      ),
                      _SquishyTap(
                        onTap: () => setState(() {
                          _recOnlineAvailable = false;
                          _chatFolders.add(_ChatFolder(id: 'cf_online_${DateTime.now().millisecondsSinceEpoch}', name: 'Online', filterType: _FolderFilterType.online));
                        }),
                        child: _LiquidGlassSurface(
                          isDark: isDark,
                          borderRadius: BorderRadius.circular(999),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          blurSigma: 14.0,
                          tintGradient: const LinearGradient(colors: [Color(0xC2925CFC), Color(0xC25CAEFE)]),
                          child: const Text('Add', style: TextStyle(color: Colors.white, fontSize: 12.0, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              for (int i = 0; i < _chatFolders.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: GestureDetector(
                    onTap: _chatFolders[i].filterType == _FolderFilterType.members
                        ? () => setState(() => _editingFolderId = _editingFolderId == _chatFolders[i].id ? null : _chatFolders[i].id)
                        : null,
                    child: _LiquidGlassSurface(
                      isDark: isDark,
                      borderRadius: BorderRadius.circular(20),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                      blurSigma: 18.0,
                      tintOpacity: isDark ? 0.56 : 0.42,
                      tintGradient: _chatFolders[i].pinned
                          ? LinearGradient(
                              colors: isDark
                                  ? const [Color(0x948A4CF8), Color(0x886672FC), Color(0x8F38BDF8)]
                                  : const [Color(0xB3925CFC), Color(0xA87486FE), Color(0xB35CAEFE)],
                            )
                          : null,
                      child: Row(
                        children: [
                          GestureDetector(
                            onTap: i > 1
                                ? () => setState(() {
                                      final moved = _chatFolders.removeAt(i);
                                      _chatFolders.insert(i - 1, moved);
                                    })
                                : null,
                            child: Icon(Icons.drag_handle_rounded, size: 18, color: _chatFolders[i].pinned ? Colors.white70 : subCol),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_chatFolders[i].name, style: TextStyle(color: _chatFolders[i].pinned ? Colors.white : titleCol, fontSize: 13.6, fontWeight: FontWeight.w700)),
                                Text(_folderSubText(_chatFolders[i]), style: TextStyle(color: _chatFolders[i].pinned ? Colors.white70 : subCol, fontSize: 11.2)),
                              ],
                            ),
                          ),
                          if (_chatFolders[i].pinned)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: Colors.white.withOpacity(0.22)),
                              child: const Text('Default', style: TextStyle(color: Colors.white, fontSize: 10.6, fontWeight: FontWeight.w700)),
                            )
                          else
                            GestureDetector(
                              onTap: () => setState(() {
                                final removed = _chatFolders.removeAt(i);
                                if (_editingFolderId == removed.id) _editingFolderId = null;
                                if (_activeFolderId == removed.id) _activeFolderId = 'cf_all';
                                if (removed.filterType == _FolderFilterType.unread) _recUnreadAvailable = true;
                                if (removed.filterType == _FolderFilterType.online) _recOnlineAvailable = true;
                              }),
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x33FF4C6C)),
                                child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFFFF6B8B)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_editingFolderId == _chatFolders[i].id && _chatFolders[i].filterType == _FolderFilterType.members)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _allFolderPool.map((c) {
                        final picked = _chatFolders[i].memberIds.contains(c.id);
                        return GestureDetector(
                          onTap: () => setState(() {
                            if (picked) {
                              _chatFolders[i].memberIds.remove(c.id);
                            } else {
                              _chatFolders[i].memberIds.add(c.id);
                            }
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: picked ? const LinearGradient(colors: [Color(0xC7925CFC), Color(0xC75CAEFE)]) : null,
                              color: picked ? null : Colors.white.withOpacity(isDark ? 0.10 : 0.44),
                            ),
                            child: Text(
                              '${picked ? '✓ ' : ''}${c.name}',
                              style: TextStyle(color: picked ? Colors.white : titleCol, fontSize: 11.4, fontWeight: FontWeight.w600),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
              if (_folderComposerOpen) ...[
                const SizedBox(height: 2),
                _LiquidGlassSurface(
                  isDark: isDark,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.all(10),
                  blurSigma: 16.0,
                  tintOpacity: isDark ? 0.50 : 0.34,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _newFolderCtrl,
                              style: TextStyle(color: titleCol, fontSize: 13.5, fontWeight: FontWeight.w600),
                              decoration: InputDecoration(
                                hintText: 'Folder name (e.g. Gaming)...',
                                hintStyle: TextStyle(color: subCol, fontSize: 12.6),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              ),
                            ),
                          ),
                          _SquishyTap(
                            onTap: () {
                              final name = _newFolderCtrl.text.trim();
                              if (name.isEmpty) return;
                              final newId = 'cf_${DateTime.now().millisecondsSinceEpoch}';
                              setState(() {
                                _chatFolders.add(_ChatFolder(
                                  id: newId,
                                  name: name,
                                  shortName: name.length > 10 ? '${name.substring(0, 9)}…' : name,
                                  filterType: _FolderFilterType.members,
                                  memberIds: Set<String>.from(_newFolderPickedIds),
                                ));
                                _activeFolderId = newId;
                                _newFolderCtrl.clear();
                                _folderComposerOpen = false;
                              });
                            },
                            child: _LiquidGlassSurface(
                              isDark: isDark,
                              borderRadius: BorderRadius.circular(999),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              blurSigma: 14.0,
                              tintGradient: const LinearGradient(colors: [Color(0xC7925CFC), Color(0xC75CAEFE)]),
                              child: const Text('Save', style: TextStyle(color: Colors.white, fontSize: 12.0, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _allFolderPool.map((c) {
                          final picked = _newFolderPickedIds.contains(c.id);
                          return GestureDetector(
                            onTap: () => setState(() {
                              if (picked) {
                                _newFolderPickedIds.remove(c.id);
                              } else {
                                _newFolderPickedIds.add(c.id);
                              }
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: picked ? const LinearGradient(colors: [Color(0xC7925CFC), Color(0xC75CAEFE)]) : null,
                                color: picked ? null : Colors.white.withOpacity(isDark ? 0.10 : 0.44),
                              ),
                              child: Text(
                                '${picked ? '✓ ' : ''}${c.name}',
                                style: TextStyle(color: picked ? Colors.white : titleCol, fontSize: 11.4, fontWeight: FontWeight.w600),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 2),
              _SquishyTap(
                onTap: () => setState(() => _folderComposerOpen = !_folderComposerOpen),
                child: _LiquidGlassSurface(
                  isDark: isDark,
                  borderRadius: BorderRadius.circular(999),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  blurSigma: 18.0,
                  tintGradient: const LinearGradient(colors: [Color(0xBD925CFC), Color(0xB37486FE), Color(0xBD5CAEFE)]),
                  child: Center(
                    child: Text(_folderComposerOpen ? 'Close Composer' : '+ Create New Folder', style: const TextStyle(color: Colors.white, fontSize: 12.6, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 7. V31 DISK & NETWORK USAGE (Consistent Chat Liquid-Glass Gauges + Ruby-Glass Reset)
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 6),
          child: Text('DATA & STORAGE', style: TextStyle(color: secCol, fontSize: 11.4, fontWeight: FontWeight.w800, letterSpacing: 0.72)),
        ),
        Row(
          children: [
            Expanded(
              child: _LiquidGlassSurface(
                isDark: isDark,
                borderRadius: BorderRadius.circular(22),
                padding: const EdgeInsets.all(11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Storage Usage', style: TextStyle(color: subCol, fontSize: 11.0)),
                    const SizedBox(height: 3),
                    Text(_storageCleared ? '0.12 GB' : '2.58 GB', style: TextStyle(color: titleCol, fontSize: 17.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 7),
                    _LiquidGlassSurface(
                      isDark: isDark,
                      borderRadius: BorderRadius.circular(999),
                      padding: const EdgeInsets.all(2),
                      blurSigma: 12.0,
                      tintOpacity: isDark ? 0.58 : 0.34,
                      child: FractionallySizedBox(
                        widthFactor: _storageCleared ? 0.12 : 0.64,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(colors: [Color(0xDB925CFC), Color(0xE05CAEFE)]),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _SquishyTap(
                      onTap: () => setState(() => _storageCleared = !_storageCleared),
                      child: _LiquidGlassSurface(
                        isDark: isDark,
                        borderRadius: BorderRadius.circular(999),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        blurSigma: 14.0,
                        tintGradient: const LinearGradient(colors: [Color(0xBD925CFC), Color(0xBD5CAEFE)]),
                        child: Center(child: Text(_storageCleared ? 'Cache Cleared ✓' : 'Clear Cache', style: const TextStyle(color: Colors.white, fontSize: 11.2, fontWeight: FontWeight.w700))),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _LiquidGlassSurface(
                isDark: isDark,
                borderRadius: BorderRadius.circular(22),
                padding: const EdgeInsets.all(11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Data Usage', style: TextStyle(color: subCol, fontSize: 11.0)),
                    const SizedBox(height: 3),
                    Text('387.83 GB', style: TextStyle(color: titleCol, fontSize: 17.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 7),
                    _LiquidGlassSurface(
                      isDark: isDark,
                      borderRadius: BorderRadius.circular(999),
                      padding: const EdgeInsets.all(2),
                      blurSigma: 12.0,
                      tintOpacity: isDark ? 0.58 : 0.34,
                      child: FractionallySizedBox(
                        widthFactor: 0.84,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(colors: [Color(0xDB2ED49C), Color(0xE038BDF8)]),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Text('Wi-Fi & Cellular', style: TextStyle(color: subCol, fontSize: 11.2)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        _SquishyTap(
          onTap: () {},
          child: _LiquidGlassSurface(
            isDark: isDark,
            borderRadius: BorderRadius.circular(999),
            padding: const EdgeInsets.symmetric(vertical: 10),
            blurSigma: 18.0,
            tintGradient: const LinearGradient(colors: [Color(0xC7FF4C6C), Color(0xBDFF2A52), Color(0xC7E2143E)]),
            child: const Center(
              child: Text('Reset Auto-Download Settings', style: TextStyle(color: Colors.white, fontSize: 12.4, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Full Mochi Chat Screen v34 (Glass & Mochi Dual Themes + Built-in Downloader Chat + Saved Messages + Forward).
class MochiChatScreen extends StatefulWidget {
  final Brightness? brightnessOverride;
  final String contactName;
  final String? avatarKey;
  final MochiChatMode chatMode;
  final List<_ChatMessage>? initialMessages;
  final ValueChanged<List<_ChatMessage>>? onMessagesChanged;
  final List<(String id, String name, String avatarKey)> forwardTargets;
  final void Function(String targetId, _ChatMessage msg)? onForwardMessage;
  final MochiFriendPulseState initialPulse;
  final bool autoReplyEnabled;
  final bool isLive;
  final bool cloudReady;
  final List<live.ChatMessage> liveInitial;
  final Stream<List<live.ChatMessage>>? liveStream;
  final VoidCallback? onBack;
  final ValueChanged<MochiFriendPulseState>? onPulseChanged;
  /// Optional hook to persist photos/videos to device gallery (e.g. via `gal` or `image_gallery_saver`).
  final Future<void> Function(String fileName, bool isVideo)? onSaveToGallery;

  const MochiChatScreen({
    super.key,
    this.brightnessOverride,
    this.contactName = 'Partner',
    this.avatarKey,
    this.chatMode = MochiChatMode.contact,
    this.initialMessages,
    this.onMessagesChanged,
    this.forwardTargets = const [],
    this.onForwardMessage,
    this.initialPulse = MochiFriendPulseState.online,
    this.autoReplyEnabled = false,
    this.isLive = false,
    this.cloudReady = true,
    this.liveInitial = const [],
    this.liveStream,
    this.onBack,
    this.onPulseChanged,
    this.onSaveToGallery,
  });

  @override
  State<MochiChatScreen> createState() => _MochiChatScreenState();
}

enum _MsgKind { text, sticker, photo, video, file, voice, dlFormat, dlResult }
enum _DrawerMode { none, emoji, attach }
enum _AttachFilter { all, photos, videos, files }

// ignore: unused_element
const List<_ChatMessage> _kInitialFriendMessages = [
  _ChatMessage(id: '1', isMe: false, kind: _MsgKind.text, text: 'Hey! :happy:', time: '9:41 PM'),
  _ChatMessage(id: '2', isMe: true, kind: _MsgKind.text, text: 'Hello! :starry:', time: '9:41 PM'),
  _ChatMessage(
    id: '2b',
    isMe: false,
    kind: _MsgKind.photo,
    fileName: 'IMG_20261208_214126.jpg',
    fileSize: '2.8 MB',
    thumbColorA: Color(0xFF7B48E8),
    thumbColorB: Color(0xFFF3B8E8),
    time: '9:42 PM',
    isSpoiler: true,
  ),
  _ChatMessage(
    id: '3',
    isMe: true,
    kind: _MsgKind.video,
    fileName: 'Never Gonna Give You Up.mp4',
    fileSize: '15.8 MB',
    duration: '00:15',
    thumbColorA: Color(0xFF3B25A8),
    thumbColorB: Color(0xFFF072C8),
    time: '9:42 PM',
  ),
  _ChatMessage(
    id: '3m',
    isMe: false,
    kind: _MsgKind.file,
    fileName: 'IU - Love wins all.mp3',
    fileSize: '3.7 MB',
    duration: '03:49',
    time: '9:42 PM',
  ),
  _ChatMessage(
    id: '4',
    isMe: true,
    kind: _MsgKind.file,
    fileName: 'Project_Files.zip',
    fileSize: '24.7 MB',
    time: '9:43 PM',
  ),
  _ChatMessage(id: '5', isMe: false, kind: _MsgKind.text, text: 'Tap the Spoiler card to reveal, or tap the Mini Player above to expand! :hug_blue:', time: '9:43 PM'),
];

class _ChatMessage {
  final String id;
  final bool isMe;
  final _MsgKind kind;
  final String text;
  final List<String> mochiIds;
  final String fileName;
  final String fileSize;
  final String duration;
  final Color thumbColorA;
  final Color thumbColorB;
  final String time;
  final bool animateIn;
  final bool isSpoiler;
  final String platform;
  final String quality;
  final double totalMb;
  final bool isAudioDownload;
  final bool downloadDone;
  final String? forwardedFrom;

  const _ChatMessage({
    required this.id,
    required this.isMe,
    required this.kind,
    this.text = '',
    this.mochiIds = const [],
    this.fileName = '',
    this.fileSize = '',
    this.duration = '',
    this.thumbColorA = const Color(0xFF4C1D95),
    this.thumbColorB = const Color(0xFFF472B6),
    required this.time,
    this.animateIn = false,
    this.isSpoiler = false,
    this.platform = 'YouTube',
    this.quality = '1080P',
    this.totalMb = 17.2,
    this.isAudioDownload = false,
    this.downloadDone = false,
    this.forwardedFrom,
  });
}

class _AudioTrackItem {
  final String id;
  final String displayTitle;
  final String title;
  final String artist;
  final String size;
  final String duration;
  final double durationSec;
  final Color artColorA;
  final Color artColorB;
  final bool isVoice;

  const _AudioTrackItem({
    required this.id,
    required this.displayTitle,
    required this.title,
    required this.artist,
    required this.size,
    required this.duration,
    required this.durationSec,
    this.artColorA = const Color(0xFF3B25A8),
    this.artColorB = const Color(0xFFF072C8),
    this.isVoice = false,
  });
}

const _AudioTrackItem _kNoAudio = _AudioTrackItem(id: 'none', displayTitle: '', title: '', artist: '', size: '', duration: '00:00', durationSec: 1);

// ignore: unused_element
const List<_AudioTrackItem> _kDefaultDownloadedAudios = [
  _AudioTrackItem(id: 'tr_iu', displayTitle: 'IU – Love wins all', title: 'Love wins all', artist: 'IU', size: '3.7 MB', duration: '03:49', durationSec: 229, artColorA: Color(0xFF3B25A8), artColorB: Color(0xFFF072C8)),
  _AudioTrackItem(id: 'tr_nj', displayTitle: 'NewJeans – Super Shy', title: 'Super Shy', artist: 'NewJeans', size: '3.5 MB', duration: '02:34', durationSec: 154, artColorA: Color(0xFF8FD3FE), artColorB: Color(0xFFFBCFE8)),
  _AudioTrackItem(id: 'tr_tate', displayTitle: 'Tate McRae – greedy', title: 'greedy', artist: 'Tate McRae', size: '4.1 MB', duration: '02:50', durationSec: 170, artColorA: Color(0xFF4C1D95), artColorB: Color(0xFFA855F7)),
  _AudioTrackItem(id: 'tr_billie', displayTitle: 'Billie Eilish – ocean eyes', title: 'ocean eyes', artist: 'Billie Eilish', size: '3.8 MB', duration: '03:20', durationSec: 200, artColorA: Color(0xFF38BDF8), artColorB: Color(0xFF818CF8)),
  _AudioTrackItem(id: 'tr_ive', displayTitle: 'IVE – After LIKE', title: 'After LIKE', artist: 'IVE', size: '3.6 MB', duration: '02:59', durationSec: 179, artColorA: Color(0xFF312E81), artColorB: Color(0xFFFF8FA3)),
];

class _MochiEmojiDef {
  final String id;
  final String label;
  final Color topColor;
  final Color leftColor;
  final Color rightColor;
  final String expression;
  final List<String> cats;

  const _MochiEmojiDef(
    this.id,
    this.label,
    this.topColor,
    this.leftColor,
    this.rightColor,
    this.expression,
    this.cats,
  );
}

const List<_MochiEmojiDef> _kMochiEmojis = [
  _MochiEmojiDef('happy', 'Happy', Color(0xFFFFFFFF), Color(0xFF70C8FF), Color(0xFFC69BFF), 'happy', ['all', 'cute', 'fav']),
  _MochiEmojiDef('xd', 'Hehe', Color(0xFFFFF8FF), Color(0xFFB192FF), Color(0xFFFF9AD8), 'xd', ['all', 'cute', 'react']),
  _MochiEmojiDef('hug_blue', 'Love', Color(0xFFFFFFFF), Color(0xFF8BD2FF), Color(0xFFD69EFF), 'heart', ['all', 'cute', 'fav']),
  _MochiEmojiDef('starry', 'Starry', Color(0xFFFFFFFF), Color(0xFF7CEFD4), Color(0xFFFFAFCC), 'starry', ['all', 'cute', 'fav']),
  _MochiEmojiDef('sleepy', 'Sleepy', Color(0xFFEEF4FF), Color(0xFF6AB4FF), Color(0xFFC388FF), 'sleepy', ['all', 'react']),
  _MochiEmojiDef('blush', 'Blush', Color(0xFFFFF7FA), Color(0xFFFF78BA), Color(0xFFFFB79E), 'blush', ['all', 'cute', 'fav']),
  _MochiEmojiDef('cry', 'Crying', Color(0xFFFFFFFF), Color(0xFF70C8FF), Color(0xFFC8A4FF), 'cry', ['all', 'react']),
  _MochiEmojiDef('angry', 'Angry', Color(0xFFFFF7F6), Color(0xFFFF86B8), Color(0xFFFFBF75), 'angry', ['all', 'react']),
  _MochiEmojiDef('shock', 'Shocked', Color(0xFFFFFFFF), Color(0xFF70C2FF), Color(0xFFECA0FF), 'shock', ['all', 'react']),
  _MochiEmojiDef('question', 'Huh?', Color(0xFFFFFFFF), Color(0xFF8AEFD8), Color(0xFFA4B2FF), 'question', ['all', 'react']),
  _MochiEmojiDef('cool', 'Cool', Color(0xFFFFFFFF), Color(0xFF9C9EFF), Color(0xFFFF9AD8), 'cool', ['all', 'cute', 'react']),
  _MochiEmojiDef('crown', 'Royal', Color(0xFFFFFFFF), Color(0xFF70C2FF), Color(0xFFDF9EFF), 'crown', ['all', 'cute', 'fav']),
  _MochiEmojiDef('peek_shelf', 'Peek', Color(0xFFFFFFFF), Color(0xFFB4DAFF), Color(0xFFDCE4FF), 'peek', ['all', 'cute']),
  _MochiEmojiDef('sprout', 'Zen', Color(0xFFFFFFEE), Color(0xFF82F2C6), Color(0xFFFFD775), 'sprout', ['all', 'cute']),
  _MochiEmojiDef('cheer', 'Cheer', Color(0xFFFFFFFF), Color(0xFFA49CFF), Color(0xFFFF9AD6), 'cheer', ['all', 'react', 'fav']),
  _MochiEmojiDef('wink_star', 'Wink', Color(0xFFFFFFFF), Color(0xFF70C4FF), Color(0xFFC89EFF), 'wink', ['all', 'cute', 'fav']),
  _MochiEmojiDef('party', 'Party', Color(0xFFFFFDF2), Color(0xFFFFACD6), Color(0xFF8CF2CE), 'party', ['all', 'cute', 'react']),
  _MochiEmojiDef('shy', 'Shy', Color(0xFFFFF9F2), Color(0xFFFFB8D0), Color(0xFFFFD4A6), 'shy', ['all', 'cute']),
  _MochiEmojiDef('heart_msg', 'Sweet', Color(0xFFFFFFFF), Color(0xFF7CEAD8), Color(0xFFA0C4FF), 'heart_msg', ['all', 'cute', 'fav']),
  _MochiEmojiDef('hug_peach', 'Warm', Color(0xFFFFF9F6), Color(0xFFFFA2C8), Color(0xFFFFD29E), 'heart', ['all', 'cute', 'fav']),
  _MochiEmojiDef('melted', 'Tired', Color(0xFFF5F2FF), Color(0xFFB4A6FF), Color(0xFFD8B4FE), 'sleepy', ['all', 'react']),
  _MochiEmojiDef('sick', 'Fever', Color(0xFFFFFFFF), Color(0xFF98C8FF), Color(0xFFDFC2FF), 'sick', ['all', 'react']),
  _MochiEmojiDef('leaf_calm', 'Calm', Color(0xFFFFFFFF), Color(0xFF7CEFD4), Color(0xFFFFB6E0), 'sprout', ['all', 'cute']),
  _MochiEmojiDef('dizzy', 'Dizzy', Color(0xFFFFFFFF), Color(0xFF78C2FF), Color(0xFFD59EFF), 'xd', ['all', 'react']),
  _MochiEmojiDef('peek_right', 'Psst', Color(0xFFFFFFF0), Color(0xFFFFE580), Color(0xFFFFF2B2), 'peek', ['all', 'cute']),
];

final Map<String, _MochiEmojiDef> _kMochiMap = {
  for (final m in _kMochiEmojis) m.id: m,
};

class _SampleMedia {
  final bool isVideo;
  final String name;
  final String size;
  final String dur;
  final Color c1;
  final Color c2;
  const _SampleMedia(this.isVideo, this.name, this.size, this.dur, this.c1, this.c2);
}

const List<_SampleMedia> _kGalleryMedia = [
  _SampleMedia(true, 'Never Gonna Give You Up.mp4', '15.8 MB', '00:15', Color(0xFF3B25A8), Color(0xFFF072C8)),
  _SampleMedia(false, 'Afternoon_Sunlight.jpg', '2.4 MB', '', Color(0xFF6B4226), Color(0xFFFFDFB0)),
  _SampleMedia(false, 'Mochi_Contacts_UI.png', '1.1 MB', '', Color(0xFF6B21D4), Color(0xFFC8E6FE)),
  _SampleMedia(true, 'Mochi_Chat_Demo.mp4', '6.2 MB', '00:12', Color(0xFF8B5CF6), Color(0xFFCFE8FE)),
  _SampleMedia(true, 'Garden_Walk_Clip.mp4', '9.4 MB', '00:08', Color(0xFF1E5631), Color(0xFFD62828)),
  _SampleMedia(false, 'Autumn_Lookbook.jpg', '1.6 MB', '', Color(0xFF6F513B), Color(0xFFE8DEC8)),
  _SampleMedia(false, 'Mochi_Friend_Art.png', '2.1 MB', '', Color(0xFFEBDDFB), Color(0xFFD4DCFE)),
  _SampleMedia(true, 'Twilight_Skyline.mp4', '12.4 MB', '00:15', Color(0xFF312E81), Color(0xFFFF8FA3)),
  _SampleMedia(false, 'Pastel_Aura_Wall.png', '512 KB', '', Color(0xFF8FD3FE), Color(0xFFFBCFE8)),
];

const List<(String, String)> _kSampleFiles = [
  ('Project_Files.zip', '24.7 MB'),
  ('Mochi_Design_Spec.pdf', '4.2 MB'),
  ('Client_Proposal.docx', '1.8 MB'),
  ('Hero_Banner_Final.psd', '68.4 MB'),
  ('Logo_Vector_Pack.ai', '12.1 MB'),
  ('IU - Love wins all.mp3', '3.7 MB'),
  ('Voiceover_Master.mp3', '6.4 MB'),
  ('Studio_Budget_2026.xlsx', '890 KB'),
];

class _MochiChatScreenState extends State<MochiChatScreen>
    with TickerProviderStateMixin {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  late final AnimationController _sendBtnCtrl;
  late final AnimationController _recCancelCtrl;
  _DrawerMode _drawer = _DrawerMode.none;
  _DrawerMode _lastDrawer = _DrawerMode.emoji;
  late final AnimationController _drawerHeightSpring;
  static const _kDrawerSpringDesc = SpringDescription(mass: 1.0, stiffness: 265.0, damping: 25.5);
  _AttachFilter _attachFilter = _AttachFilter.all;
  int _emojiTab = 0;
  String _emojiCat = 'all';
  bool _stickerMode = false;
  int _bottomPack = 0;
  bool _isTyping = false;
  Brightness? _localOverride;

  // V17: Mic <-> Send Morph + Voice Recording + Fluid Cancel + Fluid Delete + Gallery Toast
  bool _hasInputText = false;
  bool _isRecording = false;
  bool _isRecLocked = false;
  DateTime? _recLockedAt;
  bool _isRecCancelling = false;
  double _recDragDx = 0.0;
  double _recCancelOriginDx = 0.0;
  int _recElapsedMs = 0;
  Timer? _recTimer;

  bool _selectMode = false;
  final Set<String> _selectedIds = {};
  final Set<String> _deletingIds = {};
  _ChatMessage? _replyTarget;

  String? _galleryToastText;
  String _galleryToastSub = 'Stored in Mochi Gallery';
  int _galleryToastSeq = 0;
  Timer? _galleryToastTimer;

  // V20: Spoiler Media State + Attachment Spoiler Toggle & Multi-Select
  final Set<String> _revealedSpoilerIds = {};
  bool _attachSpoilerMode = false;
  final List<int> _selectedMediaIndices = [];

  // V23: Unified Single-Surface 120Hz Squishy Spring Audio Morph (Pill <-> Floating Card)
  late final AnimationController _audioMorphSpring;
  late final AnimationController _audioVisSpring;
  late final AnimationController _audioSquishSpring;
  static const _kAudioMorphDesc = SpringDescription(mass: 1.0, stiffness: 235.0, damping: 18.5);
  static const _kAudioVisDesc   = SpringDescription(mass: 1.0, stiffness: 260.0, damping: 20.5);
  static const _kAudioSquishDesc = SpringDescription(mass: 1.0, stiffness: 285.0, damping: 14.5);
  final List<_AudioTrackItem> _downloadedAudios = <_AudioTrackItem>[];
  bool _miniPlayerVisible = false;
  bool _audioSheetExpanded = false;
  bool _audioPlaying = false;
  late _AudioTrackItem _activeAudio = _downloadedAudios.isNotEmpty ? _downloadedAudios.first : _kNoAudio;
  double _audioElapsedSec = 42.0;
  Timer? _audioTickTimer;

  // V25: Connection & Battery Pulse (Online Green Dot <-> Weak Signal Red Dot <-> Low Battery Pill)
  MochiFriendPulseState _friendPulse = MochiFriendPulseState.online;

  // V26: Clean Shared Shelf (Badge-Free Floating Glass Circle <-> Dynamic-Island Squishy Shelf Card)
  late final AnimationController _shelfMorphSpring;
  late final AnimationController _shelfSquishSpring;
  bool _shelfExpanded = false;
  int _shelfFilterIdx = 0; // 0: All, 1: Text, 2: Media, 3: Files
  final List<String> _shelfSavedMsgIds = <String>[];

  // V29/V35 Live Voice & Video Call State + Smooth Icon Shape-Transform Morph
  bool _callActive = false;
  bool _callMinimized = false;
  bool _callIsVideo = false;
  bool _callOverlayMounted = false;
  late final AnimationController _callMorphSpring;
  static const _kCallMorphDesc = SpringDescription(mass: 1.0, stiffness: 345.0, damping: 34.0);
  // V36 Chat Bubble Mochi Reactions State (msgId -> {emojiId: count}) + User's own reacted emojiIds
  final Map<String, Map<String, int>> _msgReactions = {};
  final Map<String, Set<String>> _myReactions = {};
  static const List<String> _kQuickMochiReacts = ['hug_blue', 'xd', 'starry', 'blush', 'shock', 'cry'];

  void _toggleMsgReaction(String msgId, String emojiId) {
    setState(() {
      final counts = _msgReactions.putIfAbsent(msgId, () => <String, int>{});
      final mine = _myReactions.putIfAbsent(msgId, () => <String>{});
      if (mine.contains(emojiId)) {
        mine.remove(emojiId);
        final next = (counts[emojiId] ?? 1) - 1;
        if (next <= 0) {
          counts.remove(emojiId);
        } else {
          counts[emojiId] = next;
        }
      } else {
        mine.add(emojiId);
        counts[emojiId] = (counts[emojiId] ?? 0) + 1;
      }
    });
  }
  final GlobalKey _chatStackKey = GlobalKey();
  final GlobalKey _voiceBtnKey = GlobalKey();
  final GlobalKey _videoBtnKey = GlobalKey();
  Rect _callOriginRect = const Rect.fromLTWH(290, 48, 36, 36);

  void _captureCallOrigin(bool isVideo) {
    final stackBox = _chatStackKey.currentContext?.findRenderObject() as RenderBox?;
    final btnBox = (isVideo ? _videoBtnKey : _voiceBtnKey).currentContext?.findRenderObject() as RenderBox?;
    if (stackBox != null && btnBox != null && btnBox.hasSize) {
      final topLeft = btnBox.localToGlobal(Offset.zero, ancestor: stackBox);
      _callOriginRect = Rect.fromLTWH(topLeft.dx, topLeft.dy, btnBox.size.width, btnBox.size.height);
    }
  }
  bool _callMuted = false;
  bool _callSpeaker = true;
  MochiAudioRoute _callAudioRoute = MochiAudioRoute.speaker;
  bool _callCamOff = false;
  bool _callFlipped = false;
  int _callSeconds = 0;
  String _callStatusText = 'Calling...';
  Timer? _callTicker;
  Timer? _callRingT1;
  Timer? _callRingT2;

  void _startCall({required bool isVideo}) {
    if (widget.chatMode != MochiChatMode.contact) return;
    if (_isLive) {
      _addNotice('Voice and video calls are not available yet.');
      return;
    }
    _callTicker?.cancel();
    _callRingT1?.cancel();
    _callRingT2?.cancel();
    _captureCallOrigin(isVideo);
    setState(() {
      _callActive = true;
      _callMinimized = false;
      _callOverlayMounted = true;
      _callIsVideo = isVideo;
      _callMuted = false;
      _callSpeaker = true;
      _callCamOff = false;
      _callFlipped = false;
      _callSeconds = 0;
      _callStatusText = 'Calling...';
    });
    _callMorphSpring.value = 0.0;
    _callMorphSpring.animateWith(SpringSimulation(_kCallMorphDesc, 0.0, 1.0, 1.4));
    _callRingT1 = Timer(const Duration(milliseconds: 750), () {
      if (!mounted || !_callActive) return;
      setState(() => _callStatusText = 'Ringing...');
    });
    _callRingT2 = Timer(const Duration(milliseconds: 1850), () {
      if (!mounted || !_callActive) return;
      setState(() {
        _callSeconds = 1;
        _callStatusText = _fmtCallTime(_callSeconds);
      });
      _callTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_callActive) return;
        setState(() {
          _callSeconds++;
          _callStatusText = _fmtCallTime(_callSeconds);
        });
      });
    });
  }

  String _fmtCallTime(int sec) => '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

  void _endCall() {
    _callTicker?.cancel();
    _callRingT1?.cancel();
    _callRingT2?.cancel();
    final wasMinimized = _callMinimized;
    _captureCallOrigin(_callIsVideo);
    setState(() {
      _callActive = false;
      _callMinimized = false;
    });
    if (!wasMinimized && _callOverlayMounted) {
      _callMorphSpring
          .animateWith(SpringSimulation(_kCallMorphDesc, _callMorphSpring.value, 0.0, -1.5))
          .whenComplete(() {
        if (mounted && !_callActive) {
          setState(() => _callOverlayMounted = false);
        }
      });
    } else {
      _callMorphSpring.value = 0.0;
      setState(() => _callOverlayMounted = false);
    }
  }

  void _cycleAudioRoute() {
    const all = MochiAudioRoute.values;
    final next = all[(_callAudioRoute.index + 1) % all.length];
    setState(() {
      _callAudioRoute = next;
      _callSpeaker = next == MochiAudioRoute.speaker;
    });
  }

  void _showAudioRoutePickerSheet(bool isDark) {
    _showMochiAudioRouteSheet(
      context: context,
      isDark: isDark,
      current: _callAudioRoute,
      onSelected: (route) => setState(() {
        _callAudioRoute = route;
        _callSpeaker = route == MochiAudioRoute.speaker;
      }),
    );
  }

  // ── Live chat state ──
  StreamSubscription<List<live.ChatMessage>>? _liveSub;
  final Set<String> _knownLiveIds = <String>{};
  final List<_ChatMessage> _notices = <_ChatMessage>[];
  Set<String> _hiddenIds = <String>{};
  bool get _isLive => widget.isLive && widget.chatMode == MochiChatMode.contact;

  void _applyLive(List<live.ChatMessage> list, {bool initial = false}) {
    final me = ProfileStore.profile.myPhone;
    final before = _messages.length;
    final next = <_ChatMessage>[];
    for (final m in list) {
      if (_hiddenIds.contains(m.id)) continue;
      next.add(_uiFromLive(m, me, animate: !initial && !_knownLiveIds.contains(m.id)));
      _knownLiveIds.add(m.id);
    }
    next.addAll(_notices);
    void apply() {
      _messages
        ..clear()
        ..addAll(next);
    }

    if (initial) {
      apply();
      return;
    }
    if (!mounted) return;
    setState(apply);
    if (next.length > before) _scrollToBottom();
  }

  void _addNotice(String text) {
    if (!mounted) return;
    final n = _ChatMessage(
      id: 'notice_${DateTime.now().microsecondsSinceEpoch}',
      isMe: false,
      kind: _MsgKind.text,
      text: '⚠️ $text',
      time: _formatNow(),
      animateIn: true,
    );
    setState(() {
      _notices.add(n);
      _messages.add(n);
    });
    _scrollToBottom();
  }

  Future<void> _sendLive(String raw) async {
    var body = raw;
    final rt = _replyTarget;
    if (rt != null && rt.kind == _MsgKind.text && rt.text.trim().isNotEmpty) {
      final t = rt.text.replaceAll('\n', ' ').trim();
      body = '↪ ${t.length > 40 ? '${t.substring(0, 40)}…' : t}\n$raw';
    }
    setState(() {
      _inputCtrl.clear();
      _replyTarget = null;
    });
    _scrollToBottom();
    if (!widget.cloudReady) {
      _addNotice('Cloud is not configured yet, so this message could not be sent. Add the Firebase config and rebuild.');
      return;
    }
    try {
      final r = await ChatRepository.instance.sendText(body);
      if (!r.ok) _addNotice(r.error ?? 'Message could not be sent.');
    } catch (_) {
      _addNotice('Message could not be sent. Check your connection and try again.');
    }
  }

  late final List<_ChatMessage> _messages = widget.initialMessages != null
      ? List<_ChatMessage>.from(widget.initialMessages!)
      : <_ChatMessage>[];

  @override
  void initState() {
    super.initState();
    _localOverride = widget.brightnessOverride;
    _friendPulse = widget.initialPulse;
    _sendBtnCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
    _drawerHeightSpring = AnimationController.unbounded(vsync: this, value: 0.0);
    _recCancelCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 880));
    _audioMorphSpring = AnimationController.unbounded(vsync: this, value: 0.0);
    _audioVisSpring = AnimationController.unbounded(vsync: this, value: _miniPlayerVisible ? 1.0 : 0.0);
    _audioSquishSpring = AnimationController.unbounded(vsync: this, value: 0.0);
    _shelfMorphSpring = AnimationController.unbounded(vsync: this, value: 0.0);
    _shelfSquishSpring = AnimationController.unbounded(vsync: this, value: 0.0);
    _callMorphSpring = AnimationController.unbounded(vsync: this, value: 0.0);
    _inputCtrl.addListener(_onInputChanged);
    _LiquidGlassShaderHost.ensureLoaded();
    if (_isLive) {
      try {
        _hiddenIds = (ProfileStore.prefs.getStringList('hidden_ids') ?? <String>[]).toSet();
      } catch (_) {
        _hiddenIds = <String>{};
      }
      _applyLive(widget.liveInitial, initial: true);
      _liveSub = widget.liveStream?.listen((l) => _applyLive(l));
      void jump() {
        if (mounted && _scrollCtrl.hasClients) _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }

      WidgetsBinding.instance.addPostFrameCallback((_) => jump());
      Future.delayed(const Duration(milliseconds: 180), jump);
    }
  }

  @override
  void didUpdateWidget(covariant MochiChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brightnessOverride != widget.brightnessOverride) {
      _localOverride = widget.brightnessOverride;
    }
    if (oldWidget.initialPulse != widget.initialPulse) {
      _friendPulse = widget.initialPulse;
    }
  }

  void _onInputChanged() {
    final has = _inputCtrl.text.trim().isNotEmpty;
    if (has != _hasInputText) setState(() => _hasInputText = has);
  }

  @override
  void dispose() {
    _liveSub?.cancel();
    _recTimer?.cancel();
    _galleryToastTimer?.cancel();
    _audioTickTimer?.cancel();
    _callTicker?.cancel();
    _callRingT1?.cancel();
    _callRingT2?.cancel();
    _audioMorphSpring.dispose();
    _audioVisSpring.dispose();
    _audioSquishSpring.dispose();
    _shelfMorphSpring.dispose();
    _shelfSquishSpring.dispose();
    _callMorphSpring.dispose();
    _inputCtrl.removeListener(_onInputChanged);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _drawerHeightSpring.dispose();
    _sendBtnCtrl.dispose();
    _recCancelCtrl.dispose();
    super.dispose();
  }

  String _formatRecDuration(int ms) {
    final sec = ms ~/ 1000;
    final m = sec ~/ 60;
    final s = (sec % 60).toString().padLeft(2, '0');
    final d = (ms % 1000) ~/ 100;
    return '$m:$s,$d';
  }

  void _startVoiceRecording() {
    if (_isRecording || _isRecCancelling) return;
    FocusScope.of(context).unfocus();
    if (_drawer != _DrawerMode.none) _drawerHeightSpring.animateWith(SpringSimulation(_kDrawerSpringDesc, _drawerHeightSpring.value, 0.0, 0.0));
    setState(() {
      _drawer = _DrawerMode.none;
      _isRecording = true;
      _isRecLocked = false;
      _recDragDx = 0.0;
      _recElapsedMs = 0;
    });
    _recTimer?.cancel();
    _recTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || !_isRecording) return;
      setState(() => _recElapsedMs += 100);
    });
  }

  void _finishVoiceRecording() {
    if (!_isRecording) return;
    _recTimer?.cancel();
    final ms = _recElapsedMs;
    setState(() {
      _isRecording = false;
      _isRecLocked = false;
      _recDragDx = 0.0;
    });
    if (ms < 350) return;
    if (_isLive) {
      _addNotice('Voice notes are not available yet.');
      return;
    }
    final sec = math.max(1, (ms / 1000).round());
    final dur = '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';
    _sendBtnCtrl.forward(from: 0);
    setState(() {
      _messages.add(_ChatMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        isMe: true,
        kind: _MsgKind.voice,
        duration: dur,
        time: _formatNow(),
        animateIn: true,
      ));
    });
    _scrollToBottom();
    _triggerAutoReply('Aww love hearing your voice note~ :hug_blue:');
  }

  /// V19 Audio-Button → Button-Purple Liquid Cancel (Exact Dragged Button Origin!)
  void _cancelVoiceRecording() {
    if (!_isRecording || _isRecCancelling) return;
    _recTimer?.cancel();
    final originDx = _isRecLocked ? 0.0 : _recDragDx;
    setState(() {
      _isRecording = false;
      _isRecLocked = false;
      _isRecCancelling = true;
      _recCancelOriginDx = originDx;
      _recDragDx = 0.0;
    });
    _recCancelCtrl.forward(from: 0).then((_) {
      if (mounted) setState(() => _isRecCancelling = false);
    });
  }

  /// Smooth Fluid Liquid-Dissolve Message Delete (NO Particles!)
  void _fluidDeleteMessages(Iterable<String> ids) {
    final targetIds = ids.toList();
    if (targetIds.isEmpty) return;
    setState(() {
      _selectMode = false;
      _selectedIds.clear();
      _deletingIds.addAll(targetIds);
    });
    Future.delayed(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      if (_isLive) {
        _hiddenIds.addAll(targetIds);
        _notices.removeWhere((m) => targetIds.contains(m.id));
        try {
          ProfileStore.prefs.setStringList('hidden_ids', _hiddenIds.toList());
        } catch (_) {}
      }
      setState(() {
        _messages.removeWhere((m) => targetIds.contains(m.id));
        _deletingIds.removeAll(targetIds);
      });
    });
  }

  Future<void> _saveToGallery(_ChatMessage msg) async {
    final isVid = msg.kind == _MsgKind.video;
    if (widget.onSaveToGallery != null) {
      await widget.onSaveToGallery!(msg.fileName, isVid);
    }
    if (!mounted) return;
    setState(() {
      _galleryToastSeq++;
      _galleryToastText = isVid ? 'Video saved to gallery' : 'Photo saved to gallery';
      _galleryToastSub = '${msg.fileName} · Saved ✓';
    });
    _galleryToastTimer?.cancel();
    _galleryToastTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _galleryToastText = null);
    });
  }

  String _msgPreviewLabel(_ChatMessage msg) {
    return switch (msg.kind) {
      _MsgKind.photo => 'Photo · ${msg.fileName}',
      _MsgKind.video => 'Video · ${msg.fileName}',
      _MsgKind.file => msg.fileName,
      _MsgKind.voice => 'Voice Message (${msg.duration})',
      _MsgKind.sticker => 'Mochi Sticker',
      _MsgKind.dlFormat => 'Choose Format (${msg.platform})',
      _MsgKind.dlResult => '${msg.fileName} (${msg.fileSize})',
      _MsgKind.text => msg.text.replaceAll(RegExp(r':[a-z0-9_]+:'), '🍡'),
    };
  }

  void _showBubbleGlassMenu(_ChatMessage msg, bool isDark) {
    final isMedia = msg.kind == _MsgKind.photo || msg.kind == _MsgKind.video;
    final isMochi = _MochiThemeScope.isMochi(context);
    bool showAllReacts = false;
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x4D0E0822),
      builder: (ctx) => BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 12.0, sigmaY: 12.0),
        child: StatefulBuilder(
          builder: (ctx, setDlgState) {
            final mine = _myReactions[msg.id] ?? const <String>{};
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Material(
                  color: Colors.transparent,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // V37 Zero-Overlap Floating Mochi Reaction Bar (Fixed 27px Radius + Smooth AnimatedSize + One-by-One Wave!)
                      _LiquidGlassSurface(
                        isDark: isDark,
                        borderRadius: BorderRadius.circular(27),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 340),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (int qi = 0; qi < _kQuickMochiReacts.length; qi++)
                                    if (_kMochiMap[_kQuickMochiReacts[qi]] != null)
                                      _StaggeredWavePop(
                                        delayMs: 35 + qi * 45,
                                        child: _SquishyTap(
                                          onTap: () {
                                            Navigator.pop(ctx);
                                            _toggleMsgReaction(msg.id, _kQuickMochiReacts[qi]);
                                          },
                                          child: Container(
                                            width: 38,
                                            height: 38,
                                            margin: const EdgeInsets.symmetric(horizontal: 2),
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: mine.contains(_kQuickMochiReacts[qi])
                                                  ? (isMochi
                                                      ? (isDark ? const Color(0xFF342454) : const Color(0xFFEDE8FA))
                                                      : const Color(0x388B5CF6))
                                                  : Colors.transparent,
                                            ),
                                            child: Center(
                                              child: _MochiEmojiWidget(def: _kMochiMap[_kQuickMochiReacts[qi]]!, size: 30),
                                            ),
                                          ),
                                        ),
                                      ),
                                  const SizedBox(width: 4),
                                  _StaggeredWavePop(
                                    delayMs: 35 + _kQuickMochiReacts.length * 45,
                                    child: _SquishyTap(
                                      onTap: () => setDlgState(() => showAllReacts = !showAllReacts),
                                      child: AnimatedRotation(
                                        duration: const Duration(milliseconds: 280),
                                        curve: Curves.easeOutBack,
                                        turns: showAllReacts ? 0.125 : 0.0,
                                        child: Container(
                                          width: 34,
                                          height: 34,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Color(0x227C3AED),
                                          ),
                                          child: Icon(
                                            Icons.add_rounded,
                                            size: 18,
                                            color: isDark ? const Color(0xFFCFBCF3) : const Color(0xFF6F4CC3),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (showAllReacts) ...[
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: 176,
                                  width: 284,
                                  child: GridView.builder(
                                    padding: EdgeInsets.zero,
                                    itemCount: _kMochiEmojis.length,
                                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 6,
                                      mainAxisSpacing: 6,
                                      crossAxisSpacing: 6,
                                    ),
                                    itemBuilder: (_, idx) {
                                      final def = _kMochiEmojis[idx];
                                      final active = mine.contains(def.id);
                                      return _StaggeredWavePop(
                                        delayMs: 20 + idx * 18,
                                        child: _SquishyTap(
                                          onTap: () {
                                            Navigator.pop(ctx);
                                            _toggleMsgReaction(msg.id, def.id);
                                          },
                                          child: Container(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: active ? const Color(0x388B5CF6) : Colors.transparent,
                                            ),
                                            child: Center(child: _MochiEmojiWidget(def: def, size: 30)),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        child: showAllReacts
                            ? const SizedBox.shrink()
                            : SizedBox(
                                width: 230,
                                child: _LiquidGlassSurface(
                        isDark: isDark,
                        borderRadius: BorderRadius.circular(24),
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                  _GlassMenuTile(
                    icon: Icons.reply_rounded,
                    label: 'Reply',
                    isDark: isDark,
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _replyTarget = msg);
                    },
                  ),
                  _GlassMenuTile(
                    icon: Icons.forward_rounded,
                    label: 'Forward',
                    isDark: isDark,
                    onTap: () {
                      Navigator.pop(ctx);
                      _showForwardSheet(msg, isDark);
                    },
                  ),
                  if (isMedia)
                    _GlassMenuTile(
                      icon: Icons.download_for_offline_outlined,
                      label: 'Save to Gallery',
                      isDark: isDark,
                      onTap: () {
                        Navigator.pop(ctx);
                        _saveToGallery(msg);
                      },
                    ),
                  _GlassMenuTile(
                    icon: Icons.check_circle_outline_rounded,
                    label: 'Select',
                    isDark: isDark,
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _selectMode = true;
                        _selectedIds
                          ..clear()
                          ..add(msg.id);
                      });
                    },
                  ),
                  _GlassMenuTile(
                    icon: Icons.inbox_rounded,
                    customIcon: _ShelfBinIcon(size: 18, color: isDark ? Colors.white : const Color(0xFF1A103C)),
                    label: _shelfSavedMsgIds.contains(msg.id) ? 'Remove from Shelf' : 'Add to Shelf',
                    isDark: isDark,
                    onTap: () {
                      Navigator.pop(ctx);
                      _toggleMsgOnShelf(msg);
                    },
                  ),
                  Divider(height: 8, color: Colors.white.withOpacity(isDark ? 0.12 : 0.35)),
                  _GlassMenuTile(
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete',
                    isDark: isDark,
                    isDanger: true,
                    onTap: () {
                      Navigator.pop(ctx);
                      _fluidDeleteMessages([msg.id]);
                    },
                  ),
                          ],
                        ),
                      ),
                    ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openMediaViewer(_ChatMessage msg, bool isDark) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, anim, __) => FadeTransition(
          opacity: anim,
          child: _MochiMediaViewerPage(
            msg: msg,
            allMedia: _messages.where((m) => m.kind == _MsgKind.photo || m.kind == _MsgKind.video).toList(),
            onSaveToGallery: (m) => _saveToGallery(m),
            onReply: (m) => setState(() => _replyTarget = m),
            onDelete: (m) => _fluidDeleteMessages([m.id]),
          ),
        ),
      ),
    );
  }

  String _formatNow() {
    final now = DateTime.now();
    final ap = now.hour >= 12 ? 'PM' : 'AM';
    final h = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final m = now.minute.toString().padLeft(2, '0');
    return '$h:$m $ap';
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 220,
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _setDrawer(_DrawerMode mode) {
    if (mode != _DrawerMode.none) _lastDrawer = mode;
    setState(() => _drawer = mode);
    final targetH = mode == _DrawerMode.emoji
        ? 376.0
        : (mode == _DrawerMode.attach ? 352.0 : 0.0);
    _drawerHeightSpring.animateWith(
      SpringSimulation(_kDrawerSpringDesc, _drawerHeightSpring.value, targetH, 0.0),
    );
    if (mode != _DrawerMode.none) _scrollToBottom();
  }

  void _toggleDrawer(_DrawerMode mode) {
    FocusScope.of(context).unfocus();
    _setDrawer(_drawer == mode ? _DrawerMode.none : mode);
  }

  void _triggerAutoReply(String replyText) {
    if (!widget.autoReplyEnabled || widget.chatMode != MochiChatMode.contact) return;
    Future.delayed(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() => _isTyping = true);
      _scrollToBottom();
    });
    Future.delayed(const Duration(milliseconds: 1300), () {
      if (!mounted) return;
      setState(() {
        _isTyping = false;
        _messages.add(_ChatMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          isMe: false,
          kind: _MsgKind.text,
          text: replyText,
          time: _formatNow(),
          animateIn: true,
        ));
      });
      _scrollToBottom();
    });
  }

  void _sendMessage() {
    final raw = _inputCtrl.text.trim();
    if (raw.isEmpty) return;

    _sendBtnCtrl.forward(from: 0);
    if (_isLive) {
      _sendLive(raw);
      return;
    }
    // If purely 1-3 :mochi_id: tokens, send as big Mochi Sticker bubble!
    final tokenReg = RegExp(r'^(:[a-z0-9_]+:\s*){1,3}$');
    if (tokenReg.hasMatch(raw)) {
      final ids = RegExp(r':([a-z0-9_]+):')
          .allMatches(raw)
          .map((m) => m.group(1)!)
          .where(_kMochiMap.containsKey)
          .toList();
      if (ids.isNotEmpty) {
        setState(() {
          _messages.add(_ChatMessage(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            isMe: true,
            kind: _MsgKind.sticker,
            mochiIds: ids,
            time: _formatNow(),
            animateIn: true,
          ));
          _inputCtrl.clear();
          _replyTarget = null;
        });
        _scrollToBottom();
        _triggerAutoReply('So squishy & cute! :blush:');
        return;
      }
    }

    setState(() {
      _messages.add(_ChatMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        isMe: true,
        kind: _MsgKind.text,
        text: raw,
        time: _formatNow(),
        animateIn: true,
      ));
      _inputCtrl.clear();
      _replyTarget = null;
    });
    widget.onMessagesChanged?.call(_messages);
    _scrollToBottom();

    if (widget.chatMode == MochiChatMode.downloader) {
      final plat = _detectSocialPlatform(raw);
      Future.delayed(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        setState(() {
          if (plat != null) {
            final colors = _platformThumbColors(plat);
            _messages.add(_ChatMessage(
              id: 'dlfmt_${DateTime.now().microsecondsSinceEpoch}',
              isMe: false,
              kind: _MsgKind.dlFormat,
              text: raw,
              platform: plat,
              fileName: '${plat}_Video',
              thumbColorA: colors.$1,
              thumbColorB: colors.$2,
              totalMb: 17.2,
              duration: '00:32',
              time: _formatNow(),
              animateIn: true,
            ));
          } else {
            _messages.add(_ChatMessage(
              id: 'dlerr_${DateTime.now().microsecondsSinceEpoch}',
              isMe: false,
              kind: _MsgKind.text,
              text: 'Please send a link from Facebook, TikTok, Threads, Instagram, YouTube, or Pinterest! :question:',
              time: _formatNow(),
              animateIn: true,
            ));
          }
        });
        widget.onMessagesChanged?.call(_messages);
        _scrollToBottom();
      });
      return;
    }

    _triggerAutoReply('Hehe got your message~ :wink_star:');
  }

  String? _detectSocialPlatform(String raw) {
    final t = raw.toLowerCase();
    if (t.contains('facebook.com') || t.contains('fb.watch') || t.contains('fb.com')) return 'Facebook';
    if (t.contains('tiktok.com') || t.contains('vt.tiktok')) return 'TikTok';
    if (t.contains('threads.net') || t.contains('threads.com')) return 'Threads';
    if (t.contains('instagram.com') || t.contains('instagr.am')) return 'Instagram';
    if (t.contains('youtube.com') || t.contains('youtu.be')) return 'YouTube';
    if (t.contains('pinterest.com') || t.contains('pin.it')) return 'Pinterest';
    if (RegExp(r'https?://\S+', caseSensitive: false).hasMatch(raw)) return 'YouTube';
    return null;
  }

  (Color, Color) _platformThumbColors(String plat) => switch (plat) {
        'TikTok' => (const Color(0xFF1F1646), const Color(0xFF2AF0EA)),
        'Facebook' => (const Color(0xFF1D4ED8), const Color(0xFF60A5FA)),
        'Instagram' => (const Color(0xFF9333EA), const Color(0xFFF472B6)),
        'Threads' => (const Color(0xFF312E81), const Color(0xFFA78BFA)),
        'Pinterest' => (const Color(0xFF9F1239), const Color(0xFFFB7185)),
        _ => (const Color(0xFF3B25A8), const Color(0xFFF072C8)),
      };

  void _startDownloaderTask(_ChatMessage fmtMsg, bool isAudio, String quality) {
    final ext = isAudio ? 'mp3' : 'mp4';
    final mult = isAudio ? 0.28 : (quality == '1080P' ? 1.0 : quality == '720P' ? 0.68 : quality == '480P' ? 0.44 : 0.26);
    final mb = double.parse(math.max(2.1, fmtMsg.totalMb * mult).toStringAsFixed(1));
    final fname = '${fmtMsg.platform}_Clip_$quality.$ext';
    setState(() {
      _messages.add(_ChatMessage(
        id: 'dlres_${DateTime.now().microsecondsSinceEpoch}',
        isMe: false,
        kind: _MsgKind.dlResult,
        fileName: fname,
        fileSize: '$mb MB',
        duration: isAudio ? '03:18' : '00:24',
        thumbColorA: fmtMsg.thumbColorA,
        thumbColorB: fmtMsg.thumbColorB,
        platform: fmtMsg.platform,
        quality: quality,
        totalMb: mb,
        isAudioDownload: isAudio,
        downloadDone: false,
        time: _formatNow(),
        animateIn: true,
      ));
    });
    widget.onMessagesChanged?.call(_messages);
    _scrollToBottom();
  }

  void _showForwardSheet(_ChatMessage msg, bool isDark) {
    final targets = widget.forwardTargets.isNotEmpty
        ? widget.forwardTargets
        : const [('__saved__', 'Saved Messages', 'saved')];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(28),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Forward to...', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF140D28), fontSize: 15.5, fontWeight: FontWeight.w700)),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Icon(Icons.close_rounded, size: 20, color: isDark ? Colors.white70 : const Color(0xFF4A3478)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: targets.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final (tid, tname, tav) = targets[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () {
                        Navigator.pop(ctx);
                        widget.onForwardMessage?.call(tid, msg);
                        setState(() {
                          _galleryToastSeq++;
                          _galleryToastText = 'Forwarded to $tname';
                          _galleryToastSub = '${msg.fileName.isNotEmpty ? msg.fileName : 'Message'} · Sent ✓';
                        });
                        _galleryToastTimer?.cancel();
                        _galleryToastTimer = Timer(const Duration(milliseconds: 2200), () {
                          if (mounted) setState(() => _galleryToastText = null);
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          color: Colors.white.withOpacity(isDark ? 0.08 : 0.34),
                        ),
                        child: Row(
                          children: [
                            SizedBox(width: 38, height: 38, child: ClipOval(child: _ContactAvatar(avatarKey: tav))),
                            const SizedBox(width: 11),
                            Expanded(child: Text(tname, style: TextStyle(color: isDark ? Colors.white : const Color(0xFF140D28), fontSize: 14, fontWeight: FontWeight.w600))),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: const LinearGradient(colors: [Color(0xFF9333EA), Color(0xFF6366F1)]),
                              ),
                              child: const Text('Send', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _fmtAudioSec(double sec) {
    final total = math.max(0, sec.floor());
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _startAudioTicker() {
    _audioTickTimer?.cancel();
    _audioTickTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || !_audioPlaying) return;
      setState(() {
        _audioElapsedSec += 0.2;
        if (_audioElapsedSec >= _activeAudio.durationSec) {
          if (!_activeAudio.isVoice && _downloadedAudios.isNotEmpty) {
            final idx = _downloadedAudios.indexWhere((t) => t.id == _activeAudio.id);
            _activeAudio = _downloadedAudios[(idx + 1) % _downloadedAudios.length];
            _audioElapsedSec = 0.0;
          } else {
            _audioPlaying = false;
            _audioElapsedSec = 0.0;
            _audioTickTimer?.cancel();
          }
        }
      });
    });
  }

  void _showMiniPlayerSpring() {
    if (_audioVisSpring.value < 0.95) {
      _audioVisSpring.animateWith(SpringSimulation(_kAudioVisDesc, _audioVisSpring.value, 1.0, 2.2));
      _audioSquishSpring.animateWith(SpringSimulation(_kAudioSquishDesc, _audioSquishSpring.value, 0.0, 1.8));
    }
  }

  void _playOrToggleTrack(_AudioTrackItem track) {
    setState(() {
      final exists = _downloadedAudios.any((t) => t.id == track.id);
      if (!exists) _downloadedAudios.insert(0, track);
      if (_activeAudio.id == track.id) {
        _audioPlaying = !_audioPlaying;
      } else {
        _activeAudio = track;
        _audioElapsedSec = 0.0;
        _audioPlaying = true;
      }
      _miniPlayerVisible = true;
    });
    _showMiniPlayerSpring();
    if (_audioPlaying) {
      _startAudioTicker();
    } else {
      _audioTickTimer?.cancel();
    }
  }

  void _toggleGlobalAudioPlay() {
    setState(() {
      _audioPlaying = !_audioPlaying;
      _miniPlayerVisible = true;
    });
    _showMiniPlayerSpring();
    if (_audioPlaying) {
      _startAudioTicker();
    } else {
      _audioTickTimer?.cancel();
    }
  }

  void _openAudioSheet() {
    if (_drawer != _DrawerMode.none) _setDrawer(_DrawerMode.none);
    if (_shelfExpanded) _closeShelfCard();
    setState(() {
      _miniPlayerVisible = true;
      _audioSheetExpanded = true;
    });
    _audioVisSpring.animateWith(SpringSimulation(_kAudioVisDesc, _audioVisSpring.value, 1.0, 0.0));
    _audioMorphSpring.animateWith(SpringSimulation(_kAudioMorphDesc, _audioMorphSpring.value, 1.0, 1.4));
    _audioSquishSpring.animateWith(SpringSimulation(_kAudioSquishDesc, _audioSquishSpring.value, 0.0, 2.4));
  }

  void _closeAudioSheet() {
    if (!_audioSheetExpanded) return;
    setState(() => _audioSheetExpanded = false);
    _audioMorphSpring.animateWith(SpringSimulation(_kAudioMorphDesc, _audioMorphSpring.value, 0.0, -1.6));
    _audioSquishSpring.animateWith(SpringSimulation(_kAudioSquishDesc, _audioSquishSpring.value, 0.0, -2.8));
  }

  void _closeMiniPlayer() {
    _audioTickTimer?.cancel();
    setState(() {
      _audioPlaying = false;
      _miniPlayerVisible = false;
      _audioSheetExpanded = false;
    });
    _audioMorphSpring.animateWith(SpringSimulation(_kAudioMorphDesc, _audioMorphSpring.value, 0.0, 0.0));
    _audioVisSpring.animateWith(SpringSimulation(_kAudioVisDesc, _audioVisSpring.value, 0.0, -1.8));
    _audioSquishSpring.animateWith(SpringSimulation(_kAudioSquishDesc, _audioSquishSpring.value, 0.0, -2.0));
  }

  void _cycleFriendPulse() {
    const vals = MochiFriendPulseState.values;
    final next = vals[(_friendPulse.index + 1) % vals.length];
    setState(() => _friendPulse = next);
    widget.onPulseChanged?.call(next);
  }

  void _openShelfCard() {
    if (_drawer != _DrawerMode.none) _setDrawer(_DrawerMode.none);
    if (_audioSheetExpanded) _closeAudioSheet();
    setState(() => _shelfExpanded = true);
    _shelfMorphSpring.animateWith(SpringSimulation(_kAudioMorphDesc, _shelfMorphSpring.value, 1.0, 1.5));
    _shelfSquishSpring.animateWith(SpringSimulation(_kAudioSquishDesc, _shelfSquishSpring.value, 0.0, 2.4));
  }

  void _closeShelfCard() {
    if (!_shelfExpanded) return;
    setState(() => _shelfExpanded = false);
    _shelfMorphSpring.animateWith(SpringSimulation(_kAudioMorphDesc, _shelfMorphSpring.value, 0.0, -1.6));
    _shelfSquishSpring.animateWith(SpringSimulation(_kAudioSquishDesc, _shelfSquishSpring.value, 0.0, -2.6));
  }

  void _toggleMsgOnShelf(_ChatMessage msg) {
    final exists = _shelfSavedMsgIds.contains(msg.id);
    setState(() {
      if (exists) {
        _shelfSavedMsgIds.remove(msg.id);
      } else {
        _shelfSavedMsgIds.insert(0, msg.id);
      }
    });
    if (!exists) {
      // Squishy catch bounce on the Badge-Free Floating Glass Shelf Circle!
      _shelfSquishSpring.animateWith(SpringSimulation(_kAudioSquishDesc, _shelfSquishSpring.value, 0.0, -3.2));
    }
  }


  Future<void> _openMediaEditor(_SampleMedia media, bool isDark) async {
    if (_drawer != _DrawerMode.none) {
      _drawerHeightSpring.animateWith(SpringSimulation(_kDrawerSpringDesc, _drawerHeightSpring.value, 0.0, 0.0));
      setState(() => _drawer = _DrawerMode.none);
    }
    final res = await showModalBottomSheet<_MediaEditResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MochiMediaEditorModal(
        media: media,
        recipientName: widget.contactName,
        initialSpoiler: _attachSpoilerMode,
        isDark: isDark,
      ),
    );
    if (res != null && mounted) {
      _sendMedia(
        _SampleMedia(media.isVideo, media.name, res.sizeLabel, res.durationLabel, media.c1, media.c2),
        spoiler: res.spoiler,
      );
    }
  }

  void _sendMedia(_SampleMedia media, {bool? spoiler}) {
    if (_isLive) {
      if (_drawer != _DrawerMode.none) _setDrawer(_DrawerMode.none);
      _addNotice('Photos, videos and files can’t be sent yet. Text and stickers work.');
      return;
    }
    final useSpoiler = spoiler ?? _attachSpoilerMode;
    if (_drawer != _DrawerMode.none) _drawerHeightSpring.animateWith(SpringSimulation(_kDrawerSpringDesc, _drawerHeightSpring.value, 0.0, 0.0));
    setState(() {
      _drawer = _DrawerMode.none;
      _selectedMediaIndices.clear();
      _messages.add(_ChatMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        isMe: true,
        kind: media.isVideo ? _MsgKind.video : _MsgKind.photo,
        fileName: media.name,
        fileSize: media.size,
        duration: media.dur,
        thumbColorA: media.c1,
        thumbColorB: media.c2,
        time: _formatNow(),
        animateIn: true,
        isSpoiler: useSpoiler,
      ));
    });
    _scrollToBottom();
    _triggerAutoReply(useSpoiler
        ? 'Ooh a secret spoiler!! Let me tap to reveal it :starry:'
        : (media.isVideo ? 'Awesome clip! :cheer:' : 'Love that photo! :starry:'));
  }

  void _sendSelectedMediaList(List<_SampleMedia> mediaList) {
    if (_isLive) {
      if (_drawer != _DrawerMode.none) _setDrawer(_DrawerMode.none);
      _addNotice('Photos, videos and files can’t be sent yet. Text and stickers work.');
      return;
    }
    if (_selectedMediaIndices.isEmpty) return;
    final picked = _selectedMediaIndices
        .where((i) => i >= 0 && i < mediaList.length)
        .map((i) => mediaList[i])
        .toList();
    final useSpoiler = _attachSpoilerMode;
    if (_drawer != _DrawerMode.none) _drawerHeightSpring.animateWith(SpringSimulation(_kDrawerSpringDesc, _drawerHeightSpring.value, 0.0, 0.0));
    setState(() {
      _drawer = _DrawerMode.none;
      _selectedMediaIndices.clear();
      for (final media in picked) {
        _messages.add(_ChatMessage(
          id: '${DateTime.now().microsecondsSinceEpoch}_${media.name}',
          isMe: true,
          kind: media.isVideo ? _MsgKind.video : _MsgKind.photo,
          fileName: media.name,
          fileSize: media.size,
          duration: media.dur,
          thumbColorA: media.c1,
          thumbColorB: media.c2,
          time: _formatNow(),
          animateIn: true,
          isSpoiler: useSpoiler,
        ));
      }
    });
    _scrollToBottom();
    _triggerAutoReply(useSpoiler ? 'Ooh secret spoiler! Tap to reveal :starry:' : 'Love those!! :cheer:');
  }

  void _sendFile(String name, String size) {
    if (_isLive) {
      if (_drawer != _DrawerMode.none) _setDrawer(_DrawerMode.none);
      _addNotice('Photos, videos and files can’t be sent yet. Text and stickers work.');
      return;
    }
    if (_drawer != _DrawerMode.none) _drawerHeightSpring.animateWith(SpringSimulation(_kDrawerSpringDesc, _drawerHeightSpring.value, 0.0, 0.0));
    setState(() {
      _drawer = _DrawerMode.none;
      _messages.add(_ChatMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        isMe: true,
        kind: _MsgKind.file,
        fileName: name,
        fileSize: size,
        time: _formatNow(),
        animateIn: true,
      ));
    });
    _scrollToBottom();
    _triggerAutoReply('Got $name! Downloading now :crown:');
  }

  void _onMochiPicked(_MochiEmojiDef m) {
    if (_stickerMode && _isLive) {
      _sendLive(':${m.id}:');
      return;
    }
    if (_stickerMode) {
      setState(() {
        _messages.add(_ChatMessage(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          isMe: true,
          kind: _MsgKind.sticker,
          mochiIds: [m.id],
          time: _formatNow(),
          animateIn: true,
        ));
      });
      _scrollToBottom();
      _triggerAutoReply('OMG adorable sticker!! :hug_peach:');
    } else {
      final cur = _inputCtrl.text;
      final sep = (cur.isEmpty || cur.endsWith(' ')) ? '' : ' ';
      _inputCtrl.text = '$cur$sep:${m.id}: ';
      _inputCtrl.selection = TextSelection.collapsed(offset: _inputCtrl.text.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = _localOverride ?? Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    final isMochi = _MochiThemeScope.isMochi(context);
    return Scaffold(
      backgroundColor: isMochi
          ? (isDark ? const Color(0xFF141319) : const Color(0xFFF8F7FC))
          : (isDark ? const Color(0xFF07021A) : const Color(0xFF410995)),
      body: Stack(
        key: _chatStackKey,
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
              child: RepaintBoundary(
                key: ValueKey('chatbg_${isDark}_$isMochi'),
                child: CustomPaint(
                  painter: _MochiChatBgPainter(isDark: isDark, isMochi: isMochi),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
          Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    // Full-height chat list scrolling seamlessly BEHIND Floating Glass Top Header & Bottom Dock (ZERO Cutout!)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          if (_drawer != _DrawerMode.none) _setDrawer(_DrawerMode.none);
                        },
                        child: ListView.builder(
                          controller: _scrollCtrl,
                          padding: EdgeInsets.fromLTRB(
                            14,
                            MediaQuery.of(context).padding.top + 122,
                            14,
                            _drawer == _DrawerMode.none ? 104 : 84,
                          ),
                          physics: const BouncingScrollPhysics(),
                          itemCount: _messages.length + 1 + (_isTyping ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == 0) return _buildTodayPill(isDark);
                            if (_isTyping && index == _messages.length + 1) {
                              return _buildTypingIndicator(isDark);
                            }
                            final msg = _messages[index - 1];
                            final isDeleting = _deletingIds.contains(msg.id);
                            final isSelected = _selectedIds.contains(msg.id);
                            return _FluidDissolveDeleteWrapper(
                              key: ValueKey('wrap_${msg.id}'),
                              isMe: msg.isMe,
                              deleting: isDeleting,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 13),
                                child: GestureDetector(
                                  onLongPress: () => _showBubbleGlassMenu(msg, isDark),
                                  onDoubleTap: _selectMode ? null : () => _toggleMsgReaction(msg.id, 'hug_blue'),
                                  onTap: _selectMode
                                      ? () => setState(() {
                                            if (isSelected) {
                                              _selectedIds.remove(msg.id);
                                              if (_selectedIds.isEmpty) _selectMode = false;
                                            } else {
                                              _selectedIds.add(msg.id);
                                            }
                                          })
                                      : null,
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      AnimatedContainer(
                                        duration: const Duration(milliseconds: 240),
                                        curve: Curves.easeOutCubic,
                                        width: _selectMode ? 32 : 0,
                                        child: _selectMode
                                            ? Container(
                                                width: 22,
                                                height: 22,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  gradient: isSelected
                                                      ? const LinearGradient(colors: [Color(0xFF9F64FD), Color(0xFF6366F1)])
                                                      : null,
                                                  color: isSelected ? null : Colors.white.withOpacity(isDark ? 0.14 : 0.42),
                                                  border: isSelected
                                                      ? null
                                                      : Border.all(color: const Color(0xFF9F64FD).withOpacity(0.65), width: 1.8),
                                                ),
                                                child: isSelected
                                                    ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                                                    : null,
                                              )
                                            : null,
                                      ),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: msg.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                          children: [
                                            _MochiJellyBubble(
                                              key: ValueKey(msg.id),
                                              isMe: msg.isMe,
                                              animateOnMount: msg.animateIn,
                                              child: _buildMessageWidget(msg, isDark),
                                            ),
                                            _buildBubbleReactionsRow(msg, isDark),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    // Floating Mochi Frosted-Glass Top Header (Blurs messages smoothly underneath!)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 13, sigmaY: 13),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: _MochiThemeScope.isMochi(context)
                                    ? (isDark
                                        ? const [Color(0xFF1D1A24), Color(0xFF1D1A24), Color(0xFF1D1A24)]
                                        : const [Color(0xFFE7E2F7), Color(0xFFE7E2F7), Color(0xFFE7E2F7)])
                                    : (isDark
                                        ? const [Color(0x9E0A061C), Color(0x70120C2A), Color(0x42161030)]
                                        : const [Color(0x705418BA), Color(0x47702ED4), Color(0x298A4EE8)]),
                              ),
                              border: Border(
                                bottom: BorderSide(
                                  color: Colors.white.withOpacity(isDark ? 0.16 : 0.24),
                                  width: 1.0,
                                ),
                              ),
                            ),
                            child: SafeArea(
                              bottom: false,
                              child: _buildHeader(isDark),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Floating Lock Pill while Holding Mic
                    if (_isRecording && !_isRecLocked)
                      Positioned(
                        right: 18,
                        bottom: 84,
                        child: _LiquidGlassSurface(
                          isDark: isDark,
                          borderRadius: BorderRadius.circular(999),
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_outline_rounded, size: 18, color: isDark ? Colors.white : const Color(0xFF4E24B8)),
                              const SizedBox(height: 6),
                              Icon(Icons.keyboard_arrow_up_rounded, size: 16, color: isDark ? Colors.white70 : const Color(0xFF4E24B8)),
                            ],
                          ),
                        ),
                      ),
                    // Floating Bottom Dock (Reply Banner + Selection Bar OR Input/Recording Dock)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SafeArea(
                        top: false,
                        bottom: _drawer == _DrawerMode.none,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.chatMode == MochiChatMode.downloader && !_selectMode)
                              SizedBox(
                                height: 38,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                                  children: [
                                    for (final (plat, url, col) in const [
                                      ('YouTube', 'https://youtu.be/dQw4w9WgXcQ', Color(0xFFFF2D55)),
                                      ('TikTok', 'https://vt.tiktok.com/ZSmochi2026/', Color(0xFF2AF0EA)),
                                      ('Facebook', 'https://fb.watch/mochi-reel-2026/', Color(0xFF3B82F6)),
                                      ('Instagram', 'https://instagram.com/reel/MochiVibes/', Color(0xFFF472B6)),
                                      ('Threads', 'https://www.threads.net/@mochi/post/88', Color(0xFFA78BFA)),
                                      ('Pinterest', 'https://pin.it/mochiAesthetic26', Color(0xFFE11D48)),
                                    ])
                                      Padding(
                                        padding: const EdgeInsets.only(right: 6),
                                        child: _SquishyTap(
                                          onTap: () {
                                            _inputCtrl.text = url;
                                            _sendMessage();
                                          },
                                          child: _LiquidGlassSurface(
                                            isDark: isDark,
                                            borderRadius: BorderRadius.circular(999),
                                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                                            blurSigma: 12.0,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: col)),
                                                const SizedBox(width: 5),
                                                Text(plat, style: TextStyle(color: isDark ? Colors.white : const Color(0xFF180E38), fontSize: 11.6, fontWeight: FontWeight.w700)),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (_replyTarget != null && !_selectMode)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                                child: _LiquidGlassSurface(
                                  isDark: isDark,
                                  borderRadius: BorderRadius.circular(20),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  blurSigma: 13.0,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 3,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(99),
                                          gradient: const LinearGradient(colors: [Color(0xFF9F64FD), Color(0xFF58B8FE)]),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Replying to ${_replyTarget!.isMe ? 'Yourself' : _partnerLabel()}',
                                              style: TextStyle(color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF5C32BE), fontSize: 11.5, fontWeight: FontWeight.w700),
                                            ),
                                            Text(
                                              _msgPreviewLabel(_replyTarget!),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF28184C), fontSize: 12.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: () => setState(() => _replyTarget = null),
                                        child: Icon(Icons.close_rounded, size: 18, color: isDark ? Colors.white70 : const Color(0xFF4A3478)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            _selectMode ? _buildSelectActionBar(isDark) : _buildBottomInputDock(isDark),
                          ],
                        ),
                      ),
                    ),
                    // V18 Animated Mochi Glass Save-to-Gallery Confirmation Banner
                    if (_galleryToastText != null)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 84,
                        child: _AnimatedGallerySaveToast(
                          key: ValueKey('gt_$_galleryToastSeq'),
                          title: _galleryToastText!,
                          subtitle: _galleryToastSub,
                          isDark: isDark,
                        ),
                      ),
                  ],
                ),
              ),
              _buildAnimatedDrawer(isDark),
            ],
          ),
          // V25 Unified Morphing Audio Player (Shortened Pill <-> Floating Card)
          Positioned.fill(
            child: _buildUnifiedMorphingAudioPlayer(isDark),
          ),
          // V25 Shared "Right Now" Shelf (Floating Glass Circle <-> Morphing Shelf Card)
          Positioned.fill(
            child: _buildUnifiedMorphingShelf(isDark),
          ),
          // V30 Below-Header Liquid-Glass Minimized Call Pill (Like Mini Player!)
          if (_callActive && _callMinimized)
            Positioned(
              top: MediaQuery.of(context).padding.top + 63.0,
              left: 16,
              right: 16,
              child: _SquishyTap(
                onTap: () => setState(() => _callMinimized = false),
                child: _LiquidGlassSurface(
                  isDark: isDark,
                  borderRadius: BorderRadius.circular(999),
                  padding: const EdgeInsets.fromLTRB(10, 6, 7, 6),
                  blurSigma: 22.0,
                  tintGradient: LinearGradient(
                    colors: isDark
                        ? const [Color(0x5C18B27E), Color(0x616C4AF0), Color(0x5C2C98F0)]
                        : const [Color(0x572ED098), Color(0x577C5CFC), Color(0x5C58AEFE)],
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: ClipOval(child: _ContactAvatar(avatarKey: widget.avatarKey ?? 'mochi_friend')),
                      ),
                      const SizedBox(width: 8),
                      Container(width: 8, height: 8, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFA7F3D0))),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${widget.contactName} · $_callStatusText',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: isDark ? Colors.white : const Color(0xFF140D28), fontSize: 12.6, fontWeight: FontWeight.w700),
                        ),
                      ),
                      _SquishyTap(
                        onTap: _endCall,
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: _LiquidGlassSurface(
                            isDark: isDark,
                            borderRadius: BorderRadius.circular(999),
                            blurSigma: 16.0,
                            tintGradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xC7FF4C6C), Color(0xBDFF2650), Color(0xC7DC123A)],
                            ),
                            child: const Center(child: Icon(Icons.call_end_rounded, color: Colors.white, size: 16)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // V35 Fullscreen Voice & Video Call Overlay with Smooth Phone/Video Icon Shape-Transform Open & Close!
          if (_callOverlayMounted && !_callMinimized)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, cBox) {
                  final fullRect = Rect.fromLTWH(0, 0, cBox.maxWidth, cBox.maxHeight);
                  return AnimatedBuilder(
                    animation: _callMorphSpring,
                    builder: (context, child) {
                      final p = _callMorphSpring.value;
                      final clamped = p.clamp(0.0, 1.0);
                      final gp = p.clamp(0.0, 1.03);
                      if (clamped <= 0.004 && !_callActive) return const SizedBox.shrink();
                      final curW = math.max(_callOriginRect.width, ui.lerpDouble(_callOriginRect.width, cBox.maxWidth, gp)!);
                      final curH = math.max(_callOriginRect.height, ui.lerpDouble(_callOriginRect.height, cBox.maxHeight, gp)!);
                      final curCenter = Offset.lerp(_callOriginRect.center, fullRect.center, clamped)!;
                      final rect = Rect.fromCenter(center: curCenter, width: curW, height: curH);
                      final rad = ui.lerpDouble(math.max(17.0, _callOriginRect.width * 0.5), 0.0, clamped)!;
                      final contentScale = (curW / math.max(1.0, cBox.maxWidth)).clamp(0.08, 1.03);
                      return Stack(
                        children: [
                          if (clamped > 0.004 && clamped < 0.995)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Opacity(
                                  opacity: (clamped * 1.15).clamp(0.0, 1.0),
                                  child: BackdropFilter(
                                    filter: ui.ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0),
                                    child: const ColoredBox(color: Color(0x4A0C081E)),
                                  ),
                                ),
                              ),
                            ),
                          Positioned.fromRect(
                            rect: rect,
                            child: IgnorePointer(
                              ignoring: !_callActive,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(rad),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Opacity(
                                      opacity: (clamped * 3.5).clamp(0.0, 1.0),
                                      child: OverflowBox(
                                        alignment: Alignment.center,
                                        minWidth: cBox.maxWidth,
                                        maxWidth: cBox.maxWidth,
                                        minHeight: cBox.maxHeight,
                                        maxHeight: cBox.maxHeight,
                                        child: Transform.scale(
                                          scale: contentScale,
                                          child: child,
                                        ),
                                      ),
                                    ),
                                    if (clamped > 0.02 && clamped < 0.98)
                                      IgnorePointer(
                                        child: Opacity(
                                          opacity: (math.sin(clamped * math.pi) * 0.68).clamp(0.0, 1.0),
                                          child: BackdropFilter(
                                            filter: ui.ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
                                            child: ColoredBox(color: isDark ? const Color(0x24120C28) : const Color(0x16FFFFFF)),
                                          ),
                                        ),
                                      ),
                                    if (clamped < 0.44)
                                      IgnorePointer(
                                        child: Opacity(
                                          opacity: (1.0 - clamped * 2.3).clamp(0.0, 1.0),
                                          child: DecoratedBox(
                                            decoration: const BoxDecoration(
                                              gradient: RadialGradient(
                                                colors: [Color(0xFFA678FF), Color(0xFF6F4CC3)],
                                              ),
                                            ),
                                            child: Center(
                                              child: Icon(
                                                _callIsVideo ? Icons.videocam_outlined : Icons.call_outlined,
                                                color: Colors.white,
                                                size: 18,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                    child: RepaintBoundary(
                      child: _MochiLiveCallOverlay(
                      contactName: widget.contactName,
                      avatarKey: widget.avatarKey ?? 'mochi_friend',
                      isDark: isDark,
                      isVideo: _callIsVideo,
                      isMuted: _callMuted,
                      isSpeaker: _callSpeaker,
                      audioRoute: _callAudioRoute,
                      camOff: _callCamOff,
                      flipped: _callFlipped,
                      statusText: _callStatusText,
                      onMinimize: () => setState(() => _callMinimized = true),
                      onToggleMute: () => setState(() => _callMuted = !_callMuted),
                      onToggleSpeaker: _cycleAudioRoute,
                      onHoldSpeaker: () => _showAudioRoutePickerSheet(isDark),
                      onToggleVideo: () => setState(() {
                        if (!_callIsVideo) {
                          _callIsVideo = true;
                          _callCamOff = false;
                        } else {
                          _callCamOff = !_callCamOff;
                        }
                      }),
                      onFlipCam: () => setState(() => _callFlipped = !_callFlipped),
                      onEndCall: _endCall,
                    ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    final isMochi = _MochiThemeScope.isMochi(context);
    final hdrFg = isMochi
        ? (isDark ? const Color(0xFFD5C8F2) : const Color(0xFF4E3C76))
        : Colors.white;
    final hdrTitle = isMochi
        ? (isDark ? const Color(0xFFF5F3FA) : const Color(0xFF1F1930))
        : Colors.white;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 10, 8),
      child: Row(
        children: [
          _AnimatedIconTap(
            animKind: _IconAnimKind.nudgeLeft,
            onTap: () => widget.onBack != null ? widget.onBack!() : Navigator.maybePop(context),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(Icons.chevron_left_rounded, color: hdrFg, size: 30),
            ),
          ),
          _SquishyTap(
            onTap: _cycleFriendPulse,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (widget.avatarKey == 'downloader' || widget.avatarKey == 'saved')
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: _ContactAvatar(avatarKey: widget.avatarKey!),
                  )
                else
                  SizedBox(
                    width: 46,
                    height: 46,
                    child: _LiquidGlassSurface(
                      isDark: isDark,
                      borderRadius: BorderRadius.circular(999),
                      padding: const EdgeInsets.all(2.5),
                      blurSigma: 18.0,
                      tintOpacity: isDark ? 0.14 : 0.22,
                      child: ClipOval(
                        child: widget.avatarKey != null
                            ? _ContactAvatar(avatarKey: widget.avatarKey!)
                            : const _MochiAvatarWidget(size: 41),
                      ),
                    ),
                  ),
                if (widget.chatMode == MochiChatMode.contact)
                  Positioned(
                    right: _friendPulse == MochiFriendPulseState.lowBattery ? -5 : -2,
                    bottom: _friendPulse == MochiFriendPulseState.lowBattery ? -2 : -1,
                    child: _ConnectionBatteryPulseBadge(state: _friendPulse, isDark: isDark),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.contactName, style: TextStyle(color: hdrTitle, fontSize: 16.5, fontWeight: FontWeight.w700)),
                Text(
                  widget.chatMode == MochiChatMode.downloader
                      ? 'FB · TikTok · IG · YT · Threads · Pin'
                      : (widget.chatMode == MochiChatMode.savedMessages
                          ? 'Personal cloud · Notes & Media'
                          : (_isTyping
                              ? 'Typing...'
                              : switch (_friendPulse) {
                                  MochiFriendPulseState.online => 'Online',
                                  MochiFriendPulseState.weakSignal => (_isLive ? 'Offline' : 'Weak signal'),
                                  MochiFriendPulseState.lowBattery => 'Low battery · 9%',
                                })),
                  style: TextStyle(
                    color: switch (_friendPulse) {
                      MochiFriendPulseState.online => Colors.white.withOpacity(0.84),
                      MochiFriendPulseState.weakSignal => const Color(0xFFFFD1DC),
                      MochiFriendPulseState.lowBattery => const Color(0xFFFFE1B8),
                    },
                    fontSize: 12.5,
                    fontWeight: _friendPulse == MochiFriendPulseState.online ? FontWeight.w400 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          _AnimatedIconTap(
            animKind: _IconAnimKind.popSpin,
            onTap: () => setState(() => _localOverride = isDark ? Brightness.light : Brightness.dark),
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Icon(isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded, color: hdrFg, size: 20),
            ),
          ),
          if (widget.chatMode == MochiChatMode.contact) ...[
            _AnimatedIconTap(
              key: _voiceBtnKey,
              animKind: _IconAnimKind.ring,
              onTap: () => _startCall(isVideo: false),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Icon(Icons.call_outlined, color: hdrFg, size: 21),
              ),
            ),
            _AnimatedIconTap(
              key: _videoBtnKey,
              animKind: _IconAnimKind.camPop,
              onTap: () => _startCall(isVideo: true),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Icon(Icons.videocam_outlined, color: hdrFg, size: 23),
              ),
            ),
          ],
          _AnimatedIconTap(
            animKind: _IconAnimKind.dotsSquish,
            onTap: () {},
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Icon(Icons.more_vert_rounded, color: hdrFg, size: 21),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTodayPill(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(999),
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 5),
          child: Text('Today', style: TextStyle(color: isDark ? const Color(0xFFF0E9FF) : const Color(0xFF352058), fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  /// Renders rich text mixing prose and inline Custom Mochi Emoji widgets (`:mochi_id:`)
  Widget _buildRichMochiText(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    final reg = RegExp(r':([a-z0-9_]+):');
    int last = 0;
    for (final m in reg.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start), style: style));
      }
      final id = m.group(1)!;
      final def = _kMochiMap[id];
      if (def != null) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1.5),
            child: _MochiEmojiWidget(def: def, size: 25),
          ),
        ));
      } else {
        spans.add(TextSpan(text: m.group(0), style: style));
      }
      last = m.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last), style: style));
    }
    return Text.rich(TextSpan(children: spans));
  }

  Widget _buildBubbleReactionsRow(_ChatMessage msg, bool isDark) {
    final counts = _msgReactions[msg.id];
    if (counts == null || counts.isEmpty) return const SizedBox.shrink();
    final mine = _myReactions[msg.id] ?? const <String>{};
    final isMochi = _MochiThemeScope.isMochi(context);
    return Padding(
      padding: EdgeInsets.only(
        top: 5,
        left: msg.isMe ? 0 : 42,
        right: msg.isMe ? 18 : 0,
      ),
      child: Wrap(
        spacing: 5,
        runSpacing: 4,
        alignment: msg.isMe ? WrapAlignment.end : WrapAlignment.start,
        children: [
          for (final entry in counts.entries)
            if (entry.value > 0 && _kMochiMap[entry.key] != null)
              _SquishyTap(
                onTap: () => _toggleMsgReaction(msg.id, entry.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  height: 27,
                  padding: const EdgeInsets.only(left: 5, right: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: mine.contains(entry.key)
                        ? (isMochi
                            ? (isDark ? const Color(0xFF332252) : const Color(0xFFECE6FB))
                            : (isDark ? const Color(0x668B5CF6) : const Color(0x4DA26CFE)))
                        : (isMochi
                            ? (isDark ? const Color(0xFF1F1D28) : Colors.white)
                            : Colors.white.withOpacity(isDark ? 0.14 : 0.56)),
                    border: Border.all(
                      color: mine.contains(entry.key)
                          ? (isDark ? const Color(0xFFB49BF0) : const Color(0xFF8C6CE0))
                          : (isMochi
                              ? (isDark ? const Color(0xFF322D45) : const Color(0xFFE2DAF4))
                              : Colors.white.withOpacity(isDark ? 0.22 : 0.68)),
                      width: 1.15,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MochiEmojiWidget(def: _kMochiMap[entry.key]!, size: 19),
                      const SizedBox(width: 4),
                      Text(
                        '${entry.value}',
                        style: TextStyle(
                          fontSize: 11.6,
                          fontWeight: FontWeight.w700,
                          color: mine.contains(entry.key)
                              ? (isDark ? const Color(0xFFEFE8FF) : const Color(0xFF5B37B8))
                              : (isDark ? const Color(0xFFEAE4FA) : const Color(0xFF2A2044)),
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

  Widget _buildMessageWidget(_ChatMessage msg, bool isDark) {
    switch (msg.kind) {
      case _MsgKind.photo:
      case _MsgKind.video:
        return _buildMediaCardBubble(msg, isDark);
      case _MsgKind.file:
        return _buildFileCardBubble(msg, isDark);
      case _MsgKind.voice:
        return _VoiceMessageBubble(
          msg: msg,
          isDark: isDark,
          isPlayingGlobal: _audioPlaying && _activeAudio.id == 'voice_${msg.id}',
          progressGlobal: _activeAudio.id == 'voice_${msg.id}' && _activeAudio.durationSec > 0
              ? (_audioElapsedSec / _activeAudio.durationSec).clamp(0.0, 1.0)
              : 0.0,
          onPlayToggle: () => _playOrToggleTrack(_AudioTrackItem(
            id: 'voice_${msg.id}',
            displayTitle: 'Voice Message · ${msg.time}',
            title: 'Voice Message',
            artist: msg.isMe ? 'You' : _partnerLabel(),
            size: '48 KB',
            duration: msg.duration.isEmpty ? '0:04' : msg.duration,
            durationSec: 4.0,
            isVoice: true,
          )),
        );
      case _MsgKind.dlFormat:
        return _DownloaderFormatBubble(
          msg: msg,
          isDark: isDark,
          onDismiss: () => _fluidDeleteMessages([msg.id]),
          onStartDownload: (isAud, qual) => _startDownloaderTask(msg, isAud, qual),
        );
      case _MsgKind.dlResult:
        return _DownloaderResultBubble(
          msg: msg,
          isDark: isDark,
          onPlay: () {
            if (msg.isAudioDownload) {
              _playOrToggleTrack(_AudioTrackItem(
                id: 'dl_${msg.id}',
                displayTitle: msg.fileName.replaceAll(RegExp(r'\.[^.]+$'), ''),
                title: msg.fileName.replaceAll(RegExp(r'\.[^.]+$'), ''),
                artist: '${msg.platform} Audio · ${msg.quality}',
                size: msg.fileSize,
                duration: msg.duration,
                durationSec: 198,
                artColorA: msg.thumbColorA,
                artColorB: msg.thumbColorB,
              ));
            } else {
              _openMediaViewer(
                _ChatMessage(
                  id: msg.id,
                  isMe: msg.isMe,
                  kind: _MsgKind.video,
                  fileName: msg.fileName,
                  fileSize: msg.fileSize,
                  duration: msg.duration,
                  thumbColorA: msg.thumbColorA,
                  thumbColorB: msg.thumbColorB,
                  time: msg.time,
                ),
                isDark,
              );
            }
          },
          onDownload: () => _saveToGallery(
            _ChatMessage(
              id: msg.id,
              isMe: msg.isMe,
              kind: msg.isAudioDownload ? _MsgKind.photo : _MsgKind.video,
              fileName: msg.fileName,
              fileSize: msg.fileSize,
              time: msg.time,
            ),
          ),
          onForward: () => _showForwardSheet(msg, isDark),
          onDelete: () => _fluidDeleteMessages([msg.id]),
        );
      case _MsgKind.sticker:
        return _buildStickerBubble(msg, isDark);
      case _MsgKind.text:
        return msg.isMe ? _buildOutgoingText(msg, isDark) : _buildIncomingText(msg, isDark);
    }
  }

  Widget _buildIncomingText(_ChatMessage msg, bool isDark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: SizedBox(
            width: 35,
            height: 35,
            child: (widget.avatarKey == 'downloader' || widget.avatarKey == 'saved')
                ? _ContactAvatar(avatarKey: widget.avatarKey!)
                : ClipOval(
                    child: widget.avatarKey != null
                        ? _ContactAvatar(avatarKey: widget.avatarKey!)
                        : const _MochiAvatarWidget(size: 35),
                  ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: _LiquidGlassSurface(
            isDark: isDark,
            borderRadius: BorderRadius.circular(25),
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildRichMochiText(msg.text, TextStyle(color: isDark ? Colors.white : const Color(0xFF16102C), fontSize: 15, height: 1.38)),
                const SizedBox(height: 4),
                Text(msg.time, style: TextStyle(color: isDark ? const Color(0xBDE2DCFF) : const Color(0xFF5A4778), fontSize: 11)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 40),
      ],
    );
  }

  Widget _buildOutgoingText(_ChatMessage msg, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const SizedBox(width: 40),
            Flexible(
              child: _LiquidGlassSurface(
                isDark: isDark,
                borderRadius: BorderRadius.circular(25),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                tintGradient: LinearGradient(
                  colors: isDark
                      ? const [Color(0x948A4CF8), Color(0x856672FC), Color(0x8538BDF8)]
                      : const [Color(0xC2925CFC), Color(0xB8867AFE), Color(0xC260AEFE)],
                ),
                child: _buildRichMochiText(msg.text, const TextStyle(color: Colors.white, fontSize: 15, height: 1.38, fontWeight: FontWeight.w500)),
              ),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Icon(Icons.done_all_rounded, size: 16, color: isDark ? const Color(0xFFA78BFA) : const Color(0xFF6B3DF2)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(right: 22),
          child: Text(msg.time, style: TextStyle(color: isDark ? const Color(0xFFB6A6DC) : const Color(0xFF6A5886), fontSize: 11)),
        ),
      ],
    );
  }

  Widget _buildStickerBubble(_ChatMessage msg, bool isDark) {
    final size = msg.mochiIds.length > 1 ? 58.0 : 84.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: msg.mochiIds.map((id) {
                final def = _kMochiMap[id] ?? _kMochiEmojis.first;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _MochiEmojiWidget(def: def, size: size),
                );
              }).toList(),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Icon(Icons.done_all_rounded, size: 16, color: isDark ? const Color(0xFFA78BFA) : const Color(0xFF6B3DF2)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(right: 22),
          child: Text(msg.time, style: TextStyle(color: isDark ? const Color(0xFFB6A6DC) : const Color(0xFF6A5886), fontSize: 11)),
        ),
      ],
    );
  }

  /// V20 INSET GLASS MEDIA CARD BUBBLE + STARRY SPOILER OVERLAY (IMAGES 1 & 2)
  Widget _buildMediaCardBubble(_ChatMessage msg, bool isDark) {
    final isVid = msg.kind == _MsgKind.video;
    final isSpoilerHidden = msg.isSpoiler && !_revealedSpoilerIds.contains(msg.id);

    return Align(
      alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 276,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withOpacity(0.45) : const Color(0xFF6C48B8).withOpacity(0.16),
              blurRadius: 26,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          padding: const EdgeInsets.fromLTRB(9, 9, 9, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                onTap: () {
                  if (_selectMode) return;
                  if (isSpoilerHidden) {
                    setState(() => _revealedSpoilerIds.add(msg.id));
                  } else {
                    _openMediaViewer(msg, isDark);
                  }
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: msg.isSpoiler ? 1.0 : (16 / 10.8),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: isSpoilerHidden ? 24.0 : 0.0,
                            sigmaY: isSpoilerHidden ? 24.0 : 0.0,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [msg.thumbColorA, msg.thumbColorB],
                              ),
                            ),
                            child: Center(
                              child: Icon(
                                isVid ? Icons.movie_filter_rounded : Icons.landscape_rounded,
                                color: Colors.white.withOpacity(0.28),
                                size: 64,
                              ),
                            ),
                          ),
                        ),
                        if (msg.isSpoiler)
                          IgnorePointer(
                            ignoring: !isSpoilerHidden,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 420),
                              curve: Curves.easeOutCubic,
                              opacity: isSpoilerHidden ? 1.0 : 0.0,
                              child: const _SpoilerStarfieldOverlay(),
                            ),
                          ),
                        if (!isSpoilerHidden) ...[
                          const Positioned(
                            top: 10,
                            right: 10,
                            child: _DownloadOrbButton(size: 35, isDark: true, isMediaOverlay: true),
                          ),
                          if (isVid)
                            const Center(
                              child: _LiquidGlassOrb(
                                size: 58,
                                isDark: true,
                                child: Padding(
                                  padding: EdgeInsets.only(left: 3),
                                  child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
                                ),
                              ),
                            ),
                          if (isVid && msg.duration.isNotEmpty)
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xB31C1638),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(msg.duration, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(3, 10, 3, 1),
                child: Row(
                  children: [
                    const _PurplePhotoDocIcon(width: 33, height: 37),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            msg.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF17102E), fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Text(msg.fileSize, style: TextStyle(color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6545B8), fontSize: 12)),
                              if (!msg.isSpoiler) ...[
                                const Spacer(),
                                Text(msg.time, style: TextStyle(color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6545B8), fontSize: 11.5)),
                                const SizedBox(width: 4),
                                Icon(Icons.done_all_rounded, size: 15, color: isDark ? const Color(0xFFA78BFA) : const Color(0xFF6B3DF2)),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (msg.isSpoiler) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 1.2,
                        height: 30,
                        color: (isDark ? const Color(0xFFC4B5FD) : const Color(0xFF805CCE)).withOpacity(0.32),
                      ),
                      const SizedBox(width: 8),
                      _SquishyTap(
                        onTap: () => setState(() {
                          if (_revealedSpoilerIds.contains(msg.id)) {
                            _revealedSpoilerIds.remove(msg.id);
                          } else {
                            _revealedSpoilerIds.add(msg.id);
                          }
                        }),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? Colors.white.withOpacity(0.14)
                                : Colors.white.withOpacity(0.56),
                            border: Border.all(color: Colors.white.withOpacity(isDark ? 0.24 : 0.72)),
                          ),
                          child: Icon(
                            isSpoilerHidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            size: 18,
                            color: isDark ? const Color(0xFFD8C2FF) : const Color(0xFF5E2EE0),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (msg.isSpoiler)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 4, 4, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(msg.time, style: TextStyle(color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6545B8), fontSize: 11.5)),
                      const SizedBox(width: 4),
                      Icon(Icons.done_all_rounded, size: 15, color: isDark ? const Color(0xFFA78BFA) : const Color(0xFF6B3DF2)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// EXACT IMAGES 4 & 5: Clean Single Liquid-Glass File Bubble + Dynamic File-Type Icon
  Widget _buildFileCardBubble(_ChatMessage msg, bool isDark) {
    return Align(
      alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 300,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withOpacity(0.48) : const Color(0xFF724EC8).withOpacity(0.18),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(30),
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
          child: Column(
                children: [
                  Row(
                    children: [
                      _DynamicFileIcon(fileName: msg.fileName, width: 44, height: 52),
                      const SizedBox(width: 12),
                      Container(
                        width: 1.2,
                        height: 40,
                        color: (isDark ? const Color(0xFFC4B5FD) : const Color(0xFF805CCE)).withOpacity(0.42),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              msg.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF10084E), fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              msg.fileSize,
                              style: TextStyle(color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6143BF), fontSize: 13.5, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      RegExp(r'\.(mp3|wav|m4a|ogg|flac)$', caseSensitive: false).hasMatch(msg.fileName)
                          ? _SquishyTap(
                              onTap: () {
                                final clean = msg.fileName.replaceAll(RegExp(r'\.[^.]+$'), '');
                                final parts = clean.split(RegExp(r'\s*[-–]\s*'));
                                final artist = parts.length > 1 ? parts.first : (msg.isMe ? 'You' : _partnerLabel());
                                final title = parts.length > 1 ? parts.sublist(1).join(' – ') : clean;
                                _playOrToggleTrack(_AudioTrackItem(
                                  id: msg.fileName.contains('Love wins all') ? 'tr_iu' : 'file_${msg.id}',
                                  displayTitle: clean.replaceAll(' - ', ' – '),
                                  title: title,
                                  artist: artist,
                                  size: msg.fileSize,
                                  duration: msg.duration.isEmpty ? '03:49' : msg.duration,
                                  durationSec: 229,
                                ));
                              },
                              child: _LiquidGlassOrb(
                                size: 46,
                                isDark: isDark,
                                accentTinted: _audioPlaying &&
                                    (_activeAudio.id == 'file_${msg.id}' ||
                                        (msg.fileName.contains('Love wins all') && _activeAudio.id == 'tr_iu')),
                                child: Icon(
                                  (_audioPlaying &&
                                          (_activeAudio.id == 'file_${msg.id}' ||
                                              (msg.fileName.contains('Love wins all') && _activeAudio.id == 'tr_iu')))
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: isDark ? Colors.white : const Color(0xFF5422D8),
                                  size: 24,
                                ),
                              ),
                            )
                          : _DownloadOrbButton(size: 46, isDark: isDark),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 6, 4, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(msg.time, style: TextStyle(color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF5B43D6), fontSize: 12, fontWeight: FontWeight.w500)),
                        const SizedBox(width: 5),
                        Icon(Icons.done_all_rounded, size: 15, color: isDark ? const Color(0xFFA78BFA) : const Color(0xFF5028E0)),
                      ],
                    ),
                  ),
                ],
              ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: _MochiJellyBubble(
        isMe: false,
        animateOnMount: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _MochiAvatarWidget(size: 35),
            const SizedBox(width: 8),
            _LiquidGlassSurface(
              isDark: isDark,
              borderRadius: BorderRadius.circular(24),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: const _MochiTypingDots(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectActionBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: _LiquidGlassSurface(
        isDark: isDark,
        borderRadius: BorderRadius.circular(32),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        mode: 4.0,
        blurSigma: 11.0,
        tintOpacity: isDark ? 0.46 : 0.34,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _SquishyTap(
              onTap: () => setState(() {
                _selectMode = false;
                _selectedIds.clear();
              }),
              child: _LiquidGlassSurface(
                isDark: isDark,
                borderRadius: BorderRadius.circular(999),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                blurSigma: 14.0,
                tintOpacity: isDark ? 0.56 : 0.34,
                child: Text('Cancel', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF1A103C), fontSize: 12.2, fontWeight: FontWeight.w700)),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: const Color(0x289A62FE),
              ),
              child: Text(
                '${_selectedIds.length}',
                style: TextStyle(color: isDark ? Colors.white : const Color(0xFF1A103C), fontSize: 12.4, fontWeight: FontWeight.w800),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SquishyTap(
                  onTap: () {
                    final picked = _messages.where((m) => _selectedIds.contains(m.id)).toList();
                    if (picked.isEmpty) return;
                    setState(() {
                      _selectMode = false;
                      _selectedIds.clear();
                    });
                    _showForwardSheet(picked.last, isDark);
                  },
                  child: _LiquidGlassSurface(
                    isDark: isDark,
                    borderRadius: BorderRadius.circular(999),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    blurSigma: 14.0,
                    tintGradient: const LinearGradient(colors: [Color(0xC2945AFE), Color(0xBD5CA8FE)]),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.forward_rounded, size: 15, color: Colors.white),
                        SizedBox(width: 4),
                        Text('Forward', style: TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _SquishyTap(
                  onTap: () => _fluidDeleteMessages(_selectedIds),
                  child: _LiquidGlassSurface(
                    isDark: isDark,
                    borderRadius: BorderRadius.circular(999),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    blurSigma: 12.0,
                    tintGradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xE6FF4C6C), Color(0xE0FF2650), Color(0xE6DC123A)],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 15, color: Colors.white),
                        SizedBox(width: 4),
                        Text('Delete', style: TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// V18 FLOATING GLASS DOCK (Gooey Liquid-Droplet Audio Cancel + Morphing Mic↔Send Button)
  Widget _buildBottomInputDock(bool isDark) {
    final isMochi = _MochiThemeScope.isMochi(context);
    final showSendIcon = _hasInputText || _isRecLocked;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _LiquidGlassSurface(
        isDark: isDark,
        borderRadius: BorderRadius.circular(32),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        mode: 4.0,
        blurSigma: 11.0,
        tintOpacity: isDark ? 0.46 : 0.34,
        child: Row(
          children: [
            Expanded(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Normal Text Composer Controls (during cancel: '+' hides for trash bin while input tray returns cleanly!)
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _isRecording ? 0.0 : 1.0,
                    child: IgnorePointer(
                      ignoring: _isRecording || _isRecCancelling,
                      child: Row(
                        children: [
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 140),
                            opacity: _isRecCancelling ? 0.0 : 1.0,
                            child: _SquishyTap(
                            onTap: () => _toggleDrawer(_DrawerMode.attach),
                            child: isMochi
                                ? Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isDark ? const Color(0xFFCFBCF3) : const Color(0xFFA388E2),
                                    ),
                                    child: AnimatedRotation(
                                      duration: const Duration(milliseconds: 400),
                                      curve: Curves.elasticOut,
                                      turns: _drawer == _DrawerMode.attach ? 0.375 : 0.0,
                                      child: Icon(Icons.add_rounded, color: isDark ? const Color(0xFF1B1726) : Colors.white, size: 22),
                                    ),
                                  )
                                : SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: _LiquidGlassSurface(
                                      isDark: isDark,
                                      borderRadius: BorderRadius.circular(999),
                                      blurSigma: 24.0,
                                      tintGradient: LinearGradient(
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight,
                                        colors: isDark
                                            ? const [Color(0xA88A4CF8), Color(0x9E6672FC), Color(0xA338BDF8)]
                                            : const [Color(0xBD925CFC), Color(0xB87486FE), Color(0xBD5CAEFE)],
                                      ),
                                      child: Center(
                                        child: AnimatedRotation(
                                          duration: const Duration(milliseconds: 400),
                                          curve: Curves.elasticOut,
                                          turns: _drawer == _DrawerMode.attach ? 0.375 : 0.0,
                                          child: const Icon(
                                            Icons.add_rounded,
                                            color: Colors.white,
                                            size: 21,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.only(left: 14, right: 6),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0x47080812)
                                    : Colors.white.withOpacity(0.28),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: Colors.white.withOpacity(isDark ? 0.14 : 0.42),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _inputCtrl,
                                      onSubmitted: (_) => _sendMessage(),
                                      style: TextStyle(
                                        color: isDark ? Colors.white : const Color(0xFF181030),
                                        fontSize: 14.5,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Type a message...',
                                        hintStyle: TextStyle(
                                          color: isDark
                                              ? const Color(0xA3E2E0F8)
                                              : const Color(0xFF68598A),
                                        ),
                                        border: InputBorder.none,
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                                      ),
                                    ),
                                  ),
                                  _AnimatedIconTap(
                                    animKind: _IconAnimKind.emojiWiggle,
                                    onTap: () => _toggleDrawer(_DrawerMode.emoji),
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Icon(
                                        Icons.sentiment_satisfied_alt_rounded,
                                        color: isDark ? const Color(0xFFE2DAFF) : const Color(0xFF5C32BE),
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Active Recording Bar (timer stays pinned on left while button & hint slide left, ZERO overlap!)
                  if (_isRecording && !_isRecCancelling)
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFFFF3B6C),
                                boxShadow: [BoxShadow(color: Color(0xB3FF3B6C), blurRadius: 8)],
                              ),
                            ),
                            const SizedBox(width: 9),
                            Text(
                              _formatRecDuration(_recElapsedMs),
                              style: TextStyle(
                                color: isDark ? Colors.white : const Color(0xFF181030),
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _isRecLocked
                                  ? GestureDetector(
                                      onTap: _cancelVoiceRecording,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: const Color(0x2EFF4B7D),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          'Cancel',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: isDark ? const Color(0xFFFF8AA8) : const Color(0xFFE11D48),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    )
                                  : Opacity(
                                      opacity: (1.0 - (_recDragDx.abs() / 92.0)).clamp(0.0, 1.0),
                                      child: Transform.translate(
                                        offset: Offset(_recDragDx * 0.52, 0),
                                        child: Text(
                                          '‹ Slide to cancel',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: isDark ? Colors.white60 : const Color(0xFF68598A),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                          ),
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
            const SizedBox(width: 9),
            // Exact V11 Purple Action Button with Smooth Mic <-> Send Morph + Hold/Slide Recording
            GestureDetector(
              onTap: () {
                if (_isRecLocked) {
                  if (_recLockedAt != null && DateTime.now().difference(_recLockedAt!).inMilliseconds < 420) return;
                  _finishVoiceRecording();
                } else if (_hasInputText) {
                  _sendBtnCtrl.forward(from: 0);
                  _sendMessage();
                }
              },
              onLongPressStart: (_) {
                if (!_hasInputText && !_isRecLocked) _startVoiceRecording();
              },
              onLongPressMoveUpdate: (details) {
                if (!_isRecording || _isRecLocked) return;
                final dx = details.offsetFromOrigin.dx;
                final dy = details.offsetFromOrigin.dy;
                if (dy.abs() > dx.abs() && dy < -8) {
                  if (dy <= -46) {
                    setState(() {
                      _isRecLocked = true;
                      _recLockedAt = DateTime.now();
                      _recDragDx = 0.0;
                    });
                  }
                  return;
                }
                setState(() => _recDragDx = dx.clamp(-124.0, 0.0));
                if (dx <= -114) {
                  _cancelVoiceRecording();
                }
              },
              onLongPressEnd: (_) {
                if (_isRecording && !_isRecLocked) _finishVoiceRecording();
              },
              child: AnimatedBuilder(
                animation: Listenable.merge([_sendBtnCtrl, _recCancelCtrl]),
                builder: (context, child) {
                  final t = _sendBtnCtrl.value;
                  double sx = t == 0 ? 1.0 : 1.0 + 0.14 * math.exp(-5.0 * t) * math.sin(t * math.pi * 2.8);
                  double sy = t == 0 ? 1.0 : 1.0 - 0.14 * math.exp(-5.0 * t) * math.sin(t * math.pi * 2.8);
                  double dx = 0.0;
                  double op = 1.0;

                  if (_isRecording && !_isRecLocked) {
                    final p = (_recDragDx.abs() / 114.0).clamp(0.0, 1.0);
                    dx = _recDragDx;
                    sx *= (1.28 + 0.16 * p);
                    sy *= (1.28 - 0.11 * p);
                  } else if (_isRecCancelling) {
                    // Instantly liquefied at drag spot -> resting Mic springs back on right edge after 150ms!
                    final ct = _recCancelCtrl.value;
                    if (ct < 0.16) {
                      op = 0.0;
                      sx = 0.3; sy = 0.3;
                    } else {
                      final pop = Curves.easeOutBack.transform(((ct - 0.16) / 0.32).clamp(0.0, 1.0));
                      op = ((ct - 0.16) / 0.16).clamp(0.0, 1.0);
                      sx = 0.35 + 0.65 * pop;
                      sy = 0.35 + 0.65 * pop;
                    }
                  }

                  return Opacity(
                    opacity: op,
                    child: Transform.translate(
                      offset: Offset(dx, 0),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.diagonal3Values(sx, sy, 1.0),
                        child: child,
                      ),
                    ),
                  );
                },
                  child: isMochi
                      ? Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark ? const Color(0xFFCFBCF3) : const Color(0xFFA388E2),
                          ),
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 280),
                              switchInCurve: Curves.easeOutBack,
                              switchOutCurve: Curves.easeInCubic,
                              child: showSendIcon
                                  ? Icon(Icons.send_rounded, key: const ValueKey('send_m'), color: isDark ? const Color(0xFF1B1726) : Colors.white, size: 19)
                                  : Icon(Icons.mic_none_rounded, key: const ValueKey('mic_m'), color: isDark ? const Color(0xFF1B1726) : Colors.white, size: 22),
                            ),
                          ),
                        )
                      : SizedBox(
                          width: 40,
                          height: 40,
                          child: _LiquidGlassSurface(
                            isDark: isDark,
                            borderRadius: BorderRadius.circular(999),
                            blurSigma: 24.0,
                            tintGradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: _isRecording
                                  ? const [Color(0xC7925CFC), Color(0xBD7486FE), Color(0xC238BDF8)]
                                  : (isDark
                                      ? const [Color(0xA88A4CF8), Color(0x9E6672FC), Color(0xA338BDF8)]
                                      : const [Color(0xBD925CFC), Color(0xB87486FE), Color(0xBD5CAEFE)]),
                            ),
                            child: Center(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                switchInCurve: Curves.easeOutBack,
                                switchOutCurve: Curves.easeInCubic,
                                transitionBuilder: (child, anim) => FadeTransition(
                                  opacity: anim,
                                  child: ScaleTransition(
                                    scale: Tween<double>(begin: 0.45, end: 1.0).animate(anim),
                                    child: RotationTransition(
                                      turns: Tween<double>(begin: -0.08, end: 0.0).animate(anim),
                                      child: child,
                                    ),
                                  ),
                                ),
                                child: showSendIcon
                                    ? const Padding(
                                        key: ValueKey('send'),
                                        padding: EdgeInsets.only(right: 1, top: 1),
                                        child: _OutlinedPaperPlaneIcon(size: 19),
                                      )
                                    : const Icon(
                                        Icons.mic_none_rounded,
                                        key: ValueKey('mic'),
                                        color: Colors.white,
                                        size: 22,
                                      ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
          if (_isRecCancelling)
            Positioned(
              left: 0,
              right: 0,
              top: -54,
              bottom: 0,
              child: IgnorePointer(
                child: _LiquidCancelStageOverlay(
                  animation: _recCancelCtrl,
                  isDark: isDark,
                  originDx: _recCancelOriginDx,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// V24 Zero-Glitch Spring-Animated Bottom Drawer Host (Fixed-Height OverflowBox -> ZERO Reflow/Blink!)
  Widget _buildAnimatedDrawer(bool isDark) {
    return AnimatedBuilder(
      animation: _drawerHeightSpring,
      builder: (context, _) {
        final h = _drawerHeightSpring.value.clamp(0.0, 420.0);
        if (h <= 0.5 && _drawer == _DrawerMode.none) return const SizedBox.shrink();
        final showMode = _drawer != _DrawerMode.none ? _drawer : _lastDrawer;
        final fullH = showMode == _DrawerMode.emoji ? 376.0 : 352.0;
        final p = (h / fullH).clamp(0.0, 1.0);

        return SizedBox(
          height: h,
          width: double.infinity,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: fullH,
              maxHeight: fullH,
              child: Opacity(
                opacity: (p * 3.2).clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, (1.0 - p) * 14.0),
                  child: _MochiThemeScope.isSoftFluid(context)
                      ? _LiquidGlassSurface(
                          isDark: isDark,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                          blurSigma: 22.0,
                          tintOpacity: isDark ? 0.18 : 0.24,
                          child: showMode == _DrawerMode.emoji
                              ? _buildMochiEmojiSheet(isDark)
                              : _buildAttachmentSheet(isDark),
                        )
                      : ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                            child: showMode == _DrawerMode.emoji
                                ? _buildMochiEmojiSheet(isDark)
                                : _buildAttachmentSheet(isDark),
                          ),
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// EXACT IMAGE 1: Custom Mochi Emoji Sheet
  Widget _buildMochiEmojiSheet(bool isDark) {
    final iconCol = isDark ? const Color(0xFFC4B5FD) : const Color(0xFF5C32B8);
    final items = _emojiCat == 'all'
        ? _kMochiEmojis
        : _kMochiEmojis.where((m) => m.cats.contains(_emojiCat)).toList();

    const topIcons = [
      (Icons.access_time_rounded, 'all'),
      (Icons.sentiment_satisfied_outlined, 'all'),
      (Icons.pets_rounded, 'cute'),
      (Icons.sticky_note_2_outlined, 'react'),
      (Icons.star_border_rounded, 'fav'),
      (Icons.add_rounded, 'all'),
    ];
    const botIcons = [
      (Icons.face_retouching_natural_rounded, 'all'),
      (Icons.favorite_border_rounded, 'fav'),
      (Icons.card_giftcard_rounded, 'cute'),
      (Icons.auto_awesome_outlined, 'react'),
      (Icons.redeem_rounded, 'cute'),
      (Icons.outlined_flag_rounded, 'all'),
    ];

    final isSoftFluid = _MochiThemeScope.isSoftFluid(context);
    return Container(
      decoration: isSoftFluid
          ? null
          : BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [const Color(0xA60E0E18), const Color(0xBD0A0A14)]
                    : [const Color(0x9EFFFFFF), const Color(0xB0F6F8FF)],
              ),
              border: Border(top: BorderSide(color: Colors.white.withOpacity(0.45), width: 1.2)),
            ),
      child: Column(
        children: [
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(top: 8, bottom: 6),
            decoration: BoxDecoration(
              color: (isDark ? const Color(0xFFC4B5FD) : const Color(0xFF8B72C4)).withOpacity(0.42),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Row(
            children: List.generate(topIcons.length, (i) {
              final (ic, cat) = topIcons[i];
              final active = _emojiTab == i;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() {
                    _emojiTab = i;
                    _emojiCat = cat;
                  }),
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: active ? const Color(0xFF7C3AED) : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Icon(ic, color: iconCol.withOpacity(active ? 1.0 : 0.65), size: 22),
                  ),
                ),
              );
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 14, 6),
            child: Row(
              children: [
                Icon(Icons.mood_rounded, color: iconCol, size: 22),
                const SizedBox(width: 8),
                Text(
                  _stickerMode ? 'Mochi Stickers' : 'Mochi Emoji',
                  style: TextStyle(color: isDark ? Colors.white : const Color(0xFF221445), fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                _SquishyTap(
                  onTap: () => setState(() => _stickerMode = !_stickerMode),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: _stickerMode ? const LinearGradient(colors: [Color(0xFF9333EA), Color(0xFF6366F1)]) : null,
                      color: _stickerMode ? null : Colors.white.withOpacity(isDark ? 0.12 : 0.56),
                      border: Border.all(color: Colors.white.withOpacity(isDark ? 0.24 : 0.85)),
                    ),
                    child: Text(
                      _stickerMode ? 'Emoji Mode ›' : 'Stickers ›',
                      style: TextStyle(
                        color: _stickerMode ? Colors.white : iconCol,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 8,
                crossAxisSpacing: 6,
              ),
              itemCount: items.length,
              itemBuilder: (_, idx) {
                final m = items[idx];
                return _SquishyTap(
                  onTap: () => _onMochiPicked(m),
                  child: _MochiEmojiWidget(def: m, size: 54),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(isDark ? 0.08 : 0.56),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withOpacity(isDark ? 0.18 : 0.85)),
              ),
              child: Row(
                children: List.generate(botIcons.length, (i) {
                  final (ic, cat) = botIcons[i];
                  final active = _bottomPack == i;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _bottomPack = i;
                        _emojiCat = cat;
                      }),
                      child: Container(
                        height: 34,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: active
                              ? (isDark ? const Color(0x73934AFC) : const Color(0x75C2AEFF))
                              : Colors.transparent,
                        ),
                        child: Icon(ic, color: iconCol, size: 20),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// EXACT IMAGE 2: Frosted Purple-Lavender Attachment Sheet (All / Photos / Videos / Files)
  Widget _buildAttachmentSheet(bool isDark) {
    // ignore: unused_element
    Widget filterPill(_AttachFilter f, String label, IconData ic) {
      final active = _attachFilter == f;
      final fg = active
          ? (isDark ? Colors.white : const Color(0xFF140D68))
          : (isDark ? Colors.white.withOpacity(0.76) : const Color(0xFF221066));
      return Expanded(
        child: _SquishyTap(
          onTap: () => setState(() => _attachFilter = f),
          child: SizedBox(
            height: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  active && f == _AttachFilter.all ? Icons.photo_rounded : ic,
                  size: 16,
                  color: fg,
                ),
                const SizedBox(width: 5),
                Text(label, style: TextStyle(fontSize: 12.8, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: fg)),
              ],
            ),
          ),
        ),
      );
    }

    final mediaList = _attachFilter == _AttachFilter.all
        ? _kGalleryMedia
        : _kGalleryMedia.where((m) => _attachFilter == _AttachFilter.videos ? m.isVideo : !m.isVideo).toList();

    final isSoftFluid = _MochiThemeScope.isSoftFluid(context);
    return Container(
      decoration: isSoftFluid
          ? null
          : BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [const Color(0xA80E0E18), const Color(0xBF0A0A14)]
                    : [const Color(0x9E8E52E4), const Color(0x96CCB8FE), const Color(0xB0F2F5FF)],
              ),
              border: Border(top: BorderSide(color: Colors.white.withOpacity(0.45), width: 1.2)),
            ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
            child: _DraggableLiquidGlassSwitch(
              isDark: isDark,
              selectedIndex: _attachFilter.index,
              items: const [
                ('All', Icons.photo_library_outlined),
                ('Photos', Icons.image_outlined),
                ('Videos', Icons.smart_display_outlined),
                ('Files', Icons.description_outlined),
              ],
              onChanged: (idx) => setState(() => _attachFilter = _AttachFilter.values[idx]),
            ),
          ),
          if (_attachFilter != _AttachFilter.files)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedMediaIndices.isNotEmpty
                          ? '${_selectedMediaIndices.length} selected${_attachSpoilerMode ? ' · Spoiler' : ''}'
                          : (_attachSpoilerMode ? 'Tap photo/video to send as Spoiler' : 'Tap to send · Circle to select'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF281668),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _SquishyTap(
                    onTap: () => setState(() => _attachSpoilerMode = !_attachSpoilerMode),
                    child: Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: _attachSpoilerMode
                            ? const LinearGradient(colors: [Color(0xFF9F64FD), Color(0xFF6E3BF5)])
                            : null,
                        color: _attachSpoilerMode
                            ? null
                            : Colors.white.withOpacity(isDark ? 0.12 : 0.44),
                        border: Border.all(color: Colors.white.withOpacity(isDark ? 0.24 : 0.68)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.visibility_off_outlined,
                            size: 14,
                            color: _attachSpoilerMode
                                ? Colors.white
                                : (isDark ? Colors.white : const Color(0xFF221066)),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _attachSpoilerMode ? 'Spoiler ON' : 'Spoiler',
                            style: TextStyle(
                              color: _attachSpoilerMode
                                  ? Colors.white
                                  : (isDark ? Colors.white : const Color(0xFF221066)),
                              fontSize: 11.8,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_selectedMediaIndices.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    _SquishyTap(
                      onTap: () => _sendSelectedMediaList(mediaList),
                      child: Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(colors: [Color(0xFFA376FE), Color(0xFF753CF6)]),
                        ),
                        child: Center(
                          child: Text(
                            'Send (${_selectedMediaIndices.length})',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          Expanded(
            child: _attachFilter == _AttachFilter.files
                ? ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
                    itemCount: _kSampleFiles.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final (name, size) = _kSampleFiles[idx];
                      return _SquishyTap(
                        onTap: () => _sendFile(name, size),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            color: Colors.white.withOpacity(isDark ? 0.10 : 0.50),
                            border: Border.all(color: Colors.white.withOpacity(isDark ? 0.18 : 0.72)),
                          ),
                          child: Row(
                            children: [
                              _DynamicFileIcon(fileName: name, width: 34, height: 40),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name, style: TextStyle(color: isDark ? Colors.white : const Color(0xFF17102E), fontSize: 13.5, fontWeight: FontWeight.w600)),
                                    Text('$size · Tap to send', style: TextStyle(color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6545B8), fontSize: 11.5)),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: const LinearGradient(colors: [Color(0xFF9333EA), Color(0xFF6366F1)]),
                                ),
                                child: const Text('Send', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 2, 10, 16),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 7,
                      crossAxisSpacing: 7,
                      childAspectRatio: 0.94,
                    ),
                    itemCount: mediaList.length,
                    itemBuilder: (_, idx) {
                      final m = mediaList[idx];
                      final selPos = _selectedMediaIndices.indexOf(idx);
                      final isSel = selPos != -1;
                      final showSpoilerPrev = _attachSpoilerMode && (_selectedMediaIndices.isEmpty || isSel);
                      return _SquishyTap(
                        onTap: () {
                          if (_selectedMediaIndices.isNotEmpty) {
                            setState(() {
                              if (isSel) {
                                _selectedMediaIndices.remove(idx);
                              } else {
                                _selectedMediaIndices.add(idx);
                              }
                            });
                          } else {
                            _openMediaEditor(m, isDark);
                          }
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ImageFiltered(
                                imageFilter: ui.ImageFilter.blur(
                                  sigmaX: showSpoilerPrev ? 8.0 : 0.0,
                                  sigmaY: showSpoilerPrev ? 8.0 : 0.0,
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [m.c1, m.c2],
                                    ),
                                  ),
                                  child: Icon(
                                    m.isVideo ? Icons.movie_creation_outlined : Icons.photo_outlined,
                                    color: Colors.white.withOpacity(0.32),
                                    size: 36,
                                  ),
                                ),
                              ),
                              if (showSpoilerPrev)
                                Container(
                                  color: const Color(0x4D7B48E8),
                                  child: const Center(
                                    child: Icon(Icons.visibility_off_outlined, color: Colors.white, size: 22),
                                  ),
                                ),
                              Positioned(
                                top: 6,
                                left: 6,
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    if (isSel) {
                                      _selectedMediaIndices.remove(idx);
                                    } else {
                                      _selectedMediaIndices.add(idx);
                                    }
                                  }),
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: isSel
                                          ? const LinearGradient(colors: [Color(0xFF9F64FD), Color(0xFF58B8FE)])
                                          : null,
                                      color: isSel ? null : const Color(0x52140C2E),
                                      border: Border.all(color: Colors.white, width: 1.6),
                                    ),
                                    child: Center(
                                      child: isSel
                                          ? Text('${selPos + 1}', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800))
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Container(
                                  width: 25,
                                  height: 25,
                                  decoration: BoxDecoration(
                                    shape: m.isVideo ? BoxShape.circle : BoxShape.rectangle,
                                    borderRadius: m.isVideo ? null : BorderRadius.circular(7),
                                    color: m.isVideo ? const Color(0xD62C1266) : const Color(0xA82E1860),
                                    border: Border.all(color: Colors.white.withOpacity(0.36)),
                                  ),
                                  child: Icon(m.isVideo ? Icons.play_arrow_rounded : Icons.photo_rounded, color: Colors.white, size: 14),
                                ),
                              ),
                              Positioned(
                                left: 6,
                                bottom: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xA3141028),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    m.isVideo ? m.dur.replaceFirst(RegExp(r'^0'), '') : m.size,
                                    style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// V23 UNIFIED SINGLE-SURFACE SQUISHY SPRING AUDIO PLAYER (PILL <-> FLOATING CARD)
  /// - Single persistent Mochi Glass surface (ZERO mid-air disappearance, ZERO blur flash!)
  /// - Tight ~5px spacing right below compact header
  /// - All Play/Pause, Close & Minimize buttons use Mochi Glass Orb + Accent/Rose Tint + Squishy Tap!
  Widget _buildUnifiedMorphingAudioPlayer(bool isDark) {
    return AnimatedBuilder(
      animation: Listenable.merge([_audioMorphSpring, _audioVisSpring, _audioSquishSpring, _shelfMorphSpring]),
      builder: (context, _) {
        final v = _audioVisSpring.value;
        final vClamped = v.clamp(0.0, 1.0);
        if (vClamped <= 0.008) return const SizedBox.shrink();

        final m = _audioMorphSpring.value;
        final mClamped = m.clamp(0.0, 1.0);
        final q = _audioSquishSpring.value;
        final progress = _activeAudio.durationSec > 0
            ? (_audioElapsedSec / _activeAudio.durationSec).clamp(0.0, 1.0)
            : 0.0;
        final topAnchor = MediaQuery.of(context).padding.top + 63.0 + ((_callActive && _callMinimized) ? 50.0 : 0.0);

        final compactOp = (1.0 - mClamped * 2.5).clamp(0.0, 1.0);
        final expandedOp = ((mClamped - 0.14) / 0.56).clamp(0.0, 1.0);
        final bdOp = (mClamped * vClamped).clamp(0.0, 1.0);

        final entryScale = 0.88 + 0.12 * v;
        final entryY = (1.0 - v) * -18.0;
        final sx = (entryScale * (1.0 - q * 0.052)).clamp(0.76, 1.18);
        final sy = (entryScale * (1.0 + q * 0.062)).clamp(0.76, 1.18);
        final curLeft = ui.lerpDouble(16.0, 10.0, mClamped)!;
        final curRight = ui.lerpDouble(72.0, 10.0, mClamped)!;
        final shelfHide = _shelfMorphSpring.value.clamp(0.0, 1.0);
        final effV = (vClamped * (1.0 - shelfHide * 0.92)).clamp(0.0, 1.0);

        return LayoutBuilder(
          builder: (context, constraints) {
            final targetHeight = math.min(566.0, math.max(330.0, constraints.maxHeight - topAnchor - 28.0));
            final currentHeight = math.max(44.0, 48.0 + (targetHeight - 48.0) * m);
            final currentRadius = ui.lerpDouble(24.0, 32.0, mClamped)!;

            return Stack(
              children: [
                // 1. Dreamy Blurred Chat Backdrop (Constant Blur, Opacity-Only Fade -> Zero Flicker!)
                if (bdOp > 0.008)
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: m <= 0.25,
                      child: GestureDetector(
                        onTap: _closeAudioSheet,
                        child: Opacity(
                          opacity: bdOp,
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0),
                            child: Container(
                              color: isDark
                                  ? const Color(0x61080516)
                                  : const Color(0x29361C7E),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 2. ONE SINGLE Persistent Mochi Glass Morphing Container (Dynamic-Island Pill <-> Floating Card)
                Positioned(
                  top: topAnchor,
                  left: curLeft,
                  right: curRight,
                  height: currentHeight,
                  child: IgnorePointer(
                    ignoring: effV < 0.35,
                    child: Opacity(
                      opacity: effV,
                      child: Transform.translate(
                        offset: Offset(0, entryY),
                        child: Transform(
                          alignment: Alignment.topCenter,
                          transform: Matrix4.diagonal3Values(sx, sy, 1.0),
                          child: _LiquidGlassSurface(
                            isDark: isDark,
                            borderRadius: BorderRadius.circular(currentRadius),
                            blurSigma: 26.0,
                            tintOpacity: isDark ? 0.72 : 0.60,
                            lift: 0.45 * mClamped,
                            child: Stack(
                              children: [
                                // Layer B: Maximized Floating Audio Card (Fixed targetHeight -> ZERO internal reflow!)
                                if (expandedOp > 0.008)
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    right: 0,
                                    height: targetHeight,
                                    child: IgnorePointer(
                                      ignoring: m <= 0.42,
                                      child: Opacity(
                                        opacity: expandedOp,
                                        child: Transform.translate(
                                          offset: Offset(0, (1.0 - mClamped) * -14.0),
                                          child: Transform.scale(
                                            alignment: Alignment.topCenter,
                                            scale: 0.90 + 0.10 * mClamped,
                                            child: Column(
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                                                child: Row(
                                                  children: [
                                                    const Icon(Icons.music_note_rounded, color: Color(0xFF6B32EE), size: 22),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      'Downloaded Audio',
                                                      style: TextStyle(
                                                        color: isDark ? Colors.white : const Color(0xFF180E34),
                                                        fontSize: 16.0,
                                                        fontWeight: FontWeight.w700,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        borderRadius: BorderRadius.circular(999),
                                                        color: const Color(0x288A54F8),
                                                      ),
                                                      child: Text(
                                                        '${_downloadedAudios.length}',
                                                        style: TextStyle(
                                                          color: isDark ? const Color(0xFFD8C2FF) : const Color(0xFF6B32EE),
                                                          fontSize: 11.2,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                    const Spacer(),
                                                    _SquishyTap(
                                                      onTap: _closeAudioSheet,
                                                      child: _LiquidGlassOrb(
                                                        size: 34,
                                                        isDark: isDark,
                                                        child: Icon(
                                                          Icons.keyboard_arrow_down_rounded,
                                                          color: isDark ? Colors.white : const Color(0xFF3A1E8A),
                                                          size: 22,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              // Scrollable Track List + Smooth Bottom Blur Fade behind Floating Now-Playing Bar
                                              Expanded(
                                                child: Stack(
                                                  children: [
                                                    Positioned.fill(
                                                      child: ShaderMask(
                                                        shaderCallback: (bounds) => const LinearGradient(
                                                          begin: Alignment.topCenter,
                                                          end: Alignment.bottomCenter,
                                                          colors: [
                                                            Colors.transparent,
                                                            Colors.black,
                                                            Colors.black,
                                                            Color(0x78000000),
                                                            Colors.transparent,
                                                          ],
                                                          stops: [0.0, 0.03, 0.76, 0.86, 0.97],
                                                        ).createShader(bounds),
                                                        blendMode: BlendMode.dstIn,
                                                        child: ListView.separated(
                                                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 102),
                                                          physics: const BouncingScrollPhysics(),
                                                          itemCount: _downloadedAudios.length,
                                                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                                                          itemBuilder: (_, idx) {
                                                            final tr = _downloadedAudios[idx];
                                                            final isCur = _activeAudio.id == tr.id;
                                                            final isPlay = isCur && _audioPlaying;
                                                            return GestureDetector(
                                                              onTap: () => _playOrToggleTrack(tr),
                                                              child: _LiquidGlassSurface(
                                                                isDark: isDark,
                                                                borderRadius: BorderRadius.circular(22),
                                                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                                                                blurSigma: 6.0,
                                                                tintGradient: isCur
                                                                    ? LinearGradient(
                                                                        colors: isDark
                                                                            ? const [Color(0x479258FC), Color(0x335C72FC), Color(0xAD161230)]
                                                                            : const [Color(0x339A68FE), Color(0x29728EFE), Color(0x8FFFFFFF)],
                                                                      )
                                                                    : null,
                                                                tintOpacity: isDark ? 0.50 : 0.42,
                                                                child: Row(
                                                                  children: [
                                                                    Container(
                                                                      width: 44,
                                                                      height: 44,
                                                                      decoration: BoxDecoration(
                                                                        borderRadius: BorderRadius.circular(14),
                                                                        gradient: isPlay
                                                                            ? const LinearGradient(colors: [Color(0xCC925CFC), Color(0xC27486FE), Color(0xCC5CAEFE)])
                                                                            : null,
                                                                        color: isPlay
                                                                            ? null
                                                                            : (isDark ? const Color(0x2EA376FE) : Colors.white.withOpacity(0.50)),
                                                                        border: Border.all(color: Colors.white.withOpacity(isDark ? 0.22 : 0.62)),
                                                                      ),
                                                                      child: Icon(
                                                                        tr.isVoice ? Icons.mic_rounded : Icons.music_note_rounded,
                                                                        color: isPlay
                                                                            ? Colors.white
                                                                            : (isDark ? const Color(0xFFD8C2FF) : const Color(0xFF5E2AE0)),
                                                                        size: 21,
                                                                      ),
                                                                    ),
                                                                    const SizedBox(width: 11),
                                                                    Expanded(
                                                                      child: Column(
                                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                                        children: [
                                                                          Text(
                                                                            tr.displayTitle,
                                                                            maxLines: 1,
                                                                            overflow: TextOverflow.ellipsis,
                                                                            style: TextStyle(
                                                                              color: isDark ? Colors.white : const Color(0xFF110A38),
                                                                              fontSize: 14.2,
                                                                              fontWeight: FontWeight.w600,
                                                                            ),
                                                                          ),
                                                                          const SizedBox(height: 3),
                                                                          Text(
                                                                            '${tr.size} • ${tr.duration}',
                                                                            style: TextStyle(
                                                                              color: isDark ? Colors.white70 : const Color(0xFF5034AC),
                                                                              fontSize: 12.0,
                                                                            ),
                                                                          ),
                                                                        ],
                                                                      ),
                                                                    ),
                                                                    _SquishyTap(
                                                                      onTap: () => _playOrToggleTrack(tr),
                                                                      child: _LiquidGlassOrb(
                                                                        size: 38,
                                                                        isDark: isDark,
                                                                        accentTinted: isPlay,
                                                                        child: Icon(
                                                                          isPlay ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                                                          color: isPlay
                                                                              ? Colors.white
                                                                              : (isDark ? Colors.white : const Color(0xFF4622D4)),
                                                                          size: 19,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                    const SizedBox(width: 4),
                                                                    Icon(Icons.more_vert_rounded, size: 17, color: isDark ? Colors.white60 : const Color(0xFF5034AC)),
                                                                  ],
                                                                ),
                                                              ),
                                                            );
                                                          },
                                                        ),
                                                      ),
                                                    ),
                                                    // Progressive Bottom Blur-Fade Veil above Now-Playing Bar
                                                    Positioned(
                                                      left: 0,
                                                      right: 0,
                                                      bottom: 0,
                                                      height: 112,
                                                      child: IgnorePointer(
                                                        child: ShaderMask(
                                                          shaderCallback: (bounds) => const LinearGradient(
                                                            begin: Alignment.bottomCenter,
                                                            end: Alignment.topCenter,
                                                            colors: [Colors.black, Colors.black, Color(0x88000000), Colors.transparent],
                                                            stops: [0.0, 0.52, 0.78, 1.0],
                                                          ).createShader(bounds),
                                                          blendMode: BlendMode.dstIn,
                                                          child: ClipRect(
                                                            child: BackdropFilter(
                                                              filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                                                              child: Container(
                                                                decoration: BoxDecoration(
                                                                  gradient: LinearGradient(
                                                                    begin: Alignment.bottomCenter,
                                                                    end: Alignment.topCenter,
                                                                    colors: isDark
                                                                        ? const [Color(0xCC100C24), Color(0x52100C24), Color(0x00100C24)]
                                                                        : const [Color(0xB3F4EEFF), Color(0x47F4EEFF), Color(0x00F4EEFF)],
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    // Floating Bottom Now-Playing Bar with Mochi Glass Tint Orbs!
                                                    Positioned(
                                                      left: 10,
                                                      right: 10,
                                                      bottom: 10,
                                                      child: _LiquidGlassSurface(
                                                        isDark: isDark,
                                                        borderRadius: BorderRadius.circular(24),
                                                        padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                                                        blurSigma: 8.0,
                                                        tintOpacity: isDark ? 0.82 : 0.70,
                                                        child: Row(
                                                          children: [
                                                            Container(
                                                              width: 46,
                                                              height: 46,
                                                              decoration: BoxDecoration(
                                                                borderRadius: BorderRadius.circular(14),
                                                                gradient: LinearGradient(
                                                                  begin: Alignment.topLeft,
                                                                  end: Alignment.bottomRight,
                                                                  colors: [_activeAudio.artColorA, _activeAudio.artColorB],
                                                                ),
                                                              ),
                                                              child: Icon(
                                                                _activeAudio.isVoice ? Icons.mic_rounded : Icons.headphones_rounded,
                                                                color: Colors.white,
                                                                size: 23,
                                                              ),
                                                            ),
                                                            const SizedBox(width: 10),
                                                            Expanded(
                                                              child: Column(
                                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                                mainAxisSize: MainAxisSize.min,
                                                                children: [
                                                                  Text(
                                                                    _activeAudio.title,
                                                                    maxLines: 1,
                                                                    overflow: TextOverflow.ellipsis,
                                                                    style: TextStyle(
                                                                      color: isDark ? Colors.white : const Color(0xFF110A38),
                                                                      fontSize: 14.4,
                                                                      fontWeight: FontWeight.w700,
                                                                    ),
                                                                  ),
                                                                  Row(
                                                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                                    children: [
                                                                      Text(
                                                                        _activeAudio.artist,
                                                                        style: TextStyle(
                                                                          color: isDark ? Colors.white70 : const Color(0xFF5034AC),
                                                                          fontSize: 11.8,
                                                                        ),
                                                                      ),
                                                                      Text(
                                                                        '${_fmtAudioSec(_audioElapsedSec)} / ${_fmtAudioSec(_activeAudio.durationSec)}',
                                                                        style: TextStyle(
                                                                          color: isDark ? Colors.white70 : const Color(0xFF5034AC),
                                                                          fontSize: 11.2,
                                                                        ),
                                                                      ),
                                                                    ],
                                                                  ),
                                                                  const SizedBox(height: 4),
                                                                  ClipRRect(
                                                                    borderRadius: BorderRadius.circular(99),
                                                                    child: LinearProgressIndicator(
                                                                      value: progress,
                                                                      minHeight: 3.5,
                                                                      backgroundColor: const Color(0x287C3AED),
                                                                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF9F64FD)),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                            const SizedBox(width: 8),
                                                            _SquishyTap(
                                                              onTap: _toggleGlobalAudioPlay,
                                                              child: _LiquidGlassOrb(
                                                                size: 36,
                                                                isDark: isDark,
                                                                accentTinted: _audioPlaying,
                                                                child: Icon(
                                                                  _audioPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                                                  color: _audioPlaying
                                                                      ? Colors.white
                                                                      : (isDark ? Colors.white : const Color(0xFF4622D4)),
                                                                  size: 20,
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(width: 7),
                                                            _SquishyTap(
                                                              onTap: _closeAudioSheet,
                                                              child: _LiquidGlassOrb(
                                                                size: 36,
                                                                isDark: isDark,
                                                                child: Icon(
                                                                  Icons.playlist_play_rounded,
                                                                  color: isDark ? const Color(0xFFD8C2FF) : const Color(0xFF5C28E6),
                                                                  size: 21,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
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
                                    ),
                                  ),

                                // Layer A: Compact Floating Pill View (Crossfades cleanly on top of the SAME surface!)
                                if (compactOp > 0.008)
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    right: 0,
                                    height: 48,
                                    child: IgnorePointer(
                                      ignoring: m >= 0.45,
                                      child: Opacity(
                                        opacity: compactOp,
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: _openAudioSheet,
                                          child: Stack(
                                            children: [
                                              // V24 Video_1.mp4-Style Flowing Bottom Ambient Aurora Gradient
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: _MiniBottomAuroraGlow(playing: _audioPlaying, isDark: isDark),
                                                ),
                                              ),
                                              Padding(
                                                padding: const EdgeInsets.fromLTRB(6, 5, 7, 5),
                                                child: Row(
                                                  children: [
                                                    Container(
                                                      width: 36,
                                                      height: 36,
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
                                                        gradient: LinearGradient(
                                                          begin: Alignment.topLeft,
                                                          end: Alignment.bottomRight,
                                                          colors: [_activeAudio.artColorA, _activeAudio.artColorB],
                                                        ),
                                                        border: Border.all(color: Colors.white.withOpacity(0.48), width: 1.0),
                                                      ),
                                                      child: Icon(
                                                        _activeAudio.isVoice ? Icons.mic_rounded : Icons.music_note_rounded,
                                                        color: Colors.white,
                                                        size: 18,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 9),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        mainAxisAlignment: MainAxisAlignment.center,
                                                        children: [
                                                          Text(
                                                            _activeAudio.title,
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: TextStyle(
                                                              color: isDark ? Colors.white : const Color(0xFF191038),
                                                              fontSize: 13.4,
                                                              fontWeight: FontWeight.w700,
                                                            ),
                                                          ),
                                                          Text(
                                                            _activeAudio.artist,
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: TextStyle(
                                                              color: isDark ? const Color(0xC7D6CAFF) : const Color(0xCC4A3080),
                                                              fontSize: 11.4,
                                                              fontWeight: FontWeight.w500,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    _SquishyTap(
                                                      onTap: _toggleGlobalAudioPlay,
                                                      child: _LiquidGlassOrb(
                                                        size: 32,
                                                        isDark: isDark,
                                                        accentTinted: _audioPlaying,
                                                        child: Icon(
                                                          _audioPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                                          size: 17,
                                                          color: _audioPlaying
                                                              ? Colors.white
                                                              : (isDark ? Colors.white : const Color(0xFF4622D4)),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    _SquishyTap(
                                                      onTap: _closeMiniPlayer,
                                                      child: Container(
                                                        width: 30,
                                                        height: 30,
                                                        decoration: BoxDecoration(
                                                          shape: BoxShape.circle,
                                                          boxShadow: [
                                                            BoxShadow(
                                                              color: const Color(0xFFFF2A56).withOpacity(isDark ? 0.54 : 0.44),
                                                              blurRadius: 14,
                                                              offset: const Offset(0, 3),
                                                            ),
                                                          ],
                                                        ),
                                                        child: _LiquidGlassSurface(
                                                          isDark: isDark,
                                                          borderRadius: BorderRadius.circular(999),
                                                          blurSigma: 8.0,
                                                          tintGradient: const LinearGradient(
                                                            begin: Alignment.topLeft,
                                                            end: Alignment.bottomRight,
                                                            colors: [Color(0xE6FF4C6C), Color(0xE0FF2650), Color(0xE6DC123A)],
                                                          ),
                                                          child: const Center(
                                                            child: Icon(Icons.close_rounded, size: 15, color: Colors.white),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Positioned(
                                                left: 26,
                                                right: 26,
                                                bottom: 0,
                                                child: ClipRRect(
                                                  borderRadius: BorderRadius.circular(99),
                                                  child: LinearProgressIndicator(
                                                    value: progress,
                                                    minHeight: 2.0,
                                                    backgroundColor: const Color(0x248C66F0),
                                                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF9F64FD)),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// V26 CLEAN SHARED SHELF: Badge-Free Floating Glass Circle (48x48) <-> Morphing Floating Shelf Card + Liquid Glass Draggable Switch
  Widget _buildUnifiedMorphingShelf(bool isDark) {
    return AnimatedBuilder(
      animation: Listenable.merge([_shelfMorphSpring, _shelfSquishSpring, _audioMorphSpring]),
      builder: (context, _) {
        final m = _shelfMorphSpring.value;
        final mClamped = m.clamp(0.0, 1.0);
        final q = _shelfSquishSpring.value;
        final audioExp = _audioMorphSpring.value.clamp(0.0, 1.0);
        final hideByAudio = audioExp * (1.0 - mClamped);
        final op = (1.0 - hideByAudio * 1.45).clamp(0.0, 1.0);
        if (op <= 0.01) return const SizedBox.shrink();

        final topAnchor = MediaQuery.of(context).padding.top + 63.0 + ((_callActive && _callMinimized) ? 50.0 : 0.0);
        final savedCount = _shelfSavedMsgIds.length;
        final circleOp = (1.0 - mClamped * 2.6).clamp(0.0, 1.0);
        final expOp = ((mClamped - 0.14) / 0.56).clamp(0.0, 1.0);

        final scAudio = 1.0 - hideByAudio * 0.28;
        final sx = (scAudio * (1.0 - q * 0.055)).clamp(0.74, 1.20);
        final sy = (scAudio * (1.0 + q * 0.065)).clamp(0.74, 1.20);

        return LayoutBuilder(
          builder: (context, constraints) {
            final targetW = constraints.maxWidth - 20.0;
            final targetH = math.min(556.0, math.max(330.0, constraints.maxHeight - topAnchor - 28.0));
            final curW = math.max(44.0, 48.0 + (targetW - 48.0) * m);
            final curH = math.max(44.0, 48.0 + (targetH - 48.0) * m);
            final curRight = ui.lerpDouble(16.0, 10.0, mClamped)!;
            final curR = ui.lerpDouble(24.0, 32.0, mClamped)!;

            final savedMsgs = _shelfSavedMsgIds
                .map((id) => _messages.where((mm) => mm.id == id).firstOrNull)
                .whereType<_ChatMessage>()
                .where((mm) {
                  if (_shelfFilterIdx == 1) return mm.kind == _MsgKind.text || mm.kind == _MsgKind.sticker;
                  if (_shelfFilterIdx == 2) return mm.kind == _MsgKind.photo || mm.kind == _MsgKind.video;
                  if (_shelfFilterIdx == 3) return mm.kind == _MsgKind.file || mm.kind == _MsgKind.voice;
                  return true;
                })
                .toList();

            return Stack(
              children: [
                if (mClamped > 0.008)
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: m <= 0.25,
                      child: GestureDetector(
                        onTap: _closeShelfCard,
                        child: Opacity(
                          opacity: mClamped,
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0),
                            child: Container(
                              color: isDark ? const Color(0x66080516) : const Color(0x29361C7E),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                Positioned(
                  top: topAnchor,
                  right: curRight,
                  width: curW,
                  height: curH,
                  child: IgnorePointer(
                    ignoring: op < 0.35,
                    child: Opacity(
                      opacity: op,
                      child: Transform(
                        alignment: Alignment.topRight,
                        transform: Matrix4.diagonal3Values(sx, sy, 1.0),
                        child: _LiquidGlassSurface(
                          isDark: isDark,
                          borderRadius: BorderRadius.circular(curR),
                          blurSigma: 26.0,
                          tintOpacity: isDark ? 0.72 : 0.60,
                          lift: 0.45 * mClamped,
                          child: Stack(
                            children: [
                              if (expOp > 0.008)
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  width: targetW,
                                  height: targetH,
                                  child: IgnorePointer(
                                    ignoring: m <= 0.42,
                                    child: Opacity(
                                      opacity: expOp,
                                      child: Transform.translate(
                                        offset: Offset(0, (1.0 - mClamped) * -12.0),
                                        child: Transform.scale(
                                          alignment: Alignment.topRight,
                                          scale: 0.88 + 0.12 * mClamped,
                                          child: Column(
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
                                                child: Row(
                                                  children: [
                                                    _ShelfBinIcon(size: 20, color: isDark ? const Color(0xFFCFBCF3) : const Color(0xFF6A47BD)),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      'Shared Shelf',
                                                      style: TextStyle(
                                                        color: isDark ? Colors.white : const Color(0xFF180E34),
                                                        fontSize: 16.0,
                                                        fontWeight: FontWeight.w700,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        borderRadius: BorderRadius.circular(999),
                                                        color: const Color(0x288A54F8),
                                                      ),
                                                      child: Text(
                                                        '$savedCount',
                                                        style: TextStyle(
                                                          color: isDark ? const Color(0xFFD8C2FF) : const Color(0xFF6B32EE),
                                                          fontSize: 11.2,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                    const Spacer(),
                                                    _SquishyTap(
                                                      onTap: _closeShelfCard,
                                                      child: _LiquidGlassOrb(
                                                        size: 34,
                                                        isDark: isDark,
                                                        child: Icon(Icons.keyboard_arrow_down_rounded, color: isDark ? Colors.white : const Color(0xFF3A1E8A), size: 22),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              // V26 Draggable Liquid Glass Switch (Exact Attachment Panel Design!)
                                              Padding(
                                                padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                                                child: _DraggableLiquidGlassSwitch(
                                                  isDark: isDark,
                                                  selectedIndex: _shelfFilterIdx,
                                                  items: const [
                                                    ('All', Icons.grid_view_rounded),
                                                    ('Text', Icons.chat_bubble_outline_rounded),
                                                    ('Media', Icons.image_outlined),
                                                    ('Files', Icons.description_outlined),
                                                  ],
                                                  onChanged: (idx) => setState(() => _shelfFilterIdx = idx),
                                                ),
                                              ),
                                              Expanded(
                                                child: ListView(
                                                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 18),
                                                  physics: const BouncingScrollPhysics(),
                                                  children: [
                                                    Padding(
                                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                                      child: Row(
                                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                        children: [
                                                          Text(
                                                            'SAVED ON SHELF',
                                                            style: TextStyle(
                                                              color: isDark ? Colors.white70 : const Color(0xFF5034AC),
                                                              fontSize: 11.2,
                                                              fontWeight: FontWeight.w800,
                                                              letterSpacing: 0.7,
                                                            ),
                                                          ),
                                                          Text(
                                                            'Tap to jump in chat',
                                                            style: TextStyle(
                                                              color: (isDark ? Colors.white70 : const Color(0xFF5034AC)).withOpacity(0.76),
                                                              fontSize: 11.0,
                                                              fontWeight: FontWeight.w500,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    if (savedMsgs.isEmpty)
                                                      Padding(
                                                        padding: const EdgeInsets.symmetric(vertical: 28),
                                                        child: Text(
                                                          'Long-press any bubble, photo, video or audio and tap "Add to Shelf" ✨',
                                                          textAlign: TextAlign.center,
                                                          style: TextStyle(color: isDark ? Colors.white60 : const Color(0xFF5034AC), fontSize: 12.6),
                                                        ),
                                                      )
                                                    else
                                                      ...savedMsgs.map((mm) => Padding(
                                                            padding: const EdgeInsets.only(bottom: 9),
                                                            child: GestureDetector(
                                                              onTap: _closeShelfCard,
                                                              child: _LiquidGlassSurface(
                                                                isDark: isDark,
                                                                borderRadius: BorderRadius.circular(20),
                                                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                                                blurSigma: 6.0,
                                                                tintOpacity: isDark ? 0.50 : 0.42,
                                                                child: Row(
                                                                  children: [
                                                                    Container(
                                                                      width: 42,
                                                                      height: 42,
                                                                      decoration: BoxDecoration(
                                                                        borderRadius: BorderRadius.circular(13),
                                                                        gradient: (mm.kind == _MsgKind.photo || mm.kind == _MsgKind.video)
                                                                            ? LinearGradient(colors: [mm.thumbColorA, mm.thumbColorB])
                                                                            : null,
                                                                        color: (mm.kind == _MsgKind.photo || mm.kind == _MsgKind.video)
                                                                            ? null
                                                                            : const Color(0x289A6CFE),
                                                                      ),
                                                                      child: Icon(
                                                                        switch (mm.kind) {
                                                                          _MsgKind.photo => Icons.photo_rounded,
                                                                          _MsgKind.video => Icons.play_arrow_rounded,
                                                                          _MsgKind.file => Icons.insert_drive_file_rounded,
                                                                          _MsgKind.voice => Icons.mic_rounded,
                                                                          _MsgKind.sticker => Icons.mood_rounded,
                                                                          _MsgKind.dlFormat => Icons.download_rounded,
                                                                          _MsgKind.dlResult => mm.isAudioDownload ? Icons.music_note_rounded : Icons.video_file_rounded,
                                                                          _MsgKind.text => Icons.chat_bubble_outline_rounded,
                                                                        },
                                                                        color: (mm.kind == _MsgKind.photo || mm.kind == _MsgKind.video)
                                                                            ? Colors.white
                                                                            : (isDark ? const Color(0xFFD8C2FF) : const Color(0xFF5E2AE0)),
                                                                        size: 20,
                                                                      ),
                                                                    ),
                                                                    const SizedBox(width: 11),
                                                                    Expanded(
                                                                      child: Column(
                                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                                        children: [
                                                                          Text(_msgPreviewLabel(mm), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: isDark ? Colors.white : const Color(0xFF110A38), fontSize: 13.5, fontWeight: FontWeight.w600)),
                                                                          const SizedBox(height: 2),
                                                                          Text('${mm.isMe ? 'You' : _partnerLabel()} · ${mm.time}${mm.fileSize.isNotEmpty ? ' · ${mm.fileSize}' : ''}', style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF5034AC), fontSize: 11.4)),
                                                                        ],
                                                                      ),
                                                                    ),
                                                                    GestureDetector(
                                                                      onTap: () => _toggleMsgOnShelf(mm),
                                                                      child: Container(
                                                                        width: 28,
                                                                        height: 28,
                                                                        decoration: const BoxDecoration(
                                                                          shape: BoxShape.circle,
                                                                          color: Color(0x26FF446C),
                                                                        ),
                                                                        child: Icon(Icons.close_rounded, size: 15, color: isDark ? const Color(0xFFFF8AA8) : const Color(0xFFE11D48)),
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          )),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                              // Badge-Free Compact Floating Glass Circle Button (right beside Mini Player Pill)
                              if (circleOp > 0.008)
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  width: 48,
                                  height: 48,
                                  child: IgnorePointer(
                                    ignoring: m >= 0.40,
                                    child: Opacity(
                                      opacity: circleOp,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: _openShelfCard,
                                        child: Center(
                                          child: _ShelfBinIcon(
                                            size: 20,
                                            color: isDark ? const Color(0xFFCFBCF3) : const Color(0xFF6A47BD),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Interactive Download Circle Button (Download -> Spinner -> Checkmark)
class _DownloadOrbButton extends StatefulWidget {
  final double size;
  final bool isDark;
  final bool isMediaOverlay;
  const _DownloadOrbButton({required this.size, required this.isDark, this.isMediaOverlay = false});

  @override
  State<_DownloadOrbButton> createState() => _DownloadOrbButtonState();
}

class _DownloadOrbButtonState extends State<_DownloadOrbButton> {
  int _state = 0; // 0=idle, 1=loading, 2=done

  void _tap() {
    if (_state != 0) return;
    setState(() => _state = 1);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _state = 2);
    });
  }

  @override
  Widget build(BuildContext context) {
    final col = (widget.isMediaOverlay || widget.isDark)
        ? Colors.white
        : const Color(0xFF4E26E0);
    return _SquishyTap(
      onTap: _tap,
      child: _LiquidGlassOrb(
        size: widget.size,
        isDark: widget.isMediaOverlay ? true : widget.isDark,
        child: _state == 1
            ? SizedBox(
                width: widget.size * 0.44,
                height: widget.size * 0.44,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: col),
              )
            : Icon(
                _state == 2 ? Icons.check_rounded : Icons.download_rounded,
                color: col,
                size: widget.size * 0.48,
              ),
      ),
    );
  }
}

/// Dynamic File-Type Folded-Corner Icon (ZIP, PDF, DOCX, PSD, AI, XLSX, MP3, etc.)
class _DynamicFileIcon extends StatelessWidget {
  final String fileName;
  final double width;
  final double height;
  const _DynamicFileIcon({required this.fileName, required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    final parts = fileName.split('.');
    final ext = (parts.length > 1 ? parts.last : 'FILE').toUpperCase();
    final shortExt = ext.length > 4 ? ext.substring(0, 4) : ext;

    final (Color c1, Color c2, Color fold, Color badgeBg) = switch (shortExt) {
      'ZIP' || 'RAR' || '7Z' => (const Color(0xFFB474FE), const Color(0xFF5D26E6), const Color(0xFFDFC2FF), const Color(0xFF8B74B8)),
      'PDF' => (const Color(0xFFFF6B8B), const Color(0xFFD9264E), const Color(0xFFFFC2D1), const Color(0xFF9E1B3A)),
      'DOCX' || 'DOC' => (const Color(0xFF60A5FA), const Color(0xFF2563EB), const Color(0xFFBFDBFE), const Color(0xFF1D4ED8)),
      'PSD' => (const Color(0xFF1E3A8A), const Color(0xFF0F173B), const Color(0xFF38BDF8), const Color(0xFF0EA5E9)),
      'AI' || 'FIG' => (const Color(0xFFFB923C), const Color(0xFFC2410C), const Color(0xFFFED7AA), const Color(0xFF7C2D12)),
      'XLSX' || 'CSV' => (const Color(0xFF34D399), const Color(0xFF059669), const Color(0xFFA7F3D0), const Color(0xFF065F46)),
      'MP3' || 'WAV' => (const Color(0xFFF472B6), const Color(0xFFC026D3), const Color(0xFFFBCFE8), const Color(0xFF86198F)),
      _ => (const Color(0xFF94A3B8), const Color(0xFF475569), const Color(0xFFCBD5E1), const Color(0xFF334155)),
    };

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(width, height),
            painter: _FileDocPainter(c1: c1, c2: c2, fold: fold, isZip: shortExt == 'ZIP' || shortExt == 'RAR'),
          ),
          Positioned(
            bottom: height * 0.12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(3.5)),
              child: Text(
                shortExt,
                style: TextStyle(color: Colors.white, fontSize: shortExt.length >= 4 ? 7.5 : 8.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FileDocPainter extends CustomPainter {
  final Color c1, c2, fold;
  final bool isZip;
  const _FileDocPainter({required this.c1, required this.c2, required this.fold, required this.isZip});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = Path()
      ..moveTo(w * 0.16, h * 0.04)
      ..lineTo(w * 0.65, h * 0.04)
      ..lineTo(w * 0.92, h * 0.26)
      ..lineTo(w * 0.92, h * 0.88)
      ..quadraticBezierTo(w * 0.92, h * 0.96, w * 0.80, h * 0.96)
      ..lineTo(w * 0.16, h * 0.96)
      ..quadraticBezierTo(w * 0.04, h * 0.96, w * 0.04, h * 0.88)
      ..lineTo(w * 0.04, h * 0.14)
      ..quadraticBezierTo(w * 0.04, h * 0.04, w * 0.16, h * 0.04)
      ..close();
    canvas.drawPath(body, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [c1, c2]));

    final corner = Path()
      ..moveTo(w * 0.65, h * 0.04)
      ..lineTo(w * 0.65, h * 0.26)
      ..lineTo(w * 0.92, h * 0.26)
      ..close();
    canvas.drawPath(corner, Paint()..color = fold.withOpacity(0.90));

    final whiteP = Paint()..color = Colors.white.withOpacity(0.90);
    if (isZip) {
      for (int i = 0; i < 4; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * (i.isEven ? 0.43 : 0.49), h * (0.16 + i * 0.075), w * 0.09, h * 0.055),
            const Radius.circular(1),
          ),
          whiteP,
        );
      }
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.41, h * 0.47, w * 0.18, h * 0.13), const Radius.circular(2.5)), whiteP);
    } else {
      final lineP = Paint()..color = Colors.white.withOpacity(0.88)..strokeWidth = 2.0..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(w * 0.24, h * 0.30), Offset(w * 0.56, h * 0.30), lineP);
      canvas.drawLine(Offset(w * 0.24, h * 0.42), Offset(w * 0.72, h * 0.42), lineP);
      canvas.drawLine(Offset(w * 0.24, h * 0.54), Offset(w * 0.52, h * 0.54), lineP);
    }
  }

  @override
  bool shouldRepaint(covariant _FileDocPainter oldDelegate) => false;
}

/// Exact Purple Folded-Corner Photo Document Icon (Reference Image 3 Bottom-Left)
class _PurplePhotoDocIcon extends StatelessWidget {
  final double width;
  final double height;
  const _PurplePhotoDocIcon({required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(painter: _PurplePhotoDocPainter()),
    );
  }
}

class _PurplePhotoDocPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 36.0, sy = size.height / 40.0;
    canvas.save();
    canvas.scale(sx, sy);

    final body = Path()
      ..moveTo(6, 2)
      ..lineTo(23, 2)
      ..lineTo(34, 13)
      ..lineTo(34, 34)
      ..quadraticBezierTo(34, 38.5, 29.5, 38.5)
      ..lineTo(6, 38.5)
      ..quadraticBezierTo(1.5, 38.5, 1.5, 34)
      ..lineTo(1.5, 6.5)
      ..quadraticBezierTo(1.5, 2, 6, 2)
      ..close();
    canvas.drawPath(
      body,
      Paint()..shader = ui.Gradient.linear(const Offset(2, 2), const Offset(34, 38), const [Color(0xFFC87EF8), Color(0xFF7B22F6)]),
    );

    final fold = Path()..moveTo(23, 2)..lineTo(23, 13)..lineTo(34, 13)..close();
    canvas.drawPath(fold, Paint()..color = const Color(0xEBEBD6FF));

    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(7, 13.5, 21, 17), const Radius.circular(3.2)),
      Paint()..color = Colors.white.withOpacity(0.95),
    );
    canvas.drawCircle(const Offset(13, 19), 2.1, Paint()..color = const Color(0xFFA155F7));
    final mtn = Path()
      ..moveTo(9.2, 28.5)
      ..lineTo(14.5, 22.6)
      ..lineTo(18.2, 26.2)
      ..lineTo(21.8, 21.5)
      ..lineTo(26.2, 28.5)
      ..close();
    canvas.drawPath(mtn, Paint()..color = const Color(0xFF8C3BF7));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Live TGS-Style Animated Custom Vector Mochi Emoji Widget (all 25 expressions animate continuously!)
class _MochiEmojiWidget extends StatefulWidget {
  final _MochiEmojiDef def;
  final double size;
  const _MochiEmojiWidget({required this.def, required this.size});

  @override
  State<_MochiEmojiWidget> createState() => _MochiEmojiWidgetState();
}

class _MochiEmojiWidgetState extends State<_MochiEmojiWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    final ms = switch (widget.def.expression) {
      'angry' => 1100,
      'xd' || 'party' => 1400,
      'sleepy' || 'sprout' => 2600,
      _ => 2000,
    };
    _ctrl = AnimationController(vsync: this, duration: Duration(milliseconds: ms))..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) {
        final t = _ctrl.value * math.pi * 2;
        final w = math.sin(t);
        final w2 = math.sin(t * 2);
        double dx = 0, dy = 0, rot = 0, sx = 1, sy = 1;
        switch (widget.def.expression) {
          case 'angry':
            dx = 1.6 * math.sin(t * 3);
            sx = 1 + 0.04 * w;
            sy = 1 - 0.04 * w;
          case 'xd':
          case 'party':
            rot = 0.055 * w;
            dy = -2.2 * w2.abs();
            sx = 1 - 0.05 * w2.abs();
            sy = 1 + 0.06 * w2.abs();
          case 'sleepy':
          case 'sprout':
            sx = 1 + 0.055 * w;
            sy = 1 - 0.065 * w;
          default:
            dy = -3.0 * math.max(0.0, w);
            sx = 1 - 0.055 * w;
            sy = 1 + 0.065 * w;
        }
        return Transform.translate(
          offset: Offset(dx, dy),
          child: Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.identity()
              ..rotateZ(rot)
              ..scale(sx, sy, 1.0),
            child: child,
          ),
        );
      },
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: RepaintBoundary(child: CustomPaint(painter: _MochiEmojiPainter(widget.def))),
      ),
    );
  }
}

class _MochiEmojiPainter extends CustomPainter {
  final _MochiEmojiDef def;
  const _MochiEmojiPainter(this.def);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 80.0;
    canvas.save();
    canvas.scale(s, s);

    final body = Path()
      ..moveTo(40, 20)
      ..cubicTo(60, 20, 71, 33, 71, 49)
      ..cubicTo(71, 64, 58, 69, 40, 69)
      ..cubicTo(22, 69, 9, 64, 9, 49)
      ..cubicTo(9, 33, 20, 20, 40, 20)
      ..close();

    // Soft 3D airbrushed subsurface shading + clipped white Fresnel inner glow (zero harsh outline!)
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(40, 70), width: 50, height: 9),
      Paint()..color = def.leftColor.withOpacity(0.24)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
    );
    canvas.save();
    canvas.clipPath(body);
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(24, 20),
          const Offset(56, 70),
          [def.topColor, const Color(0xFFF7F5FF), def.leftColor],
          const [0.0, 0.48, 1.0],
        ),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(38, 27), width: 52, height: 30),
      Paint()..color = Colors.white.withOpacity(0.95)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8.0),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(26, 57), width: 44, height: 36),
      Paint()..color = def.leftColor.withOpacity(0.90)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8.0),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(55, 56), width: 44, height: 36),
      Paint()..color = def.rightColor.withOpacity(0.90)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8.0),
    );
    // Clipped soft white Fresnel jelly inner glow
    canvas.drawPath(
      body,
      Paint()..style = PaintingStyle.stroke..strokeWidth = 11..color = Colors.white.withOpacity(0.68)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.2),
    );
    canvas.drawPath(
      body,
      Paint()..style = PaintingStyle.stroke..strokeWidth = 4.2..color = Colors.white.withOpacity(0.76)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
    );
    canvas.restore();

    final stroke = Paint()
      ..color = const Color(0xFF262672)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = const Color(0xFF262672);

    switch (def.expression) {
      case 'xd':
        canvas.drawPath(Path()..moveTo(24, 41)..lineTo(31, 45)..lineTo(24, 48), stroke);
        canvas.drawPath(Path()..moveTo(56, 41)..lineTo(49, 45)..lineTo(56, 48), stroke);
        canvas.drawPath(Path()..moveTo(36, 48)..quadraticBezierTo(40, 53, 44, 48), stroke);
      case 'cry':
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(24, 43, 9, 24), const Radius.circular(3)), Paint()..color = const Color(0xD04CB8FF));
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(47, 43, 9, 24), const Radius.circular(3)), Paint()..color = const Color(0xD04CB8FF));
        canvas.drawLine(const Offset(23, 43), const Offset(34, 41), stroke);
        canvas.drawLine(const Offset(46, 41), const Offset(57, 43), stroke);
      case 'cool':
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(19, 37, 19, 13), const Radius.circular(4)), Paint()..color = const Color(0xFF18122B));
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(42, 37, 19, 13), const Radius.circular(4)), Paint()..color = const Color(0xFF18122B));
        canvas.drawLine(const Offset(38, 42), const Offset(42, 42), Paint()..color = const Color(0xFF18122B)..strokeWidth = 2.5);
        canvas.drawPath(Path()..moveTo(36, 54)..quadraticBezierTo(40, 57, 45, 53), stroke);
      case 'wink':
        canvas.drawCircle(const Offset(28, 44), 3.6, fill);
        canvas.drawPath(Path()..moveTo(54, 40)..lineTo(46, 44)..lineTo(54, 48), stroke);
        canvas.drawPath(Path()..moveTo(35, 49)..quadraticBezierTo(40, 54, 45, 48), stroke);
      case 'angry':
        canvas.drawLine(const Offset(26, 40), const Offset(34, 43), stroke);
        canvas.drawLine(const Offset(54, 40), const Offset(46, 43), stroke);
        canvas.drawCircle(const Offset(30, 46), 2.2, fill);
        canvas.drawCircle(const Offset(50, 46), 2.2, fill);
        canvas.drawPath(Path()..moveTo(36, 52)..lineTo(40, 47)..lineTo(44, 52)..close(), stroke);
      case 'heart':
        canvas.drawLine(const Offset(25, 41), const Offset(32, 39), stroke);
        canvas.drawLine(const Offset(48, 39), const Offset(55, 41), stroke);
        final h = Path()
          ..moveTo(42, 53)
          ..cubicTo(39, 46, 28, 46, 28, 55)
          ..cubicTo(28, 63, 38, 67, 42, 70)
          ..cubicTo(46, 67, 56, 63, 56, 55)
          ..cubicTo(56, 46, 45, 46, 42, 53)
          ..close();
        canvas.drawPath(h, Paint()..color = const Color(0xFFFF5CA8));
      default:
        canvas.drawPath(Path()..moveTo(24, 44)..quadraticBezierTo(28, 39, 32, 44), stroke);
        canvas.drawPath(Path()..moveTo(48, 44)..quadraticBezierTo(52, 39, 56, 44), stroke);
        canvas.drawPath(Path()..moveTo(35, 46)..quadraticBezierTo(40, 52, 45, 46), stroke);
    }

    if (def.expression == 'crown') {
      final crown = Path()..moveTo(28, 24)..lineTo(26, 13)..lineTo(34, 18)..lineTo(40, 10)..lineTo(46, 18)..lineTo(54, 13)..lineTo(52, 24)..close();
      canvas.drawPath(crown, Paint()..color = const Color(0xFFFFD43B));
    } else if (def.expression == 'sprout') {
      canvas.drawOval(Rect.fromCenter(center: const Offset(34, 16), width: 12, height: 7), Paint()..color = const Color(0xFF58E39A));
      canvas.drawOval(Rect.fromCenter(center: const Offset(46, 16), width: 12, height: 7), Paint()..color = const Color(0xFF7BF0A4));
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MochiEmojiPainter oldDelegate) => oldDelegate.def.id != def.id;
}

/// Luminous 3D Translucent Periwinkle-Violet Orb Button (matching exact target design)
// ignore: unused_element
class _FloatingJellyOrb extends StatelessWidget {
  final bool isDark;
  final double size;
  final Widget child;

  const _FloatingJellyOrb({
    required this.isDark,
    required this.size,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: (isDark ? const Color(0xFF6C42F6) : const Color(0xFF885AF6))
                .withOpacity(isDark ? 0.46 : 0.32),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.04, -0.76),
                radius: 1.05,
                colors: isDark
                    ? [
                        Colors.white.withOpacity(0.56),
                        const Color(0xFFB09AFF).withOpacity(0.46),
                        const Color(0xFF7C5BF9).withOpacity(0.92),
                        const Color(0xFF5C34E8).withOpacity(0.98),
                      ]
                    : [
                        Colors.white.withOpacity(0.74),
                        const Color(0xFFC4BAFF).withOpacity(0.50),
                        const Color(0xFF957DFB).withOpacity(0.90),
                        const Color(0xFF8556FB).withOpacity(0.96),
                      ],
                stops: const [0.0, 0.24, 0.56, 1.0],
              ),
              border: Border.all(
                color: Colors.white.withOpacity(isDark ? 0.46 : 0.84),
                width: 1.4,
              ),
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// Crisp solid-white filled paper plane pointing top-right (matches target Send icon)
// ignore: unused_element
class _SolidPaperPlaneIcon extends StatelessWidget {
  final double size;
  const _SolidPaperPlaneIcon({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _PaperPlanePainter()),
    );
  }
}

class _PaperPlanePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.94, h * 0.08)
      ..lineTo(w * 0.08, h * 0.43)
      ..quadraticBezierTo(w * 0.02, h * 0.46, w * 0.08, h * 0.51)
      ..lineTo(w * 0.39, h * 0.63)
      ..lineTo(w * 0.77, h * 0.27)
      ..lineTo(w * 0.48, h * 0.70)
      ..lineTo(w * 0.60, h * 0.94)
      ..quadraticBezierTo(w * 0.64, h * 1.00, w * 0.68, h * 0.93)
      ..lineTo(w * 0.97, h * 0.14)
      ..quadraticBezierTo(w * 0.99, h * 0.07, w * 0.94, h * 0.08)
      ..close();

    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// ============================================================================
/// V2 SILKY CONTINUOUS SPRING MOCHI JELLY BUBBLE
/// Uses real Flutter SpringSimulation (120Hz smooth, zero keyframe hitches),
/// smooth SizeTransition row push-up, and interruptible press/release squish!
/// ============================================================================
class _MochiJellyBubble extends StatefulWidget {
  final Widget child;
  final bool isMe;
  final bool animateOnMount;

  const _MochiJellyBubble({
    super.key,
    required this.child,
    required this.isMe,
    this.animateOnMount = false,
  });

  @override
  State<_MochiJellyBubble> createState() => _MochiJellyBubbleState();
}

class _MochiJellyBubbleState extends State<_MochiJellyBubble>
    with TickerProviderStateMixin {
  late final AnimationController _sizeCtrl;
  late final AnimationController _moveSpring;
  late final AnimationController _squishSpring;
  late final AnimationController _fadeCtrl;

  static const _moveDesc = SpringDescription(mass: 1.0, stiffness: 230.0, damping: 21.5);
  static const _jellyDesc = SpringDescription(mass: 1.0, stiffness: 280.0, damping: 16.5);
  static const _pressDesc = SpringDescription(mass: 1.0, stiffness: 380.0, damping: 24.0);

  @override
  void initState() {
    super.initState();
    _sizeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      value: widget.animateOnMount ? 0.0 : 1.0,
    );
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: widget.animateOnMount ? 0.0 : 1.0,
    );
    _moveSpring = AnimationController.unbounded(
      vsync: this,
      value: widget.animateOnMount ? 1.0 : 0.0,
    );
    // _squishSpring drives complementary volume-preserving squish:
    // 0.0 = rest (1, 1), positive = taller/narrower, negative = wider/shorter
    _squishSpring = AnimationController.unbounded(
      vsync: this,
      value: 0.0,
    );

    if (widget.animateOnMount) {
      _sizeCtrl.animateTo(1.0, curve: Curves.easeOutCubic);
      _fadeCtrl.forward();
      // Continuous spring glide from offset 1.0 -> 0.0 with airy upward velocity
      _moveSpring.animateWith(SpringSimulation(_moveDesc, 1.0, 0.0, -2.6));
      // Complementary jelly stretch -> soft cushion -> velvety settle
      _squishSpring.animateWith(SpringSimulation(_jellyDesc, -0.14, 0.0, 2.2));
    }
  }

  void _onPressDown() {
    // Interruptibly compress under finger with zero jump!
    _squishSpring.animateWith(
      SpringSimulation(_pressDesc, _squishSpring.value, 0.038, _squishSpring.velocity),
    );
  }

  void _onPressRelease({required bool bounce}) {
    // Interruptibly rebound back to rest preserving live momentum!
    final impulse = bounce ? 1.15 : 0.0;
    _squishSpring.animateWith(
      SpringSimulation(
        _jellyDesc,
        _squishSpring.value,
        0.0,
        _squishSpring.velocity + impulse,
      ),
    );
  }

  @override
  void dispose() {
    _sizeCtrl.dispose();
    _moveSpring.dispose();
    _squishSpring.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _sizeCtrl,
      axisAlignment: -1.0,
      child: GestureDetector(
        onTapDown: (_) => _onPressDown(),
        onTapUp: (_) => _onPressRelease(bounce: true),
        onTapCancel: () => _onPressRelease(bounce: false),
        child: AnimatedBuilder(
          animation: Listenable.merge([_moveSpring, _squishSpring, _fadeCtrl]),
          builder: (context, child) {
            final m = _moveSpring.value;
            final q = _squishSpring.value;

            final dx = m * (widget.isMe ? 12.0 : -12.0);
            final dy = m * 28.0;
            final baseScale = (1.0 - m * 0.22).clamp(0.65, 1.15);
            final sx = (baseScale * (1.0 - q * 0.92)).clamp(0.75, 1.25);
            final sy = (baseScale * (1.0 + q * 1.06)).clamp(0.75, 1.25);
            final rot = m * (widget.isMe ? 0.028 : -0.028);

            return Opacity(
              opacity: _fadeCtrl.value.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(dx, dy),
                child: Transform(
                  alignment: widget.isMe ? Alignment.bottomRight : Alignment.bottomLeft,
                  transform: Matrix4.identity()
                    ..rotateZ(rot)
                    ..scale(sx, sy, 1.0),
                  child: child,
                ),
              ),
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// Reusable silky spring tap wrapper for emoji & action buttons
class _SquishyTap extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _SquishyTap({required this.child, required this.onTap, this.onLongPress});

  @override
  State<_SquishyTap> createState() => _SquishyTapState();
}

class _SquishyTapState extends State<_SquishyTap> with SingleTickerProviderStateMixin {
  late final AnimationController _spring;

  SpringDescription get _desc {
    final bouncy = _MochiThemeScope.isBouncy(context);
    return SpringDescription(mass: 1.0, stiffness: bouncy ? 275.0 : 320.0, damping: bouncy ? 10.6 : 16.0);
  }

  @override
  void initState() {
    super.initState();
    _spring = AnimationController.unbounded(vsync: this, value: 0.0);
  }

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bouncy = _MochiThemeScope.isBouncy(context);
    return GestureDetector(
      onTapDown: (_) => _spring.animateWith(
        SpringSimulation(_desc, _spring.value, bouncy ? -0.13 : -0.095, _spring.velocity),
      ),
      onTap: () {
        _spring.animateWith(SpringSimulation(_desc, _spring.value, 0.0, bouncy ? 2.1 : 1.35));
        widget.onTap();
      },
      onLongPress: widget.onLongPress != null
          ? () {
              _spring.animateWith(SpringSimulation(_desc, _spring.value, 0.0, bouncy ? 1.8 : 1.1));
              widget.onLongPress!();
            }
          : null,
      onTapCancel: () => _spring.animateWith(
        SpringSimulation(_desc, _spring.value, 0.0, _spring.velocity),
      ),
      child: AnimatedBuilder(
        animation: _spring,
        builder: (_, child) {
          final q = _spring.value;
          return Transform.scale(
            scaleX: (1.0 - q).clamp(0.8, 1.25),
            scaleY: (1.0 + q).clamp(0.8, 1.25),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Squishy bouncing typing dots
class _MochiTypingDots extends StatefulWidget {
  const _MochiTypingDots();

  @override
  State<_MochiTypingDots> createState() => _MochiTypingDotsState();
}

class _MochiTypingDotsState extends State<_MochiTypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = ((_ctrl.value - i * 0.16) % 1.0);
            final bounce = phase < 0.45 ? math.sin(phase / 0.45 * math.pi) : 0.0;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              child: Transform.translate(
                offset: Offset(0, -5.5 * bounce),
                child: Transform.scale(
                  scaleX: 1.0 - 0.12 * bounce,
                  scaleY: 1.0 + 0.18 * bounce,
                  child: Container(
                    width: 7.5,
                    height: 7.5,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Color(0xFF9862FD), Color(0xFF7EB8FE)],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Crisp vector Mochi Friend circular avatar
class _MochiAvatarWidget extends StatelessWidget {
  final double size;
  const _MochiAvatarWidget({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MochiAvatarPainter()),
    );
  }
}

class _MochiAvatarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100.0;
    canvas.save();
    canvas.scale(s, s);

    final clipCircle = Path()..addOval(const Rect.fromLTWH(1, 1, 98, 98));
    canvas.save();
    canvas.clipPath(clipCircle);

    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(35, 25),
          80,
          const [Color(0xFFFFFFFF), Color(0xFFDDF4FF), Color(0xFF69B3FF), Color(0xFF9A5CFF)],
          const [0.0, 0.42, 0.76, 1.0],
        ),
    );

    final horn = Path()
      ..moveTo(43, 32)
      ..cubicTo(44, 21, 47, 14, 50, 14)
      ..cubicTo(53, 14, 57, 21, 58, 32)
      ..close();
    canvas.drawPath(horn, Paint()..color = const Color(0xFFFFE8A6));

    final body = Path()
      ..moveTo(50, 29)
      ..cubicTo(76, 29, 92, 46, 92, 65)
      ..cubicTo(92, 84, 74, 91, 50, 91)
      ..cubicTo(26, 91, 8, 84, 8, 65)
      ..cubicTo(8, 46, 24, 29, 50, 29)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(30, 29),
          const Offset(70, 91),
          const [Color(0xFFFFFFFF), Color(0xFFDFF6FF), Color(0xFF58B0FF), Color(0xFF3FEAFE)],
          const [0.0, 0.45, 0.78, 1.0],
        ),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = Colors.white.withOpacity(0.85),
    );

    final stroke = Paint()
      ..color = const Color(0xFF1C34A6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(const Offset(25, 53), const Offset(38, 49), stroke);
    canvas.drawLine(const Offset(62, 49), const Offset(75, 52), stroke);

    final tri = Path()
      ..moveTo(50, 51)
      ..lineTo(56, 61)
      ..lineTo(44, 61)
      ..close();
    canvas.drawPath(tri, Paint()..color = const Color(0xFF9BD2FF));
    canvas.drawPath(tri, stroke..strokeWidth = 3.4);

    canvas.restore();
    canvas.drawCircle(
      const Offset(50, 50),
      48.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white.withOpacity(0.76),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// ============================================================================
/// MOCHI CHAT BACKGROUND PAINTER (Light & Dark Mode + 3-Tier White Inner Glow)
/// ============================================================================
class _MochiChatBgPainter extends CustomPainter {
  static const double _vw = 868.0;
  static const double _vh = 1813.0;
  final bool isDark;
  final bool isMochi;

  const _MochiChatBgPainter({required this.isDark, this.isMochi = false});

  @override
  void paint(Canvas canvas, Size size) {
    if (isMochi) {
      // V35 Exact Mochi Theme Chat Wallpaper (Clean #F8F7FC Light / #141319 Dark + Minimalist Lavender Line-Art Doodles)
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = isDark ? const Color(0xFF141319) : const Color(0xFFF8F7FC),
      );
      final doodleCol = isDark ? const Color(0x24BCAEE8) : const Color(0x3D9A86D2);
      final strokeP = Paint()
        ..color = doodleCol
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final fillP = Paint()..color = doodleCol;
      canvas.drawCircle(Offset(size.width * 0.90, size.height * 0.175), 76, strokeP);
      // 4-point sparkles
      for (final pt in [
        Offset(size.width * 0.17, size.height * 0.17),
        Offset(size.width * 0.71, size.height * 0.195),
        Offset(size.width * 0.67, size.height * 0.42),
        Offset(size.width * 0.12, size.height * 0.57),
        Offset(size.width * 0.87, size.height * 0.65),
      ]) {
        final star = Path()
          ..moveTo(pt.dx, pt.dy - 9)
          ..lineTo(pt.dx + 2.5, pt.dy - 2.5)
          ..lineTo(pt.dx + 9, pt.dy)
          ..lineTo(pt.dx + 2.5, pt.dy + 2.5)
          ..lineTo(pt.dx, pt.dy + 9)
          ..lineTo(pt.dx - 2.5, pt.dy + 2.5)
          ..lineTo(pt.dx - 9, pt.dy)
          ..lineTo(pt.dx - 2.5, pt.dy - 2.5)
          ..close();
        canvas.drawPath(star, fillP);
      }
      canvas.drawCircle(Offset(size.width * 0.10, size.height * 0.71), 6.5, strokeP);
      return;
    }
    final scale = math.max(size.width / _vw, size.height / _vh);
    final dx = (size.width - _vw * scale) / 2.0;
    final dy = (size.height - _vh * scale) / 2.0;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);

    _drawSkyAndClouds(canvas);
    _drawTopRightMochiAndSparkles(canvas);
    _drawBottomLeftPeachMochi(canvas);
    _drawBottomRightWinkMochi(canvas);

    canvas.restore();
  }

  void _blurOval(Canvas canvas, double cx, double cy, double rx, double ry,
      Color color, double blur, [double opacity = 1.0]) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2),
      Paint()
        ..color = color.withOpacity(opacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  void _drawJellyInnerGlow(Canvas canvas, Path path, {double wideWidth = 42}) {
    final mult = isDark ? 0.80 : 1.0;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = wideWidth
        ..color = Colors.white.withOpacity(0.68 * mult)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 15
        ..color = Colors.white.withOpacity(0.76 * mult)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..color = Colors.white.withOpacity(0.40 * mult)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.3),
    );
  }

  Path _mochiBlob(double cx, double yTop, double yBot, double rx) {
    final h = yBot - yTop;
    final ySide = yTop + h * 0.58;
    return Path()
      ..moveTo(cx, yTop)
      ..cubicTo(cx + rx * 0.56, yTop, cx + rx, ySide - h * 0.34, cx + rx, ySide)
      ..cubicTo(cx + rx, ySide + h * 0.33, cx + rx * 0.62, yBot, cx, yBot)
      ..cubicTo(cx - rx * 0.62, yBot, cx - rx, ySide + h * 0.33, cx - rx, ySide)
      ..cubicTo(cx - rx, ySide - h * 0.34, cx - rx * 0.56, yTop, cx, yTop)
      ..close();
  }

  Path _star4(double rx, double ry) {
    final ix = rx * 0.35, iy = ry * 0.35;
    return Path()
      ..moveTo(0, -ry)
      ..quadraticBezierTo(ix * 0.42, -iy, ix, -iy)
      ..quadraticBezierTo(ix, -iy * 0.42, rx, 0)
      ..quadraticBezierTo(ix, iy * 0.42, ix, iy)
      ..quadraticBezierTo(ix * 0.42, iy, 0, ry)
      ..quadraticBezierTo(-ix * 0.42, iy, -ix, iy)
      ..quadraticBezierTo(-ix, iy * 0.42, -rx, 0)
      ..quadraticBezierTo(-ix, -iy * 0.42, -ix, -iy)
      ..quadraticBezierTo(-ix * 0.42, -iy, 0, -ry)
      ..close();
  }

  void _drawSkyAndClouds(Canvas canvas) {
    const rect = Rect.fromLTWH(0, 0, _vw, _vh);
    if (!isDark) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(_vw * 0.45, 0),
            const Offset(_vw * 0.55, _vh),
            const [
              Color(0xFF410995),
              Color(0xFF6916C8),
              Color(0xFF9A3AF0),
              Color(0xFFD686FC),
              Color(0xFFEAD2FD),
              Color(0xFFE7E0FE),
              Color(0xFFECE7FE),
              Color(0xFFE7F2FE),
            ],
            const [0.0, 0.10, 0.20, 0.30, 0.44, 0.62, 0.80, 1.0],
          ),
      );
      _blurOval(canvas, 110, 460, 310, 230, const Color(0xFFEA9CFE), 88, 0.72);
      _blurOval(canvas, 780, 590, 280, 220, const Color(0xFFB2D6FE), 88, 0.76);
      _blurOval(canvas, 220, 790, 320, 220, const Color(0xFFF6E0FE), 88, 0.75);
      _blurOval(canvas, 760, 960, 270, 210, const Color(0xFFDCE4FE), 88, 0.78);
      _blurOval(canvas, 140, 1180, 280, 220, const Color(0xFFE8D8FE), 88, 0.78);
      _blurOval(canvas, 790, 1340, 280, 240, const Color(0xFFCEE8FE), 88, 0.82);
      _blurOval(canvas, 160, 1660, 310, 220, const Color(0xFFF2DCFE), 88, 0.76);
      _blurOval(canvas, 760, 1710, 310, 240, const Color(0xFFD5F1FE), 88, 0.88);
    } else {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(_vw * 0.45, 0),
            const Offset(_vw * 0.55, _vh),
            const [
              Color(0xFF07021A),
              Color(0xFF170644),
              Color(0xFF290B68),
              Color(0xFF22104F),
              Color(0xFF140D35),
              Color(0xFF0D0A26),
              Color(0xFF08071B),
            ],
            const [0.0, 0.12, 0.26, 0.44, 0.66, 0.85, 1.0],
          ),
      );
      _blurOval(canvas, 110, 460, 310, 230, const Color(0xFFA824E8), 88, 0.34);
      _blurOval(canvas, 780, 590, 280, 220, const Color(0xFF0EA5E9), 88, 0.26);
      _blurOval(canvas, 220, 820, 320, 220, const Color(0xFF7E22CE), 88, 0.28);
      _blurOval(canvas, 760, 980, 270, 210, const Color(0xFF3730A3), 88, 0.30);
      _blurOval(canvas, 140, 1220, 280, 220, const Color(0xFF6B21A8), 88, 0.26);
      _blurOval(canvas, 790, 1360, 280, 240, const Color(0xFF0E7490), 88, 0.28);
      _blurOval(canvas, 160, 1660, 310, 220, const Color(0xFF86198F), 88, 0.24);
      _blurOval(canvas, 760, 1710, 310, 240, const Color(0xFF155E75), 88, 0.28);
    }
  }

  void _drawSparkle(Canvas canvas, Offset pos, double rx, double ry, double op) {
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    final outerCol = (isDark ? const Color(0xFF7CE8FF) : const Color(0xFFC8D8FF)).withOpacity(op);
    final innerCol = const Color(0xFFF5FAFF).withOpacity(op);
    final p = _star4(rx, ry);
    canvas.drawPath(p, Paint()..color = outerCol..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    canvas.drawPath(p, Paint()..color = outerCol);
    canvas.drawPath(_star4(rx * 0.60, ry * 0.60), Paint()..color = innerCol);
    canvas.restore();
  }

  void _drawTopRightMochiAndSparkles(Canvas canvas) {
    _drawSparkle(canvas, const Offset(553, 309), 25, 25, 0.90);
    _drawSparkle(canvas, const Offset(525, 391), 18, 19, 0.78);

    final path = Path()
      ..moveTo(806, 294)
      ..cubicTo(925, 290, 998, 362, 998, 448)
      ..cubicTo(998, 538, 902, 578, 772, 584)
      ..cubicTo(648, 589, 586, 538, 586, 462)
      ..cubicTo(586, 364, 678, 298, 806, 294)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFB4ECFF).withOpacity(isDark ? 0.42 : 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
    );

    final horn = Path()
      ..moveTo(753, 305)
      ..cubicTo(752, 269, 766, 236, 782, 235)
      ..cubicTo(799, 234, 818, 264, 826, 299)
      ..close();
    canvas.drawPath(
      horn,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(770, 235),
          const Offset(800, 305),
          const [Color(0xFFFFF2F8), Color(0xFFF7D8F2), Color(0xFFCBEFF8)],
          const [0.0, 0.48, 1.0],
        ),
    );

    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(640, 294),
          const Offset(860, 584),
          const [Color(0xFFFFFFFF), Color(0xFFEAF5FF), Color(0xFF8EC8FF), Color(0xFF60EBFE)],
          const [0.0, 0.38, 0.72, 1.0],
        ),
    );
    _blurOval(canvas, 696, 336, 152, 102, const Color(0xFFFFFFFF), 26, 0.95);
    _blurOval(canvas, 622, 422, 74, 112, const Color(0xFFF0FEFF), 26, 0.88);
    _blurOval(canvas, 748, 496, 128, 78, const Color(0xFF5AA6FE), 26, 0.84);
    _blurOval(canvas, 816, 554, 135, 56, const Color(0xFF5AF2FE), 26, 0.88);
    _blurOval(canvas, 860, 442, 72, 64, const Color(0xFFC584FF), 26, 0.72);
    _drawJellyInnerGlow(canvas, path, wideWidth: 44);
    canvas.restore();

    final faceStroke = Paint()
      ..color = const Color(0xE64E56BF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(const Offset(674, 414), const Offset(728, 395), faceStroke);
    canvas.drawLine(const Offset(806, 378), const Offset(859, 378), faceStroke);

    final tri = Path()
      ..moveTo(771, 395)
      ..lineTo(796, 428)
      ..lineTo(751, 436)
      ..close();
    canvas.drawPath(tri, Paint()..color = const Color(0xA69ECAFF));
    canvas.drawPath(tri, faceStroke..strokeWidth = 11.5);
  }

  void _drawBottomLeftPeachMochi(Canvas canvas) {
    final path = _mochiBlob(134, 1362, 1616, 164);
    canvas.saveLayer(
      const Rect.fromLTWH(-120, 1220, 520, 500),
      Paint()..color = Colors.white.withOpacity(isDark ? 0.66 : 0.78),
    );
    canvas.translate(134, 1488);
    canvas.rotate(-11 * math.pi / 180.0);
    canvas.translate(-134, -1488);

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x70FFD4EC)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
    );

    final stem = Path()
      ..moveTo(60, 1384)
      ..quadraticBezierTo(52, 1361, 40, 1350);
    canvas.drawPath(
      stem,
      Paint()
        ..color = const Color(0xFFB699A0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round,
    );
    final leaf = Path()
      ..moveTo(62, 1378)
      ..cubicTo(57, 1344, 86, 1318, 130, 1317)
      ..cubicTo(128, 1350, 104, 1378, 62, 1378)
      ..close();
    canvas.drawPath(
      leaf,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(130, 1317),
          const Offset(62, 1378),
          const [Color(0xFFD2FDE6), Color(0xFF62E8B2), Color(0xFF2CC88D)],
          const [0.0, 0.48, 1.0],
        ),
    );

    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(120, 1362),
          const Offset(140, 1616),
          const [Color(0xFFFFF9F7), Color(0xFFFFD4E4), Color(0xFFFFA6E6)],
          const [0.0, 0.48, 1.0],
        ),
    );
    _blurOval(canvas, 142, 1392, 132, 68, const Color(0xFFFFFDFC), 26, 0.95);
    _blurOval(canvas, 56, 1526, 112, 88, const Color(0xFFFF86D6), 26, 0.84);
    _blurOval(canvas, 145, 1584, 126, 56, const Color(0xFFFF9BE6), 26, 0.80);
    _blurOval(canvas, 252, 1508, 96, 88, const Color(0xFFFFC8B8), 26, 0.88);
    _drawJellyInnerGlow(canvas, path, wideWidth: 44);
    canvas.restore();

    const fCol = Color(0xE0B16D93);
    canvas.drawCircle(const Offset(96, 1442), 12.5, Paint()..color = fCol);
    canvas.drawCircle(const Offset(168, 1426), 12.5, Paint()..color = fCol);
    final smile = Path()
      ..moveTo(118, 1470)
      ..quadraticBezierTo(145, 1489, 168, 1459);
    canvas.drawPath(
      smile,
      Paint()
        ..color = fCol
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  void _drawBottomRightWinkMochi(Canvas canvas) {
    final path = _mochiBlob(770, 1398, 1646, 155);
    canvas.saveLayer(
      const Rect.fromLTWH(560, 1320, 420, 420),
      Paint()..color = Colors.white.withOpacity(isDark ? 0.66 : 0.78),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x70D6FBE8)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
    );

    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(710, 1398),
          const Offset(830, 1646),
          const [Color(0xFFFFFEE8), Color(0xFFDDFCE8), Color(0xFF96F6EC)],
          const [0.0, 0.48, 1.0],
        ),
    );
    _blurOval(canvas, 770, 1422, 122, 58, const Color(0xFFFFFFF2), 26, 0.95);
    _blurOval(canvas, 696, 1560, 102, 84, const Color(0xFF60F2DF), 26, 0.86);
    _blurOval(canvas, 755, 1615, 112, 52, const Color(0xFF7BF8E8), 26, 0.82);
    _blurOval(canvas, 852, 1498, 104, 92, const Color(0xFFFFE87C), 26, 0.92);
    _blurOval(canvas, 860, 1576, 84, 64, const Color(0xFFFFCCB6), 26, 0.82);
    _drawJellyInnerGlow(canvas, path, wideWidth: 42);
    canvas.restore();

    const fCol = Color(0xE6648B6E);
    canvas.drawCircle(const Offset(715, 1474), 12, Paint()..color = fCol);
    final wink = Path()
      ..moveTo(786, 1460)
      ..lineTo(762, 1471)
      ..lineTo(786, 1480);
    canvas.drawPath(
      wink,
      Paint()
        ..color = fCol
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final tongue = Path()
      ..moveTo(768, 1510)
      ..cubicTo(765, 1528, 786, 1534, 795, 1521)
      ..cubicTo(801, 1512, 794, 1499, 784, 1502)
      ..close();
    canvas.drawPath(tongue, Paint()..color = const Color(0xFFE8F6B2));
    canvas.drawPath(
      tongue,
      Paint()
        ..color = fCol
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeJoin = StrokeJoin.round,
    );
    final smile = Path()
      ..moveTo(720, 1511)
      ..quadraticBezierTo(756, 1522, 791, 1496);
    canvas.drawPath(
      smile,
      Paint()
        ..color = fCol
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MochiChatBgPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}


/// ============================================================================
/// V12 SLEEK THIN-RIM DIRECTIONAL GLASS ENGINE FOR FLUTTER
/// 1. Loads `shaders/liquid_glass.frag` via ui.FragmentProgram when bundled in
///    pubspec.yaml and applies real Impeller `ui.ImageFilter.shader` with
///    razor-thin ~1.25px Top/Bottom Light Rim + Left/Right Dark Rim!
/// 2. Automatically falls back to `_DirectionalThinGlassRimPainter` (crisp 1.25px
///    top/bottom white light rim + left/right dark rim over smooth frosted glass)
///    when the shader asset isn't registered yet.
/// 3. Includes `_DraggableLiquidGlassSwitch` with full V10 draggable spring
///    physics, liquid inflation (`scaleY: 1.20`), and crisp magnified label.
/// ============================================================================
class _LiquidGlassShaderHost {
  static ui.FragmentProgram? program;
  static bool _attempted = false;

  static Future<void> ensureLoaded() async {
    if (_attempted) return;
    _attempted = true;
    try {
      program = await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
    } catch (_) {
      program = null; // Seamlessly uses thin directional rim fallback
    }
  }
}

class _NoBlur extends StatelessWidget {
  final Widget child;
  const _NoBlur({required this.child});
  @override
  Widget build(BuildContext context) => child;
}

class _LiquidGlassSurface extends StatefulWidget {
  final bool isDark;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final Gradient? tintGradient;
  final double lift;
  final double mode;
  final double blurSigma;
  final double? tintOpacity;
  /// Heavy surfaces (nav bar, big panels) get the real backdrop blur + shader.
  /// Small surfaces (list tiles, chips, bubbles, buttons) use a cheap frosted
  /// fill instead so dozens of them can scroll at full frame rate.
  final bool heavy;
  final Widget child;

  const _LiquidGlassSurface({
    required this.isDark,
    required this.borderRadius,
    this.padding,
    this.tintGradient,
    this.lift = 0.0,
    this.mode = 0.0,
    this.blurSigma = 24.0,
    this.tintOpacity,
    this.heavy = false,
    required this.child,
  });

  @override
  State<_LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<_LiquidGlassSurface> {
  Offset? _pointerLocal;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final borderRadius = widget.borderRadius;
    final padding = widget.padding;
    final tintGradient = widget.tintGradient;
    final lift = widget.lift;
    final mode = widget.mode;
    final blurSigma = widget.blurSigma;
    final tintOpacity = widget.tintOpacity;
    final child = widget.child;

    final isMochi = _MochiThemeScope.isMochi(context);
    if (isMochi) {
      final isOutgoing = tintGradient != null;
      final fillColor = isOutgoing
          ? (isDark ? const Color(0xFF2D1E45) : const Color(0xFFE7E2F8))
          : (isDark ? const Color(0xFF1F1D28) : Colors.white);
      final borderColor = isOutgoing
          ? (isDark ? const Color(0xFF443065) : const Color(0xFFD5CBF2))
          : (isDark ? const Color(0xFF2F2B3F) : const Color(0xFFE5DFF4));
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          color: fillColor,
          border: Border.all(color: borderColor, width: 1.15),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withOpacity(0.28 + 0.08 * lift)
                  : const Color(0xFF694CAF).withOpacity(0.055 + 0.04 * lift),
              blurRadius: 14 + 4 * lift,
              offset: Offset(0, 4 + 2 * lift),
            ),
          ],
        ),
        child: child,
      );
    }

    final isSoftFluid = _MochiThemeScope.isSoftFluid(context);
    final baseMode = tintGradient != null ? 1.0 : mode;
    final effMode = isSoftFluid ? (baseMode + 10.0) : baseMode;
    final radiusPx = borderRadius.topLeft.x;

    Widget surface = Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.28 + 0.10 * lift)
                : const Color(0xFF221648).withOpacity(0.09 + 0.05 * lift),
            blurRadius: 18 + 6 * lift,
            offset: Offset(0, 5 + 4 * lift),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final prog = _LiquidGlassShaderHost.program;
            final bounded = constraints.hasBoundedWidth && constraints.hasBoundedHeight;
            final bigArea = bounded && constraints.maxWidth * constraints.maxHeight >= 90000.0;
            final realBlur = widget.heavy || bigArea;
            final useShader = widget.heavy &&
                prog != null &&
                ui.ImageFilter.isShaderFilterSupported &&
                bounded;

            ui.ImageFilter filter;
            if (useShader) {
              final shader = prog.fragmentShader()
                ..setFloat(0, constraints.maxWidth)
                ..setFloat(1, constraints.maxHeight)
                ..setFloat(2, radiusPx)
                ..setFloat(3, 3.0)
                ..setFloat(4, isDark ? 1.0 : 0.0)
                ..setFloat(5, lift)
                ..setFloat(6, effMode);
              final shaderBlur = math.max(4.0, blurSigma - 2.0);
              filter = ui.ImageFilter.compose(
                outer: ui.ImageFilter.shader(shader),
                inner: ui.ImageFilter.blur(sigmaX: shaderBlur, sigmaY: shaderBlur, tileMode: TileMode.mirror),
              );
            } else if (isSoftFluid) {
              // V48 Full-Panel Optical Background Light Response (Dark stays deep obsidian, bright blobs bloom!)
              const darkMatrix = <double>[
                2.7577, -1.1903, -0.1202, 0.0, -46.818,
                -0.3538, 1.9212, -0.1202, 0.0, -46.818,
                -0.3538, -1.1903, 2.9913, 0.0, -46.818,
                0.0, 0.0, 0.0, 1.0, 0.0,
              ];
              const lightMatrix = <double>[
                2.0811, -0.7840, -0.0791, 0.0, -21.420,
                -0.2331, 1.5302, -0.0791, 0.0, -21.420,
                -0.2331, -0.7840, 2.2351, 0.0, -21.420,
                0.0, 0.0, 0.0, 1.0, 0.0,
              ];
              filter = ui.ImageFilter.compose(
                outer: ColorFilter.matrix(isDark ? darkMatrix : lightMatrix),
                inner: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              );
            } else {
              filter = ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma);
            }

            final resolvedTint = isSoftFluid
                ? (isDark ? 0.16 : 0.24)
                : (tintOpacity ?? (isDark ? 0.60 : 0.48));
            if (!realBlur) {
              // Cheap frosted path: no backdrop blur, static rim, raster-cached.
              final lightTint = isDark
                  ? (isSoftFluid ? const Color(0xFF0E0C1C) : const Color(0xFF0B0C16)).withOpacity((resolvedTint + 0.16).clamp(0.0, 0.86))
                  : Colors.white.withOpacity((resolvedTint + 0.20).clamp(0.0, 0.90));
              return CustomPaint(
                foregroundPainter: _DirectionalThinGlassRimPainter(
                  borderRadius: borderRadius,
                  isDark: isDark,
                  lift: lift,
                  isTinted: tintGradient != null,
                  softFluid: isSoftFluid,
                  pointerLocal: null,
                  reactiveOnly: false,
                ),
                child: Container(
                  padding: padding,
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: tintGradient,
                    color: tintGradient == null ? lightTint : null,
                  ),
                  child: child,
                ),
              );
            }
            return BackdropFilter(
              filter: filter,
              child: CustomPaint(
                foregroundPainter: (useShader && _pointerLocal == null)
                    ? null
                    : _DirectionalThinGlassRimPainter(
                        borderRadius: borderRadius,
                        isDark: isDark,
                        lift: lift,
                        isTinted: tintGradient != null,
                        softFluid: isSoftFluid,
                        pointerLocal: isSoftFluid ? _pointerLocal : null,
                        reactiveOnly: useShader,
                      ),
                child: Container(
                  padding: padding,
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: useShader ? null : tintGradient,
                    color: useShader
                        ? Colors.transparent
                        : (tintGradient == null
                            ? (isDark
                                ? (isSoftFluid ? const Color(0xFF0E0C1C) : const Color(0xFF0B0C16)).withOpacity(resolvedTint)
                                : Colors.white.withOpacity(resolvedTint))
                            : null),
                  ),
                  child: child,
                ),
              ),
            );
          },
        ),
      ),
    );

    if (!isSoftFluid || !widget.heavy) return RepaintBoundary(child: surface);

    // V46 Interactive Cursor & Touch Reactive Rim Light Tracker for Soft Fluid!
    return MouseRegion(
      opaque: false,
      onHover: (e) => setState(() => _pointerLocal = e.localPosition),
      onExit: (_) {
        if (_pointerLocal != null) setState(() => _pointerLocal = null);
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => setState(() => _pointerLocal = e.localPosition),
        onPointerMove: (e) => setState(() => _pointerLocal = e.localPosition),
        onPointerUp: (_) {
          if (_pointerLocal != null) setState(() => _pointerLocal = null);
        },
        onPointerCancel: (_) {
          if (_pointerLocal != null) setState(() => _pointerLocal = null);
        },
        child: surface,
      ),
    );
  }
}

/// V46 Dual-Style Glass Rim Painter:
/// - Classic Liquid Glass: Top/Bottom Light Rim (0.45 / 0.37) + Left/Right Dark Rim
/// - Soft Fluid Glass: Exact Liquid Glass Top/Bottom Light Rim + Soft Diffused Left/Right Side Light Rim
///   (NO dark side shadow, NO flat uniform white outline) + Reactive Cursor/Touch Rim Light!
class _DirectionalThinGlassRimPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final bool isDark;
  final double lift;
  final bool isTinted;
  final bool softFluid;
  final Offset? pointerLocal;
  final bool reactiveOnly;

  const _DirectionalThinGlassRimPainter({
    required this.borderRadius,
    required this.isDark,
    this.lift = 0.0,
    this.isTinted = false,
    this.softFluid = false,
    this.pointerLocal,
    this.reactiveOnly = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);
    final strokeRRect = rrect.deflate(0.65);

    if (softFluid) {
      final lBoost = 0.07 * lift.clamp(0.0, 1.0);
      final rad = math.min(borderRadius.topLeft.x, math.min(size.width, size.height) * 0.5);
      final hFade = ((rad * 0.90) / math.max(1.0, size.width)).clamp(0.12, 0.36);
      final vFade = ((rad * 0.72) / math.max(1.0, size.height)).clamp(0.14, 0.38);

      if (!reactiveOnly) {
        // 1. Left & Right ONLY: Tight, Sleek ~3.5px Soft Side Light Rim (Reduced Feather!)
        canvas.save();
        canvas.clipRRect(rrect);
        final sideSoftCol = Colors.white.withOpacity((isDark ? 0.26 : 0.38) + lBoost * 0.5);
        canvas.drawRRect(
          rrect.deflate(1.1),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.8)
            ..shader = ui.Gradient.linear(
              Offset(0, size.height * 0.5),
              Offset(size.width, size.height * 0.5),
              [sideSoftCol, Colors.transparent, Colors.transparent, sideSoftCol],
              [0.0, hFade, 1.0 - hFade, 1.0],
            ),
        );
        canvas.restore();

        // 2. Top & Bottom ONLY: Exact Crisp Liquid Glass Light Rim (NOT softened on top/bottom!)
        final topCol = Colors.white.withOpacity(0.45 + lBoost);
        final botCol = Colors.white.withOpacity(0.37 + lBoost * 0.8);
        canvas.drawRRect(
          strokeRRect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.20
            ..shader = ui.Gradient.linear(
              Offset(size.width * 0.5, 0),
              Offset(size.width * 0.5, size.height),
              [topCol, Colors.transparent, Colors.transparent, botCol],
              [0.0, vFade, 1.0 - vFade, 1.0],
            ),
        );
      }

      // 3. Split Reactive Cursor/Finger Rim Light:
      //    - Soft feathered bloom along Left/Right sides when pointer is near sides
      //    - Crisp sleek shimmer along Top/Bottom rim when pointer is near top/bottom
      if (pointerLocal != null) {
        final px = pointerLocal!.dx;
        final py = pointerLocal!.dy.clamp(0.0, size.height);
        final sideReach = math.min(96.0, math.max(46.0, size.width * 0.45));
        final tbReach = math.min(84.0, math.max(42.0, size.height * 0.65));

        final leftG = (1.0 - (px.abs() / sideReach)).clamp(0.0, 1.0);
        final rightG = (1.0 - ((size.width - px).abs() / sideReach)).clamp(0.0, 1.0);
        if (leftG > 0.02 || rightG > 0.02) {
          canvas.save();
          canvas.clipRRect(rrect);
          if (leftG > 0.02) {
            final pL = math.pow(leftG, 1.4).toDouble();
            canvas.drawOval(
              Rect.fromCenter(center: Offset(0, py), width: 24.0, height: math.max(34.0, size.height * 0.56)),
              Paint()
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5)
                ..color = Colors.white.withOpacity((isDark ? 0.28 : 0.42) * pL),
            );
          }
          if (rightG > 0.02) {
            final pR = math.pow(rightG, 1.4).toDouble();
            canvas.drawOval(
              Rect.fromCenter(center: Offset(size.width, py), width: 24.0, height: math.max(34.0, size.height * 0.56)),
              Paint()
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5)
                ..color = Colors.white.withOpacity((isDark ? 0.28 : 0.42) * pR),
            );
          }
          canvas.restore();
        }

        final dTop = py.abs();
        final dBot = (size.height - py).abs();
        final dTB = math.min(dTop, dBot);
        final tbG = (1.0 - (dTB / tbReach)).clamp(0.0, 1.0);
        if (tbG > 0.02) {
          final pTB = math.pow(tbG, 1.5).toDouble();
          final edgeY = dTop <= dBot ? 0.0 : size.height;
          final glowR = math.max(52.0, math.min(120.0, size.width * 0.42));
          canvas.drawRRect(
            strokeRRect,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.35
              ..shader = ui.Gradient.radial(
                Offset(px.clamp(0.0, size.width), edgeY),
                glowR,
                [Colors.white.withOpacity(0.72 * pTB), Colors.white.withOpacity(0.22 * pTB), Colors.transparent],
                const [0.0, 0.45, 1.0],
              ),
          );
        }
      }
      return;
    }

    final rad = math.min(borderRadius.topLeft.x, math.min(size.width, size.height) * 0.5);
    final hFade = ((rad * 0.85) / math.max(1.0, size.width)).clamp(0.08, 0.36);
    final vFade = ((rad * 0.72) / math.max(1.0, size.height)).clamp(0.14, 0.38);

    // Classic Liquid Glass: Left & Right Side Dark Rim
    final darkOp = isDark ? (isTinted ? 0.26 : 0.34) : (isTinted ? 0.05 : 0.08);
    final darkCol = (isDark ? const Color(0xFF04060E) : const Color(0xFF14122E)).withOpacity(darkOp);
    canvas.drawRRect(
      strokeRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..shader = ui.Gradient.linear(
          Offset(0, size.height * 0.5),
          Offset(size.width, size.height * 0.5),
          [darkCol, Colors.transparent, Colors.transparent, darkCol],
          [0.0, hFade, 1.0 - hFade, 1.0],
        ),
    );

    // Classic Liquid Glass: Top & Bottom Balanced Light Rim (~0.45)
    final topCol = Colors.white.withOpacity(0.45 + 0.07 * lift.clamp(0.0, 1.0));
    final botCol = Colors.white.withOpacity(0.37 + 0.06 * lift.clamp(0.0, 1.0));
    canvas.drawRRect(
      strokeRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.20
        ..shader = ui.Gradient.linear(
          Offset(size.width * 0.5, 0),
          Offset(size.width * 0.5, size.height),
          [topCol, Colors.transparent, Colors.transparent, botCol],
          [0.0, vFade, 1.0 - vFade, 1.0],
        ),
    );

    // Classic Liquid Glass: Whisper-thin inner top/bottom sheen
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRRect(
      rrect.deflate(1.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2)
        ..shader = ui.Gradient.linear(
          Offset(size.width * 0.5, 0),
          Offset(size.width * 0.5, size.height),
          [
            Colors.white.withOpacity(isDark ? 0.08 : 0.12),
            Colors.transparent,
            Colors.transparent,
            Colors.white.withOpacity(isDark ? 0.05 : 0.09),
          ],
          [0.0, vFade * 0.9, 1.0 - vFade * 0.9, 1.0],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DirectionalThinGlassRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.isDark != isDark ||
      oldDelegate.lift != lift ||
      oldDelegate.isTinted != isTinted ||
      oldDelegate.softFluid != softFluid ||
      oldDelegate.pointerLocal != pointerLocal ||
      oldDelegate.reactiveOnly != reactiveOnly;
}

/// Circular Thin-Rim Glass Orb (Top/Bottom Light Rim · Left/Right Dark Rim)
class _LiquidGlassOrb extends StatelessWidget {
  final double size;
  final bool isDark;
  final bool accentTinted;
  final Widget child;

  const _LiquidGlassOrb({
    super.key,
    required this.size,
    required this.isDark,
    this.accentTinted = false,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: _LiquidGlassSurface(
        isDark: isDark,
        borderRadius: BorderRadius.circular(size),
        mode: accentTinted ? 3.0 : 2.0,
        tintGradient: accentTinted
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0x9E8A56FC), Color(0x963EA8FC)]
                    : const [Color(0xB3905CFE), Color(0xB354A2FE)],
              )
            : null,
        child: Center(child: child),
      ),
    );
  }
}

/// ============================================================================
/// V12 THIN-RIM DRAGGABLE SLIDING GLASS SWITCH (V10 PHYSICS + RAZOR-THIN RIM)
/// - Tap OR press-and-drag continuously across tabs
/// - Droplet inflates smoothly (`scaleY: 1.20`) & stretches with velocity
/// - Clean razor-thin Top/Bottom Light Rim + Left/Right Dark Rim (no chunky rim!)
/// ============================================================================
class _DraggableLiquidGlassSwitch extends StatefulWidget {
  final bool isDark;
  final int selectedIndex;
  final List<(String, IconData?)> items;
  final ValueChanged<int> onChanged;
  final bool verticalNav;
  final double height;

  const _DraggableLiquidGlassSwitch({
    required this.isDark,
    required this.selectedIndex,
    required this.items,
    required this.onChanged,
    this.verticalNav = false,
    this.height = 40.0,
  });

  @override
  State<_DraggableLiquidGlassSwitch> createState() => _DraggableLiquidGlassSwitchState();
}

class _DraggableLiquidGlassSwitchState extends State<_DraggableLiquidGlassSwitch>
    with TickerProviderStateMixin {
  late final AnimationController _posSpring;
  late final AnimationController _liftSpring;
  bool _dragging = false;

  SpringDescription get _moveDesc {
    final bouncy = _MochiThemeScope.isBouncy(context);
    return SpringDescription(mass: 1.0, stiffness: bouncy ? 245.0 : 265.0, damping: bouncy ? 15.5 : 21.5);
  }
  SpringDescription get _liftDesc {
    final bouncy = _MochiThemeScope.isBouncy(context);
    return SpringDescription(mass: 1.0, stiffness: bouncy ? 290.0 : 310.0, damping: bouncy ? 15.0 : 20.0);
  }

  @override
  void initState() {
    super.initState();
    _posSpring = AnimationController.unbounded(vsync: this, value: widget.selectedIndex.toDouble());
    _liftSpring = AnimationController.unbounded(vsync: this, value: 0.0);
  }

  @override
  void didUpdateWidget(covariant _DraggableLiquidGlassSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    final maxIdx = math.max(0, widget.items.length - 1);
    final safeIdx = widget.selectedIndex.clamp(0, maxIdx);
    if (oldWidget.items.length != widget.items.length) {
      _posSpring.value = safeIdx.toDouble();
    } else if (!_dragging && oldWidget.selectedIndex != widget.selectedIndex) {
      _animateTo(safeIdx);
    }
  }

  void _animateTo(int idx) {
    _posSpring.animateWith(
      SpringSimulation(_moveDesc, _posSpring.value, idx.toDouble(), _posSpring.velocity),
    );
    _liftSpring.animateWith(SpringSimulation(_liftDesc, 0.85, 0.0, 2.8));
  }

  void _handleDragUpdate(double localX, double trackW) {
    final n = widget.items.length;
    final slotW = (trackW - 8.0) / n;
    final pos = ((localX - 4.0) / slotW - 0.5).clamp(-0.15, n - 0.85);
    _posSpring.value = pos;
    final nearest = pos.round().clamp(0, n - 1);
    if (nearest != widget.selectedIndex) {
      widget.onChanged(nearest);
    }
  }

  @override
  void dispose() {
    _posSpring.dispose();
    _liftSpring.dispose();
    super.dispose();
  }

  Widget _buildTabRow(Color fg, {required bool bold}) {
    return Row(
      children: List.generate(widget.items.length, (i) {
        final (label, icon) = widget.items[i];
        return Expanded(
          child: SizedBox(
            height: widget.height,
            child: widget.verticalNav
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) Icon(icon, size: 21.5, color: fg),
                      const SizedBox(height: 2.5),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.6,
                          fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 15.0, color: fg),
                        const SizedBox(width: 4.5),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.2,
                            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                            color: fg,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length;
    final isMochi = _MochiThemeScope.isMochi(context);
    final baseFg = widget.isDark
        ? Colors.white.withOpacity(0.74)
        : (isMochi ? const Color(0xFF3A1F86) : const Color(0xFF221066)).withOpacity(0.82);
    final activeFg = widget.isDark
        ? Colors.white
        : (isMochi ? const Color(0xFF2A1288) : const Color(0xFF120B62));

    return LayoutBuilder(
      builder: (context, constraints) {
        final trackW = constraints.maxWidth;
        final innerW = trackW - 8.0;
        final slotW = innerW / n;

        return GestureDetector(
          onHorizontalDragStart: (d) {
            _dragging = true;
            _liftSpring.animateWith(SpringSimulation(_liftDesc, _liftSpring.value, 1.0, 0.0));
            _handleDragUpdate(d.localPosition.dx, trackW);
          },
          onHorizontalDragUpdate: (d) => _handleDragUpdate(d.localPosition.dx, trackW),
          onHorizontalDragEnd: (_) {
            _dragging = false;
            final nearest = _posSpring.value.round().clamp(0, n - 1);
            widget.onChanged(nearest);
            _posSpring.animateWith(SpringSimulation(_moveDesc, _posSpring.value, nearest.toDouble(), 0.0));
            _liftSpring.animateWith(SpringSimulation(_liftDesc, _liftSpring.value, 0.0, 0.0));
          },
          onTapDown: (d) {
            final idx = ((d.localPosition.dx - 4.0) / slotW).floor().clamp(0, n - 1);
            widget.onChanged(idx);
            _animateTo(idx);
          },
          child: _LiquidGlassSurface(
            isDark: widget.isDark,
            borderRadius: BorderRadius.circular(999),
            padding: const EdgeInsets.all(4),
            heavy: widget.verticalNav,
            child: SizedBox(
              height: widget.height,
              child: AnimatedBuilder(
                animation: Listenable.merge([_posSpring, _liftSpring]),
                builder: (context, _) {
                  final pos = _posSpring.value.clamp(-0.2, math.max(0.0, n - 0.8));
                  final lift = _liftSpring.value.clamp(0.0, 1.4);
                  final vel = _posSpring.velocity.abs().clamp(0.0, 14.0);
                  final xPx = pos * slotW;
                  final sx = 1.0 + lift * 0.07 + vel * 0.012;
                  final sy = 1.0 + lift * (widget.verticalNav ? 0.12 : 0.20) + vel * 0.008;
                  final mag = 1.05 + lift * 0.055;

                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _buildTabRow(baseFg, bold: false),
                      Positioned(
                        left: xPx,
                        top: 0,
                        bottom: 0,
                        width: slotW,
                        child: Transform.scale(
                          scaleX: sx,
                          scaleY: sy,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: null,
                              color: isMochi
                                  ? (widget.verticalNav
                                      ? (widget.isDark ? const Color(0xFF312C43) : const Color(0xFFEDE9F8))
                                      : (widget.isDark ? const Color(0xFF653FB5) : const Color(0xFF6F4CC3)))
                                  : (widget.isDark
                                      ? const Color(0x9E0E0E1C)
                                      : Colors.white.withOpacity(0.54)),
                              border: null,
                              boxShadow: [
                                BoxShadow(
                                  color: isMochi
                                      ? (widget.isDark
                                          ? const Color(0x88934AFC)
                                          : const Color(0x367C3AED))
                                      : Colors.black.withOpacity(widget.isDark ? 0.30 : 0.10),
                                  blurRadius: 14 + 5 * lift,
                                  offset: Offset(0, 4 + 3 * lift),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: _NoBlur(
                                child: CustomPaint(
                                  foregroundPainter: isMochi
                                      ? null
                                      : _DirectionalThinGlassRimPainter(
                                          borderRadius: BorderRadius.circular(999),
                                          isDark: widget.isDark,
                                          lift: lift,
                                        ),
                                  child: Stack(
                                    clipBehavior: Clip.hardEdge,
                                    children: [
                                      Positioned(
                                        left: -xPx,
                                        top: 0,
                                        bottom: 0,
                                        width: innerW,
                                        child: Transform.scale(
                                          scale: mag,
                                          origin: Offset((xPx + slotW * 0.5) - innerW * 0.5, 0),
                                          child: _buildTabRow(activeFg, bold: true),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

/// ============================================================================
/// V14 EXACT REFERENCE GLOWING 3D PURPLE ORB (+ Attachment & Send Buttons)
/// ============================================================================
// ignore: unused_element
class _GlowingPurpleOrb extends StatelessWidget {
  final double size;
  final bool isDark;
  final Widget child;

  const _GlowingPurpleOrb({
    required this.size,
    required this.isDark,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF9C6DFB), Color(0xFF8347F7), Color(0xFF6D30EB)]
              : const [Color(0xFFA479FC), Color(0xFF8E55FA), Color(0xFF7E42F6)],
        ),
        border: Border.all(
          color: Colors.white.withOpacity(0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8444F8).withOpacity(isDark ? 0.54 : 0.40),
            blurRadius: isDark ? 18 : 15,
            offset: const Offset(0, 5),
          ),
          BoxShadow(
            color: const Color(0xFF7C3AED).withOpacity(0.22),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft top specular highlight crescent
          Positioned(
            top: 1.5,
            left: size * 0.14,
            right: size * 0.14,
            height: size * 0.44,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size),
                gradient: RadialGradient(
                  center: const Alignment(0, -0.65),
                  radius: 0.95,
                  colors: [
                    Colors.white.withOpacity(isDark ? 0.36 : 0.46),
                    Colors.white.withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
          // Soft bottom lavender inner bounce glow
          Positioned(
            bottom: 1.5,
            left: size * 0.18,
            right: size * 0.18,
            height: size * 0.32,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size),
                gradient: RadialGradient(
                  center: const Alignment(0, 0.8),
                  radius: 0.9,
                  colors: [
                    const Color(0xFFD6B8FF).withOpacity(isDark ? 0.28 : 0.38),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Crisp White Outlined Paper Plane Icon (Matches Reference Send Button!)
class _OutlinedPaperPlaneIcon extends StatelessWidget {
  final double size;
  const _OutlinedPaperPlaneIcon({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _OutlinedPaperPlanePainter()),
    );
  }
}

class _OutlinedPaperPlanePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final poly = Path()
      ..moveTo(22, 2)
      ..lineTo(15, 22)
      ..lineTo(11, 13)
      ..lineTo(2, 9)
      ..close();
    canvas.drawPath(poly, p);
    canvas.drawLine(const Offset(22, 2), const Offset(11, 13), p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// ============================================================================
/// V14 TACTILE ICON TAP MICRO-ANIMATIONS (Nudge, Phone Ring, Cam Pop, Wiggle)
/// ============================================================================
enum _IconAnimKind { nudgeLeft, ring, camPop, dotsSquish, emojiWiggle, popSpin }

class _AnimatedIconTap extends StatefulWidget {
  final _IconAnimKind animKind;
  final VoidCallback onTap;
  final Widget child;

  const _AnimatedIconTap({
    super.key,
    required this.animKind,
    required this.onTap,
    required this.child,
  });

  @override
  State<_AnimatedIconTap> createState() => _AnimatedIconTapState();
}

class _AnimatedIconTapState extends State<_AnimatedIconTap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _trigger() {
    _ctrl.forward(from: 0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _trigger,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) {
          final t = _ctrl.value;
          if (t == 0.0 || t == 1.0) return child!;
          double dx = 0, rot = 0, sx = 1, sy = 1;
          switch (widget.animKind) {
            case _IconAnimKind.nudgeLeft:
              dx = -5.5 * math.sin(t * math.pi) * math.exp(-1.5 * t);
              final sc = 1.0 + 0.08 * math.sin(t * math.pi * 2);
              sx = sc; sy = sc;
            case _IconAnimKind.ring:
              rot = 0.30 * math.sin(t * math.pi * 4) * (1.0 - t);
              final sc = 1.0 + 0.14 * math.sin(t * math.pi);
              sx = sc; sy = sc;
            case _IconAnimKind.camPop:
              final sc = 1.0 + 0.18 * math.sin(t * math.pi * 1.5) * math.exp(-1.2 * t);
              rot = 0.10 * math.sin(t * math.pi * 2) * (1.0 - t);
              sx = sc; sy = sc;
            case _IconAnimKind.dotsSquish:
              final q = 0.22 * math.sin(t * math.pi * 2) * (1.0 - t);
              sx = 1.0 + q; sy = 1.0 - q;
            case _IconAnimKind.emojiWiggle:
              rot = 0.24 * math.sin(t * math.pi * 3) * (1.0 - t);
              final sc = 1.0 + 0.18 * math.sin(t * math.pi);
              sx = sc; sy = sc;
            case _IconAnimKind.popSpin:
              rot = t * math.pi * 2;
              final sc = 1.0 + 0.15 * math.sin(t * math.pi);
              sx = sc; sy = sc;
          }
          return Transform.translate(
            offset: Offset(dx, 0),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..rotateZ(rot)
                ..scale(sx, sy, 1.0),
              child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}


/// ============================================================================
/// V17 SMOOTH FLUID LIQUID-DISSOLVE DELETE WRAPPER (ZERO PARTICLES!)
/// Gently pre-squishes, liquefies with progressive Gaussian blur + scale + glide,
/// and collapses row height smoothly so surrounding bubbles close like water.
/// ============================================================================
class _FluidDissolveDeleteWrapper extends StatefulWidget {
  final bool isMe;
  final bool deleting;
  final Widget child;
  const _FluidDissolveDeleteWrapper({
    super.key,
    required this.isMe,
    required this.deleting,
    required this.child,
  });

  @override
  State<_FluidDissolveDeleteWrapper> createState() => _FluidDissolveDeleteWrapperState();
}

class _FluidDissolveDeleteWrapperState extends State<_FluidDissolveDeleteWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    if (widget.deleting) _ctrl.forward();
  }

  @override
  void didUpdateWidget(covariant _FluidDissolveDeleteWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.deleting && !oldWidget.deleting) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) {
        final t = _ctrl.value;
        if (t == 0.0) return child!;
        final dissolve = Curves.easeInCubic.transform((t / 0.78).clamp(0.0, 1.0));
        final collapse = Curves.easeInOutCubic.transform(((t - 0.35) / 0.65).clamp(0.0, 1.0));
        final dx = (widget.isMe ? 28.0 : -28.0) * dissolve;
        final dy = -10.0 * dissolve;
        final sx = 1.0 - 0.44 * dissolve;
        final sy = 1.0 - 0.68 * dissolve;
        final blur = 12.0 * dissolve;
        final op = (1.0 - dissolve).clamp(0.0, 1.0);

        return Align(
          alignment: Alignment.topCenter,
          heightFactor: (1.0 - collapse).clamp(0.0, 1.0),
          child: Opacity(
            opacity: op,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: Transform.translate(
                offset: Offset(dx, dy),
                child: Transform(
                  alignment: widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
                  transform: Matrix4.diagonal3Values(sx, sy, 1.0),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// ============================================================================
/// V17 MOCHI LIQUID-GLASS VOICE MESSAGE BUBBLE
/// ============================================================================
class _VoiceMessageBubble extends StatefulWidget {
  final _ChatMessage msg;
  final bool isDark;
  final bool isPlayingGlobal;
  final double progressGlobal;
  final VoidCallback? onPlayToggle;

  const _VoiceMessageBubble({
    required this.msg,
    required this.isDark,
    this.isPlayingGlobal = false,
    this.progressGlobal = 0.0,
    this.onPlayToggle,
  });

  @override
  State<_VoiceMessageBubble> createState() => _VoiceMessageBubbleState();
}

class _VoiceMessageBubbleState extends State<_VoiceMessageBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _playCtrl;
  bool _playing = false;
  static const List<double> _bars = [7, 13, 18, 10, 16, 20, 12, 8, 17, 21, 14, 9, 19, 15, 11, 18, 12, 8, 15, 11, 7];

  @override
  void initState() {
    super.initState();
    _playCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
      ..addStatusListener((st) {
        if (st == AnimationStatus.completed && mounted) {
          setState(() => _playing = false);
          _playCtrl.reset();
        }
      });
  }

  @override
  void dispose() {
    _playCtrl.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (widget.onPlayToggle != null) {
      widget.onPlayToggle!();
      return;
    }
    setState(() => _playing = !_playing);
    if (_playing) {
      _playCtrl.forward(from: 0);
    } else {
      _playCtrl.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(
          width: 244,
          child: _LiquidGlassSurface(
            isDark: widget.isDark,
            borderRadius: BorderRadius.circular(26),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            tintGradient: LinearGradient(
              colors: widget.isDark
                  ? const [Color(0xA88A4CF8), Color(0x9E6672FC), Color(0xA338BDF8)]
                  : const [Color(0xC2925CFC), Color(0xB8867AFE), Color(0xC260AEFE)],
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _togglePlay,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.24),
                    ),
                    child: Icon((widget.onPlayToggle != null ? widget.isPlayingGlobal : _playing) ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 22),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedBuilder(
                        animation: _playCtrl,
                        builder: (_, __) {
                          final p = widget.onPlayToggle != null ? widget.progressGlobal : _playCtrl.value;
                          final isPlayNow = widget.onPlayToggle != null ? widget.isPlayingGlobal : _playing;
                          final lit = (p * _bars.length).floor();
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: List.generate(_bars.length, (i) {
                              final active = (isPlayNow || p > 0) && i <= lit;
                              return Container(
                                width: 3,
                                height: _bars[i],
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(99),
                                  color: Colors.white.withOpacity(active ? 1.0 : 0.46),
                                ),
                              );
                            }),
                          );
                        },
                      ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(widget.msg.duration.isEmpty ? '0:03' : widget.msg.duration, style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 11, fontWeight: FontWeight.w600)),
                          Text(widget.msg.time, style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 11)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Icon(Icons.done_all_rounded, size: 16, color: widget.isDark ? const Color(0xFFA78BFA) : const Color(0xFF6B3DF2)),
        ),
      ],
    );
  }
}

class _GlassMenuTile extends StatelessWidget {
  final IconData icon;
  final Widget? customIcon;
  final String label;
  final bool isDark;
  final bool isDanger;
  final VoidCallback onTap;

  const _GlassMenuTile({
    required this.icon,
    this.customIcon,
    required this.label,
    required this.isDark,
    this.isDanger = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isDanger
        ? (isDark ? const Color(0xFFFF7B9C) : const Color(0xFFE11D48))
        : (isDark ? Colors.white : const Color(0xFF1A103C));
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        child: Row(
          children: [
            customIcon ?? Icon(icon, size: 19, color: fg),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// ============================================================================
/// V17 FULLSCREEN MOCHI GLASS MEDIA VIEWER (SAVE TO GALLERY + ALL MEDIA STRIP)
/// ============================================================================
class _MochiMediaViewerPage extends StatefulWidget {
  final _ChatMessage msg;
  final List<_ChatMessage> allMedia;
  final Future<void> Function(_ChatMessage) onSaveToGallery;
  final ValueChanged<_ChatMessage> onReply;
  final ValueChanged<_ChatMessage> onDelete;

  const _MochiMediaViewerPage({
    required this.msg,
    required this.allMedia,
    required this.onSaveToGallery,
    required this.onReply,
    required this.onDelete,
  });

  @override
  State<_MochiMediaViewerPage> createState() => _MochiMediaViewerPageState();
}

class _MochiMediaViewerPageState extends State<_MochiMediaViewerPage> {
  late _ChatMessage _current;
  bool _menuOpen = false;
  bool _showStrip = false;
  String? _savedBanner;
  Timer? _bannerTimer;

  @override
  void initState() {
    super.initState();
    _current = widget.msg;
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleSave() async {
    setState(() => _menuOpen = false);
    await widget.onSaveToGallery(_current);
    if (!mounted) return;
    setState(() {
      _savedBanner = _current.kind == _MsgKind.video ? 'Video saved to gallery.' : 'Photo saved to gallery.';
    });
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _savedBanner = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isVid = _current.kind == _MsgKind.video;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        onTap: () {
          if (_menuOpen) setState(() => _menuOpen = false);
        },
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xE01C0C44), Color(0xF00C081C)],
              ),
            ),
            child: Stack(
              children: [
                Column(
                  children: [
                    // Floating Mochi Glass Top Bar
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0x52341878),
                        border: Border(bottom: BorderSide(color: Colors.white.withOpacity(0.18))),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                          child: Row(
                            children: [
                              IconButton(
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 28),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_current.isMe ? 'You' : _partnerLabel(), style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w700)),
                                    Text('Today at ${_current.time} · ${_current.fileSize}', style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 12)),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Save to Gallery',
                                onPressed: _handleSave,
                                icon: const Icon(Icons.download_rounded, color: Colors.white, size: 22),
                              ),
                              IconButton(
                                onPressed: () => setState(() => _menuOpen = !_menuOpen),
                                icon: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 22),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Media Preview Stage
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: AspectRatio(
                                  aspectRatio: 16 / 11,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [_current.thumbColorA, _current.thumbColorB],
                                      ),
                                      border: Border.all(color: Colors.white.withOpacity(0.32), width: 1.3),
                                    ),
                                    child: Center(
                                      child: Icon(
                                        isVid ? Icons.play_circle_fill_rounded : Icons.photo_rounded,
                                        color: Colors.white.withOpacity(0.85),
                                        size: 76,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                '${_current.fileName}${_current.duration.isNotEmpty ? ' · ${_current.duration}' : ''}',
                                style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Optional All Media Strip
                    if (_showStrip && widget.allMedia.isNotEmpty)
                      Container(
                        height: 84,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0x8A160C34),
                          border: Border(top: BorderSide(color: Colors.white.withOpacity(0.16))),
                        ),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: widget.allMedia.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            final item = widget.allMedia[idx];
                            final active = item.id == _current.id;
                            return GestureDetector(
                              onTap: () => setState(() => _current = item),
                              child: Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  gradient: LinearGradient(colors: [item.thumbColorA, item.thumbColorB]),
                                  border: Border.all(
                                    color: active ? const Color(0xFFB484FF) : Colors.white.withOpacity(0.24),
                                    width: active ? 2.2 : 1.0,
                                  ),
                                ),
                                child: Icon(
                                  item.kind == _MsgKind.video ? Icons.play_arrow_rounded : Icons.photo_outlined,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
                // Floating Mochi Glass Dropdown Menu (Save to Gallery, Show All Media, Reply, Share, Delete)
                if (_menuOpen)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 60,
                    right: 14,
                    width: 210,
                    child: _LiquidGlassSurface(
                      isDark: true,
                      borderRadius: BorderRadius.circular(22),
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _GlassMenuTile(icon: Icons.download_for_offline_outlined, label: 'Save to Gallery', isDark: true, onTap: _handleSave),
                          _GlassMenuTile(
                            icon: Icons.grid_view_rounded,
                            label: 'Show All Media',
                            isDark: true,
                            onTap: () => setState(() {
                              _menuOpen = false;
                              _showStrip = !_showStrip;
                            }),
                          ),
                          _GlassMenuTile(
                            icon: Icons.visibility_outlined,
                            label: 'Show in Chat',
                            isDark: true,
                            onTap: () => Navigator.pop(context),
                          ),
                          _GlassMenuTile(
                            icon: Icons.reply_rounded,
                            label: 'Reply',
                            isDark: true,
                            onTap: () {
                              Navigator.pop(context);
                              widget.onReply(_current);
                            },
                          ),
                          Divider(height: 8, color: Colors.white.withOpacity(0.14)),
                          _GlassMenuTile(
                            icon: Icons.delete_outline_rounded,
                            label: 'Delete',
                            isDark: true,
                            isDanger: true,
                            onTap: () {
                              Navigator.pop(context);
                              widget.onDelete(_current);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                // V18 Animated Mochi Glass Save-to-Gallery Banner
                if (_savedBanner != null)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 28,
                    child: _AnimatedGallerySaveToast(
                      key: ValueKey('vgt_${_current.id}_$_savedBanner'),
                      title: _savedBanner!,
                      subtitle: '${_current.fileName} · Saved ✓',
                      isDark: true,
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


/// ============================================================================
/// V19 AUDIO-BUTTON -> BUTTON-PURPLE LIQUID CANCEL OVERLAY (FLUTTER)
/// Spawns a Hero Purple Orb (#B088FF -> #7B45F7) at the EXACT dragged position
/// of the audio button, melts & splits it into cohesive button-purple liquid
/// droplets, and pours them smoothly into the hinged Mochi glass trash bin!
/// ============================================================================
class _LiquidCancelStageOverlay extends StatelessWidget {
  final Animation<double> animation;
  final bool isDark;
  final double originDx;

  const _LiquidCancelStageOverlay({
    required this.animation,
    required this.isDark,
    required this.originDx,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return CustomPaint(
          painter: _LiquidDropletsCancelPainter(
            t: animation.value,
            isDark: isDark,
            originDx: originDx,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _LiquidDropletsCancelPainter extends CustomPainter {
  final double t;
  final bool isDark;
  final double originDx;

  const _LiquidDropletsCancelPainter({
    required this.t,
    required this.isDark,
    required this.originDx,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0.0 || t >= 1.0) return;
    final dockH = size.height - 54.0;
    final baseY = 54.0 + dockH * 0.5;
    const tx = 27.0;
    final ty = baseY - 1.5;
    final ox = ((size.width - 29.0) + originDx).clamp(76.0, size.width - 26.0);

    const cLight = Color(0xFFB088FF);
    const cMid = Color(0xFF9A68FE);
    const cDeep = Color(0xFF7B45F7);

    // 1. Purple liquid catch ripple ring when droplets pour into trash mouth
    if (t > 0.44 && t < 0.86) {
      final rp = ((t - 0.44) / 0.42).clamp(0.0, 1.0);
      final easeRp = 1.0 - math.pow(1.0 - rp, 3);
      canvas.drawCircle(
        Offset(tx, ty),
        11.0 + 19.0 * easeRp,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFFA376FE).withOpacity((1.0 - rp) * 0.85),
      );
    }

    // 2. Hero Purple Button Orb melting directly at dragged audio button position (0.0 -> 0.28)
    final heroU = (t / 0.28).clamp(0.0, 1.0);
    if (heroU < 1.0) {
      final easeH = heroU * heroU;
      final hx = ox - easeH * 34.0;
      final hrx = 25.5 * (1.0 + 0.32 * math.sin(heroU * math.pi)) * (1.0 - 0.72 * easeH);
      final hry = 25.5 * (1.0 - 0.38 * easeH) * (1.0 - 0.55 * easeH);
      _drawGlossyDrop(canvas, Offset(hx, baseY), hrx, hry, 0.0, cLight, cDeep, (1.0 - easeH * 0.92).clamp(0.0, 1.0));
    }

    // 3. 8 Cohesive Button-Purple Liquid Droplets peeling out of the melting audio button & streaming into trash!
    const drops = <(double oxOff, double oyOff, double r, double delay, double dur, double arc)>[
      (-12, -3, 14.2, 0.03, 0.48, 15),
      (-5,   5, 12.6, 0.05, 0.51, -6),
      (0,   -7, 11.8, 0.08, 0.53, 22),
      (4,    2, 13.0, 0.10, 0.55, 10),
      (9,   -5, 10.4, 0.12, 0.57, 26),
      (11,   6,  9.6, 0.15, 0.59,  4),
      (15,  -2,  8.4, 0.18, 0.60, 18),
      (18,   3,  7.0, 0.21, 0.62,  9),
    ];

    final activeCenters = <(Offset pos, double r)>[];
    for (final d in drops) {
      final (oxOff, oyOff, r, delay, dur, arc) = d;
      final sx = ox + oxOff;
      final sy = baseY + oyOff;
      final uRaw = (t - delay) / dur;
      if (uRaw <= 0) {
        final pre = (t / math.max(0.03, delay)).clamp(0.0, 1.0);
        final rr = r * (0.45 + 0.55 * pre);
        _drawGlossyDrop(canvas, Offset(sx, sy), rr, rr, 0.0, cLight, cDeep, pre);
        activeCenters.add((Offset(sx, sy), rr));
        continue;
      }
      if (uRaw >= 1.0) continue;

      final cu = (uRaw < 0.45 ? 2.2 * uRaw * uRaw : 1.0 - math.pow(1.0 - uRaw, 2.2) * 1.15).clamp(0.0, 1.0);
      final inv = 1.0 - cu;
      final ctrlX = (sx + tx) * 0.48;
      final ctrlY = baseY - arc;
      final x = inv * inv * sx + 2 * inv * cu * ctrlX + cu * cu * tx;
      final y = inv * inv * sy + 2 * inv * cu * ctrlY + cu * cu * ty;

      final vx = 2 * inv * (ctrlX - sx) + 2 * cu * (tx - ctrlX);
      final vy = 2 * inv * (ctrlY - sy) + 2 * cu * (ty - ctrlY);
      final angle = math.atan2(vy, vx);
      final stretch = math.sin(cu * math.pi);
      final shrink = cu > 0.76 ? (1.0 - (cu - 0.76) / 0.24).clamp(0.0, 1.0) : 1.0;
      final rx = r * (1.0 + 0.66 * stretch) * (0.38 + 0.62 * shrink);
      final ry = r * (1.0 - 0.26 * stretch) * (0.38 + 0.62 * shrink);

      _drawGlossyDrop(canvas, Offset(x, y), rx, ry, angle, cLight, cDeep, (shrink * 1.45).clamp(0.0, 1.0));
      activeCenters.add((Offset(x, y), ry));
    }

    // Cohesive purple metaball liquid bridges connecting nearby droplets
    for (int i = 0; i < activeCenters.length - 1; i++) {
      final (p1, r1) = activeCenters[i];
      final (p2, r2) = activeCenters[i + 1];
      final dist = (p1 - p2).distance;
      if (dist < (r1 + r2) * 2.2 && dist > 2.0) {
        final str = (1.0 - dist / ((r1 + r2) * 2.2)).clamp(0.0, 1.0);
        canvas.drawLine(
          p1,
          p2,
          Paint()
            ..color = cMid.withOpacity(0.68 * str)
            ..strokeWidth = math.min(r1, r2) * 1.15 * str
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
        );
      }
    }

    // 4. Hinged Mochi Glass Trash Bin on the left (matched purple glass tint!)
    double binScale = 1.0;
    double binOp = 1.0;
    if (t < 0.14) {
      binScale = Curves.easeOutBack.transform((t / 0.14).clamp(0.0, 1.0));
      binOp = (t / 0.09).clamp(0.0, 1.0);
    } else if (t > 0.82) {
      final out = ((t - 0.82) / 0.18).clamp(0.0, 1.0);
      binScale = 1.0 - 0.55 * out;
      binOp = (1.0 - out).clamp(0.0, 1.0);
    }

    double sx = binScale, sy = binScale;
    if (t >= 0.62 && t <= 0.82) {
      final b = (t - 0.62) / 0.20;
      final wave = math.sin(b * math.pi * 2) * (1.0 - b);
      sx *= (1.0 + 0.22 * wave);
      sy *= (1.0 - 0.20 * wave);
    }

    final lidAngle = t < 0.62
        ? -1.02 * Curves.easeOutBack.transform((t / 0.20).clamp(0.0, 1.0))
        : -1.02 * (1.0 - Curves.easeOutBack.transform(((t - 0.62) / 0.14).clamp(0.0, 1.0)));

    canvas.save();
    canvas.translate(tx, baseY);
    canvas.scale(sx, sy);

    canvas.drawCircle(
      Offset.zero,
      18,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-14, -14),
          const Offset(14, 14),
          [
            cLight.withOpacity(0.32 * binOp),
            cDeep.withOpacity(0.30 * binOp),
          ],
        ),
    );
    canvas.drawCircle(
      Offset.zero,
      18,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withOpacity(0.56 * binOp),
    );

    final icoPaint = Paint()
      ..color = (isDark ? const Color(0xFFD8C2FF) : const Color(0xFF6B32EE)).withOpacity(binOp)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final body = Path()
      ..moveTo(-5.5, -3.5)
      ..lineTo(-4.5, 6.5)
      ..quadraticBezierTo(-4.3, 8.2, -2.6, 8.2)
      ..lineTo(2.6, 8.2)
      ..quadraticBezierTo(4.3, 8.2, 4.5, 6.5)
      ..lineTo(5.5, -3.5);
    canvas.drawPath(body, icoPaint);

    canvas.save();
    canvas.translate(-6.5, -4.0);
    canvas.rotate(lidAngle);
    canvas.drawLine(Offset.zero, const Offset(13.0, 0), icoPaint);
    canvas.drawPath(
      Path()
        ..moveTo(4.0, 0)
        ..lineTo(4.0, -2.0)
        ..quadraticBezierTo(4.0, -3.0, 5.2, -3.0)
        ..lineTo(7.8, -3.0)
        ..quadraticBezierTo(9.0, -3.0, 9.0, -2.0)
        ..lineTo(9.0, 0),
      icoPaint,
    );
    canvas.restore();
    canvas.restore();
  }

  void _drawGlossyDrop(Canvas canvas, Offset center, double rx, double ry, double angle, Color c1, Color c2, double opacity) {
    if (opacity <= 0.01 || rx <= 0.5 || ry <= 0.5) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final rect = Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2);
    canvas.drawOval(
      rect.inflate(2.0),
      Paint()
        ..color = c1.withOpacity(0.32 * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
    );
    canvas.drawOval(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-rx, -ry),
          Offset(rx, ry),
          [c1.withOpacity(0.96 * opacity), c2.withOpacity(0.96 * opacity)],
        ),
    );
    canvas.drawCircle(
      Offset(-rx * 0.24, -ry * 0.26),
      math.max(1.2, ry * 0.24),
      Paint()..color = Colors.white.withOpacity(0.70 * opacity),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LiquidDropletsCancelPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.isDark != isDark || oldDelegate.originDx != originDx;
}

/// ============================================================================
/// V18 ANIMATED MOCHI GLASS SAVE-TO-GALLERY TOAST + 2-STAGE ICON ANIMATION
/// Stage 1 (0–40%): Gallery Frame + Download Arrow drops smoothly into tray + ripple
/// Stage 2 (40–100%): Morphs to Self-Drawing Checkmark + Twinkling Mochi Star + Sheen
/// ============================================================================
class _AnimatedGallerySaveToast extends StatefulWidget {
  final String title;
  final String subtitle;
  final bool isDark;

  const _AnimatedGallerySaveToast({
    super.key,
    required this.title,
    required this.subtitle,
    required this.isDark,
  });

  @override
  State<_AnimatedGallerySaveToast> createState() => _AnimatedGallerySaveToastState();
}

class _AnimatedGallerySaveToastState extends State<_AnimatedGallerySaveToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1150))..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final enter = Curves.easeOutBack.transform((t / 0.30).clamp(0.0, 1.0));
        final op = (t / 0.16).clamp(0.0, 1.0);
        final sheenP = ((t - 0.20) / 0.68).clamp(0.0, 1.0);

        // Badge bounce squish
        double bsx = 1.0, bsy = 1.0;
        if (t < 0.72) {
          final w = math.sin(t / 0.72 * math.pi * 2.5) * (1.0 - t / 0.72);
          bsx = 1.0 + 0.14 * w;
          bsy = 1.0 - 0.14 * w;
        }

        final rippleP = ((t - 0.22) / 0.56).clamp(0.0, 1.0);

        return Opacity(
          opacity: op,
          child: Transform.translate(
            offset: Offset(0, 22.0 * (1.0 - enter)),
            child: Transform.scale(
              scale: 0.90 + 0.10 * enter,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  children: [
                    _LiquidGlassSurface(
                      isDark: widget.isDark,
                      borderRadius: BorderRadius.circular(24),
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 34,
                            height: 34,
                            child: Stack(
                              alignment: Alignment.center,
                              clipBehavior: Clip.none,
                              children: [
                                if (rippleP > 0 && rippleP < 1)
                                  Transform.scale(
                                    scale: 0.85 + 0.75 * Curves.easeOutCubic.transform(rippleP),
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: const Color(0xFFA880FF).withOpacity((1.0 - rippleP) * 0.85),
                                          width: 2.0,
                                        ),
                                      ),
                                    ),
                                  ),
                                Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.diagonal3Values(bsx, bsy, 1.0),
                                  child: Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      gradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [Color(0xFFA376FE), Color(0xFF7C44FA), Color(0xFF58B8FE)],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF8448F8).withOpacity(0.42),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: CustomPaint(
                                      painter: _GallerySaveIconPainter(t: t),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.title,
                                  style: TextStyle(
                                    color: widget.isDark ? Colors.white : const Color(0xFF1A103C),
                                    fontSize: 13.8,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  widget.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: (widget.isDark ? Colors.white : const Color(0xFF1A103C)).withOpacity(0.70),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Specular Glass Light Sweep across Pill
                    if (sheenP > 0 && sheenP < 1)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: FractionallySizedBox(
                            alignment: Alignment(-1.6 + 3.2 * Curves.easeInOutCubic.transform(sheenP), 0),
                            widthFactor: 0.42,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.white.withOpacity(0.0),
                                    Colors.white.withOpacity(0.32),
                                    Colors.white.withOpacity(0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GallerySaveIconPainter extends CustomPainter {
  final double t;
  const _GallerySaveIconPainter({required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Stage 1: Gallery Frame + Dropping Download Arrow (0.0 -> 0.44)
    if (t < 0.46) {
      final fadeOut = t > 0.28 ? (1.0 - ((t - 0.28) / 0.18).clamp(0.0, 1.0)) : 1.0;
      final sc = 0.55 + 0.45 * fadeOut;
      final drop = Curves.easeOutBack.transform((t / 0.30).clamp(0.0, 1.0));
      final arrowDy = -6.0 * (1.0 - drop);

      canvas.save();
      canvas.translate(12, 12);
      canvas.scale(sc);
      canvas.translate(-12, -12);

      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(4.5, 5.2, 15, 13.6), const Radius.circular(3.2)),
        stroke..strokeWidth = 1.9..color = Colors.white.withOpacity(0.92 * fadeOut),
      );
      canvas.save();
      canvas.translate(0, arrowDy);
      final arr = Path()
        ..moveTo(12, 7.8)
        ..lineTo(12, 14.5)
        ..moveTo(9.2, 12.0)
        ..lineTo(12, 14.8)
        ..lineTo(14.8, 12.0);
      canvas.drawPath(arr, stroke..strokeWidth = 2.1..color = Colors.white.withOpacity(fadeOut));
      canvas.restore();
      canvas.restore();
    }

    // Stage 2: Crisp Self-Drawing Checkmark (0.34 -> 0.72)
    if (t >= 0.34) {
      final drawP = Curves.easeOutCubic.transform(((t - 0.34) / 0.36).clamp(0.0, 1.0));
      final fullCheck = Path()
        ..moveTo(5.8, 12.6)
        ..lineTo(10.2, 17.0)
        ..lineTo(18.4, 7.8);
      final metric = fullCheck.computeMetrics().first;
      final partial = metric.extractPath(0, metric.length * drawP);
      canvas.drawPath(partial, stroke..strokeWidth = 2.5..color = Colors.white);
    }

    // Twinkling 4-point Mochi Star at top-right (0.46 -> 1.0)
    if (t >= 0.46) {
      final sp = Curves.elasticOut.transform(((t - 0.46) / 0.48).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(19.4, 4.6);
      canvas.scale(sp);
      final star = Path()
        ..moveTo(0, -3.0)
        ..lineTo(0.85, -0.85)
        ..lineTo(3.0, 0)
        ..lineTo(0.85, 0.85)
        ..lineTo(0, 3.0)
        ..lineTo(-0.85, 0.85)
        ..lineTo(-3.0, 0)
        ..lineTo(-0.85, -0.85)
        ..close();
      canvas.drawPath(star, Paint()..color = const Color(0xFFFFF7C2));
      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GallerySaveIconPainter oldDelegate) => oldDelegate.t != t;
}


/// ============================================================================
/// V21 FINE HIGH-DENSITY SPARKLING-DUST SPOILER OVERLAY (EXACT VIDEO_1.MP4 LOOK)
/// ~760 ultra-fine pinpoint white dust specks with 360-deg organic drift & twinkle
/// ============================================================================
class _SpoilerStarfieldOverlay extends StatefulWidget {
  const _SpoilerStarfieldOverlay();

  @override
  State<_SpoilerStarfieldOverlay> createState() => _SpoilerStarfieldOverlayState();
}

class _SpoilerStarfieldOverlayState extends State<_SpoilerStarfieldOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<(double x, double y, double dx, double dy, double sz, double phase, double rate, double peak)> _dust;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(2026);
    _dust = List.generate(960, (_) {
      final ang = rng.nextDouble() * math.pi * 2;
      final spd = 0.03 + rng.nextDouble() * 0.11;
      final isGlint = rng.nextDouble() > 0.86;
      return (
        rng.nextDouble(),
        rng.nextDouble(),
        math.cos(ang) * spd,
        math.sin(ang) * spd,
        isGlint ? (0.85 + rng.nextDouble() * 0.30) : (0.42 + rng.nextDouble() * 0.34),
        rng.nextDouble(),
        1.0 + rng.nextDouble() * 2.4,
        isGlint ? (0.85 + rng.nextDouble() * 0.15) : (0.48 + rng.nextDouble() * 0.44),
      );
    });
    _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.center,
              radius: 0.95,
              colors: [
                Color(0x0AFFFFFF),
                Color(0x38241648),
              ],
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _ctrl,
          builder: (_, __) => CustomPaint(
            painter: _SpoilerStarsPainter(t: _ctrl.value, dust: _dust),
          ),
        ),
        const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.visibility_off_outlined, color: Colors.white, size: 34),
              SizedBox(height: 5),
              Text(
                'SPOILER',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Tap to reveal',
                style: TextStyle(
                  color: Color(0xE6FFFFFF),
                  fontSize: 11.8,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpoilerStarsPainter extends CustomPainter {
  final double t;
  final List<(double x, double y, double dx, double dy, double sz, double phase, double rate, double peak)> dust;
  const _SpoilerStarsPainter({required this.t, required this.dust});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (final p in dust) {
      final (x, y, dx, dy, sz, phase, rate, peak) = p;
      final life = (phase + t * rate) % 1.0;
      final a = math.sin(life * math.pi) * peak;
      if (a < 0.05) continue;
      final px = ((x + dx * life) % 1.0 + 1.0) % 1.0 * size.width;
      final py = ((y + dy * life) % 1.0 + 1.0) % 1.0 * size.height;
      paint.color = Colors.white.withOpacity(a.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(px, py), sz, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpoilerStarsPainter oldDelegate) => oldDelegate.t != t;
}

/// V24 Flowing Bottom Ambient Aurora Gradient for Mini Player (Replaces Equalizer Spectrum!)
class _MiniBottomAuroraGlow extends StatefulWidget {
  final bool playing;
  final bool isDark;
  const _MiniBottomAuroraGlow({required this.playing, required this.isDark});

  @override
  State<_MiniBottomAuroraGlow> createState() => _MiniBottomAuroraGlowState();
}

class _MiniBottomAuroraGlowState extends State<_MiniBottomAuroraGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200));
    if (widget.playing) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _MiniBottomAuroraGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.playing && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 380),
      opacity: widget.playing ? 0.96 : 0.36,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => CustomPaint(
          painter: _MiniBottomAuroraPainter(t: _ctrl.value, isDark: widget.isDark),
        ),
      ),
    );
  }
}

class _MiniBottomAuroraPainter extends CustomPainter {
  final double t;
  final bool isDark;
  const _MiniBottomAuroraPainter({required this.t, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p1 = 0.5 + 0.42 * math.sin(t * math.pi * 2);
    final p2 = 0.5 + 0.40 * math.cos(t * math.pi * 2 * 0.85 + 1.1);
    final p3 = 0.5 + 0.44 * math.sin(t * math.pi * 2 * 1.15 + 2.4);

    void drawOrb(double cx, double rx, double ry, Color col) {
      final paint = Paint()
        ..color = col
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12.0);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, h + 2), width: rx * 2, height: ry * 2),
        paint,
      );
    }

    drawOrb(w * p1, w * 0.24, 15, const Color(0xFF40C2FF).withOpacity(isDark ? 0.82 : 0.68));
    drawOrb(w * p2, w * 0.26, 16, const Color(0xFFA460FF).withOpacity(isDark ? 0.84 : 0.72));
    drawOrb(w * p3, w * 0.20, 14, const Color(0xFFF46CE0).withOpacity(isDark ? 0.70 : 0.58));
  }

  @override
  bool shouldRepaint(covariant _MiniBottomAuroraPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.isDark != isDark;
}


/// V25 Connection & Battery Pulse Badge: Smoothly Morphs Glowing Dot <-> Low-Battery Pill Shape!
class _ConnectionBatteryPulseBadge extends StatefulWidget {
  final MochiFriendPulseState state;
  final bool isDark;
  const _ConnectionBatteryPulseBadge({required this.state, required this.isDark});

  @override
  State<_ConnectionBatteryPulseBadge> createState() => _ConnectionBatteryPulseBadgeState();
}

class _ConnectionBatteryPulseBadgeState extends State<_ConnectionBatteryPulseBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isBatt = widget.state == MochiFriendPulseState.lowBattery;
    final isWeak = widget.state == MochiFriendPulseState.weakSignal;
    final baseCol = isBatt
        ? const Color(0xFFFF2E55)
        : (isWeak ? const Color(0xFFFF3358) : const Color(0xFF45EA9E));

    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (_, __) {
        final glow = 0.65 + 0.35 * _pulseCtrl.value;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 460),
          curve: Curves.easeOutBack,
          width: isBatt ? 30.0 : 13.0,
          height: isBatt ? 16.0 : 13.0,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: isBatt
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFF566E), Color(0xFFFF2A50), Color(0xFFDC143C)],
                  )
                : null,
            color: isBatt ? null : baseCol,
            border: Border.all(
              color: isBatt
                  ? Colors.white.withOpacity(0.58)
                  : (widget.isDark ? const Color(0xE00E0A22) : const Color(0xB84818A8)),
              width: 1.7,
            ),
            boxShadow: [
              BoxShadow(
                color: baseCol.withOpacity(glow),
                blurRadius: 8.0 + 4.0 * _pulseCtrl.value,
                spreadRadius: isBatt ? 0.5 : (1.5 * _pulseCtrl.value),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Center(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 240),
                opacity: isBatt ? 1.0 : 0.0,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutBack,
                  scale: isBatt ? 1.0 : 0.35,
                  child: CustomPaint(
                    size: const Size(18, 10),
                    painter: _LowBatteryMiniPainter(barOpacity: 0.35 + 0.65 * _pulseCtrl.value),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LowBatteryMiniPainter extends CustomPainter {
  final double barOpacity;
  const _LowBatteryMiniPainter({required this.barOpacity});

  @override
  void paint(Canvas canvas, Size size) {
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.8, 1.0, size.width - 4.0, size.height - 2.0),
      const Radius.circular(2.2),
    );
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2.6, 2.7, 3.2, size.height - 5.4),
        const Radius.circular(0.8),
      ),
      Paint()..color = const Color(0xFFFFE082).withOpacity(barOpacity),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - 2.3, size.height * 0.30, 1.7, size.height * 0.40),
        const Radius.circular(0.8),
      ),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _LowBatteryMiniPainter oldDelegate) =>
      oldDelegate.barOpacity != barOpacity;
}


// ============================================================================
// CONTACTS CUSTOM VECTOR AVATARS & DREAMY BACKGROUND PAINTER
// ============================================================================
class _ContactAvatar extends StatelessWidget {
  final String avatarKey;
  const _ContactAvatar({required this.avatarKey});

  @override
  Widget build(BuildContext context) {
    if (avatarKey == 'downloader') return const _AnimatedDownloaderMochiAvatar();
    if (avatarKey == 'saved') return const _AnimatedSavedMochiAvatar();
    return RepaintBoundary(child: CustomPaint(painter: _ContactAvatarPainter(avatarKey)));
  }
}

class _ContactAvatarPainter extends CustomPainter {
  final String keyName;
  const _ContactAvatarPainter(this.keyName);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100.0;
    canvas.save();
    canvas.scale(s, s);

    switch (keyName) {
      case 'mochi_friend':
        _paintAnimeGirl(canvas);
      case 'aizawa':
        _paintAnimeBoy(canvas);
      case 'dreamer':
        _paintDreamerMochi(canvas);
      case 'skyline':
        _paintSkyline(canvas);
      case 'cherry':
        _paintCherryMochi(canvas);
      case 'luna':
        _paintLunaCat(canvas);
      case 'minty':
        _paintMintyMochi(canvas);
      case 'downloader':
        _paintDownloaderAvatar(canvas);
      case 'saved':
        _paintSavedAvatar(canvas);
      case 'cocoa':
      default:
        _paintCocoaMochi(canvas);
    }
    canvas.restore();
  }

  void _paintAnimeGirl(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = const Color(0xFFC5BEC8));
    final hoodie = Path()..moveTo(14, 102)..cubicTo(18, 76, 32, 69, 50, 69)..cubicTo(68, 69, 82, 76, 86, 102)..close();
    canvas.drawPath(hoodie, Paint()..color = const Color(0xFF1D1A22));
    final hair = Path()..moveTo(20, 52)..cubicTo(19, 24, 33, 13, 50, 13)..cubicTo(67, 13, 81, 24, 80, 52)..cubicTo(80, 68, 76, 80, 72, 86)..lineTo(28, 86)..cubicTo(24, 80, 20, 68, 20, 52)..close();
    canvas.drawPath(hair, Paint()..color = const Color(0xFF2B1E1B));
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 46), width: 40, height: 44), Paint()..color = const Color(0xFFFDE5D8));
    canvas.drawOval(Rect.fromCenter(center: const Offset(41.5, 46.5), width: 7.6, height: 8.8), Paint()..color = const Color(0xFF2A1B1A));
    canvas.drawOval(Rect.fromCenter(center: const Offset(58.5, 46.5), width: 7.6, height: 8.8), Paint()..color = const Color(0xFF2A1B1A));
    canvas.drawCircle(const Offset(40.3, 45), 1.4, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(57.3, 45), 1.4, Paint()..color = Colors.white);
    final glasses = Paint()..color = const Color(0xFF3D2A26)..style = PaintingStyle.stroke..strokeWidth = 1.6;
    canvas.drawCircle(const Offset(41.5, 47), 7.5, glasses);
    canvas.drawCircle(const Offset(58.5, 47), 7.5, glasses);
    canvas.drawLine(const Offset(49, 47), const Offset(51, 47), glasses);
    final bangs = Path()..moveTo(27, 42)..cubicTo(29, 22, 40, 16, 50, 16)..cubicTo(60, 16, 71, 22, 73, 42)..cubicTo(67, 34, 62, 39, 57, 31)..cubicTo(53, 38, 47, 38, 43, 31)..cubicTo(38, 39, 33, 34, 27, 42)..close();
    canvas.drawPath(bangs, Paint()..color = const Color(0xFF322320));
  }

  void _paintAnimeBoy(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = const Color(0xFFC2B5CA));
    final shirt = Path()..moveTo(20, 102)..cubicTo(26, 78, 38, 72, 54, 72)..cubicTo(66, 72, 74, 82, 76, 102)..close();
    canvas.drawPath(shirt, Paint()..color = const Color(0xFFF4F1F6));
    canvas.drawRect(const Rect.fromLTWH(40, 62, 16, 20), Paint()..color = const Color(0xFFF7D6C8));
    final face = Path()..moveTo(42, 30)..cubicTo(56, 28, 68, 35, 69, 47)..lineTo(72, 52)..lineTo(68, 55)..cubicTo(68, 62, 62, 67, 52, 67)..cubicTo(40, 67, 36, 58, 36, 46)..close();
    canvas.drawPath(face, Paint()..color = const Color(0xFFFDE4D8));
    canvas.drawOval(Rect.fromCenter(center: const Offset(62, 48.5), width: 4.4, height: 5.2), Paint()..color = const Color(0xFF2A1D22));
    final hair = Path()..moveTo(22, 48)..cubicTo(19, 25, 36, 12, 56, 14)..cubicTo(70, 16, 78, 27, 75, 40)..cubicTo(70, 36, 67, 42, 62, 37)..cubicTo(56, 42, 53, 49, 48, 56)..cubicTo(46, 62, 40, 66, 34, 65)..cubicTo(26, 62, 23, 55, 22, 48)..close();
    canvas.drawPath(hair, Paint()..color = const Color(0xFF1C151A));
  }

  void _paintDreamerMochi(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..shader = ui.Gradient.radial(const Offset(35, 22), 82, const [Color(0xFFFFFFFF), Color(0xFFDBF4FF), Color(0xFF6EB8FF), Color(0xFFA568FF)], const [0, 0.48, 0.80, 1]));
    final horn = Path()..moveTo(43, 32)..cubicTo(44, 20, 47, 13, 50, 13)..cubicTo(53, 13, 57, 20, 58, 32)..close();
    canvas.drawPath(horn, Paint()..color = const Color(0xFFFFE8A6));
    final body = Path()..moveTo(50, 28)..cubicTo(77, 28, 92, 45, 92, 64)..cubicTo(92, 84, 74, 91, 50, 91)..cubicTo(26, 91, 8, 84, 8, 64)..cubicTo(8, 45, 23, 28, 50, 28)..close();
    canvas.drawPath(body, Paint()..shader = ui.Gradient.linear(const Offset(30, 28), const Offset(70, 91), const [Color(0xFFFFFFFF), Color(0xFFDFF7FF), Color(0xFF48AEFF), Color(0xFF3AF0FE)], const [0, 0.46, 0.78, 1]));
    final st = Paint()..color = const Color(0xFF1832A2)..style = PaintingStyle.stroke..strokeWidth = 4.4..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawLine(const Offset(25, 53), const Offset(38, 49), st);
    canvas.drawLine(const Offset(62, 49), const Offset(75, 52), st);
    final tri = Path()..moveTo(50, 51)..lineTo(56, 61)..lineTo(44, 61)..close();
    canvas.drawPath(tri, Paint()..color = const Color(0xFF9DD4FF));
    canvas.drawPath(tri, st..strokeWidth = 3.5);
  }

  void _paintSkyline(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..shader = ui.Gradient.linear(const Offset(20, 0), const Offset(80, 100), const [Color(0xFF3C5482), Color(0xFF7B8CB2), Color(0xFFE7B3BA), Color(0xFFF7C7B2)], const [0, 0.38, 0.70, 1]));
    final p = Paint()..color = const Color(0xFF2C2434)..strokeWidth = 3.2..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(50, 24), const Offset(50, 102), p);
    canvas.drawLine(const Offset(36, 36), const Offset(64, 36), p..strokeWidth = 2.2);
    canvas.drawLine(const Offset(38, 47), const Offset(62, 47), p..strokeWidth = 2.0);
  }

  void _paintCherryMochi(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = const Color(0xFFFCE8F4));
    final leaf = Path()..moveTo(39, 24)..cubicTo(38, 11, 52, 5, 66, 7)..cubicTo(64, 19, 54, 25, 39, 24)..close();
    canvas.drawPath(leaf, Paint()..color = const Color(0xFF4AE2A4));
    final body = Path()..moveTo(50, 22)..cubicTo(78, 22, 94, 42, 94, 63)..cubicTo(94, 84, 76, 92, 50, 92)..cubicTo(24, 92, 6, 84, 6, 63)..cubicTo(6, 42, 22, 22, 50, 22)..close();
    canvas.drawPath(body, Paint()..shader = ui.Gradient.linear(const Offset(30, 22), const Offset(60, 92), const [Color(0xFFFFF9F7), Color(0xFFFFC7DA), Color(0xFFFF86D4)], const [0, 0.46, 1]));
    final fc = Paint()..color = const Color(0xFF7A2654);
    canvas.drawCircle(const Offset(37, 54), 4.4, fc);
    canvas.drawCircle(const Offset(62, 52), 4.4, fc);
    canvas.drawPath(Path()..moveTo(42, 63)..quadraticBezierTo(51, 71, 60, 61), Paint()..color = const Color(0xFF7A2654)..style = PaintingStyle.stroke..strokeWidth = 4.4..strokeCap = StrokeCap.round);
  }

  void _paintLunaCat(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..shader = ui.Gradient.radial(const Offset(50, 46), 58, const [Color(0xFFB955FF), Color(0xFF7622E8), Color(0xFF2D0766)], const [0, 0.56, 1]));
    final cat = Path()..moveTo(27, 102)..cubicTo(26, 84, 30, 70, 36, 62)..lineTo(32, 45)..lineTo(33, 27)..lineTo(44, 37)..cubicTo(48, 36, 54, 36, 58, 37)..lineTo(69, 27)..lineTo(70, 46)..lineTo(65, 62)..cubicTo(71, 70, 75, 84, 74, 102)..close();
    canvas.drawPath(cat, Paint()..color = const Color(0xFF070214));
  }

  void _paintMintyMochi(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..shader = ui.Gradient.radial(const Offset(35, 30), 75, const [Color(0xFFFFFEE8), Color(0xFFA8F8CE), Color(0xFFF7EA84), Color(0xFFFFC2BC)], const [0, 0.48, 0.82, 1]));
    const fCol = Color(0xFF426E52);
    canvas.drawCircle(const Offset(38, 46), 4.3, Paint()..color = fCol);
    final st = Paint()..color = fCol..style = PaintingStyle.stroke..strokeWidth = 3.6..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawPath(Path()..moveTo(66, 41)..lineTo(56, 46)..lineTo(66, 51), st);
    canvas.drawPath(Path()..moveTo(38, 58)..quadraticBezierTo(52, 63, 64, 54), st);
  }

  void _paintCocoaMochi(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = const Color(0xFFF2ECF8));
    final body = Path()..moveTo(50, 22)..cubicTo(77, 22, 92, 40, 92, 61)..cubicTo(92, 81, 75, 90, 50, 90)..cubicTo(25, 90, 8, 81, 8, 61)..cubicTo(8, 40, 23, 22, 50, 22)..close();
    canvas.drawPath(body, Paint()..shader = ui.Gradient.radial(const Offset(46, 30), 68, const [Color(0xFF9A7263), Color(0xFF6B4437), Color(0xFF3E2017)], const [0, 0.48, 1]));
    const c = Color(0xFF230C06);
    canvas.drawCircle(const Offset(37, 54), 3.6, Paint()..color = c);
    canvas.drawCircle(const Offset(63, 54), 3.6, Paint()..color = c);
    final st = Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 3.2..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(33, 47), const Offset(43, 51), st);
    canvas.drawLine(const Offset(67, 47), const Offset(57, 51), st);
    canvas.drawPath(Path()..moveTo(44, 63)..quadraticBezierTo(50, 58, 56, 63), st);
  }

  void _paintDownloaderAvatar(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..shader = ui.Gradient.linear(const Offset(10, 0), const Offset(90, 100), const [Color(0xFFA855F7), Color(0xFF7C3AED), Color(0xFF38BDF8)], const [0, 0.52, 1]));
    final p = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 6.5..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawLine(const Offset(50, 26), const Offset(50, 60), p);
    canvas.drawPath(Path()..moveTo(36, 48)..lineTo(50, 62)..lineTo(64, 48), p);
    canvas.drawLine(const Offset(32, 72), const Offset(68, 72), p..strokeWidth = 6.0);
  }

  void _paintSavedAvatar(Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..shader = ui.Gradient.linear(const Offset(10, 0), const Offset(90, 100), const [Color(0xFFC084FC), Color(0xFF8B5CF6), Color(0xFF60A5FA)], const [0, 0.50, 1]));
    final bm = Path()
      ..moveTo(34, 27)
      ..quadraticBezierTo(34, 23, 38.5, 23)
      ..lineTo(61.5, 23)
      ..quadraticBezierTo(66, 23, 66, 27)
      ..lineTo(66, 75)
      ..lineTo(50, 64)
      ..lineTo(34, 75)
      ..close();
    canvas.drawPath(bm, Paint()..color = Colors.white.withOpacity(0.95));
  }

  @override
  bool shouldRepaint(covariant _ContactAvatarPainter oldDelegate) => oldDelegate.keyName != keyName;
}

/// ============================================================================
/// CONTACTS BACKGROUND PAINTER (Clean Header — No Top-Right Blue Mochi!)
/// ============================================================================
class _ContactsBgPainter extends CustomPainter {
  static const double _vw = 867.0;
  static const double _vh = 1814.0;
  final bool isDark;
  final bool isMochi;
  const _ContactsBgPainter({required this.isDark, this.isMochi = false});

  @override
  void paint(Canvas canvas, Size size) {
    if (isMochi) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = isDark ? const Color(0xFF14121D) : const Color(0xFFF9F9FB),
      );
      return;
    }
    final scale = math.max(size.width / _vw, size.height / _vh);
    final dx = (size.width - _vw * scale) / 2.0;
    final dy = (size.height - _vh * scale) / 2.0;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);

    _drawSky(canvas);
    _drawTopHearts(canvas);
    _drawSparkles(canvas);
    _drawBottomPeachMochi(canvas);
    _drawBottomYellowMochi(canvas);

    canvas.restore();
  }

  void _blurOval(Canvas canvas, double cx, double cy, double rx, double ry, Color col, double blur, double op) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2),
      Paint()..color = col.withOpacity(op)..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  void _drawJellyInnerGlow(Canvas canvas, Path path) {
    final m = isDark ? 0.80 : 1.0;
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 38..color = Colors.white.withOpacity(0.68 * m)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 13..color = Colors.white.withOpacity(0.76 * m)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.2));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 3.0..color = Colors.white.withOpacity(0.38 * m)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));
  }

  Path _mochiBlob(double cx, double yTop, double yBot, double rx) {
    final h = yBot - yTop;
    final ySide = yTop + h * 0.58;
    return Path()
      ..moveTo(cx, yTop)
      ..cubicTo(cx + rx * 0.56, yTop, cx + rx, ySide - h * 0.34, cx + rx, ySide)
      ..cubicTo(cx + rx, ySide + h * 0.33, cx + rx * 0.62, yBot, cx, yBot)
      ..cubicTo(cx - rx * 0.62, yBot, cx - rx, ySide + h * 0.33, cx - rx, ySide)
      ..cubicTo(cx - rx, ySide - h * 0.34, cx - rx * 0.56, yTop, cx, yTop)
      ..close();
  }

  Path _star4(double rx, double ry) {
    final ix = rx * 0.36, iy = ry * 0.36;
    return Path()
      ..moveTo(0, -ry)
      ..quadraticBezierTo(ix * 0.42, -iy, ix, -iy)
      ..quadraticBezierTo(ix, -iy * 0.42, rx, 0)
      ..quadraticBezierTo(ix, iy * 0.42, ix, iy)
      ..quadraticBezierTo(ix * 0.42, iy, 0, ry)
      ..quadraticBezierTo(-ix * 0.42, iy, -ix, iy)
      ..quadraticBezierTo(-ix, iy * 0.42, -rx, 0)
      ..quadraticBezierTo(-ix, -iy * 0.42, -ix, -iy)
      ..quadraticBezierTo(-ix * 0.42, -iy, 0, -ry)
      ..close();
  }

  void _drawSky(Canvas canvas) {
    const rect = Rect.fromLTWH(0, 0, _vw, _vh);
    if (!isDark) {
      canvas.drawRect(rect, Paint()..shader = ui.Gradient.linear(const Offset(_vw * 0.4, 0), const Offset(_vw * 0.6, _vh), const [Color(0xFF3E0790), Color(0xFF6F1AC9), Color(0xFFB95AF9), Color(0xFFE7B3FD), Color(0xFFF1D8FE), Color(0xFFEBE4FE), Color(0xFFE5EBFE), Color(0xFFDDEFFE)], const [0, 0.09, 0.18, 0.28, 0.44, 0.68, 0.88, 1]));
      _blurOval(canvas, 120, 480, 310, 230, const Color(0xFFF8BAFE), 88, 0.72);
      _blurOval(canvas, 770, 540, 280, 220, const Color(0xFFC4D4FE), 88, 0.72);
      _blurOval(canvas, 140, 880, 310, 240, const Color(0xFFF4DCFE), 88, 0.78);
      _blurOval(canvas, 790, 960, 270, 250, const Color(0xFFD5EAFF), 88, 0.82);
      _blurOval(canvas, 140, 1340, 300, 240, const Color(0xFFF5E2FE), 88, 0.80);
      _blurOval(canvas, 790, 1420, 280, 260, const Color(0xFFC6EBFE), 88, 0.86);
      _blurOval(canvas, 760, 1720, 300, 210, const Color(0xFFCEEEFE), 88, 0.88);
    } else {
      canvas.drawRect(rect, Paint()..shader = ui.Gradient.linear(const Offset(_vw * 0.4, 0), const Offset(_vw * 0.6, _vh), const [Color(0xFF07021A), Color(0xFF170644), Color(0xFF290C68), Color(0xFF20104B), Color(0xFF140D34), Color(0xFF0D0A25), Color(0xFF08071B)], const [0, 0.11, 0.24, 0.42, 0.66, 0.86, 1]));
      _blurOval(canvas, 120, 480, 310, 230, const Color(0xFF9E22E6), 88, 0.34);
      _blurOval(canvas, 770, 540, 280, 220, const Color(0xFF3B82F6), 88, 0.24);
      _blurOval(canvas, 140, 920, 310, 240, const Color(0xFF7E22CE), 88, 0.26);
      _blurOval(canvas, 790, 990, 270, 250, const Color(0xFF0EA5E9), 88, 0.22);
      _blurOval(canvas, 790, 1420, 280, 260, const Color(0xFF0E7490), 88, 0.26);
      _blurOval(canvas, 160, 1700, 280, 180, const Color(0xFF9D174D), 88, 0.24);
      _blurOval(canvas, 760, 1710, 300, 210, const Color(0xFF155E75), 88, 0.28);
    }
  }

  void _drawTopHearts(Canvas canvas) {
    final heart = Path()..moveTo(0, -24)..cubicTo(-13, -46, -52, -46, -52, -11)..cubicTo(-52, 19, -18, 40, 0, 53)..cubicTo(18, 40, 52, 19, 52, -11)..cubicTo(52, -46, 13, -46, 0, -24)..close();
    const cols = [78.0, 250.0, 424.0, 598.0, 772.0];
    const rows = [
      (74.0, [0.14, 0.14, 0.14, 0.14, 0.14]),
      (204.0, [0.18, 0.20, 0.20, 0.18, 0.16]),
      (334.0, [0.14, 0.15, 0.14, 0.12, 0.10]),
    ];
    for (final (y, ops) in rows) {
      for (int c = 0; c < cols.length; c++) {
        final op = ops[c] * (isDark ? 0.90 : 1.0);
        canvas.save();
        canvas.translate(cols[c], y);
        canvas.drawPath(heart, Paint()..shader = ui.Gradient.linear(const Offset(0, -46), const Offset(0, 53), [const Color(0xFFC892FF).withOpacity(0.90 * op), const Color(0xFF8B4CF6).withOpacity(0.38 * op)])..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4));
        canvas.restore();
      }
    }
  }

  void _drawSparkle(Canvas canvas, Offset pos, double rx, double ry, Color outer, double op) {
    canvas.save();
    canvas.translate(pos.dx, pos.dy);
    final p = _star4(rx, ry);
    canvas.drawPath(p, Paint()..color = outer.withOpacity(op)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.5));
    canvas.drawPath(p, Paint()..color = outer.withOpacity(op));
    canvas.drawPath(_star4(rx * 0.58, ry * 0.58), Paint()..color = Colors.white.withOpacity(op));
    canvas.restore();
  }

  void _drawSparkles(Canvas canvas) {
    final c = isDark ? const Color(0xFF7CE8FF) : const Color(0xFFCBE4FF);
    _drawSparkle(canvas, const Offset(488, 166), 22, 22, c, 0.88);
    _drawSparkle(canvas, const Offset(454, 226), 13, 13, c, 0.68);
    _drawSparkle(canvas, const Offset(570, 1592), 16, 16, const Color(0xFFA8DFFF), 0.88);
  }

  void _drawBottomPeachMochi(Canvas canvas) {
    final path = _mochiBlob(115, 1572, 1792, 138);
    canvas.save();
    canvas.translate(115, 1680);
    canvas.rotate(-12 * math.pi / 180.0);
    canvas.translate(-115, -1680);
    canvas.drawPath(path, Paint()..color = const Color(0x73FFCDE8)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24));
    canvas.drawPath(Path()..moveTo(48, 1592)..quadraticBezierTo(40, 1571, 29, 1562), Paint()..color = const Color(0xFFB699A0)..style = PaintingStyle.stroke..strokeWidth = 11..strokeCap = StrokeCap.round);
    canvas.drawPath(Path()..moveTo(52, 1586)..cubicTo(48, 1558, 72, 1536, 108, 1536)..cubicTo(107, 1564, 86, 1586, 52, 1586)..close(), Paint()..color = const Color(0xFF5CE8AE));
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(path, Paint()..shader = ui.Gradient.linear(const Offset(100, 1572), const Offset(120, 1792), const [Color(0xFFFFF9F7), Color(0xFFFFD4E4), Color(0xFFFF9FE2)], const [0, 0.45, 1]));
    _blurOval(canvas, 122, 1598, 112, 56, const Color(0xFFFFFDFB), 24, 0.95);
    _blurOval(canvas, 52, 1708, 95, 74, const Color(0xFFFF84D4), 24, 0.86);
    _blurOval(canvas, 212, 1688, 82, 74, const Color(0xFFFFC5B2), 24, 0.88);
    _drawJellyInnerGlow(canvas, path);
    canvas.restore();
    canvas.restore();
  }

  void _drawBottomYellowMochi(Canvas canvas) {
    final path = _mochiBlob(720, 1510, 1736, 132);
    // Celebration burst drops
    canvas.save();
    canvas.translate(814, 1519);
    canvas.rotate(14 * math.pi / 180.0);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-7, -17, 14, 34), const Radius.circular(7)), Paint()..color = const Color(0xE08E70FB));
    canvas.restore();
    canvas.save();
    canvas.translate(838, 1546);
    canvas.rotate(52 * math.pi / 180.0);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-6.5, -14, 13, 28), const Radius.circular(6.5)), Paint()..color = const Color(0xEBFCE27A));
    canvas.restore();

    canvas.drawPath(path, Paint()..color = const Color(0x7AFFF5B8)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24));
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(path, Paint()..shader = ui.Gradient.linear(const Offset(660, 1510), const Offset(780, 1736), const [Color(0xFFFFFEE4), Color(0xFFF7FBD0), Color(0xFFDDF8DA)], const [0, 0.50, 1]));
    _blurOval(canvas, 718, 1538, 108, 52, const Color(0xFFFFFFF2), 24, 0.96);
    _blurOval(canvas, 642, 1645, 82, 72, const Color(0xFFB5F6D6), 24, 0.72);
    _blurOval(canvas, 792, 1620, 92, 78, const Color(0xFFFFE680), 24, 0.90);
    _blurOval(canvas, 810, 1682, 74, 54, const Color(0xFFFFD1B8), 24, 0.78);
    _drawJellyInnerGlow(canvas, path);
    canvas.restore();

    const fCol = Color(0xDC7A6D45);
    canvas.drawCircle(const Offset(690, 1560), 10.5, Paint()..color = fCol);
    canvas.drawCircle(const Offset(755, 1576), 10.5, Paint()..color = fCol);
    canvas.drawPath(Path()..moveTo(696, 1591)..quadraticBezierTo(718, 1612, 744, 1599), Paint()..color = fCol..style = PaintingStyle.stroke..strokeWidth = 10.5..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant _ContactsBgPainter oldDelegate) => oldDelegate.isDark != isDark;
}


// ============================================================================
// V28 DOWNLOADER BUBBLES (IMAGE 2: CHOOSE FORMAT · IMAGE 3: PROGRESS -> READY)
// ============================================================================
class _DownloaderFormatBubble extends StatefulWidget {
  final _ChatMessage msg;
  final bool isDark;
  final VoidCallback onDismiss;
  final void Function(bool isAudio, String quality) onStartDownload;

  const _DownloaderFormatBubble({
    required this.msg,
    required this.isDark,
    required this.onDismiss,
    required this.onStartDownload,
  });

  @override
  State<_DownloaderFormatBubble> createState() => _DownloaderFormatBubbleState();
}

class _DownloaderFormatBubbleState extends State<_DownloaderFormatBubble> {
  bool _isAudio = false;
  String _quality = '1080P';
  bool _started = false;

  static const _videoQuals = ['1080P', '720P', '480P', '360P'];
  static const _audioQuals = ['320K', '256K', '192K', '128K'];

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final quals = _isAudio ? _audioQuals : _videoQuals;
    if (!quals.contains(_quality)) _quality = quals.first;
    final titleCol = isDark ? Colors.white : const Color(0xFF140D28);
    final subCol = isDark ? const Color(0xFFD8C2FF) : const Color(0xFF5432B0);

    Widget formatCard(bool audioCard, IconData icon, String label) {
      final sel = _isAudio == audioCard;
      return Expanded(
        child: _SquishyTap(
          onTap: () => setState(() {
            _isAudio = audioCard;
            _quality = (_isAudio ? _audioQuals : _videoQuals).first;
          }),
          child: SizedBox(
            height: 82,
            child: _LiquidGlassSurface(
              isDark: isDark,
              borderRadius: BorderRadius.circular(18),
              blurSigma: 16.0,
              tintOpacity: isDark ? 0.46 : 0.34,
              tintGradient: sel
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? const [Color(0x949252FC), Color(0x826672FC), Color(0x8738B2FA)]
                          : const [Color(0xA39A60FE), Color(0x94727EFE), Color(0x9958AEFE)],
                    )
                  : null,
              child: Stack(
                children: [
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 28, color: sel ? Colors.white : (isDark ? const Color(0xFFEFEAFF) : const Color(0xFF2A1658))),
                        const SizedBox(height: 5),
                        Text(label, style: TextStyle(color: sel ? Colors.white : (isDark ? const Color(0xFFEFEAFF) : const Color(0xFF2A1658)), fontSize: 13.8, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  if (sel)
                    Positioned(
                      top: 7,
                      right: 7,
                      child: Container(
                        width: 19,
                        height: 19,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF6B2CF5)),
                        child: const Icon(Icons.check_rounded, size: 12, color: Colors.white),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(width: 35, height: 35, child: ClipOval(child: _ContactAvatar(avatarKey: 'downloader'))),
        const SizedBox(width: 8),
        Flexible(
          child: SizedBox(
            width: 294,
            child: _LiquidGlassSurface(
              isDark: isDark,
              borderRadius: BorderRadius.circular(26),
              padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.link_rounded, size: 20, color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF5428BE)),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Choose Format', style: TextStyle(color: titleCol, fontSize: 15.5, fontWeight: FontWeight.w700))),
                      _LiquidGlassSurface(
                        isDark: isDark,
                        borderRadius: BorderRadius.circular(999),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        blurSigma: 12.0,
                        tintOpacity: isDark ? 0.56 : 0.36,
                        child: Text(widget.msg.platform, style: TextStyle(color: subCol, fontSize: 10.6, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: widget.onDismiss,
                        child: Icon(Icons.close_rounded, size: 18, color: isDark ? Colors.white70 : const Color(0xFF5A4778)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      formatCard(false, Icons.videocam_rounded, 'Video'),
                      const SizedBox(width: 10),
                      formatCard(true, Icons.headphones_rounded, 'Audio'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome, size: 14, color: Color(0xFF8444F8)),
                      const SizedBox(width: 5),
                      Text(_isAudio ? 'Select Audio Quality' : 'Select Resolution', style: TextStyle(color: subCol, fontSize: 12.4, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: quals.map((q) {
                      final active = q == _quality;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: q == quals.last ? 0 : 6),
                          child: _SquishyTap(
                            onTap: () => setState(() => _quality = q),
                            child: SizedBox(
                              height: 31,
                              child: _LiquidGlassSurface(
                                isDark: isDark,
                                borderRadius: BorderRadius.circular(999),
                                blurSigma: 12.0,
                                tintOpacity: isDark ? 0.48 : 0.34,
                                tintGradient: active
                                    ? const LinearGradient(colors: [Color(0xAD9A5EFE), Color(0xA35CA8FE)])
                                    : null,
                                child: Center(
                                  child: Text(
                                    q,
                                    style: TextStyle(
                                      color: active ? Colors.white : titleCol,
                                      fontSize: 11.4,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  _SquishyTap(
                    onTap: () {
                      if (_started) return;
                      setState(() => _started = true);
                      widget.onStartDownload(_isAudio, _quality);
                    },
                    child: Opacity(
                      opacity: _started ? 0.72 : 1.0,
                      child: SizedBox(
                        height: 44,
                        child: _LiquidGlassSurface(
                          isDark: isDark,
                          borderRadius: BorderRadius.circular(999),
                          blurSigma: 16.0,
                          tintGradient: LinearGradient(
                            colors: isDark
                                ? const [Color(0xA6924CFA), Color(0x946C6CFC), Color(0xA038B2FA)]
                                : const [Color(0xB39852FD), Color(0xA67C72FE), Color(0xB358AEFE)],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.download_rounded, color: Colors.white, size: 19),
                              const SizedBox(width: 7),
                              Text(
                                _started ? 'Downloading ${_isAudio ? 'Audio' : _quality}...' : 'Download',
                                style: const TextStyle(color: Colors.white, fontSize: 14.4, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DownloaderResultBubble extends StatefulWidget {
  final _ChatMessage msg;
  final bool isDark;
  final VoidCallback onPlay;
  final VoidCallback onDownload;
  final VoidCallback onForward;
  final VoidCallback onDelete;

  const _DownloaderResultBubble({
    required this.msg,
    required this.isDark,
    required this.onPlay,
    required this.onDownload,
    required this.onForward,
    required this.onDelete,
  });

  @override
  State<_DownloaderResultBubble> createState() => _DownloaderResultBubbleState();
}

class _DownloaderResultBubbleState extends State<_DownloaderResultBubble> {
  late double _progress = widget.msg.downloadDone ? 1.0 : 0.08;
  late bool _done = widget.msg.downloadDone;
  bool _saved = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!_done) {
      _timer = Timer.periodic(const Duration(milliseconds: 190), (_) {
        if (!mounted) return;
        setState(() {
          _progress = math.min(1.0, _progress + 0.085);
          if (_progress >= 1.0) {
            _done = true;
            _timer?.cancel();
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final titleCol = isDark ? Colors.white : const Color(0xFF140D28);
    final subCol = isDark ? const Color(0xFFD8C2FF) : const Color(0xFF5432B0);
    final curMb = (widget.msg.totalMb * _progress).toStringAsFixed(1);
    final totMb = widget.msg.totalMb.toStringAsFixed(1);

    final card = SizedBox(
      width: 304,
      child: _LiquidGlassSurface(
        isDark: isDark,
        borderRadius: BorderRadius.circular(26),
        padding: const EdgeInsets.fromLTRB(12, 12, 13, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.msg.forwardedFrom != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  '↪ Forwarded from ${widget.msg.forwardedFrom}',
                  style: TextStyle(color: subCol, fontSize: 10.8, fontWeight: FontWeight.w700),
                ),
              ),
            Row(
              children: [
                GestureDetector(
                  onTap: _done ? widget.onPlay : null,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 98,
                      height: 72,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [widget.msg.thumbColorA, widget.msg.thumbColorB],
                              ),
                            ),
                            child: Icon(
                              widget.msg.isAudioDownload ? Icons.headphones_rounded : Icons.movie_filter_rounded,
                              color: Colors.white.withOpacity(0.28),
                              size: 36,
                            ),
                          ),
                          Center(
                            child: _done
                                ? Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withOpacity(0.28),
                                      border: Border.all(color: Colors.white.withOpacity(0.64), width: 1.2),
                                    ),
                                    child: Icon(
                                      widget.msg.isAudioDownload ? Icons.music_note_rounded : Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                  )
                                : Container(
                                    width: 50,
                                    height: 50,
                                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x8F221644)),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        SizedBox(
                                          width: 42,
                                          height: 42,
                                          child: CircularProgressIndicator(
                                            value: _progress,
                                            strokeWidth: 4.0,
                                            backgroundColor: Colors.white24,
                                            valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                                          ),
                                        ),
                                        Text(
                                          '${(_progress * 100).round()}%',
                                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                          Positioned(
                            left: 5,
                            bottom: 5,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(color: const Color(0xB8140C30), borderRadius: BorderRadius.circular(6)),
                              child: Text(widget.msg.quality, style: const TextStyle(color: Colors.white, fontSize: 9.2, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _done ? widget.msg.fileName : 'Downloading...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: titleCol, fontSize: 14.2, fontWeight: FontWeight.w700),
                            ),
                          ),
                          GestureDetector(
                            onTap: widget.onDelete,
                            child: Icon(Icons.close_rounded, size: 17, color: isDark ? Colors.white60 : const Color(0xFF5A4778)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _done ? '$totMb MB · ${widget.msg.platform} · Ready ✓' : '$curMb MB / $totMb MB',
                        style: TextStyle(color: subCol, fontSize: 12.0, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: _progress,
                          minHeight: 7,
                          backgroundColor: const Color(0x38926CF8),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF8B2CF5)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.white.withOpacity(isDark ? 0.12 : 0.36))),
              ),
              child: _done
                  ? Row(
                      children: [
                        Expanded(
                          child: _SquishyTap(
                            onTap: widget.onPlay,
                            child: SizedBox(
                              height: 32,
                              child: _LiquidGlassSurface(
                                isDark: isDark,
                                borderRadius: BorderRadius.circular(999),
                                blurSigma: 14.0,
                                tintGradient: const LinearGradient(colors: [Color(0xBA945AFE), Color(0xB35CA8FE)]),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.play_arrow_rounded, size: 15, color: Colors.white),
                                    SizedBox(width: 3),
                                    Text('Play', style: TextStyle(color: Colors.white, fontSize: 11.4, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _SquishyTap(
                            onTap: () {
                              setState(() => _saved = true);
                              widget.onDownload();
                            },
                            child: SizedBox(
                              height: 32,
                              child: _LiquidGlassSurface(
                                isDark: isDark,
                                borderRadius: BorderRadius.circular(999),
                                blurSigma: 14.0,
                                tintOpacity: isDark ? 0.52 : 0.36,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(_saved ? Icons.check_rounded : Icons.download_rounded, size: 14, color: isDark ? Colors.white : const Color(0xFF180E38)),
                                    const SizedBox(width: 3),
                                    Text(_saved ? 'Saved' : 'Download', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF180E38), fontSize: 11.2, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _SquishyTap(
                            onTap: widget.onForward,
                            child: SizedBox(
                              height: 32,
                              child: _LiquidGlassSurface(
                                isDark: isDark,
                                borderRadius: BorderRadius.circular(999),
                                blurSigma: 14.0,
                                tintOpacity: isDark ? 0.52 : 0.36,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.forward_rounded, size: 14, color: isDark ? Colors.white : const Color(0xFF180E38)),
                                    const SizedBox(width: 3),
                                    Text('Forward', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF180E38), fontSize: 11.2, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // V29 Delete Button: Vivid Ruby-Red Glass Orb Matching Mini Player Close Button!
                        _SquishyTap(
                          onTap: widget.onDelete,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFFF2A56).withOpacity(isDark ? 0.54 : 0.44),
                                  blurRadius: 14,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: _LiquidGlassSurface(
                              isDark: isDark,
                              borderRadius: BorderRadius.circular(999),
                              blurSigma: 8.0,
                              tintGradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xE6FF4C6C), Color(0xE0FF2650), Color(0xE6DC123A)],
                              ),
                              child: const Center(
                                child: Icon(Icons.delete_outline_rounded, size: 15, color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 19,
                          height: 19,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF8A48F8).withOpacity(0.18)),
                          child: Icon(Icons.bolt_rounded, size: 13, color: isDark ? const Color(0xFFD8C2FF) : const Color(0xFF6B28F2)),
                        ),
                        const SizedBox(width: 7),
                        Text('Keep app open for faster download', style: TextStyle(color: subCol, fontSize: 11.8, fontWeight: FontWeight.w600)),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );

    if (widget.msg.isMe) {
      return Align(alignment: Alignment.centerRight, child: card);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(width: 35, height: 35, child: ClipOval(child: _ContactAvatar(avatarKey: 'downloader'))),
        const SizedBox(width: 8),
        Flexible(child: card),
      ],
    );
  }
}

// ============================================================================
// V29 ANIMATED DOWNLOADER MOCHI AVATAR (Spinning Loader <-> Down Arrow Loop)
// ============================================================================
class _AnimatedDownloaderMochiAvatar extends StatelessWidget {
  const _AnimatedDownloaderMochiAvatar();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMochi = _MochiThemeScope.isMochi(context);
    if (isMochi) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: isDark ? const Color(0xFF1E2942) : const Color(0xFFE6F2FE),
          border: Border.all(color: isDark ? const Color(0xFF342E48) : const Color(0x286F4CC3)),
        ),
        child: Center(
          child: Icon(Icons.download_rounded, color: isDark ? const Color(0xFF90C8FF) : const Color(0xFF2E72D8), size: 21),
        ),
      );
    }
    return _LiquidGlassSurface(
      isDark: isDark,
      borderRadius: BorderRadius.circular(14),
      blurSigma: 20.0,
      tintGradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xC7607EFE), Color(0xBD38C6FC)],
      ),
      child: const Center(
        child: Icon(Icons.download_rounded, color: Colors.white, size: 21),
      ),
    );
  }
}

class _AnimatedSavedMochiAvatar extends StatelessWidget {
  const _AnimatedSavedMochiAvatar();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMochi = _MochiThemeScope.isMochi(context);
    if (isMochi) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: isDark ? const Color(0xFF292042) : const Color(0xFFEFEAFD),
          border: Border.all(color: isDark ? const Color(0xFF342E48) : const Color(0x286F4CC3)),
        ),
        child: Center(
          child: Icon(Icons.bookmark_rounded, color: isDark ? const Color(0xFFC7B2F8) : const Color(0xFF6F4CC3), size: 20),
        ),
      );
    }
    return _LiquidGlassSurface(
      isDark: isDark,
      borderRadius: BorderRadius.circular(14),
      blurSigma: 20.0,
      tintGradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xC7A466FE), Color(0xC2725CFE)],
      ),
      child: const Center(
        child: Icon(Icons.bookmark_rounded, color: Colors.white, size: 20),
      ),
    );
  }
}

// ============================================================================
// V29 LIVE VOICE & VIDEO CALL OVERLAY (GLASS THEME + MOCHI THEME ADAPTIVE!)
// ============================================================================
class _MochiLiveCallOverlay extends StatefulWidget {
  final String contactName;
  final String avatarKey;
  final bool isDark;
  final bool isVideo;
  final bool isMuted;
  final bool isSpeaker;
  final MochiAudioRoute audioRoute;
  final bool camOff;
  final bool flipped;
  final String statusText;
  final VoidCallback onMinimize;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleSpeaker;
  final VoidCallback onHoldSpeaker;
  final VoidCallback onToggleVideo;
  final VoidCallback onFlipCam;
  final VoidCallback onEndCall;

  const _MochiLiveCallOverlay({
    required this.contactName,
    required this.avatarKey,
    required this.isDark,
    required this.isVideo,
    required this.isMuted,
    required this.isSpeaker,
    required this.audioRoute,
    required this.camOff,
    required this.flipped,
    required this.statusText,
    required this.onMinimize,
    required this.onToggleMute,
    required this.onToggleSpeaker,
    required this.onHoldSpeaker,
    required this.onToggleVideo,
    required this.onFlipCam,
    required this.onEndCall,
  });

  @override
  State<_MochiLiveCallOverlay> createState() => _MochiLiveCallOverlayState();
}

class _MochiLiveCallOverlayState extends State<_MochiLiveCallOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();
  }
  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  IconData _audioRouteIcon(MochiAudioRoute r) => switch (r) {
        MochiAudioRoute.bluetooth => Icons.bluetooth_audio_rounded,
        MochiAudioRoute.wired => Icons.headphones_rounded,
        MochiAudioRoute.earpiece => Icons.phone_in_talk_rounded,
        MochiAudioRoute.speaker => Icons.volume_up_rounded,
      };

  String _audioRouteLabel(MochiAudioRoute r) => switch (r) {
        MochiAudioRoute.bluetooth => 'Bluetooth Headphones · Hold for devices',
        MochiAudioRoute.wired => 'Wired Headphones · Hold for devices',
        MochiAudioRoute.earpiece => 'Phone Earpiece · Hold for devices',
        MochiAudioRoute.speaker => 'Phone Speaker · Hold for devices',
      };

  @override
  Widget build(BuildContext context) {
    final isMochi = _MochiThemeScope.isMochi(context);
    final isCamOffNow = !widget.isVideo || widget.camOff;

    return BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isMochi
                ? (widget.isDark
                    ? const [Color(0xFF1D1A24), Color(0xFF16141E), Color(0xFF121018)]
                    : const [Color(0xFFE7E2F7), Color(0xFFF4F1FC), Color(0xFFF8F7FC)])
                : const [Color(0xEB1C0C4A), Color(0xF2120A2E), Color(0xF80C0820)],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              if (widget.isVideo)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 56),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 176,
                          height: 176,
                          child: _LiquidGlassSurface(
                            isDark: true,
                            borderRadius: BorderRadius.circular(999),
                            padding: const EdgeInsets.all(8),
                            blurSigma: 20.0,
                            tintOpacity: 0.24,
                            child: ClipOval(child: _ContactAvatar(avatarKey: widget.avatarKey)),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _LiquidGlassSurface(
                          isDark: true,
                          borderRadius: BorderRadius.circular(999),
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                          blurSigma: 14.0,
                          child: const Text('HD · 60fps · Encrypted', style: TextStyle(color: Color(0xFFE9DFFF), fontSize: 11.4, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
              if (widget.isVideo)
                Positioned(
                  right: 16,
                  bottom: 132,
                  child: _SquishyTap(
                    onTap: widget.onFlipCam,
                    child: SizedBox(
                      width: 96,
                      height: 132,
                      child: _LiquidGlassSurface(
                        isDark: true,
                        borderRadius: BorderRadius.circular(22),
                        tintOpacity: widget.camOff ? 0.78 : 0.34,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 50,
                              height: 50,
                              child: ClipOval(
                                child: Transform.scale(
                                  scaleX: widget.flipped ? -1.0 : 1.0,
                                  child: const _ContactAvatar(avatarKey: 'mochi_friend'),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
                              child: Text(widget.camOff ? 'Cam Off' : (widget.flipped ? 'Rear' : 'You'), style: const TextStyle(color: Colors.white, fontSize: 10.2, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _SquishyTap(
                              onTap: widget.onMinimize,
                              child: const _LiquidGlassOrb(size: 38, isDark: true, child: Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 22)),
                            ),
                            _LiquidGlassSurface(
                              isDark: true,
                              borderRadius: BorderRadius.circular(999),
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 13),
                                  const SizedBox(width: 6),
                                  Text(widget.isVideo ? 'Mochi Video Call' : 'Mochi Voice Call', style: const TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            if (widget.isVideo)
                              _SquishyTap(
                                onTap: widget.onFlipCam,
                                child: const _LiquidGlassOrb(size: 38, isDark: true, child: Icon(Icons.cameraswitch_rounded, color: Colors.white, size: 19)),
                              )
                            else
                              const SizedBox(width: 38),
                          ],
                        ),
                        if (widget.isVideo) ...[
                          const SizedBox(height: 12),
                          Text(widget.contactName, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                          Text(widget.statusText, style: TextStyle(color: Colors.white.withOpacity(0.86), fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ],
                      ],
                    ),
                    if (!widget.isVideo)
                      Column(
                        children: [
                          SizedBox(
                            width: 154,
                            height: 154,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                if (!widget.isMuted)
                                  AnimatedBuilder(
                                    animation: _pulseCtrl,
                                    builder: (_, __) {
                                      final p = _pulseCtrl.value;
                                      return Transform.scale(
                                        scale: 0.92 + 0.65 * p,
                                        child: Container(
                                          width: 122,
                                          height: 122,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(color: const Color(0xFFC4A8FF).withOpacity((1.0 - p) * 0.7), width: 2.2),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                SizedBox(
                                  width: 128,
                                  height: 128,
                                  child: _LiquidGlassSurface(
                                    isDark: true,
                                    borderRadius: BorderRadius.circular(999),
                                    padding: const EdgeInsets.all(6),
                                    blurSigma: 18.0,
                                    tintOpacity: 0.24,
                                    child: ClipOval(child: _ContactAvatar(avatarKey: widget.avatarKey)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(widget.contactName, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(widget.statusText, style: TextStyle(color: Colors.white.withOpacity(0.86), fontSize: 14.5, fontWeight: FontWeight.w600)),
                        ],
                      ),

                    // V34 Animated Audio Route Chip + Animated Call Control Orbs (Bluetooth/Wired/CamOff/MicOff)
                    Column(
                      children: [
                        _SquishyTap(
                          onTap: widget.onHoldSpeaker,
                          child: _LiquidGlassSurface(
                            isDark: true,
                            borderRadius: BorderRadius.circular(999),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            blurSigma: 16.0,
                            tintOpacity: 0.22,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(_audioRouteIcon(widget.audioRoute), color: Colors.white, size: 14),
                                const SizedBox(width: 6),
                                Text(_audioRouteLabel(widget.audioRoute), style: const TextStyle(color: Colors.white, fontSize: 11.2, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 9),
                        _LiquidGlassSurface(
                          isDark: true,
                          borderRadius: BorderRadius.circular(34),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _SquishyTap(
                                onTap: widget.onToggleSpeaker,
                                onLongPress: widget.onHoldSpeaker,
                                child: _LiquidGlassOrb(
                                  size: 52,
                                  isDark: true,
                                  accentTinted: widget.audioRoute != MochiAudioRoute.earpiece,
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 280),
                                    transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: c),
                                    child: Icon(_audioRouteIcon(widget.audioRoute), key: ValueKey(widget.audioRoute), color: Colors.white, size: 23),
                                  ),
                                ),
                              ),
                              _SquishyTap(
                                onTap: widget.onToggleVideo,
                                child: _LiquidGlassOrb(
                                  size: 52,
                                  isDark: true,
                                  accentTinted: !isCamOffNow,
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 280),
                                    transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: c),
                                    child: Icon(
                                      isCamOffNow ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                                      key: ValueKey('cam_$isCamOffNow'),
                                      color: Colors.white,
                                      size: 23,
                                    ),
                                  ),
                                ),
                              ),
                              _SquishyTap(
                                onTap: widget.onToggleMute,
                                child: SizedBox(
                                  width: 52,
                                  height: 52,
                                  child: _LiquidGlassSurface(
                                    isDark: true,
                                    borderRadius: BorderRadius.circular(999),
                                    blurSigma: 14.0,
                                    tintGradient: widget.isMuted
                                        ? const LinearGradient(colors: [Color(0xC7FF4C6C), Color(0xC2DC123A)])
                                        : null,
                                    child: Center(
                                      child: AnimatedSwitcher(
                                        duration: const Duration(milliseconds: 280),
                                        transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: c),
                                        child: Icon(
                                          widget.isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                                          key: ValueKey('mic_${widget.isMuted}'),
                                          color: Colors.white,
                                          size: 23,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              _SquishyTap(
                                onTap: widget.onEndCall,
                                child: Container(
                                  width: 56,
                                  height: 56,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [BoxShadow(color: Color(0x88FF264E), blurRadius: 22, offset: Offset(0, 6))],
                                  ),
                                  child: _LiquidGlassSurface(
                                    isDark: true,
                                    borderRadius: BorderRadius.circular(999),
                                    blurSigma: 14.0,
                                    tintGradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [Color(0xE0FF4C6C), Color(0xDBFF2650), Color(0xE0DC123A)],
                                    ),
                                    child: const Center(child: Icon(Icons.call_end_rounded, color: Colors.white, size: 26)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared Liquid-Glass Audio Output Picker Sheet (Speaker / Earpiece / Bluetooth / Wired)
void _showMochiAudioRouteSheet({
  required BuildContext context,
  required bool isDark,
  required MochiAudioRoute current,
  required ValueChanged<MochiAudioRoute> onSelected,
}) {
  final titleCol = isDark ? Colors.white : const Color(0xFF140D28);
  final subCol = isDark ? Colors.white70 : const Color(0xC238265C);
  const routes = [
    (MochiAudioRoute.speaker, Icons.volume_up_rounded, 'Phone Speaker', 'Loudspeaker · Built-in'),
    (MochiAudioRoute.earpiece, Icons.phone_in_talk_rounded, 'Phone Earpiece', 'Quiet receiver · Ear mode'),
    (MochiAudioRoute.bluetooth, Icons.bluetooth_audio_rounded, 'Bluetooth Headphones', 'Wireless Audio · Connected'),
    (MochiAudioRoute.wired, Icons.headphones_rounded, 'Wired Headphones', '3.5mm / USB-C · Plugged in'),
  ];

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
      child: _LiquidGlassSurface(
        isDark: isDark,
        borderRadius: BorderRadius.circular(28),
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Audio Output', style: TextStyle(color: titleCol, fontSize: 15.6, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('Switch between Speaker, Bluetooth & Wired audio', style: TextStyle(color: subCol, fontSize: 11.4)),
            const SizedBox(height: 10),
            for (final (route, ico, name, sub) in routes)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: _SquishyTap(
                  onTap: () {
                    onSelected(route);
                    Navigator.pop(ctx);
                  },
                  child: _LiquidGlassSurface(
                    isDark: isDark,
                    borderRadius: BorderRadius.circular(19),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    blurSigma: 16.0,
                    tintGradient: current == route
                        ? const LinearGradient(colors: [Color(0xC2925CFC), Color(0xC25CAEFE)])
                        : null,
                    child: Row(
                      children: [
                        Icon(ico, color: current == route ? Colors.white : (isDark ? const Color(0xFFD8C2FF) : const Color(0xFF5424DA)), size: 21),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: TextStyle(color: current == route ? Colors.white : titleCol, fontSize: 13.6, fontWeight: FontWeight.w700)),
                              Text(sub, style: TextStyle(color: current == route ? Colors.white70 : subCol, fontSize: 11.2)),
                            ],
                          ),
                        ),
                        if (current == route) const Icon(Icons.check_circle_rounded, color: Colors.white, size: 19),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// V34 Pre-Send Photo & Video Editor Result
class _MediaEditResult {
  final String caption;
  final bool spoiler;
  final String sizeLabel;
  final String durationLabel;
  const _MediaEditResult({required this.caption, required this.spoiler, required this.sizeLabel, required this.durationLabel});
}

class _DrawnStroke {
  final List<Offset> points;
  final Color color;
  final double width;
  const _DrawnStroke(this.points, this.color, this.width);
}

class _EditorCanvasPainter extends CustomPainter {
  final List<_DrawnStroke> strokes;
  const _EditorCanvasPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      if (s.points.length < 2) continue;
      final p = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
      for (int i = 1; i < s.points.length; i++) {
        path.lineTo(s.points[i].dx, s.points[i].dy);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _EditorCanvasPainter oldDelegate) => true;
}

/// V34 Liquid-Glass Pre-Send Photo & Video Editor (Crop/Rotate/Draw/Sticker/Text/Trim/Quality/Adjust)
class _MochiMediaEditorModal extends StatefulWidget {
  final _SampleMedia media;
  final String recipientName;
  final bool initialSpoiler;
  final bool isDark;
  const _MochiMediaEditorModal({
    required this.media,
    required this.recipientName,
    required this.initialSpoiler,
    required this.isDark,
  });

  @override
  State<_MochiMediaEditorModal> createState() => _MochiMediaEditorModalState();
}

class _MochiMediaEditorModalState extends State<_MochiMediaEditorModal> {
  String _mode = 'main'; // main, crop, draw, sticker, text, quality, adjust
  late bool _spoiler = widget.initialSpoiler;
  bool _hdPhoto = true;
  bool _vidMuted = false;
  int _vidQualIdx = 2;
  RangeValues _trim = const RangeValues(0.0, 1.0);
  double _angleDeg = 0.0;
  int _rot90 = 0;
  bool _flipX = false;
  double _brightness = 1.0;
  Color _drawColor = const Color(0xFFFF3B5C);
  final double _brushSize = 5.0;
  final List<_DrawnStroke> _strokes = [];
  String _overlayText = '';
  final TextEditingController _captionCtrl = TextEditingController();
  final TextEditingController _textOverlayCtrl = TextEditingController(text: 'Add text');

  static const _qualLabels = ['240p', '360p', '480p', '720p', '1080p'];

  @override
  void dispose() {
    _captionCtrl.dispose();
    _textOverlayCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVid = widget.media.isVideo;
    final durSec = math.max(1, ((_trim.end - _trim.start) * 12).round());
    final durLabel = isVid ? '00:${durSec.toString().padLeft(2, '0')}' : '';
    final qualStr = isVid ? _qualLabels[_vidQualIdx] : (_hdPhoto ? 'HD' : 'SD');

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.92,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xF21B0D44), Color(0xF70C081E)],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Top Glass Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                    child: Row(
                      children: [
                        _SquishyTap(
                          onTap: () => _mode != 'main' ? setState(() => _mode = 'main') : Navigator.pop(context),
                          child: const _LiquidGlassOrb(size: 36, isDark: true, child: Icon(Icons.chevron_left_rounded, color: Colors.white, size: 22)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.recipientName, style: const TextStyle(color: Colors.white, fontSize: 15.2, fontWeight: FontWeight.w700)),
                              Text(isVid ? '$qualStr · $durLabel · ${widget.media.size}' : '$qualStr · ${widget.media.size}', style: const TextStyle(color: Color(0xCCE2DAFF), fontSize: 11.4)),
                            ],
                          ),
                        ),
                        if (_mode == 'draw')
                          TextButton(
                            onPressed: () => setState(() { if (_strokes.isNotEmpty) _strokes.removeLast(); }),
                            child: const Text('Undo', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          ),
                        _SquishyTap(
                          onTap: () => setState(() => _spoiler = !_spoiler),
                          child: _LiquidGlassOrb(
                            size: 36,
                            isDark: true,
                            accentTinted: _spoiler,
                            child: const Icon(Icons.visibility_off_outlined, color: Colors.white, size: 17),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Interactive Media Canvas Stage
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: GestureDetector(
                          onPanStart: _mode == 'draw'
                              ? (d) => setState(() => _strokes.add(_DrawnStroke([d.localPosition], _drawColor, _brushSize)))
                              : null,
                          onPanUpdate: _mode == 'draw'
                              ? (d) => setState(() { if (_strokes.isNotEmpty) _strokes.last.points.add(d.localPosition); })
                              : null,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..scale(_flipX ? -1.0 : 1.0, 1.0, 1.0)
                                  ..rotateZ((_rot90 + _angleDeg) * math.pi / 180.0),
                                child: ColorFiltered(
                                  colorFilter: ColorFilter.matrix([
                                    _brightness, 0, 0, 0, 0,
                                    0, _brightness, 0, 0, 0,
                                    0, 0, _brightness, 0, 0,
                                    0, 0, 0, 1, 0,
                                  ]),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [widget.media.c1, widget.media.c2],
                                      ),
                                    ),
                                    child: Center(
                                      child: Icon(isVid ? Icons.play_circle_fill_rounded : Icons.photo_rounded, color: Colors.white.withOpacity(0.75), size: 74),
                                    ),
                                  ),
                                ),
                              ),
                              CustomPaint(painter: _EditorCanvasPainter(_strokes)),
                              if (_overlayText.isNotEmpty)
                                Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: Colors.white38),
                                    ),
                                    child: Text(_overlayText, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                                  ),
                                ),
                              if (isVid && _mode == 'main')
                                Positioned(
                                  left: 10,
                                  right: 10,
                                  bottom: 10,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      _SquishyTap(
                                        onTap: () => setState(() => _vidMuted = !_vidMuted),
                                        child: _LiquidGlassSurface(
                                          isDark: true,
                                          borderRadius: BorderRadius.circular(999),
                                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(_vidMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: Colors.white, size: 15),
                                              const SizedBox(width: 5),
                                              Text(_vidMuted ? 'Muted' : 'Sound', style: const TextStyle(color: Colors.white, fontSize: 11.6, fontWeight: FontWeight.w700)),
                                            ],
                                          ),
                                        ),
                                      ),
                                      _LiquidGlassSurface(
                                        isDark: true,
                                        borderRadius: BorderRadius.circular(999),
                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                        child: const Text('Edit Cover ›', style: TextStyle(color: Colors.white, fontSize: 11.6, fontWeight: FontWeight.w700)),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Video Trimmer Range Slider (Image 8)
                  if (isVid && _mode == 'main')
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: RangeSlider(
                        values: _trim,
                        activeColor: const Color(0xFFA376FE),
                        inactiveColor: Colors.white24,
                        onChanged: (v) {
                          if (v.end - v.start >= 0.15) setState(() => _trim = v);
                        },
                      ),
                    ),

                  // Contextual Sub-Tool Panel
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                    child: switch (_mode) {
                      'crop' => Column(
                          children: [
                            Text('${_angleDeg.toStringAsFixed(1)}°', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                            Row(
                              children: [
                                IconButton(onPressed: () => setState(() => _flipX = !_flipX), icon: const Icon(Icons.flip_rounded, color: Colors.white)),
                                Expanded(child: Slider(value: _angleDeg, min: -45, max: 45, activeColor: const Color(0xFFA376FE), onChanged: (v) => setState(() => _angleDeg = v))),
                                IconButton(onPressed: () => setState(() => _rot90 = (_rot90 + 90) % 360), icon: const Icon(Icons.rotate_right_rounded, color: Colors.white)),
                              ],
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(onPressed: () => setState(() { _angleDeg = 0; _rot90 = 0; _flipX = false; _mode = 'main'; }), child: const Text('CANCEL', style: TextStyle(color: Colors.white70))),
                                TextButton(onPressed: () => setState(() => _mode = 'main'), child: const Text('CROP', style: TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.w800))),
                              ],
                            ),
                          ],
                        ),
                      'draw' => Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                for (final c in const [Colors.white, Color(0xFFFF3B5C), Color(0xFFFFD60A), Color(0xFF30D158), Color(0xFF38BDF8), Color(0xFFA855F7)])
                                  GestureDetector(
                                    onTap: () => setState(() => _drawColor = c),
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: c,
                                        border: Border.all(color: Colors.white, width: _drawColor == c ? 3 : 1.2),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(onPressed: () => setState(() => _mode = 'main'), child: const Text('✕', style: TextStyle(color: Colors.white))),
                                TextButton(onPressed: () => setState(() => _mode = 'draw'), child: const Text('DRAW', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                                TextButton(onPressed: () => setState(() => _mode = 'text'), child: const Text('TEXT', style: TextStyle(color: Colors.white70))),
                                TextButton(onPressed: () => setState(() => _mode = 'main'), child: const Text('✓', style: TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.w800))),
                              ],
                            ),
                          ],
                        ),
                      'text' => Column(
                          children: [
                            _LiquidGlassSurface(
                              isDark: true,
                              borderRadius: BorderRadius.circular(999),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                              child: TextField(
                                controller: _textOverlayCtrl,
                                style: const TextStyle(color: Colors.white, fontSize: 14),
                                onChanged: (v) => setState(() => _overlayText = v),
                                decoration: const InputDecoration(hintText: 'Add text...', hintStyle: TextStyle(color: Colors.white54), border: InputBorder.none),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(onPressed: () => setState(() => _mode = 'draw'), child: const Text('DRAW', style: TextStyle(color: Colors.white70))),
                                TextButton(onPressed: () => setState(() { _overlayText = _textOverlayCtrl.text.trim(); _mode = 'main'; }), child: const Text('DONE', style: TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.w800))),
                              ],
                            ),
                          ],
                        ),
                      'quality' => Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Smaller size', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                Text(_qualLabels[_vidQualIdx], style: const TextStyle(color: Color(0xFFC4B5FD), fontWeight: FontWeight.w800)),
                                const Text('Higher quality', style: TextStyle(color: Colors.white70, fontSize: 12)),
                              ],
                            ),
                            Slider(
                              value: _vidQualIdx.toDouble(),
                              min: 0,
                              max: 4,
                              divisions: 4,
                              activeColor: const Color(0xFF58B8FE),
                              onChanged: (v) => setState(() => _vidQualIdx = v.round()),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(onPressed: () => setState(() => _mode = 'main'), child: const Text('CANCEL', style: TextStyle(color: Colors.white70))),
                                TextButton(onPressed: () => setState(() => _mode = 'main'), child: const Text('DONE', style: TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.w800))),
                              ],
                            ),
                          ],
                        ),
                      'adjust' => Column(
                          children: [
                            Row(
                              children: [
                                const Text('Brightness', style: TextStyle(color: Colors.white, fontSize: 12)),
                                Expanded(child: Slider(value: _brightness, min: 0.6, max: 1.45, activeColor: const Color(0xFFA376FE), onChanged: (v) => setState(() => _brightness = v))),
                              ],
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(onPressed: () => setState(() => _brightness = 1.0), child: const Text('RESET', style: TextStyle(color: Colors.white70))),
                                TextButton(onPressed: () => setState(() => _mode = 'main'), child: const Text('DONE', style: TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.w800))),
                              ],
                            ),
                          ],
                        ),
                      _ => Column(
                          children: [
                            _LiquidGlassSurface(
                              isDark: true,
                              borderRadius: BorderRadius.circular(999),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                              child: TextField(
                                controller: _captionCtrl,
                                style: const TextStyle(color: Colors.white, fontSize: 14),
                                decoration: const InputDecoration(hintText: 'Add a caption...', hintStyle: TextStyle(color: Colors.white60), border: InputBorder.none),
                              ),
                            ),
                            const SizedBox(height: 9),
                            Row(
                              children: [
                                Expanded(
                                  child: _LiquidGlassSurface(
                                    isDark: true,
                                    borderRadius: BorderRadius.circular(999),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                                      children: [
                                        IconButton(onPressed: () => setState(() => _mode = 'crop'), icon: const Icon(Icons.crop_rotate_rounded, color: Colors.white, size: 21)),
                                        IconButton(onPressed: () => setState(() => _mode = 'draw'), icon: const Icon(Icons.brush_rounded, color: Colors.white, size: 21)),
                                        TextButton(
                                          onPressed: () => setState(() {
                                            if (isVid) {
                                              _mode = 'quality';
                                            } else {
                                              _hdPhoto = !_hdPhoto;
                                            }
                                          }),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 1.5), borderRadius: BorderRadius.circular(6)),
                                            child: Text(qualStr, style: const TextStyle(color: Colors.white, fontSize: 10.6, fontWeight: FontWeight.w800)),
                                          ),
                                        ),
                                        IconButton(onPressed: () => setState(() => _mode = 'adjust'), icon: const Icon(Icons.tune_rounded, color: Colors.white, size: 21)),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                _SquishyTap(
                                  onTap: () => Navigator.pop(
                                    context,
                                    _MediaEditResult(
                                      caption: _captionCtrl.text.trim(),
                                      spoiler: _spoiler,
                                      sizeLabel: widget.media.size,
                                      durationLabel: durLabel,
                                    ),
                                  ),
                                  child: const _LiquidGlassOrb(
                                    size: 48,
                                    isDark: true,
                                    accentTinted: true,
                                    child: Icon(Icons.send_rounded, color: Colors.white, size: 21),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// V40 Discover: Watch Together Cinema Modal (Translucent Liquid Glass + Fullscreen Cinema + Live Voice + Mochi Reactions)
class _MochiWatchTogetherModal extends StatefulWidget {
  final bool isDark;
  const _MochiWatchTogetherModal({required this.isDark});

  @override
  State<_MochiWatchTogetherModal> createState() => _MochiWatchTogetherModalState();
}

class _MochiWatchTogetherModalState extends State<_MochiWatchTogetherModal> {
  bool _screenShareMode = false;
  bool _playing = true;
  bool _voiceMuted = false;
  bool _voiceJoined = true;
  bool _isFullscreen = false;
  bool _isLandscape = false;
  bool _hudHidden = false;
  MochiAudioRoute _audioRoute = MochiAudioRoute.speaker;
  double _progress = 0.22;
  String _movieTitle = 'Starlight Rooftop Cinema';
  String? _lastBurstMochiId;

  static const List<String> _kWtMochiIds = ['hug_blue', 'xd', 'starry', 'shock', 'party'];

  IconData _routeIcon(MochiAudioRoute r) => switch (r) {
        MochiAudioRoute.bluetooth => Icons.bluetooth_audio_rounded,
        MochiAudioRoute.wired => Icons.headphones_rounded,
        MochiAudioRoute.earpiece => Icons.phone_in_talk_rounded,
        MochiAudioRoute.speaker => Icons.volume_up_rounded,
      };

  Widget _buildCinemaBox() {
    final stage = GestureDetector(
      onTap: () => setState(() => _hudHidden = !_hudHidden),
      child: _LiquidGlassSurface(
        isDark: true,
        borderRadius: BorderRadius.circular(_isFullscreen ? 0 : 24),
        tintGradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xD62C1468), Color(0xD6121E4A)],
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LiquidGlassSurface(
                    isDark: true,
                    borderRadius: BorderRadius.circular(999),
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                    blurSigma: 18.0,
                    tintOpacity: 0.16,
                    child: Text(
                      _screenShareMode ? 'LIVE SCREEN SHARE · 60FPS' : 'MOCHI CINEMA · 1080P SYNC',
                      style: const TextStyle(color: Colors.white, fontSize: 10.6, fontWeight: FontWeight.w800, letterSpacing: 0.4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(_movieTitle, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  if (_lastBurstMochiId != null && _kMochiMap[_lastBurstMochiId!] != null) ...[
                    const SizedBox(height: 8),
                    _MochiEmojiWidget(def: _kMochiMap[_lastBurstMochiId!]!, size: 36),
                  ],
                ],
              ),
            ),
            // Fullscreen Top HUD
            if (_isFullscreen && !_hudHidden)
              Positioned(
                top: 14,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    _SquishyTap(
                      onTap: () => setState(() {
                        _isFullscreen = false;
                        _isLandscape = false;
                        _hudHidden = false;
                      }),
                      child: const _LiquidGlassOrb(size: 36, isDark: true, child: Icon(Icons.chevron_left_rounded, color: Colors.white, size: 22)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _LiquidGlassSurface(
                        isDark: true,
                        borderRadius: BorderRadius.circular(999),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        blurSigma: 20.0,
                        tintOpacity: 0.36,
                        child: Text(_movieTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12.6, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _SquishyTap(
                      onTap: () => setState(() => _isLandscape = !_isLandscape),
                      child: _LiquidGlassOrb(size: 36, isDark: true, accentTinted: _isLandscape, child: const Icon(Icons.screen_rotation_rounded, color: Colors.white, size: 17)),
                    ),
                  ],
                ),
              ),
            // Normal Mode Top-Right Fullscreen Trigger (Smooth Tap-to-Hide/Show)
            if (!_isFullscreen)
              Positioned(
                top: 10,
                right: 10,
                child: IgnorePointer(
                  ignoring: _hudHidden,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 240),
                    opacity: _hudHidden ? 0.0 : 1.0,
                    child: _SquishyTap(
                      onTap: () => setState(() {
                        _isFullscreen = true;
                        _hudHidden = false;
                      }),
                      child: const _LiquidGlassOrb(size: 34, isDark: true, child: Icon(Icons.fullscreen_rounded, color: Colors.white, size: 19)),
                    ),
                  ),
                ),
              ),
            // Translucent Glass Playback Bar (Anchored at Bottom + Smooth Tap-to-Hide/Show in Normal & Fullscreen!)
            Positioned(
              left: 10,
              right: 10,
              bottom: _isFullscreen ? 20 : 10,
              child: IgnorePointer(
                ignoring: _hudHidden,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  offset: _hudHidden ? const Offset(0, 0.45) : Offset.zero,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 240),
                    opacity: _hudHidden ? 0.0 : 1.0,
                    child: _LiquidGlassSurface(
                  isDark: true,
                  borderRadius: BorderRadius.circular(999),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  blurSigma: 22.0,
                  tintOpacity: 0.34,
                  child: Row(
                    children: [
                      _SquishyTap(
                        onTap: () => setState(() => _playing = !_playing),
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: _LiquidGlassSurface(
                            isDark: true,
                            borderRadius: BorderRadius.circular(999),
                            blurSigma: 18.0,
                            tintGradient: const LinearGradient(colors: [Color(0xB8925CFC), Color(0xB35CAEFE)]),
                            child: Center(child: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 18)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _progress,
                          activeColor: const Color(0xFFA376FE),
                          inactiveColor: Colors.white24,
                          onChanged: (v) => setState(() => _progress = v),
                        ),
                      ),
                      _SquishyTap(
                        onTap: () => setState(() {
                          _isFullscreen = !_isFullscreen;
                          _hudHidden = false;
                          if (!_isFullscreen) _isLandscape = false;
                        }),
                        child: _LiquidGlassOrb(
                          size: 28,
                          isDark: true,
                          child: Icon(_isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded, color: Colors.white, size: 16),
                        ),
                      ),
                    ],
                  ),
                ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return _isFullscreen && _isLandscape ? RotatedBox(quarterTurns: 1, child: stage) : stage;
  }

  @override
  Widget build(BuildContext context) {
    if (_isFullscreen) {
      return SizedBox(
        height: MediaQuery.of(context).size.height,
        child: Container(
          color: const Color(0xFF05040C),
          child: SafeArea(child: _buildCinemaBox()),
        ),
      );
    }

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.86,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xF51A0D44), Color(0xFA0C0820)],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _SquishyTap(
                          onTap: () => Navigator.pop(context),
                          child: const _LiquidGlassOrb(size: 36, isDark: true, child: Icon(Icons.chevron_left_rounded, color: Colors.white, size: 22)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Watch Together', style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800)),
                              Text('● Local player · ${_partnerLabel()}', style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 11.4, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _SquishyTap(
                            onTap: () => setState(() {
                              _screenShareMode = false;
                              _movieTitle = 'Starlight Rooftop Cinema';
                            }),
                            child: _LiquidGlassSurface(
                              isDark: true,
                              borderRadius: BorderRadius.circular(999),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              blurSigma: 22.0,
                              tintGradient: !_screenShareMode
                                  ? const LinearGradient(colors: [Color(0xAD925CFC), Color(0xA67486FE), Color(0xAD38BDF8)])
                                  : null,
                              tintOpacity: 0.14,
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.movie_creation_outlined, color: Colors.white, size: 16),
                                  SizedBox(width: 6),
                                  Text('Device Movie', style: TextStyle(color: Colors.white, fontSize: 12.6, fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SquishyTap(
                            onTap: () => setState(() {
                              _screenShareMode = true;
                              _movieTitle = 'Live Screen Share';
                            }),
                            child: _LiquidGlassSurface(
                              isDark: true,
                              borderRadius: BorderRadius.circular(999),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              blurSigma: 22.0,
                              tintGradient: _screenShareMode
                                  ? const LinearGradient(colors: [Color(0xAD925CFC), Color(0xA67486FE), Color(0xAD38BDF8)])
                                  : null,
                              tintOpacity: 0.14,
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.screen_share_outlined, color: Colors.white, size: 16),
                                  SizedBox(width: 6),
                                  Text('Screen Share', style: TextStyle(color: Colors.white, fontSize: 12.6, fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AspectRatio(aspectRatio: 16 / 10.2, child: _buildCinemaBox()),
                    const SizedBox(height: 12),
                    // Built-in Translucent Liquid-Glass Voice Call & Mochi Reaction Card
                    _LiquidGlassSurface(
                      isDark: true,
                      borderRadius: BorderRadius.circular(24),
                      padding: const EdgeInsets.all(12),
                      blurSigma: 24.0,
                      tintOpacity: 0.12,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              SizedBox(width: 36, height: 36, child: ClipOval(child: _ContactAvatar(avatarKey: _avatarKeyForPartner(ProfileStore.profile.partnerAvatar)))),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_partnerLabel(), style: const TextStyle(color: Colors.white, fontSize: 13.0, fontWeight: FontWeight.w700)),
                                    Text(_voiceJoined ? (_voiceMuted ? 'Mic Muted' : 'Voice Call Live') : 'Voice Paused', style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 11.0)),
                                  ],
                                ),
                              ),
                              _SquishyTap(
                                onTap: () => setState(() {
                                  const all = MochiAudioRoute.values;
                                  _audioRoute = all[(_audioRoute.index + 1) % all.length];
                                }),
                                onLongPress: () => _showMochiAudioRouteSheet(
                                  context: context,
                                  isDark: true,
                                  current: _audioRoute,
                                  onSelected: (r) => setState(() => _audioRoute = r),
                                ),
                                child: _LiquidGlassOrb(size: 38, isDark: true, accentTinted: _audioRoute != MochiAudioRoute.earpiece, child: Icon(_routeIcon(_audioRoute), color: Colors.white, size: 18)),
                              ),
                              const SizedBox(width: 7),
                              _SquishyTap(
                                onTap: () => setState(() => _voiceMuted = !_voiceMuted),
                                child: _LiquidGlassOrb(size: 38, isDark: true, accentTinted: _voiceMuted, child: Icon(_voiceMuted ? Icons.mic_off_rounded : Icons.mic_rounded, color: Colors.white, size: 18)),
                              ),
                              const SizedBox(width: 7),
                              _SquishyTap(
                                onTap: () => setState(() => _voiceJoined = !_voiceJoined),
                                child: SizedBox(
                                  width: 38,
                                  height: 38,
                                  child: _LiquidGlassSurface(
                                    isDark: true,
                                    borderRadius: BorderRadius.circular(999),
                                    blurSigma: 20.0,
                                    tintGradient: const LinearGradient(colors: [Color(0xBDFF4C6C), Color(0xBDDC123A)]),
                                    child: const Center(child: Icon(Icons.call_end_rounded, color: Colors.white, size: 18)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 11),
                          Row(
                            children: [
                              for (int i = 0; i < _kWtMochiIds.length; i++) ...[
                                if (i > 0) const SizedBox(width: 7),
                                Expanded(
                                  child: _SquishyTap(
                                    onTap: () => setState(() => _lastBurstMochiId = _kWtMochiIds[i]),
                                    child: _LiquidGlassSurface(
                                      isDark: true,
                                      borderRadius: BorderRadius.circular(999),
                                      padding: const EdgeInsets.symmetric(vertical: 6),
                                      blurSigma: 20.0,
                                      tintOpacity: 0.14,
                                      child: Center(
                                        child: _MochiEmojiWidget(def: _kMochiMap[_kWtMochiIds[i]]!, size: 24),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ============================================================================
/// V35 CUSTOM SHELF BIN ICON (Exact shelf_bin_icon.svg evenodd path!)
/// ============================================================================
class _ShelfBinIcon extends StatelessWidget {
  final double size;
  final Color color;
  const _ShelfBinIcon({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * (250.0 / 350.0),
      child: CustomPaint(painter: _ShelfBinPainter(color: color)),
    );
  }
}

class _ShelfBinPainter extends CustomPainter {
  final Color color;
  const _ShelfBinPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 350.0, size.height / 250.0);
    canvas.translate(-12.0, -46.0);

    final path = Path()..fillType = PathFillType.evenOdd;
    // Outer rounded bin body (M 73 70 H 301 C 326 70 344 88 344 113 V 228 ...)
    path.moveTo(73, 70);
    path.lineTo(301, 70);
    path.cubicTo(326, 70, 344, 88, 344, 113);
    path.lineTo(344, 228);
    path.cubicTo(344, 253, 326, 271, 301, 271);
    path.lineTo(73, 271);
    path.cubicTo(48, 271, 30, 253, 30, 228);
    path.lineTo(30, 113);
    path.cubicTo(30, 88, 48, 70, 73, 70);
    path.close();
    // Inner handle cutout (M 145 126 H 230 C 243 126 252 135 252 147 ...)
    path.moveTo(145, 126);
    path.lineTo(230, 126);
    path.cubicTo(243, 126, 252, 135, 252, 147);
    path.cubicTo(252, 159, 243, 168, 230, 168);
    path.lineTo(145, 168);
    path.cubicTo(132, 168, 123, 159, 123, 147);
    path.cubicTo(123, 135, 132, 126, 145, 126);
    path.close();

    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ShelfBinPainter oldDelegate) => oldDelegate.color != color;
}

/// ============================================================================
/// V35 EMBEDDED PROFILE AVATAR PACK (6 Custom 3D Avatars from Profile Avatar.zip)
/// ============================================================================
class _UserAvatarPackV35 {
  static const List<String> _b64 = [
    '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'
  ];
  static final List<Uint8List?> _cache = List<Uint8List?>.filled(_b64.length, null);
  static int get count => _b64.length;

  static Uint8List bytesAt(int idx) {
    final i = idx.clamp(0, _b64.length - 1);
    return _cache[i] ??= base64Decode(_b64[i]);
  }
}

/// ============================================================================
/// V35 SQUISHY PROFILE AVATAR PICKER SHEET (GLASS THEME & MOCHI THEME MATCHED!)
/// ============================================================================
class _MochiProfileAvatarPickerSheet extends StatefulWidget {
  final bool isDark;
  final bool isMochi;
  final int? initialIndex;

  const _MochiProfileAvatarPickerSheet({
    required this.isDark,
    required this.isMochi,
    required this.initialIndex,
  });

  @override
  State<_MochiProfileAvatarPickerSheet> createState() => _MochiProfileAvatarPickerSheetState();
}

class _MochiProfileAvatarPickerSheetState extends State<_MochiProfileAvatarPickerSheet>
    with TickerProviderStateMixin {
  late int? _pendingIdx = widget.initialIndex ?? 0;
  late final AnimationController _previewBounce;

  @override
  void initState() {
    super.initState();
    _previewBounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      lowerBound: 0.0,
      upperBound: 1.0,
      value: 1.0,
    );
  }

  @override
  void dispose() {
    _previewBounce.dispose();
    super.dispose();
  }

  void _selectIdx(int idx) {
    setState(() => _pendingIdx = idx);
    _previewBounce
      ..value = 0.0
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final isMochi = widget.isMochi;
    final titleCol = isDark ? const Color(0xFFF4F2FA) : const Color(0xFF1E182D);
    final subCol = isDark ? const Color(0xFF9A90B5) : const Color(0xFF7B6E9B);
    final accentCol = isMochi
        ? (isDark ? const Color(0xFFCFBCF3) : const Color(0xFF6F4CC3))
        : const Color(0xFF8B5CF6);

    final sheetContent = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 4.5,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              color: accentCol.withOpacity(0.28),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Choose Profile Avatar', style: TextStyle(color: titleCol, fontSize: 16.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      isMochi ? 'Mochi Theme · Squishy Avatar Studio 🍡' : 'Glass Theme · Squishy Avatar Studio ✨',
                      style: TextStyle(color: subCol, fontSize: 11.8, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              _SquishyTap(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accentCol.withOpacity(0.14),
                  ),
                  child: Icon(Icons.close_rounded, color: titleCol, size: 17),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Live Squishy Preview Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              color: isMochi
                  ? (isDark ? const Color(0xFF141319) : Colors.white)
                  : Colors.white.withOpacity(isDark ? 0.08 : 0.44),
              border: Border.all(
                color: isMochi
                    ? (isDark ? const Color(0xFF2B273C) : const Color(0xFFEAE5F7))
                    : Colors.white.withOpacity(isDark ? 0.16 : 0.65),
              ),
            ),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _previewBounce,
                  builder: (_, child) {
                    final t = _previewBounce.value;
                    final sx = 1.0 + math.sin(t * math.pi * 2) * (1.0 - t) * 0.14;
                    final sy = 1.0 - math.sin(t * math.pi * 2) * (1.0 - t) * 0.12;
                    return Transform.scale(scaleX: sx, scaleY: sy, child: child);
                  },
                  child: Container(
                    width: 60,
                    height: 60,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accentCol,
                    ),
                    child: ClipOval(
                      child: _pendingIdx != null
                          ? Image.memory(_UserAvatarPackV35.bytesAt(_pendingIdx!), fit: BoxFit.cover)
                          : const _ContactAvatar(avatarKey: 'mochi_friend'),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Zen', style: TextStyle(color: titleCol, fontSize: 15.0, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        color: accentCol.withOpacity(0.14),
                      ),
                      child: Text(
                        _pendingIdx != null ? 'Selected · Mochi #${_pendingIdx! + 1}' : 'Default Mochi Avatar',
                        style: TextStyle(color: accentCol, fontSize: 11.2, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 6 Custom Avatar Tiles Grid with Squishy Tap Physics!
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _UserAvatarPackV35.count,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 11,
              mainAxisSpacing: 11,
            ),
            itemBuilder: (_, idx) {
              final isSel = _pendingIdx == idx;
              return _SquishyTap(
                onTap: () => _selectIdx(idx),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    color: isMochi
                        ? (isDark ? const Color(0xFF242030) : Colors.white)
                        : Colors.white.withOpacity(isDark ? 0.10 : 0.48),
                    border: Border.all(
                      color: isSel
                          ? accentCol
                          : (isMochi
                              ? (isDark ? const Color(0xFF322D45) : const Color(0xFFEAE5F7))
                              : Colors.white.withOpacity(isDark ? 0.14 : 0.55)),
                      width: isSel ? 2.4 : 1.1,
                    ),
                    boxShadow: isSel
                        ? [BoxShadow(color: accentCol.withOpacity(0.32), blurRadius: 14, offset: const Offset(0, 5))]
                        : null,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(17),
                        child: Image.memory(_UserAvatarPackV35.bytesAt(idx), fit: BoxFit.cover),
                      ),
                      if (isSel)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: accentCol),
                            child: Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: (isMochi && isDark) ? const Color(0xFF1B1726) : Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _SquishyTap(
                onTap: () => Navigator.pop(context, -1),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: accentCol.withOpacity(0.14),
                  ),
                  alignment: Alignment.center,
                  child: Text('Default', style: TextStyle(color: titleCol, fontSize: 13.2, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SquishyTap(
                  onTap: () => Navigator.pop(context, _pendingIdx),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      color: isMochi ? accentCol : null,
                      gradient: isMochi ? null : const LinearGradient(colors: [Color(0xFF9862FD), Color(0xFF5EB5FE)]),
                      boxShadow: [BoxShadow(color: accentCol.withOpacity(0.34), blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Apply Avatar ✨',
                      style: TextStyle(
                        color: (isMochi && isDark) ? const Color(0xFF1B1726) : Colors.white,
                        fontSize: 14.0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
        child: isMochi
            ? Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  color: isDark ? const Color(0xFF1D1A24) : const Color(0xFFF8F7FC),
                  border: Border.all(color: isDark ? const Color(0xFF302B42) : const Color(0xFFE3DCF4), width: 1.5),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(isDark ? 0.55 : 0.16), blurRadius: 34, offset: const Offset(0, 12))],
                ),
                child: sheetContent,
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(32),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(32),
                      color: isDark ? const Color(0xC2120F26) : const Color(0xA6FFFFFF),
                      border: Border.all(color: Colors.white.withOpacity(isDark ? 0.22 : 0.78), width: 1.3),
                      boxShadow: const [BoxShadow(color: Color(0x52261062), blurRadius: 38, offset: Offset(0, 14))],
                    ),
                    child: sheetContent,
                  ),
                ),
              ),
      ),
    );
  }
}


/// ============================================================================
/// V37 STAGGERED ONE-BY-ONE WAVE POP ANIMATION FOR MOCHI REACTION EMOJIS
/// ============================================================================
class _StaggeredWavePop extends StatefulWidget {
  final int delayMs;
  final Widget child;
  const _StaggeredWavePop({required this.delayMs, required this.child});

  @override
  State<_StaggeredWavePop> createState() => _StaggeredWavePopState();
}

class _StaggeredWavePopState extends State<_StaggeredWavePop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
    _timer = Timer(Duration(milliseconds: widget.delayMs), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) {
        final t = _ctrl.value;
        final sc = Curves.easeOutBack.transform(t).clamp(0.0, 1.25);
        final op = (t * 2.2).clamp(0.0, 1.0);
        final dy = (1.0 - Curves.easeOutCubic.transform(t)) * 12.0;
        return Opacity(
          opacity: op,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(scale: 0.42 + 0.58 * sc, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}


/// ============================================================================
/// V44 CUSTOM THEME-ADAPTIVE IN-APP NOTIFICATION BANNER
/// (Liquid Glass · Soft Fluid 360° Rim Light · Mochi Theme + Quick Expand/Reply)
/// ============================================================================
class _MochiInAppNotificationBanner extends StatelessWidget {
  final _ContactEntry contact;
  final String body;
  final bool isDark;
  final bool expanded;
  final TextEditingController replyCtrl;
  final VoidCallback onTapBanner;
  final VoidCallback onDismiss;
  final VoidCallback onToggleExpand;
  final ValueChanged<String> onQuickReact;
  final ValueChanged<String> onQuickReply;

  static const List<String> _kNotiMochis = ['hug_blue', 'xd', 'starry', 'blush', 'party'];

  const _MochiInAppNotificationBanner({
    required this.contact,
    required this.body,
    required this.isDark,
    required this.expanded,
    required this.replyCtrl,
    required this.onTapBanner,
    required this.onDismiss,
    required this.onToggleExpand,
    required this.onQuickReact,
    required this.onQuickReply,
  });

  @override
  Widget build(BuildContext context) {
    final isMochi = _MochiThemeScope.isMochi(context);
    final titleCol = isDark ? const Color(0xFFF6F4FC) : const Color(0xFF1C162E);
    final subCol = isDark ? const Color(0xCCDFD7F6) : const Color(0xCC4B3C72);
    final mutedCol = isDark ? const Color(0x99CFC6EA) : const Color(0x996B5C8E);

    return GestureDetector(
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -180) onDismiss();
      },
      child: Material(
        color: Colors.transparent,
        child: _LiquidGlassSurface(
          isDark: isDark,
          borderRadius: BorderRadius.circular(26),
          blurSigma: 26.0,
          lift: 0.35,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(26),
                  onTap: onTapBanner,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: _ContactAvatar(avatarKey: contact.avatarKey),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      contact.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: titleCol, fontSize: 13.6, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  Text(' · now', style: TextStyle(color: mutedCol, fontSize: 11.6, fontWeight: FontWeight.w500)),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                body,
                                maxLines: expanded ? 3 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: subCol, fontSize: 12.6, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _SquishyTap(
                          onTap: onToggleExpand,
                          child: AnimatedRotation(
                            duration: const Duration(milliseconds: 260),
                            turns: expanded ? 0.5 : 0.0,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isMochi
                                    ? (isDark ? const Color(0xFF2A243A) : const Color(0xFFF0ECFD))
                                    : Colors.white.withOpacity(isDark ? 0.16 : 0.30),
                              ),
                              child: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: isMochi ? (isDark ? const Color(0xFFCFBCF3) : const Color(0xFF6A47BD)) : titleCol,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (expanded)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 11),
                    child: Column(
                      children: [
                        Divider(height: 1, color: Colors.white.withOpacity(isDark ? 0.14 : 0.30)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            for (int i = 0; i < _kNotiMochis.length; i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              Expanded(
                                child: _SquishyTap(
                                  onTap: () => onQuickReact(_kNotiMochis[i]),
                                  child: Container(
                                    height: 32,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(99),
                                      color: isMochi
                                          ? (isDark ? const Color(0xFF262134) : const Color(0xFFF2EEFC))
                                          : Colors.white.withOpacity(isDark ? 0.12 : 0.24),
                                    ),
                                    child: Center(
                                      child: _MochiEmojiWidget(def: _kMochiMap[_kNotiMochis[i]]!, size: 22),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.fromLTRB(12, 3, 4, 3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(99),
                            color: isMochi
                                ? (isDark ? const Color(0xFF141319) : const Color(0xFFF3EFFC))
                                : Colors.white.withOpacity(isDark ? 0.10 : 0.28),
                            border: Border.all(
                              color: isMochi
                                  ? (isDark ? const Color(0xFF2E2940) : const Color(0xFFE5DDF7))
                                  : Colors.white.withOpacity(isDark ? 0.18 : 0.34),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: replyCtrl,
                                  style: TextStyle(color: titleCol, fontSize: 12.6),
                                  decoration: InputDecoration(
                                    hintText: 'Quick reply...',
                                    hintStyle: TextStyle(color: mutedCol, fontSize: 12.4),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                                  ),
                                  onSubmitted: (v) {
                                    if (v.trim().isNotEmpty) onQuickReply(v.trim());
                                  },
                                ),
                              ),
                              _SquishyTap(
                                onTap: () {
                                  final v = replyCtrl.text.trim();
                                  if (v.isNotEmpty) onQuickReply(v);
                                },
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isMochi ? (isDark ? const Color(0xFFCFBCF3) : const Color(0xFF6F4CC3)) : null,
                                    gradient: isMochi
                                        ? null
                                        : const LinearGradient(colors: [Color(0xD4925CFC), Color(0xCC48BCFF)]),
                                  ),
                                  child: Icon(
                                    Icons.send_rounded,
                                    size: 14,
                                    color: (isMochi && isDark) ? const Color(0xFF1B1726) : Colors.white,
                                  ),
                                ),
                              ),
                            ],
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
