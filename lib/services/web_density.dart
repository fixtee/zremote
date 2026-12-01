import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mobile-density CSS для веб-страницы сессии (форк SZ00, 01.12.2026).
/// Универсальные правила без привязки к конкретным селекторам ZCode:
/// чуть крупнее шрифты ввода и тонкие скроллбары. Отключается в настройках.
abstract final class WebDensity {
  static const prefKey = 'web-density';

  static const css = '''
#zr-density { display: none; }
textarea, input[type="text"], input[type="search"], input:not([type]) {
  font-size: 16px !important;
}
button, [role="button"] {
  min-height: 40px;
}
* { scrollbar-width: thin; scrollbar-color: rgba(128,128,128,.5) transparent; }
::selection { background: rgba(120,160,255,.35); }
''';

  /// AT_DOCUMENT_END скрипт: ставит/убирает <style id="zr-density">.
  static String script(bool on) {
    final cssText = jsonEscape(css);
    return on
        ? "(function(){try{var s=document.getElementById('zr-density');"
              "if(!s){s=document.createElement('style');s.id='zr-density';"
              "document.head.appendChild(s);}s.textContent='$cssText';}catch(e){}})();"
        : "(function(){try{var s=document.getElementById('zr-density');"
              "if(s)s.remove();}catch(e){}})();";
  }

  static String jsonEscape(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll('\n', r'\n');
}

class WebDensityNotifier extends Notifier<bool> {
  @override
  bool build() {
    _load();
    return false;
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    state = sp.getBool(WebDensity.prefKey) ?? false;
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
