import 'package:flutter/material.dart';

import '../core/history_store.dart';
import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';
import '../widgets/kignit_dialogs.dart';
import '../widgets/kignit_header.dart';
import '../widgets/match_result_card.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.strings,
    required this.historyStore,
    required this.onGoToDetector,
    required this.onOpenLanguage,
    this.globeKey,
    this.instrumentSwitch,
    this.clearKey,
    this.firstRowKey,
  });

  final AppStrings strings;
  final HistoryStore historyStore;
  final VoidCallback onGoToDetector;
  final VoidCallback onOpenLanguage;
  final Key? globeKey;
  final Widget? instrumentSwitch;
  final Key? clearKey;
  final Key? firstRowKey;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String? _expandedId;

  String _formatDateGroup(int timestamp) {
    final d = DateTime.fromMillisecondsSinceEpoch(timestamp);
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[d.month - 1]} ${d.day}';
  }

  String _formatTime(int timestamp) {
    final d = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatDuration(double? seconds) {
    if (seconds == null || seconds <= 0) return '—';
    final m = (seconds ~/ 60).toString();
    final s = (seconds % 60).floor().toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _confirmClearAll() async {
    final s = widget.strings;
    final ok = await confirmDelete(
      context,
      strings: s,
      title: s.clearHistoryTitle,
      body: s.clearHistoryBody,
    );
    if (!ok || !mounted) return;
    setState(() => _expandedId = null);
    await widget.historyStore.clearAll();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final entries = widget.historyStore.entries;

    // Group entries by date label while preserving newest-first order
    final grouped = <String, List<HistoryEntry>>{};
    for (final entry in entries) {
      final label = _formatDateGroup(entry.timestamp);
      grouped.putIfAbsent(label, () => []).add(entry);
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.viewPaddingOf(context).top + 20,
        20,
        112 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        KignitHeader(
          eyebrow: s.historyEyebrow,
          titleA: s.historyTitleA,
          titleB: s.historyTitleB,
          lead: s.historyLead,
          isAmharic: s.isAmharic,
          onLanguageTap: widget.onOpenLanguage,
          langSemanticLabel: s.langLabel,
          globeKey: widget.globeKey,
          instrumentSwitch: widget.instrumentSwitch,
        ),
        const SizedBox(height: 22),

        if (entries.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.line, width: 1),
            ),
            child: Column(
              children: [
                Text(
                  s.noHistoryTitle,
                  textAlign: TextAlign.center,
                  style: KignitTheme.display(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.noHistorySub,
                  textAlign: TextAlign.center,
                  style: KignitTheme.mono(
                    fontSize: 12,
                    color: c.mute,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: widget.onGoToDetector,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.acc,
                      foregroundColor: c.onAcc,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      s.goToDetectorBtn,
                      style: KignitTheme.display(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: c.onAcc,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.entryCountLabel(entries.length).toUpperCase(),
                style: KignitTheme.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: c.mute,
                  letterSpacing: s.isAmharic ? 0.5 : 1.47,
                ),
              ),
              SizedBox(
                key: widget.clearKey,
                height: 44,
                child: OutlinedButton(
                  onPressed: _confirmClearAll,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: c.dangerBg,
                    foregroundColor: c.dangerFg,
                    side: BorderSide(color: c.dangerBorder, width: 1),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: Text(
                    s.clearAllBtn,
                    style: KignitTheme.display(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: c.dangerFg,
                    ),
                  ),
                ),
              ),
            ],
          ),

          for (var groupIdx = 0; groupIdx < grouped.entries.length; groupIdx++) ...[
            () {
              final group = grouped.entries.elementAt(groupIdx);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      group.key.toUpperCase(),
                      style: KignitTheme.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: c.mute,
                        letterSpacing: 1.47,
                      ),
                    ),
                  ),
                  for (var i = 0; i < group.value.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _HistoryRowCard(
                      key: groupIdx == 0 && i == 0 ? widget.firstRowKey : null,
                      entry: group.value[i],
                      expanded: _expandedId == group.value[i].id,
                      formattedTime: _formatTime(group.value[i].timestamp),
                      formattedDuration:
                          _formatDuration(group.value[i].duration),
                      strings: s,
                      onToggle: () {
                        final id = group.value[i].id;
                        setState(() {
                          _expandedId = _expandedId == id ? null : id;
                        });
                      },
                      onDelete: () {
                        final id = group.value[i].id;
                        if (_expandedId == id) {
                          setState(() => _expandedId = null);
                        }
                        widget.historyStore.deleteEntry(id);
                      },
                    ),
                  ],
                ],
              );
            }(),
          ],
        ],
      ],
    );
  }
}

class _HistoryRowCard extends StatelessWidget {
  const _HistoryRowCard({
    super.key,
    required this.entry,
    required this.expanded,
    required this.formattedTime,
    required this.formattedDuration,
    required this.strings,
    required this.onToggle,
    required this.onDelete,
  });

  final HistoryEntry entry;
  final bool expanded;
  final String formattedTime;
  final String formattedDuration;
  final AppStrings strings;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final topMatch = entry.matches.isNotEmpty ? entry.matches.first : null;
    final topName = topMatch?.kignit.localizedName(strings.isAmharic) ?? '—';
    final displayTitle = entry.name ?? entry.fileName ?? topName;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(expanded ? 20 : 18),
        border: Border.all(
          color: expanded ? c.acc : c.line,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KignitTheme.display(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                            height: 1.3,
                            letterSpacing: strings.isAmharic ? -0.1 : -0.34,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: c.chipTint,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            topName,
                            style: KignitTheme.display(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: c.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    formattedTime,
                    style: KignitTheme.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: c.mute,
                      letterSpacing: 0.72,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 22,
                    color: c.mute,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(height: 1, thickness: 1, color: c.line),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _MetaItem(
                          label: strings.methodLabel,
                          value: entry.method == DetectionMethod.mic
                              ? strings.micMethod
                              : strings.fileMethod,
                          isAmharic: strings.isAmharic,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MetaItem(
                          label: strings.durationLabel,
                          value: formattedDuration,
                          isAmharic: strings.isAmharic,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _MetaItem(
                          label: entry.name != null
                              ? strings.nameLabel
                              : (entry.fileName != null
                                  ? strings.fileLabel
                                  : strings.nameLabel),
                          value: entry.name ?? entry.fileName ?? '—',
                          isAmharic: strings.isAmharic,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MetaItem(
                          label: strings.notesDetectedLabel,
                          value: '${entry.totalNotes}',
                          isAmharic: strings.isAmharic,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
              child: Column(
                children: [
                  for (var i = 0; i < entry.matches.length; i++) ...[
                    if (i > 0) const SizedBox(height: 6),
                    CompactMatchBar(
                      match: entry.matches[i],
                      isTop: i == 0,
                      strings: strings,
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: onDelete,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: c.dangerBg,
                      foregroundColor: c.dangerFg,
                      side: BorderSide(color: c.dangerBorder, width: 1),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(
                      strings.deleteBtn,
                      style: KignitTheme.display(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: c.dangerFg,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({
    required this.label,
    required this.value,
    required this.isAmharic,
  });

  final String label;
  final String value;
  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: KignitTheme.mono(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: c.mute,
            letterSpacing: isAmharic ? 0.4 : 1.4,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KignitTheme.mono(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: c.ink,
          ),
        ),
      ],
    );
  }
}
