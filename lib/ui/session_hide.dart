import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/device.dart';
import '../services/event_observer.dart';
import '../state/session_index.dart';

/// Долгое нажатие на сессию → «Скрыть» (форк SZ00): запись остаётся в приложении,
/// но не показывается в списках телефона. Для сессий, которых в приложении уже нет.
Future<void> confirmHideSession(
  BuildContext context,
  WidgetRef ref, {
  required RemoteDevice device,
  required SessionState session,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final title = (session.title == null || session.title!.isEmpty)
      ? session.sessionId
      : session.title!;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.sessionHideTitle),
      content: Text(l10n.sessionHideMessage(title)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l10n.sessionHideAction),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await ref.read(hiddenSessionsProvider.notifier).hide(device.id, session.sessionId);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(l10n.sessionHiddenToast),
      action: SnackBarAction(
        label: l10n.sessionHideUndo,
        onPressed: () => ref
            .read(hiddenSessionsProvider.notifier)
            .unhide(device.id, session.sessionId),
      ),
    ),
  );
}
