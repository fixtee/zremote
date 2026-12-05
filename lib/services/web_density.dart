import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Режим «крупные элементы» для веб-страницы сессии (форк SZ00).
/// По слову Юры (04.12.2026): не компактнее, а крупнее под нажатие пальцем,
/// текст — чуть больше. Четыре средства, все без привязки к селекторам ZCode:
///  1. масштаб текста WebView — native text zoom: крупнее весь текст;
///  2. шаг сетки страницы (Tailwind `--spacing`): от него страница задаёт кнопки, поля
///     и отступы (`size-7` = `calc(var(--spacing) * 7)`), масштаб текста на них не действует —
///     без этого текст растёт, а кнопки нет (Юра, 05.12.2026);
///  3. видимое увеличение маленьких кнопок-иконок без текста — пропорционально (CSS zoom),
///     поэтому без растяжения, которое дала первой сборке `min-height: 40px`;
///  4. невидимая зона нажатия до 44 px через свободный псевдоэлемент.
/// Отключается в настройках.
abstract final class WebDensity {
  /// Ключ новый: у прежнего «compact» хранилось «выкл», а этот режим нужен включённым.
  static const prefKey = 'web-finger-friendly';

  /// Масштаб текста страницы сессии, % (100 — как есть).
  static const textZoomOn = 112;
  static const textZoomOff = 100;

  static int textZoomFor(bool on) => on ? textZoomOn : textZoomOff;

  /// Во сколько раз увеличить шаг сетки страницы: кнопки 32 px → 40, 28 → 35, 24 → 30.
  /// Умеренный, чтобы страница не разъезжалась на узком экране; иконки-кнопки дальше
  /// доводит до 44 px средство 3.
  static const spacingScaleOn = 1.25;

  static const css = '''
#zr-density { display: none; }
textarea, input[type="text"], input[type="search"], input:not([type]) {
  font-size: 16px !important;
}
* { scrollbar-width: thin; scrollbar-color: rgba(128,128,128,.5) transparent; }
::selection { background: rgba(120,160,255,.35); }
[data-zr-hit="after"]::after, [data-zr-hit="before"]::before {
  content: ""; position: absolute;
  left: var(--zr-l, 0px); top: var(--zr-t, 0px);
  width: var(--zr-w, 100%); height: var(--zr-h, 100%);
  margin: 0; padding: 0; border: 0; background: none; box-shadow: none;
  opacity: 1; visibility: visible; transform: none; pointer-events: auto;
  border-radius: 0; z-index: auto;
}
''';

  /// Включение (AT_DOCUMENT_END или evaluateJavascript): ставит <style id="zr-density">,
  /// обходит интерактивные элементы и следит за новыми. Повторный вызов ничего не дублирует.
  static const _jsOnA = r'''
(function () {
  'use strict';
  var W = window;
  var MIN = 44, VIS = 44, SMALL = 28, CTRL = 24, MAXK = 1.5, SCALE = 1.25;
  var SEL = 'button,[role="button"],[role="menuitem"],[role="menuitemcheckbox"],[role="menuitemradio"],[role="option"],[role="tab"],[role="switch"],[role="checkbox"],[role="radio"],a[href],summary,label,input[type="checkbox"],input[type="radio"]';
  try {
    var st0 = document.getElementById('zr-density');
    if (!st0) { st0 = document.createElement('style'); st0.id = 'zr-density'; (document.head || document.documentElement).appendChild(st0); }
    st0.textContent = "''';

  static const _jsOnB = r'''";
  } catch (e) { return; }
  if (W.__zrComfort && W.__zrComfort.on) return;
  var st = W.__zrComfort = { on: true, touched: [], observer: null, timer: 0, rtimer: 0, legacyPos: false };

  // Как движок сообщает размеры элемента с zoom. Современный (Chromium 128+) — видимые;
  // старый (WebView 113 в эмуляторе) делит и размеры, и координаты на zoom.
  // Калибровочный элемент — внутри неподвижной рамки: его позицию задаёт рамка, а не его собственный zoom.
  function calibrate() {
    try {
      var host = document.body; if (!host) return;
      var w = document.createElement('div');
      w.style.cssText = 'position:fixed;left:240px;top:160px;width:100px;height:60px;visibility:hidden;pointer-events:none';
      var d = document.createElement('div');
      d.style.cssText = 'width:50px;height:30px';
      w.appendChild(d); host.appendChild(w);
      var q0 = d.getBoundingClientRect();
      d.style.zoom = '2';
      var q1 = d.getBoundingClientRect();
      w.remove();
      if (q0.width < 1 || Math.abs(q0.left - 240) > 2) return;
      st.legacyPos = Math.abs(q1.width - q0.width) < 1 && Math.abs(q1.left * 2 - q0.left) < 2;
    } catch (e) {}
  }
  calibrate();

  // Шаг сетки страницы (у Tailwind — --spacing). Страница ZCode задаёт им кнопки и поля
  // (size-7 = calc(var(--spacing) * 7)), а масштаб текста на эти длины не действует.
  // Увеличиваем шаг на корне: пропорционально растут кнопки, поля и отступы — без перекоса
  // отдельных элементов. Не число (страница без сетки) — запоминаем «-» и больше не трогаем.
  function scaleSpacing() {
    try {
      var de = document.documentElement, v;
      if (!de.__zrSpacingBase) {
        v = getComputedStyle(de).getPropertyValue('--spacing').trim();
        de.__zrSpacingBase = /^[.\d]/.test(v) ? v : '-';
      }
      if (de.__zrSpacingBase !== '-') de.style.setProperty('--spacing', 'calc(' + de.__zrSpacingBase + ' * ' + SCALE + ')');
    } catch (e) {}
  }
  scaleSpacing();

  // Видимый прямоугольник увеличенного элемента в экранных координатах.
  function zoomedRect(el, r, k) {
    var q = el.getBoundingClientRect(), w = r.width * k, h = r.height * k;
    if (Math.abs(q.width - w) <= 1 && Math.abs(q.height - h) <= 1) return q;
    var m = st.legacyPos ? k : 1;
    return { left: q.left * m, top: q.top * m, right: q.right * m, bottom: q.bottom * m, width: w, height: h };
  }

  // Какой псевдоэлемент страница не занимает (content: none).
  function freePseudo(el) {
    try {
      var a = getComputedStyle(el, '::after').content;
      if (a === 'none' || a === 'normal') return 'after';
      var b = getComputedStyle(el, '::before').content;
      if (b === 'none' || b === 'normal') return 'before';
    } catch (e) {}
    return '';
  }

  // Виден ли текст внутри элемента и сколько его (svg-иконки текстом не считаются).
  function textInfo(el) {
    var vis = false, len = 0, n, rs, i, rg, t;
    try {
      var tw = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
      while ((n = tw.nextNode())) {
        t = n.nodeValue.trim(); if (!t) continue;
        len += t.length;
        if (!vis) {
          rg = document.createRange(); rg.selectNodeContents(n); rs = rg.getClientRects();
          for (i = 0; i < rs.length; i++) if (rs[i].width > 6 && rs[i].height > 6) { vis = true; break; }
        }
      }
    } catch (e) { return { visible: true, len: 99 }; }
    return { visible: vis, len: len };
  }

  // Родитель с обрезкой (overflow: hidden/clip) — таких обёрток у кнопок страницы ZCode большинство.
  // Пробуем увеличить и смотрим по факту, вписался ли элемент: рамка, подстроенная под содержимое,
  // растёт вместе с ним, рамка с заданным размером — нет (тогда растём только в свободное место,
  // иначе элемент обрежется). По вычисленному стилю родителя этого не узнать: браузер отдаёт
  // фактический размер вместо auto у flex- и grid-элементов. Возвращает применённый k и ставит zoom.
  function fitParent(el, r, k) {
    var p = el.parentElement, pcs, ox, oy, pr, q, fit = true, lim = k;
    if (!p) return k;
    try { pcs = getComputedStyle(p); } catch (e) { return k; }
    ox = /hidden|clip/.test(pcs.overflowX); oy = /hidden|clip/.test(pcs.overflowY);
    if (!ox && !oy) return k;
    el.__zrSave = { position: el.style.position, zoom: el.style.zoom };
    el.style.zoom = String(k);
    pr = p.getBoundingClientRect(); q = zoomedRect(el, r, k);
    // Свободное место внутри рамки: уже меньше элемента — значит 1 (не увеличивать).
    function room(cur, base, a, b, c, d) {
      var inner = cur - (parseFloat(pcs[a]) || 0) - (parseFloat(pcs[b]) || 0) - (parseFloat(pcs[c]) || 0) - (parseFloat(pcs[d]) || 0);
      return inner >= base ? inner / base : 1;
    }
    if (oy && (q.top < pr.top - 1 || q.bottom > pr.bottom + 1)) {
      fit = false; lim = Math.min(lim, room(pr.height, r.height, 'paddingTop', 'paddingBottom', 'borderTopWidth', 'borderBottomWidth'));
    }
    if (ox && (q.left < pr.left - 1 || q.right > pr.right + 1)) {
      fit = false; lim = Math.min(lim, room(pr.width, r.width, 'paddingLeft', 'paddingRight', 'borderLeftWidth', 'borderRightWidth'));
    }
    // Не вписался: либо столько, сколько есть места, либо ничего (исходный zoom элемента).
    if (!fit) { k = lim; el.style.zoom = k > 1 ? String(k) : el.__zrSave.zoom; }
    return k;
  }

  // Расстояния до ближайшего соседнего интерактивного элемента по четырём сторонам
  // (Infinity — мешать некому). Зона нажатия растёт не дальше середины просвета,
  // чтобы в плотных рядах и списках кнопки не отнимали край друг у друга.
  function neighbourGaps(el, r2, near) {
    var t = Infinity, b = Infinity, l = Infinity, rt = Infinity, i, o, q, hor, ver;
    for (i = 0; i < near.length; i++) {
      o = near[i]; if (o === el || o.contains(el) || el.contains(o)) continue;
      q = o.__zrRect || o.getBoundingClientRect(); if (q.width < 2 || q.height < 2) continue;
      hor = Math.min(r2.right, q.right) - Math.max(r2.left, q.left);
      ver = Math.min(r2.bottom, q.bottom) - Math.max(r2.top, q.top);
      if (hor > 2) {
        if (q.bottom <= r2.top + 1) t = Math.min(t, r2.top - q.bottom);
        if (q.top >= r2.bottom - 1) b = Math.min(b, q.top - r2.bottom);
      }
      if (ver > 2) {
        if (q.right <= r2.left + 1) l = Math.min(l, r2.left - q.right);
        if (q.left >= r2.right - 1) rt = Math.min(rt, q.left - r2.right);
      }
    }
    return { top: t, bottom: b, left: l, right: rt };
  }

  function keep(el) { if (st.touched.indexOf(el) < 0) st.touched.push(el); }

  function restore(el) {
    try {
      var sv = el.__zrSave;
      if (sv) { el.style.position = sv.position; el.style.zoom = sv.zoom; }
      el.style.removeProperty('--zr-l'); el.style.removeProperty('--zr-t');
      el.style.removeProperty('--zr-w'); el.style.removeProperty('--zr-h');
      el.removeAttribute('data-zr-hit');
      try { delete el.__zrSave; delete el.__zrRect; delete el.__zr; } catch (e) {}
    } catch (e2) {}
  }
  st.restore = restore;

  function process(el, list) {
    var cs = getComputedStyle(el);
    if (cs.display === 'inline' || cs.display === 'contents') { el.__zr = 'skip'; return; }
    if (cs.display === 'none' || cs.visibility === 'hidden') return; // ещё не показан: проверим в следующий обход
    if (parseFloat(cs.opacity) < 0.05 || cs.pointerEvents === 'none') return;
    if (el.disabled) { el.__zr = 'skip'; return; }
    // Внутри уже увеличенного элемента всё выросло вместе с ним.
    for (var a = el.parentElement; a; a = a.parentElement) if (a.__zrRect) { el.__zr = 'skip'; return; }
    var r = el.getBoundingClientRect();
    if (r.width < 2 || r.height < 2) return;
    if (r.width >= MIN && r.height >= MIN) { el.__zr = 'big'; return; }
    var tag = el.tagName, ti = textInfo(el), k = 1;
    var mn = Math.min(r.width, r.height), mx = Math.max(r.width, r.height);
    // Видимо увеличиваем только то, что уже мало и не несёт текста (иконки, чекбоксы).
    // Чекбоксы, радиокнопки и переключатели — не кнопки: им хватает 24 px, остальное даст зона нажатия.
    var role = el.getAttribute('role') || '';
    var ctl = /checkbox|radio|switch/.test(role) || (tag === 'INPUT' && /checkbox|radio/.test(el.type));
    if ((!ti.visible || ti.len <= 2) && mx <= 55 && mn < VIS) {
      var target = ctl ? CTRL : ((mx / mn <= 1.6) ? VIS : SMALL);
      if (mn < target) k = Math.min(MAXK, target / mn);
      if (k > 1.05) k = fitParent(el, r, k); // применяет zoom сам, если родитель обрезает
      if (k < 1.08) k = 1;
    }
    if (k > 1) {
      if (!el.__zrSave) el.__zrSave = { position: el.style.position, zoom: el.style.zoom };
      el.style.zoom = String(k);
      el.__zrRect = zoomedRect(el, r, k);
      keep(el);
    }
    el.__zr = 'done';
    if (tag === 'INPUT') return; // у input нет псевдоэлементов — только видимая часть
    var r2 = k > 1 ? el.__zrRect : r;
    var dx = (MIN - r2.width) / 2, dy = (MIN - r2.height) / 2;
    if (dx < 1 && dy < 1) return;
    // Соседи — интерактивные элементы рядом (грубый отбор по прямоугольнику, потом точные размеры).
    var near = [], j, q;
    for (j = 0; j < list.length; j++) {
      q = list[j].__zrRect || list[j].getBoundingClientRect();
      if (q.width >= 2 && q.height >= 2 && q.left < r2.right + MIN + 20 && q.right > r2.left - MIN - 20 &&
          q.top < r2.bottom + MIN + 20 && q.bottom > r2.top - MIN - 20) near.push(list[j]);
    }
    var g = neighbourGaps(el, r2, near);
    // Не отрицательные: у широких элементов зона не уже самого элемента.
    var xl = Math.max(0, Math.min(dx, g.left / 2)), xr = Math.max(0, Math.min(dx, g.right / 2));
    var yt = Math.max(0, Math.min(dy, g.top / 2)), yb = Math.max(0, Math.min(dy, g.bottom / 2));
    if (xl + xr < 1 && yt + yb < 1) return;
    var ps = freePseudo(el); if (!ps) return;
    if ((k > 1 ? getComputedStyle(el).position : cs.position) === 'static') {
      if (!el.__zrSave) el.__zrSave = { position: el.style.position, zoom: el.style.zoom };
      el.style.position = 'relative';
    }
    // Внутри увеличенного элемента размеры задаются в его собственных px: пересчёт из экранных.
    var s = (k > 1 && r.width > 0) ? r2.width / r.width : 1;
    if (!(s >= 0.5 && s <= 3)) s = k;
    el.setAttribute('data-zr-hit', ps);
    el.style.setProperty('--zr-l', (-xl / s).toFixed(1) + 'px');
    el.style.setProperty('--zr-t', (-yt / s).toFixed(1) + 'px');
    el.style.setProperty('--zr-w', ((r2.width + xl + xr) / s).toFixed(1) + 'px');
    el.style.setProperty('--zr-h', ((r2.height + yt + yb) / s).toFixed(1) + 'px');
    keep(el);
  }

  function scan() {
    st.timer = 0;
    // Страница могла переписать style у <html> (смена темы): возвращаем шаг сетки.
    scaleSpacing();
    for (var d = st.touched.length - 1; d >= 0; d--) if (!st.touched[d].isConnected) st.touched.splice(d, 1);
    var list; try { list = document.querySelectorAll(SEL); } catch (e) { return; }
    // За один проход — не больше 60 элементов: длинную страницу обходим мелкими шагами без рывков.
    var budget = 60;
    for (var i = 0; i < list.length; i++) {
      var el = list[i]; if (el.__zr) continue;
      try { process(el, list); } catch (e2) { el.__zr = 'skip'; }
      if (--budget <= 0) { schedule(16); return; }
    }
  }
  function schedule(ms) { if (!st.timer) st.timer = W.setTimeout(scan, ms); }

  // Размеры изменились (масштаб текста, поворот, клавиатура): вернуть как было и пройти заново.
  function resetAll() {
    for (var i = 0; i < st.touched.length; i++) restore(st.touched[i]);
    st.touched.length = 0;
    var all = document.querySelectorAll(SEL);
    for (var j = 0; j < all.length; j++) { try { delete all[j].__zr; } catch (e) {} }
    scan();
  }
  st.reset = resetAll;
  st.onResize = function () {
    if (st.rtimer) clearTimeout(st.rtimer);
    st.rtimer = W.setTimeout(function () { st.rtimer = 0; resetAll(); }, 300);
  };
  W.addEventListener('resize', st.onResize, true);

  try {
    st.observer = new MutationObserver(function () { schedule(150); });
    st.observer.observe(document.documentElement, { childList: true, subtree: true });
  } catch (e) {}

  scan();
  // Масштаб текста применяется со стороны WebView не мгновенно: перемеряем, когда он встал.
  [400, 1500, 4000].forEach(function (ms) {
    W.setTimeout(function () { if (W.__zrComfort === st) resetAll(); }, ms);
  });
})();
''';

  /// Выключение: снимает всё, что поставил скрипт включения, и убирает <style>.
  static const _jsOff = r'''
(function () {
  'use strict';
  var W = window, st = W.__zrComfort, i;
  try {
    if (st) {
      try { if (st.observer) st.observer.disconnect(); } catch (e) {}
      try { if (st.timer) clearTimeout(st.timer); } catch (e) {}
      try { if (st.rtimer) clearTimeout(st.rtimer); } catch (e) {}
      try { W.removeEventListener('resize', st.onResize, true); } catch (e) {}
      for (i = 0; i < st.touched.length; i++) st.restore(st.touched[i]);
      var rest = document.querySelectorAll('[data-zr-hit]');
      for (i = 0; i < rest.length; i++) st.restore(rest[i]);
    }
    var all = document.querySelectorAll('button,[role],a[href],summary,label');
    for (i = 0; i < all.length; i++) { try { delete all[i].__zr; } catch (e) {} }
    W.__zrComfort = null;
    var s = document.getElementById('zr-density'); if (s) s.remove();
  } catch (e2) {}
  try {
    var de = document.documentElement;
    de.style.removeProperty('--spacing');
    delete de.__zrSpacingBase;
  } catch (e3) {}
})();
''';

  static String script(bool on) =>
      on ? _jsOnA + jsonEscape(css) + _jsOnB : _jsOff;

  static String jsonEscape(String s) => s
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n');

  /// Замер открытой страницы сессии: что применено и каких размеров интерактивные элементы.
  /// Возвращает JSON-строку для [formatReport]; содержимое страницы не читает — только теги,
  /// роли, подписи aria-label (до 24 знаков) и размеры.
  static const _jsDiag = r'''
(function () {
  'use strict';
  var SEL = 'button,[role="button"],[role="menuitem"],[role="menuitemcheckbox"],[role="menuitemradio"],[role="option"],[role="tab"],[role="switch"],[role="checkbox"],[role="radio"],a[href],summary,label,input[type="checkbox"],input[type="radio"]';
  var out = {}, st = window.__zrComfort, cs, i, el, r;
  function px(v) {
    var d = document.createElement('div'), w;
    d.style.cssText = 'position:fixed;left:-99px;top:-99px;visibility:hidden;width:' + v;
    (document.body || document.documentElement).appendChild(d);
    w = d.getBoundingClientRect().width; d.remove();
    return Math.round(w * 100) / 100;
  }
  try {
    var de = document.documentElement;
    out.vw = de.clientWidth; out.vh = de.clientHeight;
    out.font = Math.round((parseFloat(getComputedStyle(document.body).fontSize) || 0) * 100) / 100;
    out.spacingNow = px('var(--spacing)');
    var base = de.__zrSpacingBase;
    out.spacingBase = base && base !== '-' ? px(base) : (base === '-' ? 0 : null);
    out.mode = st ? { legacy: st.legacyPos ? 1 : 0, touched: st.touched.length, zoomed: 0, zones: 0 } : null;
    var counts = { lt24: 0, b24: 0, b32: 0, b44: 0 }, small = [];
    var list = document.querySelectorAll(SEL);
    for (i = 0; i < list.length; i++) {
      el = list[i];
      cs = getComputedStyle(el);
      if (cs.display === 'none' || cs.visibility === 'hidden') continue;
      r = el.getBoundingClientRect(); if (r.width < 2 || r.height < 2) continue;
      var w = r.width, h = r.height, zoomed = !!el.__zrRect, hit = el.hasAttribute('data-zr-hit');
      if (zoomed) { w = el.__zrRect.width; h = el.__zrRect.height; }
      if (out.mode) { if (zoomed) out.mode.zoomed++; if (hit) out.mode.zones++; }
      var mn = Math.min(w, h);
      if (mn < 24) counts.lt24++; else if (mn < 32) counts.b24++; else if (mn < 44) counts.b32++; else counts.b44++;
      if (mn < 44 && small.length < 40) {
        var role = el.getAttribute('role');
        small.push([el.tagName.toLowerCase() + (role ? '[' + role + ']' : ''),
          (el.getAttribute('aria-label') || '').replace(/\s+/g, ' ').slice(0, 24),
          Math.round(w) + 'x' + Math.round(h), el.__zr || '-',
          el.style.zoom ? 'zoom ' + el.style.zoom : '', hit ? 'zone' : '', cs.display].join(' | '));
      }
    }
    out.counts = counts; out.small = small;
  } catch (e) { out.err = String(e); }
  return JSON.stringify(out);
})();
''';

  static String diagScript() => _jsDiag;

  /// Читаемый отчёт из [diagScript] — текст для экрана «Диагностика страницы сессии».
  /// Отчёт читают Юра и SZ00, поэтому он по-русски независимо от языка приложения.
  static String formatReport(String raw, {String? device}) {
    Map<String, dynamic> d;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return raw;
      d = decoded;
    } catch (_) {
      return raw;
    }
    final b = StringBuffer();
    if (device != null) b.writeln('Устройство: $device');
    final err = d['err'];
    if (err is String && err.isNotEmpty) {
      b.writeln('Ошибка замера: $err');
      return b.toString().trimRight();
    }
    b.writeln('Экран: ${d['vw']}x${d['vh']}, шрифт body: ${d['font']} px');
    final base = d['spacingBase'], now = d['spacingNow'];
    if (base is num) {
      b.writeln(
        base == 0
            ? 'Шаг сетки: страница без --spacing (масштаб кнопок не применялся)'
            : 'Шаг сетки: $now px (в странице $base px, масштаб $spacingScaleOn)',
      );
    } else {
      b.writeln('Шаг сетки: $now px (без включённого режима)');
    }
    final m = d['mode'];
    if (m is Map) {
      b.writeln(
        'Режим: вкл, увеличено ${m['zoomed']}, зон нажатия ${m['zones']}, '
        'обработано ${m['touched']}, старый движок: ${m['legacy'] == 1 ? 'да' : 'нет'}',
      );
    } else {
      b.writeln('Режим: выключен');
    }
    final c = d['counts'];
    if (c is Map) {
      b.writeln(
        'Интерактивные элементы: <24 px: ${c['lt24']} · 24–31: ${c['b24']} · '
        '32–43: ${c['b32']} · 44+: ${c['b44']}',
      );
    }
    final small = d['small'];
    if (small is List && small.isNotEmpty) {
      b.writeln('Мельче 44 px:');
      for (final s in small) {
        b.writeln('  ${s is List ? s.join('') : s}');
      }
    }
    return b.toString().trimRight();
  }
}

/// Живые WebView сессий по id машины: «Диагностика страницы» из настроек читает
/// уже открытую страницу, не открывая новую.
abstract final class WebDensityRegistry {
  static final Map<String, InAppWebViewController> _live = {};

  static Iterable<MapEntry<String, InAppWebViewController>> get live =>
      _live.entries;

  static void attach(String deviceId, InAppWebViewController controller) {
    _live[deviceId] = controller;
  }

  static void detach(String deviceId, InAppWebViewController? controller) {
    if (controller == null || _live[deviceId] == controller) {
      _live.remove(deviceId);
    }
  }
}

class WebDensityNotifier extends Notifier<bool> {
  @override
  bool build() {
    _load();
    return true;
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    state = sp.getBool(WebDensity.prefKey) ?? true;
  }

  Future<void> set(bool value) async {
    state = value;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(WebDensity.prefKey, value);
  }
}

final webDensityProvider = NotifierProvider<WebDensityNotifier, bool>(
  WebDensityNotifier.new,
);
