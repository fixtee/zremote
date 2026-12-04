import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Запрос «открыть сессию» машине из другого места приложения (страница обзора).
/// SessionView этой машины забирает запрос и выполняет переход в WebView.
class SessionJumpRequestNotifier extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  /// Ключ — id машины, значение — id сессии.
  void request(String deviceId, String sessionId) {
    state = {...state, deviceId: sessionId};
  }

  String? take(String deviceId) {
    final sessionId = state[deviceId];
    if (sessionId == null) return null;
    state = Map.of(state)..remove(deviceId);
    return sessionId;
  }
}

final sessionJumpRequestProvider =
    NotifierProvider<SessionJumpRequestNotifier, Map<String, String>>(
      SessionJumpRequestNotifier.new,
    );
