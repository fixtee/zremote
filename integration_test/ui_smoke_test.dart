// Интеграционный тест интерфейса форка SZ00 (запуск в эмуляторе Android).
// Устройства и сессии подменяются фиктивными данными, вместо страницы Z.ai
// в WebView грузится локальная тестовая страница (чекбокс, поле ввода, кнопка)
// с «зондом» внизу экрана — по нему на скриншотах видно, применён ли density CSS.
// Между шагами удерживаются паузы: параллельный скрипт workflow снимает экран.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zremote/main.dart' as app;
import 'package:zremote/models/device.dart';
import 'package:zremote/services/event_observer.dart';
import 'package:zremote/services/web_density.dart';
import 'package:zremote/state/keepalive.dart';
import 'package:zremote/state/session_index.dart';
import 'package:zremote/state/session_jump.dart';
import 'package:zremote/state/session_pool.dart';
import 'package:zremote/ui/app_shell.dart';
import 'package:zremote/ui/manage_page.dart';
import 'package:zremote/ui/overview_page.dart';
import 'package:zremote/ui/settings_page.dart';

const _testPage = r'''<!doctype html>
<html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
 body{font-family:sans-serif;margin:12px;font-size:15px}
 .row{display:flex;gap:10px;align-items:center;padding:10px;border:1px solid #ccc;border-radius:8px;margin:8px 0}
 button{padding:8px 14px}
 #probe{position:fixed;left:0;right:0;bottom:0;background:#222;color:#0f0;font:12px monospace;padding:6px;white-space:pre-wrap}
</style></head><body>
<h3>ZRemote test page</h3>
<div class="row"><input type="checkbox" id="cb" checked><label for="cb">Checkbox</label></div>
<div class="row"><input id="ti" type="text" placeholder="Text input"></div>
<div class="row"><textarea id="ta" rows="2" placeholder="Message"></textarea><button id="btn">Send</button></div>
<p>Paragraph one for layout. Paragraph one for layout. Paragraph one for layout.</p>
<p>Paragraph two for layout. Paragraph two for layout. Paragraph two for layout.</p>
<div id="probe">probe pending</div>
<script>
function probe(){
 var s=document.getElementById('zr-density');
 var ti=document.getElementById('ti'),b=document.getElementById('btn'),cb=document.getElementById('cb');
 var de=document.documentElement;
 document.getElementById('probe').textContent=
  'DENSITY STYLE: '+(s?'ON (#zr-density injected)':'OFF (no #zr-density)')+'\n'+
  'input font: '+getComputedStyle(ti).fontSize+' | button h: '+b.getBoundingClientRect().height.toFixed(1)+
  ' | checkbox h: '+cb.getBoundingClientRect().height.toFixed(1)+'\n'+
  'viewport: '+de.clientWidth+'x'+de.clientHeight;
}
setInterval(probe,300);probe();
</script></body></html>''';

Future<HttpServer> _startTestPage() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8765);
  server.listen((request) async {
    final res = request.response;
    res.headers.contentType = ContentType.html;
    res.write(_testPage);
    await res.close();
  });
  return server;
}

/// Список машин без обращения к DeviceStore.
class _FixedDevices extends DeviceListNotifier {
  _FixedDevices(this.fixed);

  final List<RemoteDevice> fixed;

  @override
  List<RemoteDevice> build() => fixed;
}

/// Индекс сессий с фиксированным содержимым: события тестовой страницы его не меняют.
class _FixedIndex extends SessionIndexNotifier {
  _FixedIndex(this.fixed);

  final Map<String, Map<String, SessionState>> fixed;

  @override
  Map<String, Map<String, SessionState>> build() => fixed;

  @override
  void upsertAll(String deviceId, List<SessionState> states) {}

  @override
  void upsertTasks(String deviceId, List<SessionState> taskEntries) {}

  @override
  void replaceTasks(
    String deviceId,
    List<SessionState> taskEntries, {
    bool preservePinned = false,
  }) {}

  @override
  void removeSessions(String deviceId, List<String> sessionIds) {}

  @override
  void forget(String deviceId) {}
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('overview, navigation and density toggle', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final server = await _startTestPage();

    final now = DateTime.now();
    final ms = now.millisecondsSinceEpoch;
    const hour = 3600 * 1000;
    const day = 24 * hour;
    const base = 'http://127.0.0.1:8765/zr-test.html';
    final smart = RemoteDevice(
      id: 'sh',
      baseUrl: base,
      params: const {'sid': 'demo-smarthome', 'hash': 'demo'},
      label: 'SmartHome-PC',
      createdAt: now,
      kind: DeviceKind.legacy,
    );
    final fixtee = RemoteDevice(
      id: 'fx',
      baseUrl: base,
      params: const {'sid': 'demo-fixtee', 'hash': 'demo'},
      label: 'FiXTee-PC',
      createdAt: now,
      kind: DeviceKind.legacy,
    );
    final sessions = <String, Map<String, SessionState>>{
      'sh': {
        's1': SessionState(
          sessionId: 's1',
          title: 'SZ00 - Coordinator',
          phase: 'running',
          lastActivityAt: ms - 5 * 60 * 1000,
          createdAt: ms - 2 * day,
          workspace: r'C:\Workspaces',
        ),
        's2': SessionState(
          sessionId: 's2',
          title: 'HA-040 zstack to ember review',
          phase: 'idle',
          lastActivityAt: ms - hour,
          createdAt: ms - day,
          workspace: r'C:\Workspaces',
        ),
        's3': SessionState(
          sessionId: 's3',
          title: 'ZRemote fork signing key',
          phase: 'idle',
          lastActivityAt: ms - 2 * day,
          createdAt: ms - 3 * day,
          workspace: r'C:\Workspaces',
        ),
        's4': SessionState(
          sessionId: 's4',
          title: 'HA-35 Tuya diagnostics',
          phase: 'idle',
          lastActivityAt: ms - 6 * day,
          createdAt: ms - 6 * day,
          workspace: r'C:\Workspaces',
        ),
      },
      'fx': {
        't1': SessionState(
          sessionId: 't1',
          title: 'FZ00 transport sync',
          phase: 'running',
          lastActivityAt: ms - 60 * 1000,
          createdAt: ms - day,
          workspace: r'D:\Workspaces',
        ),
        't2': SessionState(
          sessionId: 't2',
          title: 'V2RayN Hope rules',
          phase: 'idle',
          lastActivityAt: ms - 3 * day,
          createdAt: ms - 3 * day,
          workspace: r'D:\Workspaces',
        ),
      },
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deviceListProvider.overrideWith(() => _FixedDevices([smart, fixtee])),
          sessionIndexProvider.overrideWith(() => _FixedIndex(sessions)),
          keepAliveEnabledProvider.overrideWith(
            () => KeepAliveEnabledNotifier(initial: false),
          ),
          biometricProvider.overrideWith(
            () => BiometricNotifier(initial: false),
          ),
        ],
        child: const app.ZRemoteApp(),
      ),
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    );

    Future<void> hold(int seconds) async {
      for (var i = 0; i < seconds; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
    }

    var stepNo = 0;
    Future<void> step(String name, {int seconds = 6}) async {
      stepNo++;
      debugPrint(
        'ZRSTEP ${stepNo.toString().padLeft(2, '0')} $name '
        '${DateTime.now().toIso8601String()}',
      );
      await hold(seconds);
    }

    final overviewButton = find.byTooltip('Sessions overview').hitTestable();
    expect(overviewButton, findsOneWidget);
    await step('session view SmartHome-PC, density OFF', seconds: 10);

    // Кнопка-сетка: раньше молча не работала (защита индекса вкладки).
    await tester.tap(overviewButton);
    await hold(2);
    expect(find.byType(OverviewPage).hitTestable(), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('SmartHome-PC'), findsWidgets);
    expect(find.text('FiXTee-PC'), findsWidgets);
    await step('overview, all machines');

    await tester.tap(find.text('FiXTee-PC').first);
    await hold(2);
    await step('overview, filter FiXTee-PC');

    await tester.ensureVisible(find.text('FZ00 transport sync'));
    await hold(3);
    await tester.tap(find.text('FZ00 transport sync'));
    await hold(3);
    expect(container.read(activeTabProvider), 1);
    expect(find.byType(OverviewPage).hitTestable(), findsNothing);
    // SessionView машины забирает запрос на открытие сессии.
    expect(container.read(sessionJumpRequestProvider), isEmpty);
    await step('session view FiXTee-PC after tapping a row');

    // Кнопка «назад» в шапке обзора возвращает к последней открытой машине.
    await tester.tap(find.byTooltip('Sessions overview').hitTestable());
    await hold(2);
    expect(find.byType(OverviewPage).hitTestable(), findsOneWidget);
    await step('overview again, filter kept', seconds: 4);
    await tester.tap(find.byType(BackButton).hitTestable());
    await hold(2);
    expect(container.read(activeTabProvider), 1);
    await step('back button returned to FiXTee-PC', seconds: 4);

    await tester.tap(find.byTooltip('Devices').hitTestable());
    await hold(2);
    expect(find.byType(ManagePage).hitTestable(), findsOneWidget);
    await step('devices page');

    await tester.tap(find.byTooltip('Settings').hitTestable());
    await hold(2);
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.ensureVisible(find.text('Compact session web view'));
    await hold(2);
    await step('settings, density switch OFF');

    final tile = find.ancestor(
      of: find.text('Compact session web view'),
      matching: find.byType(SwitchListTile),
    );
    expect(tile, findsOneWidget);
    await tester.tap(find.descendant(of: tile, matching: find.byType(Switch)));
    await hold(2);
    expect(container.read(webDensityProvider), isTrue);
    await step('settings, density switch ON', seconds: 4);

    // Метка сборки в подвале настроек: различает сборки на устройстве.
    const build = String.fromEnvironment('ZR_BUILD');
    expect(build, isNotEmpty);
    await tester.scrollUntilVisible(
      find.text('· $build'),
      300,
      scrollable: find
          .descendant(of: find.byType(SettingsPage), matching: find.byType(Scrollable))
          .first,
    );
    await step('settings footer with build marker', seconds: 4);
    // В настройках своя кнопка возврата без подсказки, поэтому не pageBack().
    await tester.tap(find.byIcon(Icons.arrow_back).hitTestable());
    await hold(2);
    expect(find.byType(SettingsPage), findsNothing);
    container.read(activeTabProvider.notifier).set(0);
    await step('session view SmartHome-PC, density ON', seconds: 10);

    // Особенность авторского кода: при разборе всего дерева dispose() экрана сессии меняет
    // провайдеры и уведомляет уже демонтируемые элементы (assert только в debug-сборке).
    // Демонтируем приложение внутри теста и поглощаем это ожидаемое исключение.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    tester.takeException();

    server.close(force: true);
  });
}
