import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'installation_identity.dart';

/// 사용자 정보가 아직 없어 명언을 보관할 수 없는 상태.
class SavedQuotesUserMissing implements Exception {
  const SavedQuotesUserMissing();
}

/// 보관한 명언 ID. 홈·검색·보관함이 함께 쓴다.
///
/// 하트를 누르면 서버 응답을 기다리지 않고 바로 반영하고, 저장에 실패하면 되돌린다.
/// 설치 하나가 사용자 하나라 다른 기기에서 바뀌지 않으므로, 한 번 받은 뒤에는 메모리의
/// 값을 그대로 쓴다. 하단 메뉴를 옮긴 직후에도 방금 누른 하트가 유지된다.
class SavedQuotes extends ChangeNotifier {
  SavedQuotes._();

  static SavedQuotes _instance = SavedQuotes._();
  static SavedQuotes get instance => _instance;

  @visibleForTesting
  static void reset() => _instance = SavedQuotes._();

  /// 응답이 없는 요청에 계속 묶이지 않도록 끊는 시간.
  static const Duration timeout = Duration(seconds: 15);

  final Set<String> _ids = {};
  final Map<String, Future<void>> _writes = {}; // 명언별 마지막 저장 작업
  final Map<String, bool> _confirmed = {}; // 저장 중인 명언의 서버 기준 보관 상태
  final Set<String> _changedWhileLoading = {};
  int? _userIdx;
  bool _isLoaded = false;
  Future<bool>? _loading;

  List<String> get ids => List.unmodifiable(_ids);

  bool contains(String? quoteId) => _ids.contains(quoteId);

  /// 보관 목록을 서버에서 받는다. 이미 받았으면 [refresh]일 때만 다시 받는다.
  ///
  /// 사용자 정보가 아직 없으면 `false`를 돌려주고, 조회에 실패하면 예외를 던진다.
  Future<bool> load({bool refresh = false}) {
    if (_isLoaded && !refresh) return Future.value(true);
    return _loading ??= _load()
        .timeout(timeout)
        .whenComplete(() => _loading = null);
  }

  /// 하트 표시용으로 미리 받는다. 실패해도 목록 화면은 그대로 쓸 수 있다.
  Future<void> preload() async {
    try {
      await load();
    } catch (error) {
      debugPrint('보관한 명언 조회 실패: $error');
    }
  }

  Future<bool> _load() async {
    // 저장 중이거나 조회하는 동안 누른 하트는 조회 결과보다 새로우므로 덮어쓰지 않는다.
    _changedWhileLoading
      ..clear()
      ..addAll(_writes.keys);

    final userIdx = await _findUserIdx();
    if (userIdx == null) return false;
    final rows = await Supabase.instance.client
        .from('users_quotes')
        .select('quotes_id')
        .eq('user_idx', userIdx);

    final loaded = {
      for (final row in rows)
        if (row['quotes_id'] != null) row['quotes_id'].toString(),
    };
    for (final quoteId in _changedWhileLoading) {
      _ids.contains(quoteId) ? loaded.add(quoteId) : loaded.remove(quoteId);
    }
    _ids
      ..clear()
      ..addAll(loaded);
    _isLoaded = true;
    notifyListeners();
    return true;
  }

  /// 보관 상태를 화면에 바로 반영하고 서버에 저장한다. 실패하면 되돌리고 예외를 던진다.
  Future<void> setSaved(String quoteId, bool saved) async {
    final previous = _writes[quoteId];
    if (previous == null) _confirmed[quoteId] = _ids.contains(quoteId);
    _changedWhileLoading.add(quoteId);
    _show(quoteId, saved);

    final write = _writeAfter(previous, quoteId, saved);
    _writes[quoteId] = write;
    try {
      await write;
    } finally {
      // 뒤이어 누른 저장이 있으면 그 결과를 따른다.
      if (identical(_writes[quoteId], write)) {
        _writes.remove(quoteId);
        _show(quoteId, _confirmed.remove(quoteId)!);
      }
    }
  }

  /// 같은 명언을 연달아 누르면 누른 순서대로 저장해 마지막 상태가 남게 한다.
  Future<void> _writeAfter(
    Future<void>? previous,
    String quoteId,
    bool saved,
  ) async {
    try {
      await previous;
    } catch (_) {
      // 앞선 저장의 실패는 그 저장을 요청한 쪽에서 안내한다.
    }
    await _write(quoteId, saved).timeout(timeout);
    _confirmed[quoteId] = saved;
  }

  Future<void> _write(String quoteId, bool saved) async {
    final userIdx = await _findUserIdx();
    if (userIdx == null) throw const SavedQuotesUserMissing();

    final table = Supabase.instance.client.from('users_quotes');
    if (saved) {
      await table.upsert({
        'user_idx': userIdx,
        'quotes_id': quoteId,
      }, onConflict: 'user_idx,quotes_id');
    } else {
      await table.delete().eq('user_idx', userIdx).eq('quotes_id', quoteId);
    }
  }

  void _show(String quoteId, bool saved) {
    if (saved ? _ids.add(quoteId) : _ids.remove(quoteId)) notifyListeners();
  }

  Future<int?> _findUserIdx() async {
    if (_userIdx != null) return _userIdx;
    final user = await Supabase.instance.client
        .from('users')
        .select('idx')
        .eq('device_id', InstallationIdentity.id)
        .maybeSingle();
    return _userIdx = int.tryParse('${user?['idx']}');
  }
}
