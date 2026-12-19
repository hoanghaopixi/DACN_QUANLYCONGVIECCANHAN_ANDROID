import 'dart:collection';

/// Bộ công cụ tạo chỉ mục HashMap / HashSet O(1) nhằm loại bỏ các vòng lặp lồng nhau O(N*M)
/// trong Providers, Calendar, Tasks, Notes và Team Workspace.
class LookupMaps {
  LookupMaps._();

  /// Tạo `HashMap<K, V>` ánh xạ khóa duy nhất -> phần tử trong O(N).
  static HashMap<K, V> indexBy<K, V>(
    Iterable<V> items,
    K? Function(V item) keyOf,
  ) {
    final map = HashMap<K, V>();
    for (final item in items) {
      final key = keyOf(item);
      if (key != null) {
        map[key] = item;
      }
    }
    return map;
  }

  /// Nhóm danh sách phần tử theo khóa `K` vào `HashMap<K, List<V>>` trong O(N).
  static HashMap<K, List<V>> groupBy<K, V>(
    Iterable<V> items,
    K? Function(V item) keyOf,
  ) {
    final map = HashMap<K, List<V>>();
    for (final item in items) {
      final key = keyOf(item);
      if (key == null) continue;
      (map[key] ??= <V>[]).add(item);
    }
    return map;
  }

  /// Đếm số lượng phần tử theo khóa `K` vào `HashMap<K, int>` trong O(N).
  static HashMap<K, int> countBy<K, V>(
    Iterable<V> items,
    K? Function(V item) keyOf,
  ) {
    final map = HashMap<K, int>();
    for (final item in items) {
      final key = keyOf(item);
      if (key == null) continue;
      map[key] = (map[key] ?? 0) + 1;
    }
    return map;
  }
}

/// Bộ chuẩn hóa tiếng Việt không dấu dùng bảng băm O(1) theo mã ký tự kết hợp bộ nhớ đệm (memoization),
/// giúp tìm kiếm danh sách công việc/ghi chú/thành viên mượt mà không lag khung hình.
class VietnameseSearchIndex {
  VietnameseSearchIndex._();

  static const int _maxCacheEntries = 512;

  static final HashMap<int, String> _diacriticCharMap = _buildDiacriticMap();
  static final LinkedHashMap<String, String> _normalizedCache =
      LinkedHashMap<String, String>();

  static HashMap<int, String> _buildDiacriticMap() {
    const withDia =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ'
        'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ';
    const withoutDia =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd'
        'AAAAAAAAAAAAAAAAAEEEEEEEEEEEIIIIIOOOOOOOOOOOOOOOOOUUUUUUUUUUUYYYYYD';
    final map = HashMap<int, String>();
    for (var i = 0; i < withDia.length; i++) {
      map[withDia.codeUnitAt(i)] = withoutDia[i];
    }
    return map;
  }

  /// Chuyển chuỗi tiếng Việt sang dạng không dấu với tra cứu bảng băm O(1) mỗi ký tự.
  static String stripDiacritics(String input) {
    if (input.isEmpty) return input;
    var hasDiacritic = false;
    for (var i = 0; i < input.length; i++) {
      if (_diacriticCharMap.containsKey(input.codeUnitAt(i))) {
        hasDiacritic = true;
        break;
      }
    }
    if (!hasDiacritic) return input;

    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      final mapped = _diacriticCharMap[code];
      if (mapped != null) {
        buffer.write(mapped);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  /// Chuẩn hóa không dấu + viết thường kèm LRU cache tối đa 512 chuỗi.
  static String normalizeForSearch(String input) {
    if (input.isEmpty) return '';
    final cached = _normalizedCache.remove(input);
    if (cached != null) {
      _normalizedCache[input] = cached;
      return cached;
    }
    final normalized = stripDiacritics(input).toLowerCase();
    if (_normalizedCache.length >= _maxCacheEntries) {
      _normalizedCache.remove(_normalizedCache.keys.first);
    }
    _normalizedCache[input] = normalized;
    return normalized;
  }

  /// So khớp tìm kiếm tiếng Việt không dấu giữa [source] và [query].
  static bool matches(String? source, String query) {
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) return true;
    if (source == null || source.isEmpty) return false;
    return normalizeForSearch(source)
        .contains(normalizeForSearch(trimmedQuery));
  }
}
