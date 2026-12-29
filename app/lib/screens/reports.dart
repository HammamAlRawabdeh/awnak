import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

/// The last seven days: steps, night rest and readings. Tapping a bar selects its day.
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key, required this.watch});
  final Watch watch;
  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  /// Oldest first.
  List<DayReport>? _days;
  String? _error;
  int _selected = 6;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_days == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final days = await StoreScope.of(context).reports();
      if (!mounted) return;
      setState(() {
        _days = days.reversed.toList();
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final days = _days;
    if (days == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(s.error(_error!), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _load, child: Text(s('retry'))),
                ],
              ),
      );
    }
    final day = days[_selected];
    Widget? bars(List<int?> values, Color color, String Function(int) text) => values.nonNulls.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _Bars(
              days: days,
              values: values,
              color: color,
              text: text,
              selected: _selected,
              onSelect: (i) => setState(() => _selected = i),
            ),
          );
    final rest = day.restMinutes;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _Card(
            icon: Icons.directions_walk,
            title: s('stepsTitle'),
            day: day,
            value: day.steps?.toString(),
            child: bars([for (final d in days) d.steps], Brand.softTeal, (v) => '$v'),
          ),
          const SizedBox(height: 12),
          _Card(
            icon: Icons.bedtime_outlined,
            title: s('nightRest'),
            day: day,
            value: rest == null ? null : s.duration(rest),
            detail: rest == null
                ? null
                : '${s.clock(day.restFrom!)} – ${s.clock(day.restTo!)}   ${s('gotUp', day.restBreaks)}',
            note: s('nightRestHelp'),
            child: bars([for (final d in days) d.restMinutes], Brand.orange, s.duration),
          ),
          const SizedBox(height: 12),
          _Ranges(
            icon: Icons.favorite,
            color: Brand.danger,
            title: s('heart_rate'),
            unit: s('bpm'),
            days: days,
            of: (d) => d.heartRate,
          ),
          const SizedBox(height: 12),
          _Ranges(
            icon: Icons.water_drop,
            color: const Color(0xFF4A90C2),
            title: s('spo2'),
            unit: '%',
            days: days,
            of: (d) => d.spo2,
          ),
          const SizedBox(height: 12),
          Text(s('notMedical'), style: captionStyle),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.icon, required this.title, this.color = Brand.teal});
  final IconData icon;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: color),
      const SizedBox(width: 10),
      Expanded(
        child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
    ],
  );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.title,
    required this.day,
    required this.value,
    required this.child,
    this.detail,
    this.note,
  });
  final IconData icon;
  final String title;
  final DayReport day;
  final String? value, detail, note;

  /// The week's bars, left out while there is nothing to show.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(icon: icon, title: title),
          const SizedBox(height: 8),
          Text(s.weekday(day.day), style: captionStyle),
          if (value == null)
            Text(s('noData'), style: const TextStyle(height: 2))
          else
            Text(value!, style: const TextStyle(fontSize: 26, height: 1.3, fontWeight: FontWeight.w700)),
          if (detail != null) Text(detail!, style: captionStyle),
          ?child,
          if (note != null) ...[const SizedBox(height: 10), Text(note!, style: captionStyle)],
        ],
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({
    required this.days,
    required this.values,
    required this.color,
    required this.text,
    required this.selected,
    required this.onSelect,
  });
  final List<DayReport> days;
  final List<int?> values;
  final Color color;
  final String Function(int) text;
  final int selected;
  final ValueChanged<int> onSelect;

  static const _height = 96.0;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final letters = MaterialLocalizations.of(context).narrowWeekdays;
    final top = values.nonNulls.fold(1, max);
    return Row(
      children: [
        for (final (i, v) in values.indexed)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == selected,
              label: '${s.weekday(days[i].day)}: ${v == null ? s('noData') : text(v)}',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onSelect(i),
                child: Column(
                  children: [
                    Container(
                      height: _height,
                      alignment: Alignment.bottomCenter,
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Brand.line)),
                      ),
                      child: Container(
                        width: 20,
                        height: v == null ? 0 : max(2, _height * v / top),
                        decoration: BoxDecoration(
                          color: i == selected ? color : color.withValues(alpha: 0.4),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        letters[days[i].day.weekday % 7],
                        style: captionStyle.copyWith(
                          color: i == selected ? Brand.ink : Brand.muted,
                          fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Lowest and highest reading of each day, as a small table.
class _Ranges extends StatelessWidget {
  const _Ranges({
    required this.icon,
    required this.color,
    required this.title,
    required this.unit,
    required this.days,
    required this.of,
  });
  final IconData icon;
  final Color color;
  final String title, unit;
  final List<DayReport> days;
  final (int, int)? Function(DayReport) of;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rows = [
      for (final d in days.reversed)
        if (of(d) case final r?) (d, r),
    ];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(icon: icon, title: title, color: color),
          const SizedBox(height: 4),
          Text(rows.isEmpty ? s('noReading') : s('dayRange'), style: captionStyle),
          for (final (d, (low, high)) in rows)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(child: Text(s.weekday(d.day))),
                  Text(
                    '\u2066${low == high ? '$low' : '$low – $high'}\u2069',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 6),
                  Text(unit, style: captionStyle),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
