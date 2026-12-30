import 'geo.dart';

DateTime? _date(Object? v) => DateTime.tryParse(v?.toString() ?? '')?.toLocal();

/// بيانات المزاد كما يرسلها السيرفر.
class AuctionInfo {
  final double startPrice;
  final double minIncrement;
  final DateTime endsAt;
  final double? currentBid;
  final int bidCount;
  final bool open;
  final bool joined;
  final bool leading;
  final double? buyNowPrice;
  final String winnerName;
  final bool closedByBuyNow;

  /// صاحب أعلى مزايدة، ومعرّفه فارغ إن كانت الأسماء مخفية.
  final UserMini? topBidder;
  final bool hideBidders;

  const AuctionInfo({
    required this.startPrice,
    required this.minIncrement,
    required this.endsAt,
    this.currentBid,
    this.bidCount = 0,
    this.open = true,
    this.joined = false,
    this.leading = false,
    this.buyNowPrice,
    this.winnerName = '',
    this.closedByBuyNow = false,
    this.topBidder,
    this.hideBidders = false,
  });

  /// أقل مبلغ مسموح للمزايدة التالية.
  double get minimumNextBid =>
      currentBid == null ? startPrice : currentBid! + minIncrement;

  double get displayPrice => currentBid ?? startPrice;

  Duration get remaining {
    final d = endsAt.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  bool get isRunning => open && remaining > Duration.zero;

  Map<String, dynamic> toJson() => {
        'startPrice': startPrice,
        'minIncrement': minIncrement,
        'endsAt': endsAt.toUtc().toIso8601String(),
        'currentBid': currentBid,
        'bidCount': bidCount,
        'open': open,
        'joined': joined,
        'leading': leading,
        'buyNowPrice': buyNowPrice,
        'winnerName': winnerName,
        'closedByBuyNow': closedByBuyNow,
        'hideBidders': hideBidders,
        if (topBidder != null) 'topBidder': {'userId': topBidder!.id, 'name': topBidder!.name, 'avatarUrl': topBidder!.avatarUrl},
      };

  static AuctionInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final ends = _date(raw['endsAt']);
    if (ends == null) return null;
    return AuctionInfo(
      startPrice: (raw['startPrice'] as num?)?.toDouble() ?? 0,
      minIncrement: (raw['minIncrement'] as num?)?.toDouble() ?? 1,
      endsAt: ends,
      currentBid: (raw['currentBid'] as num?)?.toDouble(),
      buyNowPrice: (raw['buyNowPrice'] as num?)?.toDouble(),
      winnerName: raw['winnerName']?.toString() ?? '',
      closedByBuyNow: raw['closedByBuyNow'] == true,
      hideBidders: raw['hideBidders'] == true,
      topBidder: switch (raw['topBidder']) {
        final Map b => UserMini(b['userId']?.toString() ?? '', b['name']?.toString() ?? 'مزايد', b['avatarUrl']?.toString() ?? '', verified: b['verified'] == true),
        _ => null,
      },
      bidCount: (raw['bidCount'] as num?)?.toInt() ?? 0,
      open: raw['open'] != false,
      joined: raw['joined'] == true,
      leading: raw['leading'] == true,
    );
  }
}

class BidView {
  final String name;
  final double amount;
  final DateTime at;
  final bool verified;
  /// فارغ إن أخفى صاحب المزاد الأسماء.
  final String userId;
  final String avatarUrl;
  const BidView(this.name, this.amount, this.at, {this.verified = false, this.userId = '', this.avatarUrl = ''});

  static BidView? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final amount = (raw['amount'] as num?)?.toDouble();
    if (amount == null) return null;
    return BidView(
      raw['name']?.toString() ?? 'مزايد',
      amount,
      _date(raw['at']) ?? DateTime.now(),
      verified: raw['verified'] == true,
      userId: raw['userId']?.toString() ?? '',
      avatarUrl: raw['avatarUrl']?.toString() ?? '',
    );
  }
}

/// بطاقة الإعلان في المحادثة كما كانت وقت إرسال الرسالة.
class ChatListing {
  final String id;
  final String title;
  final String imageUrl;
  final num price;
  final String place;
  final bool isAuction;
  const ChatListing({required this.id, required this.title, this.imageUrl = '', this.price = 0, this.place = '', this.isAuction = false});

  static ChatListing? fromJson(Object? raw) {
    if (raw is! Map || '${raw['id'] ?? ''}'.isEmpty) return null;
    return ChatListing(
      id: '${raw['id']}',
      title: '${raw['title'] ?? ''}',
      imageUrl: '${raw['imageUrl'] ?? ''}',
      price: raw['price'] is num ? raw['price'] as num : 0,
      place: '${raw['place'] ?? ''}',
      isAuction: raw['isAuction'] == true,
    );
  }
}

class ChatThread {
  final String id;
  final String listingId;
  final String listingTitle;
  final String imageUrl;
  final String otherName;
  final bool iAmSeller;
  final String lastText;
  final bool lastMine;
  final bool lastRead;
  final DateTime updatedAt;
  final int unread;
  final bool listingActive;
  final String listingStatus;
  final String otherId;
  final String otherAvatar;
  final bool otherOnline;
  /// محادثة خاصة مع صديق (بدون إعلان).
  final bool direct;
  final ChatListing? listing;

  /// جارية: الإعلان ما زال معروضاً (أو محادثة خاصة) ونشاط خلال آخر 30 يوماً.
  bool get isOngoing =>
      (direct || listingActive) && DateTime.now().difference(updatedAt) < const Duration(days: 30);

  const ChatThread({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.imageUrl,
    required this.otherName,
    required this.iAmSeller,
    required this.lastText,
    required this.lastMine,
    this.lastRead = false,
    required this.updatedAt,
    required this.unread,
    this.listingActive = true,
    this.listingStatus = 'active',
    this.otherId = '',
    this.otherAvatar = '',
    this.otherOnline = false,
    this.direct = false,
    this.listing,
  });

  static ChatThread? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    final last = raw['lastMessage'];
    return ChatThread(
      id: id,
      listingId: raw['listingId']?.toString() ?? '',
      listingTitle: raw['listingTitle']?.toString() ?? '',
      imageUrl: raw['imageUrl']?.toString() ?? '',
      otherName: raw['otherName']?.toString() ?? 'مستخدم حراج',
      iAmSeller: raw['iAmSeller'] == true,
      lastText: last is Map ? last['text']?.toString() ?? '' : '',
      lastMine: last is Map && last['mine'] == true,
      lastRead: last is Map && last['read'] == true,
      updatedAt: _date(raw['updatedAt']) ?? DateTime.now(),
      unread: (raw['unread'] as num?)?.toInt() ?? 0,
      listingActive: raw['listingActive'] != false,
      listingStatus: raw['listingStatus']?.toString() ?? 'active',
      otherId: raw['otherId']?.toString() ?? '',
      otherAvatar: raw['otherAvatar']?.toString() ?? '',
      otherOnline: raw['otherOnline'] == true,
      direct: raw['direct'] == true,
      listing: ChatListing.fromJson(raw['listing']),
    );
  }
}

/// مرفق رسالة: صورة أو فيديو أو مقطع صوتي.
class ChatAttachment {
  final String type; // image | video | audio
  final String url;
  final int? durationSec;
  const ChatAttachment(this.type, this.url, {this.durationSec});

  static ChatAttachment? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type']?.toString() ?? '';
    final url = raw['url']?.toString() ?? '';
    if (!const ['image', 'video', 'audio'].contains(type) || !url.startsWith('https://')) return null;
    return ChatAttachment(type, url, durationSec: (raw['durationSec'] as num?)?.toInt());
  }

  Map<String, dynamic> toJson() => {'type': type, 'url': url, if (durationSec != null) 'durationSec': durationSec};
}

/// حال رسالتي: تُرسل الآن، أو وصلت للخادم، أو تعذر إرسالها.
enum SendState { sending, sent, failed }

class ChatMessage {
  final String id;
  final String text;
  final DateTime at;
  final bool mine;
  final GeoPoint? location;
  final ChatAttachment? attachment;
  final ChatListing? listing;

  /// قرأها الطرف الآخر (لرسائلي).
  final bool read;
  final SendState state;

  const ChatMessage({
    required this.id,
    required this.text,
    required this.at,
    required this.mine,
    this.location,
    this.attachment,
    this.listing,
    this.read = false,
    this.state = SendState.sent,
  });

  ChatMessage withState(SendState s) =>
      ChatMessage(id: id, text: text, at: at, mine: mine, location: location, attachment: attachment, listing: listing, read: read, state: s);

  static ChatMessage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    return ChatMessage(
      id: id,
      text: raw['text']?.toString() ?? '',
      at: _date(raw['at']) ?? DateTime.now(),
      mine: raw['mine'] == true,
      read: raw['read'] == true,
      location: GeoPoint.fromJson(raw['location']),
      attachment: ChatAttachment.fromJson(raw['attachment']),
      listing: ChatListing.fromJson(raw['listing']),
    );
  }
}

/// زر في إشعار الإدارة ووجهته.
class NoticeButton {
  final String text;
  final String action;
  final String value;
  const NoticeButton(this.text, this.action, this.value);
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final String kind;
  final String? ref;
  final DateTime at;
  final String imageUrl;
  /// صورة صاحب الحدث (مرسل الرسالة أو طلب الصداقة).
  final String iconUrl;
  /// نوع التنبيه الذي يحدد صوته ولونه في الإدارة.
  final String category;

  /// bell: للجرس فقط، فلا يظهر على شاشة الجوال.
  final String scope;
  /// ad: بطاقة إعلان بصورة كبيرة.
  final String layout;
  final String tone;
  final String color;
  final String effect;
  final List<NoticeButton> buttons;
  bool get isAd => layout == 'ad';

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.at,
    this.ref,
    this.imageUrl = '',
    this.iconUrl = '',
    this.category = '',
    this.scope = '',
    this.layout = '',
    this.tone = '',
    this.color = '',
    this.effect = '',
    this.buttons = const [],
  });

  static AppNotification? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    return AppNotification(
      id: id,
      title: raw['title']?.toString() ?? '',
      body: raw['body']?.toString() ?? '',
      kind: raw['kind']?.toString() ?? 'admin',
      ref: raw['ref']?.toString(),
      at: _date(raw['createdAt']) ?? DateTime.now(),
      imageUrl: raw['imageUrl']?.toString() ?? '',
      iconUrl: raw['iconUrl']?.toString() ?? '',
      category: raw['category']?.toString() ?? '',
      scope: raw['scope']?.toString() ?? '',
      layout: raw['layout']?.toString() ?? '',
      tone: raw['tone']?.toString() ?? '',
      color: raw['color']?.toString() ?? '',
      effect: raw['effect']?.toString() ?? '',
      buttons: [if (raw['buttons'] is List) for (final b in raw['buttons'] as List) if (b is Map && '${b['text'] ?? ''}'.isNotEmpty) NoticeButton('${b['text']}', '${b['action']}', '${b['value']}')],
    );
  }
}

/// حالة توثيق الهوية على السيرفر.
class KycInfo {
  final String status; // unverified | pending | verified | rejected
  final String docType;
  final String maskedId;
  final String note;
  const KycInfo({this.status = 'unverified', this.docType = '', this.maskedId = '', this.note = ''});

  static KycInfo fromJson(Object? raw) {
    if (raw is! Map) return const KycInfo();
    return KycInfo(
      status: raw['status']?.toString() ?? 'unverified',
      docType: raw['docType']?.toString() ?? '',
      maskedId: raw['maskedId']?.toString() ?? '',
      note: raw['note']?.toString() ?? '',
    );
  }
}

/// ملف مستخدم عام (البائع أو أي مستخدم).
/// رقم المعرّف (ID) للمستخدم: الرقم المعروض ودرجة تميزه ودور صاحبه (يحدد لونه).
class PublicIdInfo {
  final String id;
  final String base;
  final bool premium;
  final String tier; // legend | royal | diamond | gold | silver
  final String tierLabel;
  /// شعار التميز الممنوح تلقائياً حسب المشتريات، أو فارغ.
  final String emblem;
  final String role; // user | business | moderator | admin
  final String roleLabel;
  final DateTime? expiresAt;
  const PublicIdInfo({
    required this.id,
    this.base = '',
    this.premium = false,
    this.tier = '',
    this.tierLabel = '',
    this.emblem = '',
    this.role = 'user',
    this.roleLabel = '',
    this.expiresAt,
  });

  static PublicIdInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    return PublicIdInfo(
      id: id,
      base: raw['base']?.toString() ?? id,
      premium: raw['premium'] == true,
      tier: raw['tier']?.toString() ?? '',
      tierLabel: raw['tierLabel']?.toString() ?? '',
      emblem: raw['emblem']?.toString() ?? '',
      role: raw['role']?.toString() ?? 'user',
      roleLabel: raw['roleLabel']?.toString() ?? '',
      expiresAt: DateTime.tryParse(raw['expiresAt']?.toString() ?? ''),
    );
  }
}

class PublicProfile {
  final String id;
  final String name;
  final String avatarUrl;
  final String coverUrl;
  final String bio;
  final String city;
  final bool verified;
  final DateTime? joinedAt;
  final int followers;
  final int following;
  final int listings;
  final int sold;
  final bool isMe;
  final bool isFollowing;
  final List<BadgeInfo> badges;
  final int tier;
  final bool staff;
  final String phone;
  final String phoneVisibility;
  final Map<String, CosmeticItem> cosmetics;
  final String country;
  final String staffTitle;
  /// الصداقة: none | outgoing | incoming | friends (null لحسابي).
  final String? friendStatus;
  final String friendRequestId;
  final int friends;
  final PublicIdInfo? pid;
  /// male | female | '' (غير محدد).
  final String gender;
  /// حظرتُ هذا المستخدم: لا يظهر إلا اسمه مع زر إلغاء الحظر.
  final bool blockedByMe;
  /// تفاصيل الملف: العمل، التعليم، العنوان، اللغات، روابط التواصل (فارغة إن أخفاها صاحبها).
  final Map<String, dynamic> details;
  /// السيرة الذاتية العامة إن وُجدت.
  final String cvId;

  /// ما يسمح به صاحب الملف لي (المتابعة، القوائم، المراسلة...). الغائب مسموح.
  final Map<String, dynamic> can;

  /// إعدادات خصوصيتي (لملفي فقط)، و[privacyLocked] إن كانت الإدارة تديرها.
  final Map<String, dynamic> privacy;
  final bool privacyLocked;

  bool allows(String what) => can[what] != false;

  const PublicProfile({
    required this.id,
    required this.name,
    this.avatarUrl = '',
    this.coverUrl = '',
    this.bio = '',
    this.city = '',
    this.verified = false,
    this.joinedAt,
    this.followers = 0,
    this.following = 0,
    this.listings = 0,
    this.sold = 0,
    this.isMe = false,
    this.isFollowing = false,
    this.badges = const [],
    this.tier = 0,
    this.staff = false,
    this.phone = '',
    this.phoneVisibility = 'nobody',
    this.cosmetics = const {},
    this.country = '',
    this.staffTitle = '',
    this.friendStatus,
    this.friendRequestId = '',
    this.friends = 0,
    this.pid,
    this.gender = '',
    this.blockedByMe = false,
    this.details = const {},
    this.cvId = '',
    this.can = const {},
    this.privacy = const {},
    this.privacyLocked = false,
  });

  static PublicProfile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    int n(String k) => (raw[k] as num?)?.toInt() ?? 0;
    return PublicProfile(
      id: id,
      name: raw['name']?.toString() ?? 'مستخدم حراج',
      avatarUrl: raw['avatarUrl']?.toString() ?? '',
      coverUrl: raw['coverUrl']?.toString() ?? '',
      bio: raw['bio']?.toString() ?? '',
      city: raw['city']?.toString() ?? '',
      verified: raw['verified'] == true,
      joinedAt: _date(raw['joinedAt']),
      followers: n('followers'),
      following: n('following'),
      listings: n('listings'),
      sold: n('sold'),
      isMe: raw['isMe'] == true,
      isFollowing: raw['isFollowing'] == true,
      badges: BadgeInfo.listFrom(raw['badges']),
      tier: n('tier').clamp(0, 4),
      staff: raw['staff'] == true,
      phone: raw['phone']?.toString() ?? '',
      phoneVisibility: raw['phoneVisibility']?.toString() ?? 'nobody',
      cosmetics: CosmeticItem.mapFrom(raw['cosmetics']),
      country: raw['country']?.toString() ?? '',
      staffTitle: raw['staffTitle']?.toString() ?? '',
      friendStatus: raw['friendStatus']?.toString(),
      friendRequestId: raw['friendRequestId']?.toString() ?? '',
      friends: n('friends'),
      pid: PublicIdInfo.fromJson(raw['pid']),
      gender: raw['gender']?.toString() ?? '',
      blockedByMe: raw['blockedByMe'] == true,
      details: raw['details'] is Map ? Map<String, dynamic>.from(raw['details'] as Map) : const {},
      cvId: raw['cvId']?.toString() ?? '',
      can: raw['can'] is Map ? Map<String, dynamic>.from(raw['can'] as Map) : const {},
      privacy: raw['privacy'] is Map ? Map<String, dynamic>.from(raw['privacy'] as Map) : const {},
      privacyLocked: raw['privacyLocked'] == true,
    );
  }
}

/// قطعة زينة للبروفايل: إطار، لون اسم، أو علامة بجانب الاسم.
class CosmeticItem {
  final String id;
  final String type; // frame | nameStyle | nameBadge
  final String name;
  final int price;
  final int rarity;
  final List<String> colors;
  final String effect;
  final String emoji;
  final String imageUrl;
  /// مدة القطعة بالأيام (0 = دائمة).
  final int durationDays;
  const CosmeticItem({
    required this.id,
    required this.type,
    required this.name,
    this.price = 0,
    this.rarity = 1,
    this.colors = const [],
    this.effect = 'none',
    this.emoji = '',
    this.imageUrl = '',
    this.durationDays = 0,
  });

  static CosmeticItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    return CosmeticItem(
      id: id,
      type: raw['type']?.toString() ?? 'frame',
      name: raw['name']?.toString() ?? '',
      price: (raw['price'] as num?)?.toInt() ?? 0,
      rarity: (raw['rarity'] as num?)?.toInt() ?? 1,
      colors: raw['colors'] is List ? (raw['colors'] as List).map((e) => e.toString()).toList() : const [],
      effect: raw['effect']?.toString() ?? 'none',
      emoji: raw['emoji']?.toString() ?? '',
      imageUrl: raw['imageUrl']?.toString() ?? '',
      durationDays: (raw['durationDays'] as num?)?.toInt() ?? 0,
    );
  }

  static Map<String, CosmeticItem> mapFrom(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, CosmeticItem>{};
    for (final e in raw.entries) {
      final it = fromJson(e.value);
      if (it != null) out[e.key.toString()] = it;
    }
    return out;
  }
}

/// وسام/شارة المستخدم ومستواها (0 برونزي .. 3 ماسي).
class BadgeInfo {
  final String id;
  final String name;
  final String description;
  final String kind; // auto | manual | staff
  final int level;
  final int maxLevel;
  final String levelName;
  final String color;
  final String icon;
  final String iconUrl;
  final int? value;
  final int? next;
  final bool hidden;

  const BadgeInfo({
    required this.id,
    required this.name,
    this.description = '',
    this.kind = 'auto',
    this.level = 0,
    this.maxLevel = 3,
    this.levelName = '',
    this.color = '#F5B942',
    this.icon = 'award',
    this.iconUrl = '',
    this.value,
    this.next,
    this.hidden = false,
  });

  bool get isStaff => kind == 'staff';

  static BadgeInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    return BadgeInfo(
      id: id,
      name: raw['name']?.toString() ?? '',
      description: raw['description']?.toString() ?? '',
      kind: raw['kind']?.toString() ?? 'auto',
      level: (raw['level'] as num?)?.toInt() ?? 0,
      maxLevel: (raw['maxLevel'] as num?)?.toInt() ?? 3,
      levelName: raw['levelName']?.toString() ?? '',
      color: raw['color']?.toString() ?? '#F5B942',
      icon: raw['icon']?.toString() ?? 'award',
      iconUrl: raw['iconUrl']?.toString() ?? '',
      value: (raw['value'] as num?)?.toInt(),
      next: (raw['next'] as num?)?.toInt(),
      hidden: raw['hidden'] == true,
    );
  }

  static List<BadgeInfo> listFrom(Object? raw) =>
      raw is List ? raw.map(BadgeInfo.fromJson).whereType<BadgeInfo>().toList() : const [];
}

/// مستخدم مختصر في قوائم المتابعين.
class UserMini {
  final String id;
  final String name;
  final String avatarUrl;
  final bool verified;
  const UserMini(this.id, this.name, this.avatarUrl, {this.verified = false});

  static UserMini? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    return UserMini(id, raw['name']?.toString() ?? 'مستخدم حراج', raw['avatarUrl']?.toString() ?? '',
        verified: raw['verified'] == true);
  }
}
