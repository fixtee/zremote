// Интеграционный тест интерфейса форка SZ00 (запуск в эмуляторе Android).
// Устройства и сессии подменяются фиктивными данными, вместо страницы Z.ai
// в WebView грузится локальная тестовая страница (чекбоксы, иконка-кнопка, поле ввода,
// кнопки — в том числе посчитанные через шаг сетки `--spacing`, как на самой странице ZCode).
// «Зонд» внизу экрана показывает состояние режима на скриншотах, а те же
// замеры страница отправляет на локальный сервер — по ним тест проверяет режим
// «крупные элементы» (масштаб текста, шаг сетки, размер иконок, зону нажатия).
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
 .row{display:flex;gap:12px;align-items:center;padding:10px;border:1px solid #ccc;border-radius:8px;margin:8px 0}
 .fix{align-items:stretch}
 button{padding:8px 14px}
 #sb,#cbox,#wb,#badge{padding:0;border:1px solid #888;background:#eee;flex:none}
 #sb{width:24px;height:24px;border-radius:6px}
 #cbox{width:16px;height:16px;border-radius:4px;background:#fff}
 #wb{width:110px;height:26px;font-size:12px}
 #badge{position:relative;width:28px;height:28px;border-radius:6px}
 #badge::after{content:"";position:absolute;right:-3px;top:-3px;width:8px;height:8px;border-radius:50%;background:#e33}
 #em{display:inline-block;width:10em;height:1em;background:#ccd}
 /* Как на странице ZCode (Tailwind): размеры через шаг сетки --spacing. */
 :root{--spacing:.25rem}
 #tb8,#sp,.sz7,.sz7 svg{box-sizing:border-box}
 .sz7{width:calc(var(--spacing) * 7);height:calc(var(--spacing) * 7);padding:0;border:0;border-radius:6px;background:#dde;flex:none}
 .sz7 svg{width:calc(var(--spacing) * 4);height:calc(var(--spacing) * 4);display:block}
 #tb8{height:calc(var(--spacing) * 8);padding:0 8px;margin:0}
 #sp{display:inline-block;width:var(--spacing);height:0}
 /* Зонд не перехватывает точки: проверки зон нажатия тыкают в элементы страницы через elementFromPoint. */
 #probe{position:fixed;left:0;right:0;bottom:0;background:#222;color:#0f0;font:12px monospace;padding:6px;white-space:pre-wrap;pointer-events:none}
</style></head><body>
<h3>ZRemote test page</h3>
<div id="menu" role="menu" style="display:inline-flex;flex-direction:column;width:160px;border:1px solid #ccc">
 <div id="mi1" role="menuitem" tabindex="-1" style="height:30px;padding:0 8px;line-height:30px">Item one</div>
 <div id="mi2" role="menuitem" tabindex="-1" style="height:30px;padding:0 8px;line-height:30px">Item two</div>
</div>
<div class="row fix"><i id="sb0"></i><button id="sb" aria-label="star"><svg width="14" height="14" viewBox="0 0 16 16"><path d="M8 1l2 5h5l-4 3 2 5-5-3-5 3 2-5-4-3h5z" fill="#555"/></svg></button><i id="sbm"></i></div>
<div class="row fix"><i id="cb0"></i><button id="cbox" role="checkbox" aria-checked="true"><svg width="10" height="10" viewBox="0 0 16 16"><path d="M2 8l4 4 8-8" stroke="#000" stroke-width="2" fill="none"/></svg></button><i id="cbm"></i></div>
<div class="row"><input type="checkbox" id="cb" checked><label for="cb">Checkbox</label>
 <button id="badge" aria-label="badge"></button>
 <button id="wb">Wide short</button>
</div>
<div class="row"><span id="line">Text sample</span><span id="em"></span></div>
<div class="row"><input id="ti" type="text" placeholder="Text input"></div>
<div class="row fix"><i id="tb0"></i><button id="tb" class="sz7" aria-label="menu"><svg viewBox="0 0 16 16"><path d="M3 4h10M3 8h10M3 12h10" stroke="#000" stroke-width="2" fill="none"/></svg></button><i id="tbm"></i></div>
<div class="row fix"><i id="tw0"></i><span id="tbw" style="display:inline-flex;overflow:hidden"><button id="tbw2" class="sz7" aria-label="wrapped"><svg viewBox="0 0 16 16"><path d="M3 4h10M3 8h10M3 12h10" stroke="#000" stroke-width="2" fill="none"/></svg></button></span><i id="twm"></i></div>
<div class="row"><span id="tbf" style="display:inline-flex;overflow:hidden;width:calc(var(--spacing) * 7);height:calc(var(--spacing) * 7)"><button id="tbf2" class="sz7" aria-label="fixed"><svg viewBox="0 0 16 16"><path d="M3 4h10M3 8h10M3 12h10" stroke="#000" stroke-width="2" fill="none"/></svg></button></span></div>
<div class="row"><button id="tb8">Send</button><i id="sp"></i></div>
<div class="row"><textarea id="ta" rows="2" placeholder="Message"></textarea><button id="btn">Send</button></div>
<p>Paragraph one for layout. Paragraph one for layout. Paragraph one for layout.</p>
<p>Paragraph two for layout. Paragraph two for layout. Paragraph two for layout.</p>
<div id="probe">probe pending</div>
<script>
function el(id){return document.getElementById(id)}
function r1(v){return Math.round(v*10)/10}
// Видимый прямоугольник увеличенного элемента — по меткам без zoom до и после него (метки растянуты
// по высоте строки): старый WebView (Chromium 113) отдаёт размеры самого элемента делёнными на zoom.
function vis(id,m0,m1){var a=el(m0).getBoundingClientRect(),b=el(m1).getBoundingClientRect(),gap=parseFloat(getComputedStyle(el(id).parentElement).columnGap)||0;
 var l=a.right+gap,t=a.top,w=b.left-gap-l,h=b.bottom-t;
 return {left:l,top:t,width:w,height:h}}
// Точка в 8 px выше видимого верхнего края элемента попадает в его зону нажатия.
function hitAbove(id,r){return document.elementFromPoint(r.left+r.width/2,r.top-8)===el(id)?1:0}
// Плотный список без просветов: точка в 4 px над вторым пунктом принадлежит первому (зоны не залезают).
function stack(){var a=el('mi1'),b=el('mi2'),r=b.getBoundingClientRect();return document.elementFromPoint(r.left+40,r.top-4)===a?1:0}
function probe(){
 var s=document.getElementById('zr-density'),bd=el('badge');
 var sb=vis('sb','sb0','sbm'),cb=vis('cbox','cb0','cbm'),wb=el('wb').getBoundingClientRect();
 var tb=vis('tb','tb0','tbm'),tb8=el('tb8').getBoundingClientRect().height,sp=el('sp').getBoundingClientRect().width;
 var tbw=vis('tbw','tw0','twm'),tbf=el('tbf').getBoundingClientRect().width,tbfz=el('tbf2').style.zoom||'1';
 var font=parseFloat(getComputedStyle(el('ti')).fontSize),line=el('line').getBoundingClientRect().height;
 var em=el('em').getBoundingClientRect().width;
 var dot=(getComputedStyle(bd,'::after').content==='""'?1:0),bad=bd.getAttribute('data-zr-hit')||'-';
 var n=document.querySelectorAll('[data-zr-hit]').length;
 var hitc=hitAbove('cbox',cb),hitu=hitAbove('wb',wb),hitn=stack();
 document.getElementById('probe').textContent=
  'MODE: '+(s?'ON (#zr-density injected)':'OFF (no #zr-density)')+'\n'+
  'text line: '+line.toFixed(1)+' | em box: '+em.toFixed(1)+' | input font: '+font+' | hit zones: '+n+'\n'+
  'icon btn: '+sb.width.toFixed(1)+'x'+sb.height.toFixed(1)+' | custom checkbox: '+cb.width.toFixed(1)+'x'+cb.height.toFixed(1)+' | wide btn: '+wb.width.toFixed(1)+'x'+wb.height.toFixed(1)+'\n'+
  'hit above checkbox: '+hitc+' | above wide btn: '+hitu+' | stack kept: '+hitn+'\n'+
  'grid icon: '+tb.width.toFixed(1)+'x'+tb.height.toFixed(1)+' | grid text btn: '+tb8.toFixed(1)+' | spacing: '+sp.toFixed(2)+'\n'+
  'wrapped icon: '+tbw.width.toFixed(1)+'x'+tbw.height.toFixed(1)+' | fixed wrapper: '+tbf.toFixed(1)+' (zoom '+tbfz+')\n'+
  'badge pseudo: '+bad+' | badge dot kept: '+dot;
 // Сырые данные движка для разбора: что getBoundingClientRect говорит об увеличенной кнопке.
 var rs=el('sb').getBoundingClientRect(),rr=el('sb').parentElement.getBoundingClientRect(),rm=el('sbm').getBoundingClientRect();
 var box=function(r){return [r.left,r.top,r.width,r.height].map(r1)};
 var st=window.__zrComfort;
 var raw=JSON.stringify({ua:navigator.userAgent,dpr:window.devicePixelRatio,sbRep:box(rs),sbVis:[sb.left,sb.top,sb.width,sb.height].map(r1),
  row:box(rr),mark:[rm.left,rm.top,rm.height].map(r1),style:el('sb').getAttribute('style')||'',zoom:getComputedStyle(el('sb')).zoom,
  flag:el('sb').__zr||'',legacyPos:st?st.legacyPos:null,touched:st?st.touched.length:-1});
 fetch('/report?mode='+(s?1:0)+'&font='+font+'&line='+line.toFixed(2)+'&em='+em.toFixed(1)+
  '&sb='+sb.width.toFixed(1)+'&sbh='+sb.height.toFixed(1)+'&cbox='+cb.width.toFixed(1)+'&cboxh='+cb.height.toFixed(1)+
  '&wbh='+wb.height.toFixed(1)+'&hitc='+hitc+'&hitu='+hitu+'&hitn='+hitn+'&badge='+bad+'&dot='+dot+'&n='+n+
  '&tb='+tb.width.toFixed(1)+'&tbh='+tb.height.toFixed(1)+'&tb8='+tb8.toFixed(1)+'&sp='+sp.toFixed(2)+
  '&tbw='+tbw.width.toFixed(1)+'&tbwh='+tbw.height.toFixed(1)+'&tbf='+tbf.toFixed(1)+'&tbfz='+tbfz+
  '&raw='+encodeURIComponent(raw)).catch(function(){});
}
setInterval(probe,300);probe();
</script></body></html>''';

/// Отдаёт тестовую страницу и запоминает последний отчёт «зонда» (замеры страницы).
class _TestServer {
  _TestServer(this._server);

  final HttpServer _server;
  Map<String, String> report = const {};

  static Future<_TestServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8765);
    late final _TestServer result;
    server.listen((request) async {
      final res = request.response;
      if (request.uri.path == '/report') {
        result.report = request.uri.queryParameters;
        res.statusCode = 204;
        await res.close();
        return;
      }
      res.headers.contentType = ContentType.html;
      res.write(_testPage);
      await res.close();
    });
    return result = _TestServer(server);
  }

  void close() => _server.close(force: true);
}

double _num(Map<String, String> r, String key) => double.parse(
  (r[key] ?? '').replaceAll(RegExp(r'[a-z%]'), ''),
);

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

  testWidgets('overview, navigation and finger-friendly toggle', (tester) async {
    // Режим по умолчанию включён; тест начинает с выключенного и включает в настройках.
    SharedPreferences.setMockInitialValues({WebDensity.prefKey: false});
    final server = await _TestServer.start();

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

    /// Ждёт отчёт «зонда» с нужным состоянием режима и печатает его в лог прогона.
    Future<Map<String, String>> awaitReport(String mode) async {
      for (var i = 0; i < 40 && server.report['mode'] != mode; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      final r = server.report;
      debugPrint(
        'ZRPROBE ${r.entries.where((e) => e.key != 'raw').map((e) => '${e.key}=${e.value}').join(' ')}',
      );
      // Сырые данные движка: по ним видно, как WebView сообщает размеры увеличенных элементов.
      debugPrint('ZRRAW ${r['raw']}');
      expect(r['mode'], mode);
      return r;
    }

    final overviewButton = find.byTooltip('Sessions overview').hitTestable();
    expect(overviewButton, findsOneWidget);
    await step('session view SmartHome-PC, finger-friendly OFF', seconds: 10);

    // Режим выключен: страница как есть, зон нажатия нет.
    final off = await awaitReport('0');
    expect(_num(off, 'sb'), closeTo(24, 0.3));
    expect(_num(off, 'sbh'), closeTo(24, 0.3));
    expect(_num(off, 'cbox'), closeTo(16, 0.3));
    expect(_num(off, 'cboxh'), closeTo(16, 0.3));
    expect(off['hitc'], '0');
    expect(off['hitu'], '0');
    expect(off['hitn'], '1');
    expect(off['n'], '0');
    // Кнопки на шаге сетки — как на странице ZCode (size-7, h-8).
    expect(_num(off, 'tb'), closeTo(28, 0.3));
    expect(_num(off, 'tbh'), closeTo(28, 0.3));
    expect(_num(off, 'tb8'), closeTo(32, 0.3));
    expect(_num(off, 'sp'), closeTo(4, 0.1));
    expect(_num(off, 'tbw'), closeTo(28, 0.3)); // иконка в обёртке с обрезкой
    expect(_num(off, 'tbwh'), closeTo(28, 0.3));
    expect(_num(off, 'tbf'), closeTo(28, 0.3)); // иконка в обёртке, размерной по сетке
    expect(_num(off, 'tbfz'), 1);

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
    const modeTitle = 'Finger-friendly session page';
    await tester.ensureVisible(find.text(modeTitle));
    await hold(2);
    await step('settings, finger-friendly switch OFF');

    final tile = find.ancestor(
      of: find.text(modeTitle),
      matching: find.byType(SwitchListTile),
    );
    expect(tile, findsOneWidget);
    await tester.tap(find.descendant(of: tile, matching: find.byType(Switch)));
    await hold(2);
    expect(container.read(webDensityProvider), isTrue);
    await step('settings, finger-friendly switch ON', seconds: 4);

    // «Диагностика страницы сессии» (форк SZ00): отчёт снимается с уже открытой страницы.
    const diagTitle = 'Page diagnostics';
    await tester.ensureVisible(find.text(diagTitle));
    await hold(2);
    await tester.tap(find.text(diagTitle));
    await hold(3);
    expect(
      find.textContaining('Шаг сетки: 5 px (в странице 4 px, масштаб 1.25)'),
      findsOneWidget,
    );
    await step('page diagnostics report', seconds: 4);
    await tester.tap(find.text('Got it'));
    await hold(2);
    expect(find.text(diagTitle), findsOneWidget);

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
    await step('session view SmartHome-PC, finger-friendly ON', seconds: 10);

    // Режим включён: текст крупнее, иконки выросли пропорционально, зона нажатия шире элемента.
    // Размеры увеличенных элементов — по их соседям: старый WebView отдаёт их делёнными на zoom.
    final on = await awaitReport('1');
    expect(_num(on, 'line'), greaterThan(_num(off, 'line') * 1.08)); // масштаб текста 112 %
    expect(_num(on, 'font'), greaterThanOrEqualTo(16)); // полю ввода — не меньше 16 px, чтобы Android не приближал поле
    expect(_num(on, 'sb'), closeTo(36, 1)); // 24 → 36
    expect(_num(on, 'sbh'), closeTo(36, 1));
    expect(_num(on, 'cbox'), closeTo(24, 1)); // 16 → 24
    expect(_num(on, 'cboxh'), closeTo(_num(on, 'cbox'), 1)); // квадрат остался квадратом: не растянут
    expect(_num(on, 'wbh'), closeTo(26, 1.5)); // текстовая кнопка с px-размерами не растянута
    // Шаг сетки ×1.25 (масштаб текста на эти размеры не действует): 28 → 35, 32 → 40;
    // иконку-кнопку дальше доводит до 44 px видимое увеличение.
    expect(_num(on, 'sp'), closeTo(5, 0.15));
    expect(_num(on, 'tb8'), closeTo(40, 1));
    expect(_num(on, 'tb'), closeTo(44, 1.5));
    expect(_num(on, 'tbh'), closeTo(44, 1.5));
    // Обёртка с обрезкой, размерная по содержимому, растёт вместе с кнопкой; обёртка, размерную
    // по сетке, кнопка не обрезает — остаётся 35 px, как и сама обёртка.
    expect(_num(on, 'tbw'), closeTo(44, 1.5));
    expect(_num(on, 'tbwh'), closeTo(44, 1.5));
    expect(_num(on, 'tbf'), closeTo(35, 1));
    expect(_num(on, 'tbfz'), 1);
    expect(on['hitc'], '1');
    expect(on['hitu'], '1');
    expect(on['hitn'], '1'); // соседние пункты списка не залезают друг на друга
    expect(on['badge'], 'before'); // занятый страницей ::after не тронут
    expect(on['dot'], '1');
    expect(int.parse(on['n'] ?? '0'), greaterThanOrEqualTo(4));

    // Особенность авторского кода: при разборе всего дерева dispose() экрана сессии меняет
    // провайдеры и уведомляет уже демонтируемые элементы (assert только в debug-сборке).
    // Демонтируем приложение внутри теста и поглощаем это ожидаемое исключение.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    tester.takeException();

    server.close();
  });
}
