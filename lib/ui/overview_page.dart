import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/device.dart';
import '../models/device_label.dart';
import '../services/event_observer.dart';
import '../state/active_session.dart';
import '../state/session_index.dart';
import '../state/session_jump.dart';
import '../state/session_pool.dart';
import '../theme.dart';
import 'session_panel.dart';

/// Обзор всех машин: устройство → группы по дням → сессии.
/// Тап по сессии переключает вкладку на её машину и открывает её в WebView.
class OverviewPage extends ConsumerStatefulWidget {
  const OverviewPage({super.key});

  @override
  ConsumerState<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends ConsumerState<OverviewPage> {
  /// null = все машины (фильтр-чипы как в Codex-приложении).
  String? _filterDeviceId;

  /// Переход к сессии: запрос машине, затем вкладка этой машины.
  void _openSession(RemoteDevice device, String sessionId) {
    if (!mounted) return;
    ref.read(sessionJumpRequestProvider.notifier).request(device.id, sessionId);
    final index = ref.read(deviceListProvider).indexOf(device);
    if (index >= 0) ref.read(activeTabProvider.notifier).set(index);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final zt = context.zt;
    final devices = ref.watch(deviceListProvider);
    final index = ref.watch(sessionIndexProvider);
    final activeByDevice = ref.watch(activeSessionProvider);
    final now = DateTime.now();
    final selected = _filterDeviceId;
    final shown = (selected == null)
        ? devices
        : devices.where((d) => d.id == selected).toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: BackButton(
          onPressed: () =>
              ref.read(activeTabProvider.notifier).backToDevice(),
        ),
        title: Text(l10n.overviewTitle),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _DeviceChip(
                    label: l10n.overviewFilterAll,
                    selected: selected == null,
                    onTap: () => setState(() => _filterDeviceId = null),
                  ),
                  for (final d in devices)
                    _DeviceChip(
                      label: d.displayName(l10n),
                      selected: selected == d.id,
                      onTap: () => setState(() => _filterDeviceId = d.id),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              children: [
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        l10n.sessionsPanelEmpty,
                        style: TextStyle(fontSize: 13, color: zt.textLo),
                      ),
                    ),
                  )
                else
                  for (final d in shown)
                    _DeviceSection(
                      device: d,
                      sessions: () {
                        final list =
                            index[d.id]?.values.toList() ??
                            <SessionState>[];
                        list.sort(SessionRanking.compareSessions);
                        return list;
                      }(),
                      activeSessionId: activeByDevice[d.id],
                      onSessionTap: (sessionId) => _openSession(d, sessionId),
                      now: now,
                      l10n: l10n,
                      weekStartsMonday: !l10n.localeName.startsWith('zh'),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceChip extends StatelessWidget {
  const _DeviceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final zt = context.zt;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? zt.accentSubtle
              : dark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? zt.accentBorder : zt.hairline,
            width: selected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check, size: 13, color: zt.accent),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                color: selected ? zt.accent : zt.textLo,
              ),
            ),
          ],
        ),
      ),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: row,
    );
  }
}

class _DeviceSection extends StatelessWidget {
  const _DeviceSection({
    required this.device,
    required this.sessions,
    required this.activeSessionId,
    required this.onSessionTap,
    required this.now,
    required this.l10n,
    required this.weekStartsMonday,
  });

  final RemoteDevice device;
  final List<SessionState>? sessions;
  final String? activeSessionId;
  final ValueChanged<String> onSessionTap;
  final DateTime now;
  final AppLocalizations l10n;
  final bool weekStartsMonday;

  @override
  Widget build(BuildContext context) {
    final zt = context.zt;
    final list = sessions ?? const <SessionState>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 14, 2, 2),
          child: Row(
            children: [
              Icon(Icons.computer, size: 16, color: zt.textLo),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  device.displayName(l10n),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: zt.textHi,
                  ),
                ),
              ),
              Text(
                '${list.length}',
                style: zrMono(
                  fontSize: 11,
                  weight: FontWeight.w500,
                  color: zt.textLo,
                ),
              ),
            ],
          ),
        ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 10),
            child: Text(
              l10n.sessionsPanelEmpty,
              style: TextStyle(fontSize: 12.5, color: zt.textLo),
            ),
          )
        else
          for (final group in SessionGrouping.groupByDay(
            list,
            now,
            weekStartsMonday: weekStartsMonday,
          )) ...[
            _GroupHeader(
              label: SessionPanelSheet.groupLabel(l10n, group.key),
              count: group.value.length,
            ),
            for (final s in group.value)
              _OverviewSessionRow(
                session: s,
                active: activeSessionId == s.sessionId,
                onTap: () => onSessionTap(s.sessionId),
                now: now,
              ),
          ],
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final zt = context.zt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: zt.textTertiary,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: zrMono(
                fontSize: 10,
                weight: FontWeight.w400,
                color: zt.textLo,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewSessionRow extends StatelessWidget {
  const _OverviewSessionRow({
    required this.session,
    required this.active,
    required this.onTap,
    required this.now,
  });

  final SessionState session;
  final bool active;
  final VoidCallback onTap;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final s = session;
    final title = (s.title == null || s.title!.isEmpty)
        ? s.sessionId
        : s.title!;
    final pill = SessionPanelSheet.phaseL10n(l10n, s.phase, context.zt);
    final t = RelativeTime.format(s.lastActivityAt, now.millisecondsSinceEpoch);
    final rel = switch (t.kind) {
      'minute' => l10n.sessionTimeMinutes(t.n),
      'hour' => l10n.sessionTimeHours(t.n),
      'day' => l10n.sessionTimeDays(t.n),
      _ => l10n.sessionTimeNow,
    };
    final row = Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      decoration: BoxDecoration(
        color: active ? context.zt.accentSubtle : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: active
            ? Border.all(color: context.zt.accentBorder)
            : Border.all(color: Colors.transparent),
      ),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? context.zt.accent : Colors.transparent,
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: context.zt.accent.withValues(alpha: 0.6),
                        blurRadius: 6,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: active ? context.zt.accent : context.zt.textHi,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (s.phase != null && pill != null) ...[
                      Text(
                        pill.$1,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: pill.$2,
                        ),
                      ),
                      Text(
                        ' · ',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.zt.textLo,
                        ),
                      ),
                    ],
                    if (s.workspace != null) ...[
                      Flexible(
                        child: Text(
                          s.workspace!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.zt.textLo,
                          ),
                        ),
                      ),
                      Text(
                        ' · ',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.zt.textLo,
                        ),
                      ),
                    ],
                    Text(
                      rel,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.zt.textLo,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (s.permissionCount > 0)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: context.zt.danger.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${s.permissionCount}',
                style: zrMono(
                  fontSize: 11,
                  weight: FontWeight.w600,
                  color: context.zt.danger,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
