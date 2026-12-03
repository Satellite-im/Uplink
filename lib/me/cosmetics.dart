import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:flutter/widgets.dart' show Color;

/// What dresses a profile, as Discord's do (GMFB-34; Matt, 2026-11-22: "get ready for supporting profile decorations,
/// profile picture borders, custom name effects and more like discord supports"): a decoration around the picture, a
/// border on it, a banner over the card, an effect on the name, and an effect drifting over the whole card.
///
/// Each is an id from [CosmeticCatalog], sent to friends with the profile (`cx`, lib/friends/buddies.dart) and to
/// spaces with a greeting: a few short words, never a picture, so an old build passes over it and a new one draws what
/// it has. The art is the app's own (`assets/cosmetics/<kind>/<id>.png`, made with Lovart from
/// ~/Desktop/ghost-profile-cosmetics-prompts.md); where a piece's file is not in this build yet it is drawn by
/// lib/ui/cosmetics_ui.dart from its [Cosmetic.accent] instead, so an id is never lost and never shown broken.
@immutable
class Cosmetics {
  const Cosmetics({this.decoration = '', this.border = '', this.banner = '', this.name = '', this.effect = '', this.frame = '', this.nameplate = ''});

  /// Ids, '' for none.
  final String decoration;
  final String border;
  final String banner;
  final String name;
  final String effect;

  /// The frame round the profile card (Matt, 2026-11-30, the Space Station set).
  final String frame;

  /// The nameplate behind the name (lib/ui/name_tags.dart; Matt, 2026-12-02).
  final String nameplate;

  static const none = Cosmetics();

  bool get isEmpty => decoration.isEmpty && border.isEmpty && banner.isEmpty && name.isEmpty && effect.isEmpty && frame.isEmpty && nameplate.isEmpty;

  /// The id worn of [kind]; '' for none.
  String of(CosmeticKind kind) => switch (kind) {
        CosmeticKind.decoration => decoration,
        CosmeticKind.border => border,
        CosmeticKind.banner => banner,
        CosmeticKind.name => name,
        CosmeticKind.effect => effect,
        CosmeticKind.frame => frame,
        CosmeticKind.nameplate => nameplate,
      };

  /// These, with [id] worn of [kind] ('' takes it off) and the rest as they are.
  Cosmetics withKind(CosmeticKind kind, String id) => Cosmetics(
        decoration: kind == CosmeticKind.decoration ? id : decoration,
        border: kind == CosmeticKind.border ? id : border,
        banner: kind == CosmeticKind.banner ? id : banner,
        name: kind == CosmeticKind.name ? id : name,
        effect: kind == CosmeticKind.effect ? id : effect,
        frame: kind == CosmeticKind.frame ? id : frame,
        nameplate: kind == CosmeticKind.nameplate ? id : nameplate,
      );

  /// As sent and kept: the ids worn, by kind's short name. Empty ones are left out, and so are the kinds no longer
  /// worn ([CosmeticKind.worn]).
  Map<String, String> toJson() => {
        for (final k in CosmeticKind.worn)
          if (of(k).isNotEmpty) k.wire: of(k),
      };

  /// What was said: each id kept only where it is one this build knows of its kind, or one shaped like an id (a
  /// newer build's piece, kept to be passed on and drawn once this build has it). Null where nothing was said.
  static Cosmetics? fromJson(Object? j) {
    if (j is! Map) return null;
    String id(CosmeticKind k) {
      // A kind no longer worn is not read: an older build's ring or effect is drawn nowhere.
      if (!CosmeticKind.worn.contains(k)) return '';
      final v = j[k.wire];
      return v is String && _idShape.hasMatch(v) ? v : '';
    }

    return Cosmetics(
      decoration: id(CosmeticKind.decoration),
      border: id(CosmeticKind.border),
      banner: id(CosmeticKind.banner),
      name: id(CosmeticKind.name),
      effect: id(CosmeticKind.effect),
      frame: id(CosmeticKind.frame),
      nameplate: id(CosmeticKind.nameplate),
    );
  }

  static final _idShape = RegExp(r'^[a-z0-9][a-z0-9-]{0,39}$');

  @override
  bool operator ==(Object other) =>
      other is Cosmetics && other.decoration == decoration && other.border == border && other.banner == banner && other.name == name && other.effect == effect && other.frame == frame && other.nameplate == nameplate;

  @override
  int get hashCode => Object.hash(decoration, border, banner, name, effect, frame, nameplate);
}

/// The kinds of piece a profile can wear, one of each at most.
enum CosmeticKind {
  decoration('d', 'decorations', 'Profile picture border'),
  border('r', 'borders', 'Picture border'),
  banner('bn', 'banners', 'Banner'),
  name('ne', 'names', 'Name effect'),
  effect('pe', 'effects', 'Profile effect'),
  frame('fr', 'frames', 'Profile frame'),
  nameplate('np', 'nameplates', 'Nameplate');

  const CosmeticKind(this.wire, this.folder, this.label);

  /// The kinds a profile wears now: the decoration round the picture (back on 2026-11-30 for the Space Station set,
  /// whose frame is one), a banner, a name effect, a frame round the card and the effect over it (back on 2026-12-01 as
  /// GPU shaders sold in the shop) and a nameplate behind the name (2026-12-02). The border on the picture was taken away (Matt, 2026-11-25: "remove the profile
  /// decoration, the profile border and the profile effect"): not offered, not sent, and not read from anyone, so none
  /// is drawn anywhere. Its name stays for the builds that still send it.
  static const worn = [decoration, frame, banner, name, effect, nameplate];

  /// Its key in `cx`.
  final String wire;

  /// Its folder under assets/cosmetics.
  final String folder;
  final String label;
}

/// How a name effect is drawn: a texture from the art ([texture]), or the app's own ([gradient], a slow
/// [shimmer] across it, a [glow], a [rainbow] that turns, a [thruster] firing off its end (lib/ui/ion_name.dart), or a
/// GPU [shader] of its own, shaders/names/<id>.frag (lib/ui/shader_name.dart). A decoration or a profile effect is its
/// art ([texture]) or a [shader] of its own, shaders/<kind's folder>/<id>.frag (lib/ui/shader_cosmetics.dart); a
/// decoration may also be a [frame] drawn from the Galaxy plate's parts round the picture, partly behind it
/// (lib/ui/name_tag_avatar_frames.dart).
enum NameStyle { texture, gradient, shimmer, glow, rainbow, thruster, shader, frame }

/// One piece in the catalog: its kind, the id it is sent as, and what it is called.
@immutable
class Cosmetic {
  const Cosmetic(this.kind, this.id, this.label, this.accent, {this.second, this.style = NameStyle.texture, this.pack, this.price, this.levels = const [], this.choices = const [], this.retired = false});
  final CosmeticKind kind;
  final String id;
  final String label;

  /// The pack it comes in, given to some people only ([CosmeticPack]); null for a piece anyone may wear.
  final CosmeticPack? pack;

  /// Its price in the shop, in Stardust (lib/ui/shop_page.dart; the relay charges its own, Handles.shopPrices); null for
  /// a piece not sold. A piece with a price is worn only by someone who bought it.
  final int? price;

  /// What it is bought as, and kept as bought: '<kind>:<id>'.
  String get shopId => '${kind.wire}:$id';

  /// Whether someone holding [held] (Me.held: their packs and what they bought) may put it on.
  bool openTo(Iterable<String> held) => (pack == null || pack!.heldBy(held)) && (price == null || held.contains(shopId));

  /// For a piece that levels up (the Galaxy nameplate): what each level after the first costs, in Stardust, the second's
  /// first; empty for a piece that doesn't. Each is bought as [levelItem], only after the level before it (the relay's
  /// Handles.itemPrices hold the same prices and keep that order).
  final List<int> levels;

  /// No longer sold (Matt, 2026-12-02: "we should only have the bracket squiggle and this new nameplate not 60 of
  /// them"): kept for whoever bought it in an earlier build, worn and drawn as before, but out of the shop and not
  /// listed to anyone who hasn't got it.
  final bool retired;

  /// What its wearer chooses about it (the Galaxy plate's wings and frame), each with its options, the first the one
  /// it starts with; empty for a piece worn as it is.
  final List<PieceChoice> choices;

  /// Its highest level: 1 for a piece that doesn't level up.
  int get topLevel => 1 + levels.length;

  /// What its level [n] is bought as: the piece itself for the first, `<kind>:<id>-<n>` after.
  String levelItem(int n) => n <= 1 ? shopId : '$shopId-$n';

  /// What level of it someone holding [held] has: 0 for none, then each level they hold in order.
  int levelIn(Iterable<String> held) {
    if (!openTo(held)) return 0;
    var n = 1;
    while (n < topLevel && held.contains(levelItem(n + 1))) {
      n++;
    }
    return n;
  }

  /// What level [n + 1] costs, after [n]; null at the top.
  int? priceOfLevel(int n) => n >= 1 && n < topLevel ? levels[n - 1] : null;

  /// The id it is worn as: itself, or for a piece that levels up or is chosen about, `<id>-<level>-<option>…`, so
  /// everyone draws it at its wearer's level and as they chose it. [picked] holds an option for each of [choices].
  String wornId({int level = 1, List<String> picked = const []}) => levels.isEmpty && choices.isEmpty ? id : [id, if (levels.isNotEmpty) '$level', ...picked].join('-');

  /// The id [this] is shown as to someone who hasn't got it: at its top level, with each choice's first option.
  String get shownId => wornId(level: topLevel, picked: [for (final c in choices) c.options.first.$1]);

  /// Whether [worn], an id worn of its kind, is this piece: itself, or itself levelled or chosen about ([wornId]).
  bool isWorn(String worn) => worn == id || ((levels.isNotEmpty || choices.isNotEmpty) && worn.startsWith('$id-'));

  /// Its colour: what the stand-in is drawn in until its art is in the build, and a name effect's own.
  final Color accent;

  /// A second colour, for gradients and stand-ins.
  final Color? second;

  /// For a name effect: how it is drawn. For a decoration or a profile effect: its art, or its [NameStyle.shader].
  final NameStyle style;

  /// Where its art is, in the app's assets: a still, and (for a piece that moves) an animated WebP beside it, which is
  /// drawn in its place where it is there and motion is not switched off.
  String get asset => 'assets/cosmetics/${kind.folder}/$id.png';
  String get animated => 'assets/cosmetics/${kind.folder}/$id.webp';

  /// Whether it is drawn from code alone, needing no art.
  bool get coded => style == NameStyle.shader || style == NameStyle.frame || kind == CosmeticKind.nameplate || (kind == CosmeticKind.name && style != NameStyle.texture);
}

/// One thing a piece's wearer chooses about it: its [key], what it is called, and its options (each an id and a name),
/// the first the one it starts with. It shows from level [from] (the Galaxy plate's wings come with its core, at 3).
@immutable
class PieceChoice {
  const PieceChoice(this.key, this.label, this.options, {this.from = 1});
  final String key;
  final String label;
  final List<(String, String)> options;
  final int from;
}

/// A pack of pieces given to some people only: by a special badge they hold (lib/ui/special_badges.dart), or by the
/// relay, to everyone or to one person from the admin page, at any time (Me.packs). Matt, 2026-11-30: "it will be given
/// to the users that have the alpha cosmetic pack", then "Distribute the alpha gift to every user we have so far and
/// all new users until we turn it off" and "make it so gifts can be given async without updating too". Only offered to
/// someone who has it; anyone who wears one is drawn in it for everyone, as with any piece.
enum CosmeticPack {
  alpha('alpha', 'Alpha cosmetic pack', 'Alpha pack', 'assets/cosmetics/packs/alpha.jpg');

  const CosmeticPack(this.badge, this.label, this.short, this.picture);

  /// Its id: the special badge that gives it, and what the relay calls it when it gives it.
  final String badge;
  final String label;

  /// Its name on a locked piece in the picker.
  final String short;

  /// What is shown as it is given (lib/ui/pack_gift.dart).
  final String picture;

  /// Whether someone with [packs] (Me.packs: their badges and the packs the relay gave them) has it.
  bool heldBy(Iterable<String> packs) => packs.contains(badge);

  /// The packs someone with [packs] has.
  static List<CosmeticPack> of(Iterable<String> packs) => [for (final p in values) if (p.heldBy(packs)) p];
}

/// Every piece this build knows: the Space Station set, the pieces made with Lovart and the name effects the app draws
/// itself.
class CosmeticCatalog {
  CosmeticCatalog._();

  static const _ice = Color(0xFF7FD3FF), _pink = Color(0xFFFF8FC8), _gold = Color(0xFFF2C94C);
  static const _cyan = Color(0xFF4FE3F0), _silver = Color(0xFFD9DEE6);
  static const _magenta = Color(0xFFFF3DCB), _sand = Color(0xFFE2C79A), _blue = Color(0xFF3D8BFF), _smoke = Color(0xFF8D96A3);

  static const all = <Cosmetic>[
    // The Space Station set (Matt, 2026-11-30: "the space station looks great! let's get the rest of the static images
    // generated ... and the profile frame"): grimy station panels, foil, docking stripes and cables, an
    // alpha on a docking target. Made from ~/Desktop/space_station_cosmetics. The decorations from before it (the ghost
    // pack and the rest) never had art in the build and were not worn after 2026-11-25, so they are gone.
    // All three are the Alpha cosmetic pack, given to the alpha testers (their α is the badge's).
    Cosmetic(CosmeticKind.decoration, 'space-station', 'Space Station', Color(0xFFC9CDD3), second: Color(0xFFF2C230), pack: CosmeticPack.alpha),
    Cosmetic(CosmeticKind.frame, 'space-station', 'Space Station', Color(0xFFC9CDD3), second: Color(0xFFF2C230), pack: CosmeticPack.alpha),
    // The Ion Thruster, a blue ion plume off the end of the name (lib/ui/ion_name.dart).
    Cosmetic(CosmeticKind.name, 'ion-thruster', 'Ion Thruster', Color(0xFF46AAFF), second: Color(0xFF8CCFFF), style: NameStyle.thruster, pack: CosmeticPack.alpha),
    // The gift name effects (Matt, 2026-11-30: "come up with 5 new name effects I can give out to people that show up
    // as locked but can be gifted through the admin panel", then his picks from the "Gift Name Effects" preview page):
    // each a GPU shader (lib/ui/shader_name.dart), sold in the shop for 500 Stardust or given from the admin page.
    Cosmetic(CosmeticKind.name, 'prism', 'Prism', Color(0xFFFFFFFF), second: Color(0xFF9AF0FF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'embers', 'Embers', Color(0xFFFF7A1A), second: Color(0xFFFFD23F), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'nebula', 'Nebula', Color(0xFF8A4DFF), second: Color(0xFF4FD8FF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'quantum', 'Quantum', Color(0xFF66E6FF), second: Color(0xFFEEF3F8), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'ghost-trail', 'Ghost Trail', Color(0xFFEEF3F8), second: Color(0xFF99BFFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'gold-drip', 'Gold Drip', Color(0xFFCC8C1A), second: Color(0xFFFFE680), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'kaleidoscope', 'Kaleidoscope', Color(0xFFFF6AD5), second: Color(0xFF6AE3FF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'holo-card', 'Holo Card', Color(0xFFFF9AE6), second: Color(0xFF9AF0FF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'shadow-clones', 'Shadow Clones', Color(0xFFEEF3F8), second: Color(0xFFFF6AD5), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'spotlight', 'Spotlight', Color(0xFFFFF2CC), second: Color(0xFF8A8A8A), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'hearts', 'Hearts', Color(0xFFFF6699), second: Color(0xFFFFB3C8), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'shards', 'Shards', Color(0xFF6AE3FF), second: Color(0xFFFFC34D), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'blue-flame', 'Blue Flame', Color(0xFF3366FF), second: Color(0xFFB3E0FF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'god-rays', 'God Rays', Color(0xFFFFD980), second: Color(0xFFFFFFFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'rainbow-flame', 'Rainbow Flame', Color(0xFFFF4D4D), second: Color(0xFF4D7BFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'one-bit', '1-Bit', Color(0xFFFFD966), second: Color(0xFF473880), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'chroma-pulse', 'Chroma Pulse', Color(0xFFFF3355), second: Color(0xFF33CCFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'moonlight', 'Moonlight', Color(0xFFE5EBFF), second: Color(0xFF8C99BF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'sakura', 'Sakura', Color(0xFFFF8CB3), second: Color(0xFFFFD9E6), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'crystal', 'Crystal', Color(0xFFB3E6FF), second: Color(0xFFFFB3F0), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'velvet', 'Velvet', Color(0xFF5A1473), second: Color(0xFFD98CF2), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'scanner', 'Scanner', Color(0xFFFF2626), second: Color(0xFFEEF3F8), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.name, 'demo-plasma', 'Demo Plasma', Color(0xFF33FF99), second: Color(0xFFFF33CC), style: NameStyle.shader, price: 500),
    // The shader decorations round the picture and profile effects over the card (Matt, 2026-12-01: his picks from the
    // "Decorations and Profile Effects" page, "please upload these to the store"): each a GPU shader that plays, winds
    // down in its own way and comes back (lib/ui/shader_cosmetics.dart), sold in the shop for 500 Stardust.
    Cosmetic(CosmeticKind.decoration, 'aurora-ring', 'Aurora Ring', Color(0xFF1AFF99), second: Color(0xFFB34DFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.decoration, 'fire-crown', 'Fire Crown', Color(0xFFFF4D0A), second: Color(0xFFFFD94D), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.decoration, 'galaxy-swirl', 'Galaxy Swirl', Color(0xFF401A99), second: Color(0xFFF2B3FF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.decoration, 'glitch', 'Glitch', Color(0xFFFF334D), second: Color(0xFF33FFFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.decoration, 'corona', 'Corona', Color(0xFFFFBF59), second: Color(0xFFFFFAE6), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.decoration, 'saturn', 'Saturn', Color(0xFFD9B380), second: Color(0xFFFFF2D9), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.decoration, 'nebula-ring', 'Nebula Ring', Color(0xFFFF4D99), second: Color(0xFF4D99FF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.decoration, 'diamond-ring', 'Diamond Ring', Color(0xFFFFFFFF), second: Color(0xFFFFD999), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'aurora', 'Aurora', Color(0xFF1AFF8C), second: Color(0xFFA64DFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'nebula', 'Nebula', Color(0xFF4D1A8C), second: Color(0xFF1AB3BF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'thunderstorm', 'Thunderstorm', Color(0xFF6B738C), second: Color(0xFFB3CCFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'god-rays', 'God Rays', Color(0xFFFFEBB3), second: Color(0xFFFFFFFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'meteor-shower', 'Meteor Shower', Color(0xFFFF8026), second: Color(0xFFFFF2CC), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'ink-drift', 'Ink Drift', Color(0xFF05050A), second: Color(0xFF994DFF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'solar-wind', 'Solar Wind', Color(0xFFFF4DB3), second: Color(0xFF4DB3FF), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'fireworks', 'Fireworks', Color(0xFFFF66CC), second: Color(0xFFFFD94D), style: NameStyle.shader, price: 500),
    Cosmetic(CosmeticKind.effect, 'love', 'Love', Color(0xFFFF4D80), second: Color(0xFFFFB3C8), style: NameStyle.shader, price: 500),
    // The Galaxy nameplate (Matt, 2026-12-02: "add them into the app for 5,000 stardust", then "have them start at
    // level 1 where it's just the galaxy frame, then level 2 gets the top and bottom silver bits, level 3 gets the dot
    // and level 4 gets the wings, level 5 gets the additional star sparkles, have the badge cost additional stardust to
    // level up"): 5,000 Stardust, then 1,000, 2,000, 3,000 and 5,000 a level; its wings and frame chosen by whoever
    // wears it (lib/ui/name_tag_galaxy.dart).
    Cosmetic(CosmeticKind.nameplate, 'galaxy', 'Galaxy', Color(0xFF3A4A80), second: Color(0xFFB8C6FF), price: 5000, levels: [1000, 2000, 3000, 5000], choices: [
      PieceChoice('wings', 'Wings', [('prismatic', 'Prismatic'), ('moonfae', 'Moonfae')], from: 3),
      PieceChoice('frame', 'Frame', [('uplink', 'Uplink'), ('filigree', 'Filigree')]),
    ]),
    // The Lotus frame (Matt, 2026-12-03: "finish the lotus animations for both wing types and deploy with the same
    // pricing as the nametag"): the Galaxy plate's parts round the picture, its two pairs of wings opening from under
    // the chin; priced and levelled as the Galaxy plate, its wings chosen from its core, at level 3
    // (lib/ui/name_tag_avatar_frames.dart).
    Cosmetic(CosmeticKind.decoration, 'lotus', 'Lotus', Color(0xFF3A4A80), second: Color(0xFFB8C6FF), style: NameStyle.frame, price: 5000, levels: [1000, 2000, 3000, 5000], choices: [
      PieceChoice('wings', 'Wings', [('prismatic', 'Prismatic'), ('moonfae', 'Moonfae')], from: 3),
    ]),
    // The Orbit set (Matt, 2026-12-03: "prepare them for listing at half the price of the current galaxy / wing frames",
    // then "list the orbit set in the next update"): the Orbit frame round the picture and the Orbit plate behind the
    // name, sold apart, each 2,500 Stardust and then 500, 1,000, 1,500 and 2,500 a level; the core's wings chosen from
    // level 3 (lib/ui/name_tag_profile_frames.dart).
    Cosmetic(CosmeticKind.decoration, 'orbit', 'Orbit', Color(0xFF3A4A80), second: Color(0xFFB8C6FF), style: NameStyle.frame, price: 2500, levels: [500, 1000, 1500, 2500], choices: [
      PieceChoice('wings', 'Wings', [('prismatic', 'Prismatic'), ('moonfae', 'Moonfae')], from: 3),
    ]),
    Cosmetic(CosmeticKind.nameplate, 'orbit', 'Orbit', Color(0xFF3A4A80), second: Color(0xFFB8C6FF), price: 2500, levels: [500, 1000, 1500, 2500], choices: [
      PieceChoice('wings', 'Wings', [('prismatic', 'Prismatic'), ('moonfae', 'Moonfae')], from: 3),
    ]),
    // The Star Spine profile frame (Matt, 2026-12-03: "Let's go with version 54 and add it to the profile frames", then
    // "commit and release it for the same prices as the others"): the galaxy down the card's edge, its band round the
    // card, the core, the wings and the stars, levelled and priced as the Galaxy plate (lib/ui/name_tag_profile_frames.dart).
    Cosmetic(CosmeticKind.frame, 'star-spine', 'Star Spine', Color(0xFF3A4A80), second: Color(0xFFB8C6FF), style: NameStyle.frame, price: 5000, levels: [1000, 2000, 3000, 5000], choices: [
      PieceChoice('wings', 'Wings', [('prismatic', 'Prismatic'), ('moonfae', 'Moonfae')], from: 3),
    ]),
    // The nameplates (Matt, 2026-12-02: "create 20 name tags we can use ... make nameplates like these examples"): a
    // sculpted plate behind the name, a medallion at its left, an effect round it, all drawn from code
    // (lib/ui/name_tags.dart), sold in the shop for 500 Stardust in 0.13.0; retired the same week, when only Brackets,
    // Squiggle and Galaxy were to be sold, and kept for whoever bought one.
    Cosmetic(CosmeticKind.nameplate, 'uplink', 'Uplink', Color(0xFF8B5CF6), second: Color(0xFF5FE3FF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'rocket', 'Liftoff', Color(0xFF3A2A9C), second: Color(0xFFFFA23D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'crown', 'Royalty', Color(0xFF8E2BA8), second: Color(0xFFFFE08A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'flame', 'Hot Streak', Color(0xFFFF4A12), second: Color(0xFFFFE066), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'ghost', 'Ghost Mode', Color(0xFFD6DCFF), second: Color(0xFF9AA6E8), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'heart', 'Smitten', Color(0xFFFF6B9D), second: Color(0xFFFFA3C4), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'bolt', 'Overcharged', Color(0xFFE0245E), second: Color(0xFFFF6AD5), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'moon', 'Night Owl', Color(0xFF1C2E66), second: Color(0xFFFFF1C4), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'sakura', 'Sakura', Color(0xFFFF9CBF), second: Color(0xFFFFE0EC), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'gem', 'Cut Glass', Color(0xFF1E9CE0), second: Color(0xFFE0F7FF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'controller', 'Player One', Color(0xFF5A2BA8), second: Color(0xFFFFE34D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'planet', 'Ringworld', Color(0xFFC94BFF), second: Color(0xFFFF7A3D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'ufo', 'Abducted', Color(0xFF15702F), second: Color(0xFF7DFF5A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'mushroom', 'Toadstool', Color(0xFF3A7A33), second: Color(0xFFE8392D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'wave', 'Swell', Color(0xFF1E7CFF), second: Color(0xFF2EE0F0), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'skull', 'Bone Zone', Color(0xFF1E1E26), second: Color(0xFF7DFF5A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'note', 'Beat Drop', Color(0xFF8A1C9E), second: Color(0xFF2FE3FF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'coffee', 'Coffee Break', Color(0xFF8C5A2E), second: Color(0xFFF3E6CF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'satellite', 'Ground Control', Color(0xFF34507E), second: Color(0xFFFF4D6D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'terminal', 'Root Access', Color(0xFF0A1A10), second: Color(0xFF39FF88), price: 500, retired: true),
    // Forty more (Matt, 2026-12-02: "make some that have slimmer emblems on the left and have some that are just shapes
    // without emblems"): twenty with a slim piece at the left, twenty bare.
    Cosmetic(CosmeticKind.nameplate, 'rank-bronze', 'Bronze Rank', Color(0xFF9C5A2A), second: Color(0xFFFFC28A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'rank-silver', 'Silver Rank', Color(0xFF8A93A6), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'rank-gold', 'Gold Rank', Color(0xFFD9952A), second: Color(0xFFFFF3C4), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'rank-diamond', 'Diamond Rank', Color(0xFF2EA8F0), second: Color(0xFFCFF6FF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'rank-master', 'Grandmaster', Color(0xFF4A1E8C), second: Color(0xFFD9B3FF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'neon-fin', 'Neon Fin', Color(0xFF6A0F8C), second: Color(0xFF2FF3FF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'racer', 'Pole Position', Color(0xFFE0242E), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'tidepool', 'Tidepool', Color(0xFF13A3A8), second: Color(0xFFCFFFF8), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'campfire', 'Campfire', Color(0xFF7A2A08), second: Color(0xFFFF7A1A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'medic', 'Medic', Color(0xFFFFFFFF), second: Color(0xFFE0242E), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'sweetheart', 'Sweetheart', Color(0xFFFF4D9A), second: Color(0xFFFFB3D1), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'voltage', 'Voltage', Color(0xFF2E2E3A), second: Color(0xFFFFE34D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'reaper', 'Reaper', Color(0xFF3A0A12), second: Color(0xFFFF2E4D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'moonlit', 'Moonlit', Color(0xFF6A7FB8), second: Color(0xFFFFF6D6), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'superstar', 'Superstar', Color(0xFFE8B84A), second: Color(0xFFFFE34D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'evergreen', 'Evergreen', Color(0xFF1E6B33), second: Color(0xFF9DFF7A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'carbon', 'Carbon', Color(0xFF262A33), second: Color(0xFFFF3D3D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'encore', 'Encore', Color(0xFFB0156E), second: Color(0xFF2FE3FF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'afterburner', 'Afterburner', Color(0xFF1E2E73), second: Color(0xFFFF7A1A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'mainframe', 'Mainframe', Color(0xFF07332A), second: Color(0xFF39FFD6), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'ink', 'Ink', Color(0xFF2A2A33), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'snowdrift', 'Snowdrift', Color(0xFFF4FAFF), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'sunset-strip', 'Sunset Strip', Color(0xFFFF3D7A), second: Color(0xFFFF7A9C), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'vaporwave', 'Vaporwave', Color(0xFFC774E8), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'laurel', 'Laurel', Color(0xFF16663A), second: Color(0xFFFFE08A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'arcade', 'Arcade', Color(0xFF2B1B8C), second: Color(0xFFFF4FD8), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'party-time', 'Party Time', Color(0xFF8A4DFF), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'thunderhead', 'Thunderhead', Color(0xFF4A5470), second: Color(0xFF7FB8FF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'magma', 'Magma', Color(0xFF5A0E0A), second: Color(0xFFFF5A1A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'permafrost', 'Permafrost', Color(0xFFCFEFFF), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'canopy', 'Canopy', Color(0xFF2E7A33), second: Color(0xFF9DFF7A), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'chrome', 'Chrome', Color(0xFF8A93A6), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'bullion', 'Bullion', Color(0xFFB8781A), second: Color(0xFFFFF3C4), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'starfield', 'Starfield', Color(0xFF1E0E4A), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'candy-stripe', 'Candy Stripe', Color(0xFFFF7AA8), second: Color(0xFFFFFFFF), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'stealth', 'Stealth', Color(0xFF1E2028), second: Color(0xFF5A6070), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'northern-lights', 'Northern Lights', Color(0xFF0E6B5A), second: Color(0xFF3DFFB0), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'blood-moon', 'Blood Moon', Color(0xFF5A0A12), second: Color(0xFFFF2E4D), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'hanami', 'Hanami', Color(0xFFFFEEF4), second: Color(0xFFFF8CB3), price: 500, retired: true),
    Cosmetic(CosmeticKind.nameplate, 'overclock', 'Overclock', Color(0xFF07333A), second: Color(0xFF2FE3FF), price: 500, retired: true),
    // Two on the name's own line (2026-12-02): brackets round it, a squiggle under it.
    Cosmetic(CosmeticKind.nameplate, 'brackets', 'Brackets', Color(0xFF8A93A6), second: Color(0xFFFFFFFF), price: 500),
    Cosmetic(CosmeticKind.nameplate, 'squiggle', 'Squiggle', Color(0xFFFF4D9A), second: Color(0xFFFFB13D), price: 500),
    // Picture borders: a ring on the picture's edge.
    Cosmetic(CosmeticKind.border, 'silver-filigree', 'Silver filigree', _silver),
    Cosmetic(CosmeticKind.border, 'neon-tube', 'Neon', _magenta),
    Cosmetic(CosmeticKind.border, 'dotted-orbit', 'Orbit', _silver, second: _ice),
    Cosmetic(CosmeticKind.border, 'gold-laurel', 'Laurel', _gold),
    Cosmetic(CosmeticKind.border, 'holo-foil', 'Holo foil', _pink, second: _cyan),
    Cosmetic(CosmeticKind.border, 'rope-knot', 'Rope', _sand),
    Cosmetic(CosmeticKind.border, 'pixel-ring', 'Pixel', _blue),
    Cosmetic(CosmeticKind.border, 'smoke-ring', 'Smoke', _smoke),
    // Banners: over the top of the card.
    Cosmetic(CosmeticKind.banner, 'midnight-fog', 'Midnight fog', Color(0xFF1B2440), second: Color(0xFF5A6B8C)),
    Cosmetic(CosmeticKind.banner, 'dialup-dusk', 'Dial-up dusk', Color(0xFF3B1E6E), second: Color(0xFFFF7A59)),
    Cosmetic(CosmeticKind.banner, 'lamplight-street', 'Lamplight', Color(0xFF1E1A16), second: Color(0xFFE8A54B)),
    Cosmetic(CosmeticKind.banner, 'phosphor-grid', 'Phosphor grid', Color(0xFF031A08), second: Color(0xFF2BFF6A)),
    Cosmetic(CosmeticKind.banner, 'aurora', 'Aurora', Color(0xFF07343A), second: Color(0xFF8A4DFF)),
    Cosmetic(CosmeticKind.banner, 'paper-ghosts', 'Paper ghosts', Color(0xFFF3EAD8), second: Color(0xFFCBBFA8)),
    Cosmetic(CosmeticKind.banner, 'deep-space', 'Deep space', Color(0xFF0B0820), second: Color(0xFF5B3DB5)),
    Cosmetic(CosmeticKind.banner, 'sunset-dunes', 'Sunset dunes', Color(0xFFE36A5C), second: Color(0xFFF6B26B)),
    Cosmetic(CosmeticKind.banner, 'city-rain', 'City rain', Color(0xFF14102A), second: Color(0xFFFF3D9A)),
    Cosmetic(CosmeticKind.banner, 'forest-mist', 'Forest mist', Color(0xFF1F3326), second: Color(0xFF9FB8A0)),
    // Name effects: textures from the art, then the app's own.
    Cosmetic(CosmeticKind.name, 'flame', 'Flame', Color(0xFFFF4D1A), second: Color(0xFFFFD23F)),
    Cosmetic(CosmeticKind.name, 'galaxy', 'Galaxy', Color(0xFF6A3DFF), second: Color(0xFF3DB8FF)),
    Cosmetic(CosmeticKind.name, 'gold-leaf', 'Gold leaf', Color(0xFFB8860B), second: Color(0xFFFFE08A)),
    Cosmetic(CosmeticKind.name, 'ice', 'Ice', Color(0xFF3DA9FF), second: Color(0xFFE6F7FF)),
    Cosmetic(CosmeticKind.name, 'holographic', 'Holographic', Color(0xFFFF9AE6), second: Color(0xFF9AF0FF)),
    Cosmetic(CosmeticKind.name, 'toxic', 'Toxic', Color(0xFF39FF14), second: Color(0xFFB8FF3D)),
    Cosmetic(CosmeticKind.name, 'sunrise', 'Sunrise', Color(0xFFFF5F6D), second: Color(0xFFFFC371), style: NameStyle.gradient),
    Cosmetic(CosmeticKind.name, 'ocean', 'Ocean', Color(0xFF2E8BFF), second: Color(0xFF2EF2C8), style: NameStyle.gradient),
    Cosmetic(CosmeticKind.name, 'shimmer', 'Shimmer', Color(0xFFC9D2DE), second: Color(0xFFFFFFFF), style: NameStyle.shimmer),
    Cosmetic(CosmeticKind.name, 'spectral-glow', 'Spectral glow', Color(0xFFE8F4FF), second: Color(0xFF7FD3FF), style: NameStyle.glow),
    Cosmetic(CosmeticKind.name, 'rainbow', 'Rainbow', Color(0xFFFF4D4D), second: Color(0xFF4D7BFF), style: NameStyle.rainbow),
    // The profile effects from before the shader ones (Haunted, Falling ghosts, Embers, Snowfall, Starfield) never had
    // art in the build and were not worn after 2026-11-25, so they are gone: one an older build still sends is drawn as
    // nothing.
  ];

  /// The pieces of [kind], in the catalog's order.
  static List<Cosmetic> of(CosmeticKind kind) => [for (final c in [...all, ...testPieces]) if (c.kind == kind) c];

  /// Every piece of [kind] as the picker lists it for someone holding [held]: what they may put on first, then the pieces
  /// of packs they don't have and those in the shop they haven't bought, to be seen and not worn.
  static List<Cosmetic> listed(CosmeticKind kind, Iterable<String> held) => [
        ...offered(kind, held),
        for (final c in of(kind))
          if (!c.openTo(held) && !c.retired) c,
      ];

  /// The pieces of [kind] someone holding [held] (Me.held) may put on: every piece in no pack and not sold, those of
  /// the packs they have and those they bought, theirs first.
  static List<Cosmetic> offered(CosmeticKind kind, Iterable<String> held) {
    final mine = of(kind).where((c) => c.openTo(held)).toList();
    return [...mine.where((c) => c.pack != null || c.price != null), ...mine.where((c) => c.pack == null && c.price == null)];
  }

  /// Every piece sold in the shop, in the catalog's order.
  static List<Cosmetic> get forSale => [for (final c in [...all, ...testPieces]) if (c.price != null && !c.retired) c];

  /// Pieces a test adds to the catalog (one for sale, before any is).
  @visibleForTesting
  static List<Cosmetic> testPieces = [];

  /// The piece [id] of [kind] (an id worn, a levelled piece's `<id>-<level>-…` too); null for none, or one this build
  /// does not know (a newer build's).
  static Cosmetic? find(CosmeticKind kind, String id) {
    if (id.isEmpty) return null;
    final pieces = [...all, ...testPieces];
    for (final c in pieces) {
      if (c.kind == kind && c.id == id) return c;
    }
    for (final c in pieces) {
      if (c.kind == kind && c.isWorn(id)) return c;
    }
    return null;
  }
}

/// Which pieces' art is in this build: read once from the app's list of its assets, so a piece whose file has not been
/// added yet is drawn as its stand-in rather than failing to load.
class CosmeticArt extends ChangeNotifier {
  CosmeticArt._();
  static final CosmeticArt instance = CosmeticArt._();

  Set<String>? _assets;
  bool _asked = false;

  /// Whether [c]'s art is here (its still or its animation); false until the list is read (asked for then), and for a
  /// piece drawn from code.
  bool has(Cosmetic c) {
    if (c.coded) return false;
    final known = _assets;
    if (known != null) return known.contains(c.asset) || known.contains(c.animated);
    if (!_asked) {
      _asked = true;
      AssetManifest.loadFromAssetBundle(rootBundle).then((m) {
        _assets = {for (final a in m.listAssets()) if (a.startsWith('assets/cosmetics/')) a};
        if (_assets!.isNotEmpty) notifyListeners();
      }, onError: (Object _) {
        _assets = const {};
      });
    }
    return false;
  }

  /// The file to draw for [c]: its animation where there is one and [moving] (motion not switched off), else its still,
  /// else the animation's first frame (Flutter draws a WebP still where it may not move). Null where neither is here.
  String? artOf(Cosmetic c, {required bool moving}) {
    final known = _assets ?? const <String>{};
    final still = known.contains(c.asset), anim = known.contains(c.animated);
    if (anim && (moving || !still)) return c.animated;
    return still ? c.asset : null;
  }

  /// For a test: the art in the build is [assets], or not yet read where null.
  @visibleForTesting
  void reset([Set<String>? assets]) {
    _assets = assets;
    _asked = assets != null;
  }
}
