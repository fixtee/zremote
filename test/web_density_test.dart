import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zremote/services/web_density.dart';

// Форк SZ00: режим «крупные элементы» страницы сессии и его диагностика.
void main() {
  group('WebDensity.script (форк SZ00)', () {
    test('включение масштабирует шаг сетки --spacing и поднимает цель иконок до 44', () {
      final on = WebDensity.script(true);
      // Шаг сетки (Tailwind): от него страница задаёт кнопки, масштаб текста на него не действует.
      expect(on, contains("getPropertyValue('--spacing')"));
      expect(on, contains('SCALE = ${WebDensity.spacingScaleOn};'));
      expect(on, contains("' * ' + SCALE + ')'"));
      expect(on, contains('VIS = 44'));
      // Значение берётся у самой страницы, а не предполагается: страница без --spacing не трогается.
      expect(on, contains("__zrSpacingBase = "));
    });

    test('выключение снимает шаг сетки, как и остальное', () {
      final off = WebDensity.script(false);
      expect(off, contains("removeProperty('--spacing')"));
      expect(off, isNot(contains("--spacing', 'calc(")));
    });

    test('скрипты не содержат незакрытых вставок Dart: это сырой JS для WebView', () {
      expect(WebDensity.script(true), isNot(contains('\${')));
      expect(WebDensity.diagScript(), isNot(contains('\${')));
      expect(WebDensity.diagScript().trimRight().endsWith('})();'), isTrue);
    });

    test('масштаб текста: 112 % включён, 100 % выключен', () {
      expect(WebDensity.textZoomFor(true), 112);
      expect(WebDensity.textZoomFor(false), 100);
    });
  });

  group('WebDensity.formatReport (форк SZ00)', () {
    test('JSON зонда → короткий русский отчёт с устройством', () {
      final raw = jsonEncode({
        'vw': 393,
        'vh': 800,
        'font': 17.92,
        'spacingNow': 5.0,
        'spacingBase': 4.0,
        'mode': {'legacy': 0, 'touched': 12, 'zoomed': 3, 'zones': 9},
        'counts': {'lt24': 1, 'b24': 4, 'b32': 5, 'b44': 20},
        'small': ['button | Copy | 44x44 | done | zoom 1.26 | inline-flex'],
      });
      final r = WebDensity.formatReport(raw, device: 'SmartHome-PC');
      expect(r, contains('Устройство: SmartHome-PC'));
      expect(r, contains('Экран: 393x800, шрифт body: 17.92 px'));
      expect(r, contains('Шаг сетки: 5.0 px (в странице 4.0 px, масштаб 1.25)'));
      expect(r, contains('увеличено 3, зон нажатия 9'));
      expect(r, contains('старый движок: нет'));
      expect(r, contains('<24 px: 1 · 24–31: 4 · 32–43: 5 · 44+: 20'));
      expect(r, contains('  button | Copy | 44x44 | done | zoom 1.26 | inline-flex'));
    });

    test('режим выключен и страница без --spacing читаются однозначно', () {
      final off = WebDensity.formatReport(
        jsonEncode({
          'vw': 360,
          'vh': 700,
          'font': 16.0,
          'spacingNow': 16.0,
          'spacingBase': null,
          'mode': null,
          'counts': {'lt24': 0, 'b24': 0, 'b32': 0, 'b44': 3},
          'small': <String>[],
        }),
      );
      expect(off, contains('без включённого режима'));
      expect(off, contains('Режим: выключен'));
      expect(off, isNot(contains('Мельче 44 px')));

      final noGrid = WebDensity.formatReport(
        jsonEncode({
          'vw': 360,
          'vh': 700,
          'font': 16.0,
          'spacingNow': 16.0,
          'spacingBase': 0,
          'mode': {'legacy': 1, 'touched': 0, 'zoomed': 0, 'zones': 0},
          'counts': {'lt24': 0, 'b24': 0, 'b32': 0, 'b44': 3},
          'small': <String>[],
        }),
      );
      expect(noGrid, contains('страница без --spacing'));
      expect(noGrid, contains('старый движок: да'));
    });

    test('не JSON возвращается как есть; ошибка замера — одной строкой', () {
      expect(WebDensity.formatReport('undefined'), 'undefined');
      final err = WebDensity.formatReport('{"err":"boom"}');
      expect(err, 'Ошибка замера: boom');
    });
  });
}
