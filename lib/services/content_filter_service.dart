/// Client-side content moderation filter for Czytella.
/// Blocks profanity (wulgaryzmy), insults/hate speech (wyzwiska),
/// and nudity / sexual / NSFW content (nagość, pornografia, treści 18+)
/// in both text fields and image URLs.
class ContentModerationResult {
  final bool isAllowed;
  final String? category;
  final String? reason;

  const ContentModerationResult.allowed()
      : isAllowed = true,
        category = null,
        reason = null;

  const ContentModerationResult.blocked({
    required this.category,
    required this.reason,
  }) : isAllowed = false;
}

class ContentFilterService {
  static const Map<String, String> _diacriticsMap = {
    'ą': 'a', 'ć': 'c', 'ę': 'e', 'ł': 'l', 'ń': 'n',
    'ó': 'o', 'ś': 's', 'ź': 'z', 'ż': 'z',
    'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
    'ý': 'y', 'ÿ': 'y', 'ñ': 'n', 'ç': 'c',
  };

  static const Map<String, String> _leetMap = {
    '0': 'o',
    '1': 'i',
    '!': 'i',
    '|': 'i',
    '3': 'e',
    '4': 'a',
    '@': 'a',
    '5': 's',
    '\$': 's',
    '7': 't',
    '+': 't',
    '8': 'b',
    '9': 'g',
  };

  static const Map<String, String> _categoryLabels = {
    'profanity': 'wulgaryzmy',
    'insult': 'wyzwiska lub mowa nienawiści',
    'nudity': 'treści erotyczne, nagość lub materiały 18+',
    'image': 'niedozwolony link lub obraz (treści 18+ / nagość)',
  };

  static String _stripDiacritics(String text) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(_diacriticsMap[ch] ?? ch);
    }
    return buffer.toString();
  }

  static String normalizePlain(String input) {
    if (input.isEmpty) return '';
    final s = input
        .toLowerCase()
        .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '');
    return _stripDiacritics(s);
  }

  static String normalizeText(String input) {
    final s = normalizePlain(input);
    if (s.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      buffer.write(_leetMap[ch] ?? ch);
    }
    return buffer.toString();
  }

  static String normalizeObfuscated(String input) {
    final base = normalizeText(input);
    final deSeparated = base.replaceAll(
      RegExp(r'(?<=[a-z])[*._\-~]+(?=[a-z])'),
      '',
    );
    return deSeparated.replaceAllMapped(
      RegExp(r'([a-z])\1+'),
      (m) => m.group(1)!,
    );
  }

  static final List<RegExp> _profanityPatterns = [
    RegExp(r'\bkurw\w*', caseSensitive: false),
    RegExp(r'\bkurew\w*', caseSensitive: false),
    RegExp(r'\bskurw\w*', caseSensitive: false),
    RegExp(r'\bchuj\w*', caseSensitive: false),
    RegExp(r'\bhuj\w*', caseSensitive: false),
    RegExp(r'\bpizd\w*', caseSensitive: false),
    RegExp(r'\b(na|od|po|prze|przy|roz|s|u|w|wy|za|z)?pierd(ol|al)\w*', caseSensitive: false),
    RegExp(r'\b(na|od|po|prze|przy|roz|u|w|wy|za|z)?jeb\w*', caseSensitive: false),
    RegExp(r'\bjeb(ac|ie|al|an|ni|ak|ek|ny)\w*', caseSensitive: false),
    RegExp(r'\bkutas\w*', caseSensitive: false),
    RegExp(r'\bcip(a|e|y|o|ie|ka|ki|ke|ko|sk\w*)\b', caseSensitive: false),
    RegExp(r'\bfiut\w*', caseSensitive: false),
    RegExp(r'\bdziwk\w*', caseSensitive: false),
    RegExp(r'\bdziwcz\w*', caseSensitive: false),
    RegExp(r'\bszmat(a|o|y|e|om)\b', caseSensitive: false),
    RegExp(r'\bsuk(a|o|i)\b', caseSensitive: false),
    RegExp(r'\bsukinsyn\w*', caseSensitive: false),
    RegExp(r'\bdupek\b', caseSensitive: false),
    RegExp(r'\bdup(a|y|e|ie|o|sk\w*|cz\w*)\b', caseSensitive: false),
    RegExp(r'\bgown(o|a|ie|em|iany\w*)\b', caseSensitive: false),
    RegExp(r'\bsrac\b', caseSensitive: false),
    RegExp(r'\bsrak(a|i|e)\b', caseSensitive: false),
    RegExp(r'\bobsran\w*', caseSensitive: false),
    RegExp(r'\bzesran\w*', caseSensitive: false),
    RegExp(r'\bwyjeb\w*', caseSensitive: false),
    RegExp(r'\bzjeb\w*', caseSensitive: false),
    RegExp(r'\bpojeb\w*', caseSensitive: false),
    RegExp(r'\bdojeb\w*', caseSensitive: false),
    RegExp(r'\bujeb\w*', caseSensitive: false),
    RegExp(r'\bwjeb\w*', caseSensitive: false),
    RegExp(r'\bnajeb\w*', caseSensitive: false),
    RegExp(r'\bfuck\w*', caseSensitive: false),
    RegExp(r'\bfuk\w*', caseSensitive: false),
    RegExp(r'\bmotherfuck\w*', caseSensitive: false),
    RegExp(r'\bshit+\w*', caseSensitive: false),
    RegExp(r'\bbullshit\w*', caseSensitive: false),
    RegExp(r'\bbitch\w*', caseSensitive: false),
    RegExp(r'\bcunt\w*', caseSensitive: false),
    RegExp(r'\basshole\w*', caseSensitive: false),
    RegExp(r'\bdickhead\w*', caseSensitive: false),
    RegExp(r'\bwhore\w*', caseSensitive: false),
    RegExp(r'\bslut\w*', caseSensitive: false),
    RegExp(r'\bbastard\w*', caseSensitive: false),
  ];

  static final List<RegExp> _obfuscatedStems = [
    RegExp(r'\bkurw\w*', caseSensitive: false),
    RegExp(r'\bkrw\w*', caseSensitive: false),
    RegExp(r'\bskurw\w*', caseSensitive: false),
    RegExp(r'\bchuj\w*', caseSensitive: false),
    RegExp(r'\bhuj\w*', caseSensitive: false),
    RegExp(r'\bpizd\w*', caseSensitive: false),
    RegExp(r'\bpierdol\w*', caseSensitive: false),
    RegExp(r'\bpierdal\w*', caseSensitive: false),
    RegExp(r'\bjebac\w*', caseSensitive: false),
    RegExp(r'\bzjeb\w*', caseSensitive: false),
    RegExp(r'\bpojeb\w*', caseSensitive: false),
    RegExp(r'\bwypierdal\w*', caseSensitive: false),
    RegExp(r'\bspierdal\w*', caseSensitive: false),
    RegExp(r'\bfuck\w*', caseSensitive: false),
    RegExp(r'\bbitch\w*', caseSensitive: false),
    RegExp(r'\bcunt\w*', caseSensitive: false),
    RegExp(r'\bnigga\w*', caseSensitive: false),
    RegExp(r'\bnigger\w*', caseSensitive: false),
  ];

  static final List<RegExp> _insultPatterns = [
    RegExp(r'\bdebil\w*', caseSensitive: false),
    RegExp(r'\bidioci\w*', caseSensitive: false),
    RegExp(r'\bidiot(a|o|y|e|ka|ki|ke|yczny\w*)\b', caseSensitive: false),
    RegExp(r'\bkretyn\w*', caseSensitive: false),
    RegExp(r'\bimbecyl\w*', caseSensitive: false),
    RegExp(r'\bmatol\w*', caseSensitive: false),
    RegExp(r'\bcymbal\w*', caseSensitive: false),
    RegExp(r'\bfrajer\w*', caseSensitive: false),
    RegExp(r'\blamus\w*', caseSensitive: false),
    RegExp(r'\bsmieci(u|em|e|ach)?\b', caseSensitive: false),
    RegExp(r'\bpedal(e|y|em|ow|stwo|ski\w*)?\b', caseSensitive: false),
    RegExp(r'\bciot(a|o|y|e)\b', caseSensitive: false),
    RegExp(r'\bcwel\w*', caseSensitive: false),
    RegExp(r'\bczarnuch\w*', caseSensitive: false),
    RegExp(r'\bbrudas\w*', caseSensitive: false),
    RegExp(r'\bpsychol\w*', caseSensitive: false),
    RegExp(r'\bswir(us|ze|y|ow|em)?\b', caseSensitive: false),
    RegExp(r'\bpatol(us|ogia|og\w*)?\b', caseSensitive: false),
    RegExp(r'\bgnid(a|o|y|e)\b', caseSensitive: false),
    RegExp(r'\bmend(a|o|y|e)\b', caseSensitive: false),
    RegExp(r'\btuman\w*', caseSensitive: false),
    RegExp(r'\bglup(ku|ek|ia|olu)\b', caseSensitive: false),
    RegExp(r'\bzabij\s+sie\b', caseSensitive: false),
    RegExp(r'\bzdychaj\w*', caseSensitive: false),
    RegExp(r'\bwypad\b', caseSensitive: false),
    RegExp(r'\bnigger\w*', caseSensitive: false),
    RegExp(r'\bnigga\w*', caseSensitive: false),
    RegExp(r'\bfaggot\w*', caseSensitive: false),
    RegExp(r'\bretard\w*', caseSensitive: false),
    RegExp(r'\bmoron\w*', caseSensitive: false),
    RegExp(r'\bkys\b', caseSensitive: false),
    RegExp(r'\bkill\s+yourself\b', caseSensitive: false),
  ];

  static final List<RegExp> _nudityPatterns = [
    RegExp(r'\bnagosc\w*', caseSensitive: false),
    RegExp(r'\bnago\b', caseSensitive: false),
    RegExp(r'\bnagi(e|ch|m|mi)?\b', caseSensitive: false),
    RegExp(r'\bnaga\b', caseSensitive: false),
    RegExp(r'\brozebran(a|y|e|ych|ia)\b', caseSensitive: false),
    RegExp(r'\bbez\s+ubran\w*', caseSensitive: false),
    RegExp(r'\bporn(o|ograf\w*)?\b', caseSensitive: false),
    RegExp(r'\berotyk\w*', caseSensitive: false),
    RegExp(r'\berotyczn\w*', caseSensitive: false),
    RegExp(r'\bseks(ik|em|u)?\b', caseSensitive: false),
    RegExp(r'\bsex(y|cam|chat|shop|tape|ting)?\b', caseSensitive: false),
    RegExp(r'\bxxx+\b', caseSensitive: false),
    RegExp(r'\bnsfw\b', caseSensitive: false),
    RegExp(r'\bonlyfans\b', caseSensitive: false),
    RegExp(r'\bcamgirl\w*', caseSensitive: false),
    RegExp(r'\bstriptiz\w*', caseSensitive: false),
    RegExp(r'\bpenis\w*', caseSensitive: false),
    RegExp(r'\bwagin(a|y|e|o)\b', caseSensitive: false),
    RegExp(r'\bcyck(i|ow|ami|ach)\b', caseSensitive: false),
    RegExp(r'\bcyce\b', caseSensitive: false),
    RegExp(r'\bsutk(i|ow|ami)\b', caseSensitive: false),
    RegExp(r'\borgazm\w*', caseSensitive: false),
    RegExp(r'\bmasturb\w*', caseSensitive: false),
    RegExp(r'\bfetysz\w*', caseSensitive: false),
    RegExp(r'\bbdsm\b', caseSensitive: false),
    RegExp(r'\bhentai\b', caseSensitive: false),
    RegExp(r'\bnude(s)?\b', caseSensitive: false),
    RegExp(r'\bnaked\b', caseSensitive: false),
    RegExp(r'\bboobs?\b', caseSensitive: false),
    RegExp(r'\btits?\b', caseSensitive: false),
    RegExp(r'\btitties\b', caseSensitive: false),
    RegExp(r'\bpussy\b', caseSensitive: false),
    RegExp(r'\bcock\b', caseSensitive: false),
    RegExp(r'\bdick\b', caseSensitive: false),
    RegExp(r'\bblowjob\w*', caseSensitive: false),
    RegExp(r'\banal(ny|na|ne|nego)?\b', caseSensitive: false),
    RegExp(r'\broksa\b', caseSensitive: false),
    RegExp(r'\bodloty\b', caseSensitive: false),
    RegExp(r'\bsponsoring\b', caseSensitive: false),
    RegExp(r'\bmilf\b', caseSensitive: false),
    RegExp(r'\bincest\w*', caseSensitive: false),
    RegExp(r'\bpedofil\w*', caseSensitive: false),
    RegExp(r'\bgwalt\w*', caseSensitive: false),
    RegExp(r'\brape\b', caseSensitive: false),
    RegExp(r'\b18\+(?!\d)', caseSensitive: false),
    RegExp(r'\btresci\s+dla\s+doroslych\b', caseSensitive: false),
    RegExp(r'\badult\s+content\b', caseSensitive: false),
  ];

  static const List<String> _blockedImageDomains = [
    'pornhub.com',
    'xvideos.com',
    'xnxx.com',
    'redtube.com',
    'youporn.com',
    'xhamster.com',
    'onlyfans.com',
    'chaturbate.com',
    'stripchat.com',
    'bongacams.com',
    'livejasmin.com',
    'rule34.xxx',
    'e621.net',
    'nhentai.net',
    'gelbooru.com',
    'danbooru.donmai.us',
    'redgifs.com',
    'roksa.pl',
    'odloty.pl',
    'erodate.pl',
    'zbiornik.com',
  ];

  static ContentModerationResult checkText(String? text) {
    if (text == null || text.trim().isEmpty) {
      return const ContentModerationResult.allowed();
    }

    final plain = normalizePlain(text);
    final normalized = normalizeText(text);
    final obfuscated = normalizeObfuscated(text);

    final checks = [
      ('profanity', _profanityPatterns, normalized),
      ('profanity', _obfuscatedStems, obfuscated),
      ('insult', _insultPatterns, normalized),
      ('nudity', _nudityPatterns, plain),
      ('nudity', _nudityPatterns, normalized),
    ];

    for (final (category, patterns, target) in checks) {
      for (final pattern in patterns) {
        if (pattern.hasMatch(target)) {
          return ContentModerationResult.blocked(
            category: category,
            reason:
                'Wykryto niedozwolone treści (${_categoryLabels[category]}). Prosimy o zachowanie kultury i publikowanie wyłącznie bezpiecznych treści.',
          );
        }
      }
    }

    return const ContentModerationResult.allowed();
  }

  static ContentModerationResult checkImageUrl(String? url) {
    if (url == null || url.trim().isEmpty) {
      return const ContentModerationResult.allowed();
    }

    final trimmed = url.trim();
    if (trimmed.startsWith('data:')) {
      if (!RegExp(r'^data:image/(jpeg|jpg|png|webp|gif);base64,', caseSensitive: false)
          .hasMatch(trimmed)) {
        return const ContentModerationResult.blocked(
          category: 'image',
          reason:
              'Niedozwolony format obrazu. Obsługiwane są tylko obrazy JPG, PNG, WEBP oraz GIF.',
        );
      }
      return const ContentModerationResult.allowed();
    }

    final lower = trimmed.toLowerCase();
    for (final domain in _blockedImageDomains) {
      if (lower.contains(domain)) {
        return ContentModerationResult.blocked(
          category: 'image',
          reason:
              'Wykryto niedozwolony adres obrazu (${_categoryLabels['image']}).',
        );
      }
    }

    final textCheck = checkText(lower.replaceAll(RegExp(r'[\/_\-?&=]+'), ' '));
    if (!textCheck.isAllowed) {
      return ContentModerationResult.blocked(
        category: 'image',
        reason:
            'Wykryto niedozwolony adres obrazu (${_categoryLabels['image']}).',
      );
    }

    return const ContentModerationResult.allowed();
  }

  /// Helper for Flutter TextFormField validators.
  static String? validateField(String? value) {
    final result = checkText(value);
    return result.isAllowed ? null : result.reason;
  }

  /// Helper for Flutter TextFormField image URL validators.
  static String? validateImageUrlField(String? value) {
    final result = checkImageUrl(value);
    return result.isAllowed ? null : result.reason;
  }

  static ContentModerationResult checkFields(
    List<String?> textValues, {
    List<String?> imageUrls = const [],
  }) {
    for (final value in textValues) {
      final res = checkText(value);
      if (!res.isAllowed) return res;
    }
    for (final url in imageUrls) {
      final res = checkImageUrl(url);
      if (!res.isAllowed) return res;
    }
    return const ContentModerationResult.allowed();
  }
}
