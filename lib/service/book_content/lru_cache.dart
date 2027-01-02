import 'dart:collection';

/// Pure-Dart O(1) LRU cache supporting both entry-count and byte-weight caps.
class LruCache<K, V> {
  LruCache({
    required this.maxEntries,
    this.maxWeight,
    this.weightOf,
    this.onEvict,
  })  : assert(maxEntries > 0, 'maxEntries must be positive'),
        assert(maxWeight == null || maxWeight > 0,
            'maxWeight must be positive when provided');

  final int maxEntries;
  final int? maxWeight;
  final int Function(V value)? weightOf;
  final void Function(K key, V value)? onEvict;

  final LinkedHashMap<K, _LruEntry<V>> _entries = LinkedHashMap();
  int _currentWeight = 0;
  int _hits = 0;
  int _misses = 0;
  int _evictions = 0;

  int get length => _entries.length;
  int get currentWeight => _currentWeight;
  int get hits => _hits;
  int get misses => _misses;
  int get evictions => _evictions;
  bool get isEmpty => _entries.isEmpty;
  bool get isNotEmpty => _entries.isNotEmpty;

  Iterable<K> get keys => _entries.keys;

  bool containsKey(K key) => _entries.containsKey(key);

  V? get(K key) {
    final entry = _entries.remove(key);
    if (entry == null) {
      _misses++;
      return null;
    }
    _entries[key] = entry;
    _hits++;
    return entry.value;
  }

  void put(K key, V value) {
    final weight = weightOf?.call(value) ?? 1;
    final budget = maxWeight;
    if (budget != null && weight > budget) {
      // Oversized item: remove any stale value for this key and skip caching.
      remove(key);
      return;
    }

    final existing = _entries.remove(key);
    if (existing != null) {
      _currentWeight -= existing.weight;
    }

    _entries[key] = _LruEntry(value, weight);
    _currentWeight += weight;

    _evictIfNeeded();
  }

  V? remove(K key) {
    final entry = _entries.remove(key);
    if (entry == null) return null;
    _currentWeight -= entry.weight;
    onEvict?.call(key, entry.value);
    return entry.value;
  }

  void removeWhere(bool Function(K key, V value) predicate) {
    final toRemove = <K>[];
    for (final mapEntry in _entries.entries) {
      if (predicate(mapEntry.key, mapEntry.value.value)) {
        toRemove.add(mapEntry.key);
      }
    }
    for (final key in toRemove) {
      remove(key);
    }
  }

  void clear() {
    if (_entries.isEmpty) return;
    final callback = onEvict;
    if (callback != null) {
      final snapshot = _entries.entries.toList(growable: false);
      _entries.clear();
      _currentWeight = 0;
      for (final mapEntry in snapshot) {
        callback(mapEntry.key, mapEntry.value.value);
      }
      return;
    }
    _entries.clear();
    _currentWeight = 0;
  }

  void _evictIfNeeded() {
    final budget = maxWeight;
    while (_entries.length > maxEntries ||
        (budget != null && _currentWeight > budget && _entries.isNotEmpty)) {
      final oldestKey = _entries.keys.first;
      final oldest = _entries.remove(oldestKey)!;
      _currentWeight -= oldest.weight;
      _evictions++;
      onEvict?.call(oldestKey, oldest.value);
    }
  }
}

final class _LruEntry<V> {
  const _LruEntry(this.value, this.weight);

  final V value;
  final int weight;
}
