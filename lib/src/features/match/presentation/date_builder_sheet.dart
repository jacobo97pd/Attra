import 'package:flutter/material.dart';

import '../../../theme/attra_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/attra_buttons.dart';
import '../domain/date_builder.dart';
import '../../../widgets/attra_attraction.dart';
import '../../../widgets/attra_mercury.dart';

Future<DatePlanSuggestion?> showDateBuilderSheet(
  BuildContext context, {
  bool fullMode = true,
}) {
  return showModalBottomSheet<DatePlanSuggestion>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _DateBuilderBody(fullMode: fullMode),
  );
}

class _DateBuilderBody extends StatefulWidget {
  const _DateBuilderBody({required this.fullMode});

  final bool fullMode;

  @override
  State<_DateBuilderBody> createState() => _DateBuilderBodyState();
}

class _DateBuilderBodyState extends State<_DateBuilderBody> {
  DatePreferences _prefs = const DatePreferences();

  bool get _ready => widget.fullMode
      ? _prefs.isComplete
      : _prefs.planType != null && _prefs.moment != null;

  double get _progress {
    final List<Object?> picks = <Object?>[
      _prefs.planType,
      _prefs.moment,
      if (widget.fullMode) ...<Object?>[
        _prefs.budget,
        _prefs.duration,
        _prefs.vibe,
      ],
    ];
    return picks.whereType<Object>().length / picks.length;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DatePlanSuggestion suggestion = DateBuilder.suggest(_prefs);

    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 14, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Fija arriba: cada elección acerca las dos gotas.
          AttraAttraction(
            scene: AttractionScene.approach,
            progress: _progress,
            height: 92,
            tone: MercuryTone.onSurface(context),
          ),
          const SizedBox(height: 6),
          Flexible(
              child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Crear un plan juntos',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  widget.fullMode
                      ? 'Elige lo que te apetece y te propongo una cita.'
                      : 'Version basica: elige plan y momento.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: context.colors.textSecondary),
                ),
                const SizedBox(height: 14),
                _Group<PlanType>(
                  title: 'Tipo de plan',
                  values: PlanType.values,
                  selected: _prefs.planType,
                  labelOf: (PlanType v) => v.phrase,
                  onSelect: (PlanType v) =>
                      setState(() => _prefs = _prefs.copyWith(planType: v)),
                ),
                _Group<DateMoment>(
                  title: 'Momento',
                  values: DateMoment.values,
                  selected: _prefs.moment,
                  labelOf: (DateMoment v) => v.phrase,
                  onSelect: (DateMoment v) =>
                      setState(() => _prefs = _prefs.copyWith(moment: v)),
                ),
                if (widget.fullMode) ...<Widget>[
                  _Group<DateBudget>(
                    title: 'Presupuesto',
                    values: DateBudget.values,
                    selected: _prefs.budget,
                    labelOf: (DateBudget v) => v.phrase,
                    onSelect: (DateBudget v) =>
                        setState(() => _prefs = _prefs.copyWith(budget: v)),
                  ),
                  _Group<DateDuration>(
                    title: 'Duracion',
                    values: DateDuration.values,
                    selected: _prefs.duration,
                    labelOf: (DateDuration v) => v.phrase,
                    onSelect: (DateDuration v) =>
                        setState(() => _prefs = _prefs.copyWith(duration: v)),
                  ),
                  _Group<DateVibe>(
                    title: 'Vibe',
                    values: DateVibe.values,
                    selected: _prefs.vibe,
                    labelOf: (DateVibe v) => v.phrase,
                    onSelect: (DateVibe v) =>
                        setState(() => _prefs = _prefs.copyWith(vibe: v)),
                  ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Plus desbloquea presupuesto, duracion y vibe.',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: context.colors.textMuted),
                    ),
                  ),
                const SizedBox(height: 8),
                if (_prefs.planType != null)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: context.colors.surfaceHigh,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      border: Border.all(color: context.colors.surfaceLine),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.auto_awesome_rounded,
                            color: context.colors.accent, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(suggestion.summary,
                              style: theme.textTheme.bodyMedium),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                AttraPrimaryButton(
                  label: 'Proponer esta cita',
                  icon: Icons.calendar_today_rounded,
                  onPressed: _ready
                      ? () => Navigator.of(context).pop(suggestion)
                      : null,
                ),
                if (!_ready)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      widget.fullMode
                          ? 'Elige una opcion de cada apartado.'
                          : 'Elige tipo de plan y momento.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: context.colors.textMuted),
                    ),
                  ),
              ],
            ),
          )),
        ],
      ),
    );
  }
}

class _Group<T> extends StatelessWidget {
  const _Group({
    required this.title,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelect,
  });

  final String title;
  final List<T> values;
  final T? selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title,
              style: TextStyle(
                  color: context.colors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: values.map((T v) {
              final bool selectedValue = v == selected;
              return GestureDetector(
                onTap: () => onSelect(v),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: selectedValue
                        ? context.colors.accent.withValues(alpha: 0.18)
                        : context.colors.surfaceHigh,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    border: Border.all(
                        color: selectedValue
                            ? context.colors.accent
                            : context.colors.surfaceLine),
                  ),
                  child: Text(labelOf(v),
                      style: TextStyle(
                          color: context.colors.textPrimary,
                          fontSize: 13,
                          fontWeight: selectedValue
                              ? FontWeight.w700
                              : FontWeight.w500)),
                ),
              );
            }).toList(growable: false),
          ),
        ],
      ),
    );
  }
}
