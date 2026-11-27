import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../network/dio_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class ReadingCadenceData {
  final int todayMinutes;
  final int dailyGoalMinutes;
  final int streakDays;

  const ReadingCadenceData({
    required this.todayMinutes,
    required this.dailyGoalMinutes,
    required this.streakDays,
  });

  double get progressRatio =>
      dailyGoalMinutes > 0 ? (todayMinutes / dailyGoalMinutes).clamp(0.0, 1.0) : 0.0;

  bool get isGoalCompleted => todayMinutes >= dailyGoalMinutes;
}

/// Lưu trữ bền vững tùy chỉnh hiển thị của trình đọc (P0 - Basic Reader Customization)
class ReaderDisplayPrefs {
  final double fontSize;
  final double lineHeight;
  final double horizontalMargin;
  final String themeMode; // 'white', 'sepia', 'dark'
  final String fontFamily; // 'Georgia' (Serif) hoặc 'sans-serif' (Sans)

  const ReaderDisplayPrefs({
    this.fontSize = 17.0,
    this.lineHeight = 1.65,
    this.horizontalMargin = 24.0,
    this.themeMode = 'white',
    this.fontFamily = 'Georgia',
  });
}

/// Mục lục tự động bóc tách từ chương sách thực tế (P0 - Dynamic TOC)
class ChapterTocItem {
  final String title;
  final double percent;

  const ChapterTocItem({
    required this.title,
    required this.percent,
  });
}

/// Dấu trang (Bookmark) & Ghi chú/Highlight đã lưu (P0 Bookmark + P1 Multi-color Highlights)
class BookAnnotationItem {
  final String id;
  final String type; // 'bookmark' hoặc 'quote'
  final String snippet;
  final String note;
  final double percent;
  final String createdAt;
  final String colorKey; // 'yellow', 'red', 'blue', 'green'

  const BookAnnotationItem({
    required this.id,
    required this.type,
    required this.snippet,
    required this.note,
    required this.percent,
    required this.createdAt,
    this.colorKey = 'yellow',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'snippet': snippet,
        'note': note,
        'percent': percent,
        'createdAt': createdAt,
        'colorKey': colorKey,
      };

  factory BookAnnotationItem.fromJson(Map<String, dynamic> json) {
    return BookAnnotationItem(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'quote',
      snippet: json['snippet']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      percent: double.tryParse(json['percent']?.toString() ?? '0') ?? 0.0,
      createdAt: json['createdAt']?.toString() ?? '',
      colorKey: json['colorKey']?.toString() ?? 'yellow',
    );
  }
}

/// Một vùng khớp highlight trong đoạn văn bản (dùng nội bộ để loại bỏ vùng chồng lấn)
class _HighlightHit {
  final int start;
  final int end;
  final String colorKey;

  const _HighlightHit(this.start, this.end, this.colorKey);
}

/// Kết quả tìm kiếm nội văn bản (P1 - In-book Search)
class InBookSearchResult {
  final String snippet;
  final double percent;

  const InBookSearchResult({
    required this.snippet,
    required this.percent,
  });
}

/// Quản lý:
/// - "5% Quiet Gamification" (Nhịp đọc hàng ngày & Chuỗi ngày duy trì)
/// - "15% Atmospheric" (Ngữ cảnh thời gian & hiệu ứng bìa ấn phẩm)
/// - "P0/P1 MoSCoW Reader Services" (Lưu cấu hình đọc, Mục lục tự động, Bookmark, Multi-color Highlight & Tìm trong sách)
class ReadingCadenceService {
  static const String _keyDate = 'smartbook_cadence_date';
  static const String _keyTodayMinutes = 'smartbook_cadence_today_mins';
  static const String _keyGoalMinutes = 'smartbook_cadence_goal_mins';
  static const String _keyStreakDays = 'smartbook_cadence_streak_days';

  static const String _keyFontSize = 'smartbook_reader_font_size';
  static const String _keyLineHeight = 'smartbook_reader_line_height';
  static const String _keyMargin = 'smartbook_reader_margin';
  static const String _keyThemeMode = 'smartbook_reader_theme_mode';
  static const String _keyFontFamily = 'smartbook_reader_font_family';

  static final ValueNotifier<ReadingCadenceData> notifier = ValueNotifier(
    const ReadingCadenceData(
      todayMinutes: 0,
      dailyGoalMinutes: 15,
      streakDays: 1,
    ),
  );

  static String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static String _yesterdayKey() {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    return '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';
  }

  static Future<ReadingCadenceData> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = _todayKey();
      final savedDate = prefs.getString(_keyDate);
      final goal = prefs.getInt(_keyGoalMinutes) ?? 15;
      int streak = prefs.getInt(_keyStreakDays) ?? 1;
      int todayMins = prefs.getInt(_keyTodayMinutes) ?? 0;

      if (savedDate == null) {
        await prefs.setString(_keyDate, today);
        await prefs.setInt(_keyTodayMinutes, todayMins);
        await prefs.setInt(_keyGoalMinutes, goal);
        await prefs.setInt(_keyStreakDays, streak);
      } else if (savedDate != today) {
        if (savedDate == _yesterdayKey() && todayMins > 0) {
          streak += 1;
        } else if (savedDate != _yesterdayKey()) {
          streak = 1;
        }
        todayMins = 0;
        await prefs.setString(_keyDate, today);
        await prefs.setInt(_keyTodayMinutes, todayMins);
        await prefs.setInt(_keyStreakDays, streak);
      }

      final data = ReadingCadenceData(
        todayMinutes: todayMins,
        dailyGoalMinutes: goal,
        streakDays: streak,
      );
      notifier.value = data;
      return data;
    } catch (_) {
      return notifier.value;
    }
  }

  static Future<void> recordReadingSeconds(int elapsedSeconds) async {
    if (elapsedSeconds < 10) return;
    final addedMinutes = (elapsedSeconds / 60).ceil().clamp(1, 120);
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = await load();
      final updatedMinutes = (current.todayMinutes + addedMinutes).clamp(0, 600);
      await prefs.setInt(_keyTodayMinutes, updatedMinutes);
      notifier.value = ReadingCadenceData(
        todayMinutes: updatedMinutes,
        dailyGoalMinutes: current.dailyGoalMinutes,
        streakDays: current.streakDays,
      );
    } catch (_) {}
  }

  static Future<void> setDailyGoal(int goalMinutes) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyGoalMinutes, goalMinutes);
      final current = notifier.value;
      notifier.value = ReadingCadenceData(
        todayMinutes: current.todayMinutes,
        dailyGoalMinutes: goalMinutes,
        streakDays: current.streakDays,
      );
    } catch (_) {}
  }

  static Future<void> adjustTodayMinutes(int deltaMinutes) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = notifier.value;
      final nextMins = (current.todayMinutes + deltaMinutes).clamp(0, 600);
      await prefs.setInt(_keyTodayMinutes, nextMins);
      notifier.value = ReadingCadenceData(
        todayMinutes: nextMins,
        dailyGoalMinutes: current.dailyGoalMinutes,
        streakDays: current.streakDays,
      );
    } catch (_) {}
  }

  static Future<void> resetTodayMinutes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = notifier.value;
      await prefs.setInt(_keyTodayMinutes, 0);
      notifier.value = ReadingCadenceData(
        todayMinutes: 0,
        dailyGoalMinutes: current.dailyGoalMinutes,
        streakDays: current.streakDays,
      );
    } catch (_) {}
  }

  static Future<void> adjustStreakDays(int nextStreak) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = notifier.value;
      final clamped = nextStreak.clamp(1, 365);
      await prefs.setInt(_keyStreakDays, clamped);
      notifier.value = ReadingCadenceData(
        todayMinutes: current.todayMinutes,
        dailyGoalMinutes: current.dailyGoalMinutes,
        streakDays: clamped,
      );
    } catch (_) {}
  }

  // --- P0: LƯU & TẢI CẤU HÌNH HIỂN THỊ TRÌNH ĐỌC ---
  static Future<ReaderDisplayPrefs> loadReaderPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return ReaderDisplayPrefs(
        fontSize: prefs.getDouble(_keyFontSize) ?? 17.0,
        lineHeight: prefs.getDouble(_keyLineHeight) ?? 1.65,
        horizontalMargin: prefs.getDouble(_keyMargin) ?? 24.0,
        themeMode: prefs.getString(_keyThemeMode) ?? 'white',
        fontFamily: prefs.getString(_keyFontFamily) ?? 'Georgia',
      );
    } catch (_) {
      return const ReaderDisplayPrefs();
    }
  }

  static Future<void> saveReaderPrefs(ReaderDisplayPrefs display) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyFontSize, display.fontSize);
      await prefs.setDouble(_keyLineHeight, display.lineHeight);
      await prefs.setDouble(_keyMargin, display.horizontalMargin);
      await prefs.setString(_keyThemeMode, display.themeMode);
      await prefs.setString(_keyFontFamily, display.fontFamily);
    } catch (_) {}
  }

  // --- P0/P1: BOOKMARKS & HIGHLIGHT ĐA MÀU THEO TỪNG CUỐN SÁCH ---
  static String _annotationKey(String bookId) => 'smartbook_annotations_$bookId';

  static Color highlightDotColor(String colorKey) {
    switch (colorKey) {
      case 'red':
        return const Color(0xFFE11D48);
      case 'blue':
        return const Color(0xFF2563EB);
      case 'green':
        return const Color(0xFF059669);
      case 'yellow':
      default:
        return const Color(0xFFD97706);
    }
  }

  static Color highlightPaperFillColor(String colorKey) {
    switch (colorKey) {
      case 'red':
        return const Color(0xFFFFE4E6);
      case 'blue':
        return const Color(0xFFDBEAFE);
      case 'green':
        return const Color(0xFFD1FAE5);
      case 'yellow':
      default:
        return const Color(0xFFFEF3C7);
    }
  }

  static String highlightLabel(String colorKey) {
    switch (colorKey) {
      case 'red':
        return 'Đỏ hồng';
      case 'blue':
        return 'Xanh dương';
      case 'green':
        return 'Xanh ngọc';
      case 'yellow':
      default:
        return 'Vàng ấm';
    }
  }

  static Future<List<BookAnnotationItem>> loadAnnotations(String bookId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_annotationKey(bookId));
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List;
        final localList = decoded
            .map((e) => BookAnnotationItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (localList.isNotEmpty) return localList;
      }

      // Nếu bộ nhớ máy trống, tự động tải danh sách Highlight từ CSDL PostgreSQL (/library/{id}/highlights)
      try {
        final res = await DioClient().dio.get('/library/$bookId/highlights');
        if (res.data is List && (res.data as List).isNotEmpty) {
          final List<BookAnnotationItem> synced = [];
          for (final row in (res.data as List)) {
            if (row is Map) {
              final rawNote = row['note']?.toString() ?? '';
              String colorKey = 'yellow';
              double pct = 0.0;
              String cleanNote = rawNote;
              final metaMatch = RegExp(r'^color:(yellow|red|blue|green)\|pct:([\d.]+)\|?(.*)$')
                  .firstMatch(rawNote);
              if (metaMatch != null) {
                colorKey = metaMatch.group(1) ?? 'yellow';
                pct = double.tryParse(metaMatch.group(2) ?? '0') ?? 0.0;
                cleanNote = metaMatch.group(3) ?? '';
              }
              synced.add(
                BookAnnotationItem(
                  id: row['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString(),
                  type: 'quote',
                  snippet: row['selected_text']?.toString() ?? '',
                  note: cleanNote,
                  percent: pct,
                  createdAt: 'Đã đồng bộ Cloud',
                  colorKey: colorKey,
                ),
              );
            }
          }
          if (synced.isNotEmpty) {
            await prefs.setString(
              _annotationKey(bookId),
              jsonEncode(synced.map((e) => e.toJson()).toList()),
            );
            return synced;
          }
        }
      } catch (_) {}
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<List<BookAnnotationItem>> addAnnotation(
    String bookId, {
    required String type,
    required String snippet,
    String note = '',
    required double percent,
    String colorKey = 'yellow',
  }) async {
    final existing = await loadAnnotations(bookId);
    final now = DateTime.now();
    final timeStr =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    // Nếu đoạn văn bản này đã được highlight trước đó thì cập nhật lại màu/ghi chú
    final filtered = existing.where((e) {
      if (type == 'quote' && e.type == 'quote') {
        return e.snippet.trim().toLowerCase() != snippet.trim().toLowerCase();
      }
      return true;
    }).toList();

    final item = BookAnnotationItem(
      id: now.microsecondsSinceEpoch.toString(),
      type: type,
      snippet: snippet,
      note: note,
      percent: percent.clamp(0.0, 100.0),
      createdAt: timeStr,
      colorKey: colorKey,
    );
    final updated = [item, ...filtered];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _annotationKey(bookId),
        jsonEncode(updated.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}

    // Đồng bộ ngầm lên bảng highlights của Backend PostgreSQL (POST /library/highlights)
    if (type == 'quote' && snippet.trim().isNotEmpty) {
      unawaited(
        DioClient()
            .dio
            .post(
              '/library/highlights',
              data: {
                'book_id': bookId,
                'selected_text': snippet,
                'note': 'color:$colorKey|pct:${percent.toStringAsFixed(0)}|$note',
              },
            )
            .then((_) {})
            .catchError((_) {}),
      );
    }

    return updated;
  }

  static Future<List<BookAnnotationItem>> updateAnnotationColor(
    String bookId,
    String annotationId,
    String newColorKey,
  ) async {
    final existing = await loadAnnotations(bookId);
    final updated = existing.map((e) {
      if (e.id == annotationId) {
        return BookAnnotationItem(
          id: e.id,
          type: e.type,
          snippet: e.snippet,
          note: e.note,
          percent: e.percent,
          createdAt: e.createdAt,
          colorKey: newColorKey,
        );
      }
      return e;
    }).toList();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _annotationKey(bookId),
        jsonEncode(updated.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
    return updated;
  }

  static Future<List<BookAnnotationItem>> removeAnnotation(
    String bookId,
    String annotationId,
  ) async {
    final existing = await loadAnnotations(bookId);
    final updated = existing.where((e) => e.id != annotationId).toList();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _annotationKey(bookId),
        jsonEncode(updated.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
    return updated;
  }

  /// Màu nền + màu chữ của đoạn highlight, tương phản đủ trên cả nền sáng, giấy ngà và nền đêm.
  static Map<String, String> _highlightCss(String colorKey, bool isDark) {
    if (isDark) {
      switch (colorKey) {
        case 'red':
          return {'bg': '#9F1239', 'fg': '#FFF1F2'};
        case 'blue':
          return {'bg': '#1D4ED8', 'fg': '#EFF6FF'};
        case 'green':
          return {'bg': '#047857', 'fg': '#ECFDF5'};
        case 'yellow':
        default:
          return {'bg': '#A16207', 'fg': '#FEFCE8'};
      }
    }
    switch (colorKey) {
      case 'red':
        return {'bg': '#FDA4AF', 'fg': '#1C1B19'};
      case 'blue':
        return {'bg': '#93C5FD', 'fg': '#0F172A'};
      case 'green':
        return {'bg': '#86EFAC', 'fg': '#1C1B19'};
      case 'yellow':
      default:
        return {'bg': '#FDE047', 'fg': '#1C1B19'};
    }
  }

  /// Chuyển một từ (đã bôi đen, dạng chữ thường) thành mẫu regex chấp nhận cả dạng
  /// HTML entity trong sách Gutenberg (vd: ' ↔ &rsquo; / &#8217;, & ↔ &amp;, — ↔ &mdash;).
  static String _entityTolerantPattern(String word) {
    const apostrophe = r"(?:'|’|‘|&rsquo;|&lsquo;|&#8217;|&#8216;|&#39;|&apos;)";
    const dquote = r'(?:"|“|”|&ldquo;|&rdquo;|&quot;|&#8220;|&#8221;|&#34;)';
    const dash = r'(?:—|–|&mdash;|&ndash;|&#8212;|&#8211;|-)';
    final buf = StringBuffer();
    for (final rune in word.runes) {
      final ch = String.fromCharCode(rune);
      switch (ch) {
        case "'":
        case '’':
        case '‘':
          buf.write(apostrophe);
          break;
        case '"':
        case '“':
        case '”':
          buf.write(dquote);
          break;
        case '—':
        case '–':
          buf.write(dash);
          break;
        case '&':
          buf.write(r'(?:&|&amp;)');
          break;
        case '<':
          buf.write(r'(?:<|&lt;)');
          break;
        case '>':
          buf.write(r'(?:>|&gt;)');
          break;
        default:
          buf.write(RegExp.escape(ch));
      }
    }
    return buf.toString();
  }

  /// P1: Tô màu nổi bật (Vàng / Đỏ / Xanh dương / Xanh ngọc) trực tiếp lên văn bản HTML của ấn phẩm.
  ///
  /// - Chỉ dùng thuộc tính chữ (`background-color`, `color`) để đoạn tô vẫn xuống dòng bình thường.
  /// - Mỗi đoạn văn bản giữa các thẻ HTML được xử lý trong MỘT lượt, các vùng khớp chồng nhau
  ///   bị loại bỏ (đoạn dài hơn được ưu tiên) nên không bao giờ sinh thẻ `<span>` lồng/vỡ.
  /// - Giới hạn đã biết: đoạn bôi đen vắt qua thẻ định dạng (vd: một phần in nghiêng) sẽ không khớp.
  static String applyHighlightsToHtml(
    String rawHtml,
    List<BookAnnotationItem> annotations, {
    required bool isDark,
  }) {
    final quotes = annotations
        .where((a) => a.type == 'quote' && a.snippet.trim().length >= 3)
        .toList();
    if (quotes.isEmpty || rawHtml.isEmpty) return rawHtml;

    // Mỗi dòng của đoạn bôi đen thành một quy tắc (regex, màu)
    final List<MapEntry<RegExp, String>> rules = [];
    for (final q in quotes) {
      final clauses = q.snippet
          .split(RegExp(r'[\r\n]+'))
          .map((s) => s.trim())
          .where((s) => s.length >= 3);
      for (final clause in clauses) {
        final words = clause
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .map(_entityTolerantPattern)
            .toList();
        if (words.isEmpty) continue;
        final pattern = words.join(r'(?:\s|&nbsp;|&#160;)+');
        rules.add(MapEntry(RegExp(pattern, caseSensitive: false), q.colorKey));
      }
    }
    if (rules.isEmpty) return rawHtml;

    String wrap(String text, String colorKey) {
      final css = _highlightCss(colorKey, isDark);
      return '<span style="background-color: ${css['bg']}; color: ${css['fg']};">$text</span>';
    }

    // Chỉ thay thế phần văn bản nằm ngoài thẻ HTML <...> để không làm hỏng cấu trúc
    return rawHtml.splitMapJoin(
      RegExp(r'<[^>]+>'),
      onMatch: (m) => m.group(0)!,
      onNonMatch: (segment) {
        if (segment.trim().length < 3) return segment;

        // Thu thập mọi vùng khớp của mọi quy tắc
        final hits = <_HighlightHit>[];
        for (final rule in rules) {
          for (final m in rule.key.allMatches(segment)) {
            if (m.end > m.start) {
              hits.add(_HighlightHit(m.start, m.end, rule.value));
            }
          }
        }
        if (hits.isEmpty) return segment;

        // Sắp theo vị trí, cùng vị trí thì đoạn dài trước; bỏ các vùng chồng lấn
        hits.sort((a, b) {
          final c = a.start.compareTo(b.start);
          return c != 0 ? c : (b.end - b.start).compareTo(a.end - a.start);
        });

        final out = StringBuffer();
        int cursor = 0;
        for (final h in hits) {
          if (h.start < cursor) continue;
          out.write(segment.substring(cursor, h.start));
          out.write(wrap(segment.substring(h.start, h.end), h.colorKey));
          cursor = h.end;
        }
        out.write(segment.substring(cursor));
        return out.toString();
      },
    );
  }

  // --- P0: BÓC TÁCH MỤC LỤC CHƯƠNG TỰ ĐỘNG TỪ HTML ---
  static List<ChapterTocItem> extractChapters(String? rawHtml) {
    if (rawHtml == null || rawHtml.trim().isEmpty) {
      return _defaultToc();
    }

    final List<ChapterTocItem> results = [
      const ChapterTocItem(title: 'Trang bìa & Mở đầu ấn phẩm', percent: 0.0),
    ];

    final headingRegex = RegExp(
      r'<(h1|h2|h3)[^>]*>([\s\S]*?)<\/\1>',
      caseSensitive: false,
    );
    final totalLen = rawHtml.length.clamp(1, 10000000);
    final seenTitles = <String>{};

    for (final match in headingRegex.allMatches(rawHtml)) {
      String clean = match.group(2) ?? '';
      clean = clean
          .replaceAll(RegExp(r'<[^>]*>'), ' ')
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&amp;', '&')
          .replaceAll('&mdash;', '—')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (clean.length < 2 || clean.length > 90) continue;
      final upper = clean.toUpperCase();
      if (upper.contains('PROJECT GUTENBERG') || upper.contains('LICENSE')) continue;
      if (seenTitles.contains(upper)) continue;

      seenTitles.add(upper);
      final pct = ((match.start / totalLen) * 100.0).clamp(1.0, 99.0);
      results.add(ChapterTocItem(title: clean, percent: pct));
      if (results.length >= 28) break;
    }

    if (results.length <= 2) {
      return _defaultToc();
    }

    results.add(const ChapterTocItem(title: 'Phần kết tác phẩm', percent: 98.0));
    return results;
  }

  static List<ChapterTocItem> _defaultToc() {
    return const [
      ChapterTocItem(title: 'Mở đầu ấn phẩm', percent: 0.0),
      ChapterTocItem(title: 'Phần I — Khởi đoạn (20%)', percent: 20.0),
      ChapterTocItem(title: 'Phần II — Phát triển (40%)', percent: 40.0),
      ChapterTocItem(title: 'Phần III — Cao trào (60%)', percent: 60.0),
      ChapterTocItem(title: 'Phần IV — Chuyển biến (80%)', percent: 80.0),
      ChapterTocItem(title: 'Phần kết tác phẩm (98%)', percent: 98.0),
    ];
  }

  // --- P1: TÌM KIẾM TỪ KHÓA TRONG SÁCH (IN-BOOK SEARCH) ---
  static List<InBookSearchResult> searchInBook(String? rawHtml, String query) {
    final kw = query.trim().toLowerCase();
    if (rawHtml == null || rawHtml.isEmpty || kw.length < 2) return [];

    final plain = rawHtml
        .replaceAll(RegExp(r'<style[^>]*>[\s\S]*?<\/style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<script[^>]*>[\s\S]*?<\/script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (plain.isEmpty) return [];
    final lowerPlain = plain.toLowerCase();
    final totalLen = plain.length.clamp(1, 10000000);
    final List<InBookSearchResult> matches = [];

    int startIndex = 0;
    while (matches.length < 25) {
      final idx = lowerPlain.indexOf(kw, startIndex);
      if (idx == -1) break;

      final snippetStart = (idx - 45).clamp(0, plain.length);
      final snippetEnd = (idx + kw.length + 55).clamp(0, plain.length);
      String snippet = plain.substring(snippetStart, snippetEnd).trim();
      if (snippetStart > 0) snippet = '...$snippet';
      if (snippetEnd < plain.length) snippet = '$snippet...';

      final pct = ((idx / totalLen) * 100.0).clamp(0.0, 99.0);
      matches.add(InBookSearchResult(snippet: snippet, percent: pct));

      startIndex = idx + kw.length + 20;
    }

    return matches;
  }

  /// 15% Atmospheric: Thông điệp ngữ cảnh theo thời gian thực trong ngày
  static String atmosphericMastheadLabel() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      return 'EDITION • KHÔNG GIAN ĐỌC BUỔI SÁNG';
    } else if (hour >= 12 && hour < 18) {
      return 'EDITION • ẤN PHẨM CHỌN LỌC BUỔI CHIỀU';
    } else {
      return 'EDITION • TĨNH LẶNG ĐỌC ĐÊM';
    }
  }

  static void showGoalPickerModal(BuildContext context) {
    final colors = AppTheme.colorsOf(context);
    final goals = [10, 15, 20, 30, 45, 60];

    showModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
      ),
      builder: (ctx) {
        return ValueListenableBuilder<ReadingCadenceData>(
          valueListenable: notifier,
          builder: (context, cadence, _) {
            final currentGoal = cadence.dailyGoalMinutes;
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'QUIET GAMIFICATION • QUẢN LÝ NHỊP ĐỌC',
                    style: TextStyle(
                      fontFamily: AppColors.monoFont,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Mục tiêu & Bộ đếm phiên đọc',
                    style: TextStyle(
                      fontFamily: AppColors.serifFont,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: colors.textMain,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '• Tự động tính số phút thực tế khi bạn mở màn hình đọc sách (ReaderScreen).\n'
                    '• Tiến độ % trang đọc & trạng thái sách (Reading / Completed) được đồng bộ trực tiếp lên CSDL PostgreSQL (PUT /library/{id}/progress).',
                    style: TextStyle(fontSize: 12.5, color: colors.textMuted, height: 1.45),
                  ),
                  Divider(height: 24, color: colors.border),
                  Text(
                    '1. CHỌN MỤC TIÊU MỖI NGÀY',
                    style: TextStyle(
                      fontFamily: AppColors.monoFont,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: colors.textMain,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: goals.map((mins) {
                      final isSelected = mins == currentGoal;
                      return InkWell(
                        onTap: () => setDailyGoal(mins),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colors.primary
                                : (colors.isDark ? colors.surfaceElevated : AppColors.lightBlue),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isSelected ? colors.primary : colors.border,
                            ),
                          ),
                          child: Text(
                            '$mins phút',
                            style: TextStyle(
                              fontFamily: AppColors.monoFont,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isSelected ? Colors.white : colors.textMain,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '2. BỘ ĐẾM HÔM NAY',
                        style: TextStyle(
                          fontFamily: AppColors.monoFont,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                          color: colors.textMain,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '${cadence.todayMinutes}/${cadence.dailyGoalMinutes}p • Chuỗi ${cadence.streakDays} ngày',
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppColors.monoFont,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.textMain,
                            side: BorderSide(color: colors.border),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          onPressed: () => resetTodayMinutes(),
                          icon: const Icon(Icons.restart_alt_rounded, size: 16),
                          label: const Text(
                            'Về 0 phút',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.primary,
                            side: BorderSide(color: colors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          onPressed: () => adjustTodayMinutes(5),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text(
                            '+5 phút (Demo)',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text(
                          'Xong',
                          style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// 15% Atmospheric: Bìa sách hiệu ứng ấn phẩm in (Book Spine Crease + Ambient Navy Shadow)
class AtmosphericBookCover extends StatelessWidget {
  final String? coverUrl;
  final double width;
  final double height;
  final bool highElevation;

  const AtmosphericBookCover({
    super.key,
    required this.coverUrl,
    required this.width,
    required this.height,
    this.highElevation = false,
  });

  @override
  Widget build(BuildContext context) {
    const borderRadius = BorderRadius.only(
      topLeft: Radius.circular(2),
      bottomLeft: Radius.circular(2),
      topRight: Radius.circular(5),
      bottomRight: Radius.circular(5),
    );

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE6EEF8),
        borderRadius: borderRadius,
        border: Border.all(
          color: AppColors.darkBlue.withValues(alpha: 0.14),
          width: 0.7,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.darkBlue.withValues(alpha: highElevation ? 0.20 : 0.12),
            blurRadius: highElevation ? 20 : 10,
            offset: Offset(0, highElevation ? 10 : 5),
          ),
          BoxShadow(
            color: AppColors.brandMain.withValues(alpha: highElevation ? 0.08 : 0.04),
            blurRadius: highElevation ? 28 : 14,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (coverUrl != null && coverUrl!.isNotEmpty)
              Image.network(
                coverUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _buildFallback(),
              )
            else
              _buildFallback(),
            // Hiệu ứng nếp gấp gáy sách in (Book Spine Crease) dọc cạnh trái
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 6,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha: 0.22),
                        Colors.white.withValues(alpha: 0.24),
                        Colors.black.withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.35, 0.7, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFallback() {
    return Container(
      color: const Color(0xFFE8F0FA),
      alignment: Alignment.center,
      child: const Icon(
        Icons.menu_book_outlined,
        size: 28,
        color: AppColors.brandMain,
      ),
    );
  }
}
