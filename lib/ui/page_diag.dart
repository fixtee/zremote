import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/device_label.dart';
import '../services/web_density.dart';
import '../state/session_pool.dart';

/// «Диагностика страницы сессии» (форк SZ00): замеряет кнопки на уже открытой странице
/// и показывает отчёт текстом — его копируют и пересылают, если что-то не выросло.
/// Новую страницу не открывает и содержимое сессии не читает.
Future<void> showPageDiagnostics(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context)!;
  final devices = ref.read(deviceListProvider);
  final live = WebDensityRegistry.live.toList();
  if (live.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.pageDiagNoSession)),
    );
    return;
  }
  // Предпочтение — WebView машины, которая открыта сейчас.
  final active = ref.read(activeTabProvider);
  final preferred =
      active >= 0 && active < devices.length ? devices[active].id : null;
  var entry = live.first;
  for (final e in live) {
    if (e.key == preferred) {
      entry = e;
      break;
    }
  }

  String text;
  try {
    final raw = await entry.value.evaluateJavascript(
      source: WebDensity.diagScript(),
    );
    text = raw is String ? raw : l10n.pageDiagFailed;
  } catch (_) {
    text = l10n.pageDiagFailed;
  }
  if (!context.mounted) return;
  for (final d in devices) {
    if (d.id == entry.key) text = WebDensity.formatReport(text, device: d.displayName(l10n));
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.pageDiagTitle),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: SelectableText(text, style: const TextStyle(fontSize: 12)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            Navigator.pop(ctx);
          },
          child: Text(l10n.pageDiagCopy),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.commonGotIt),
        ),
      ],
    ),
  );
}
