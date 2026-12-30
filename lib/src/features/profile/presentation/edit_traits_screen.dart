import 'package:flutter/material.dart';
import '../../../theme/attra_colors.dart';

import '../../onboarding/domain/interested_in.dart';
import '../../social/domain/intent_mode.dart';
import '../domain/profile_trait.dart';
import '../domain/profile_traits_catalog.dart';
import '../domain/profile_visibility.dart';
import 'interested_in_sheet.dart';
import '../../../widgets/attra_alive.dart';

/// Editor de perfil enriquecido dirigido por [ProfileTraitsCatalog]. Cada rasgo
/// se puede completar/editar/borrar; los sensibles muestran consentimiento
/// separado (mostrar / matching / filtros) y quedan OPT-IN.
class EditTraitsScreen extends StatefulWidget {
  const EditTraitsScreen({
    super.key,
    required this.loadData,
    required this.onSetTrait,
    required this.onSetVisibility,
  });

  final Future<Map<String, dynamic>> Function() loadData;
  final Future<void> Function(ProfileTraitDefinition def, Object? value)
      onSetTrait;
  final Future<void> Function(
    String traitKey, {
    required bool visibleInProfile,
    required bool useForMatching,
    required bool useForFilters,
  }) onSetVisibility;

  @override
  State<EditTraitsScreen> createState() => _EditTraitsScreenState();
}

class _EditTraitsScreenState extends State<EditTraitsScreen> {
  Map<String, dynamic> _data = <String, dynamic>{};
  ProfileVisibility _visibility = const ProfileVisibility();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final Map<String, dynamic> data = await widget.loadData();
    if (!mounted) return;
    setState(() {
      _data = data;
      _visibility = ProfileVisibility.fromUserData(data);
      _loading = false;
    });
  }

  Map<String, dynamic> _group(String group) {
    final dynamic g = _data[group];
    if (g is Map) {
      return g.map((dynamic k, dynamic v) => MapEntry(k.toString(), v));
    }
    return <String, dynamic>{};
  }

  Object? _value(ProfileTraitDefinition def) => _group(def.group)[def.field];

  String _displayValue(ProfileTraitDefinition def) {
    final Object? v = _value(def);
    if (v == null || (v is String && v.isEmpty) || (v is List && v.isEmpty)) {
      return 'Añadir';
    }
    String label(String code) {
      for (final TraitOption o in def.options) {
        if (o.value == code) return o.label;
      }
      return code;
    }

    if (v is List) {
      return v.whereType<String>().map(label).join(', ');
    }
    if (v is String) return def.isSelect ? label(v) : v;
    return '$v';
  }

  Future<void> _save(ProfileTraitDefinition def, Object? value) async {
    await widget.onSetTrait(def, value);
    await _reload();
  }

  Future<void> _edit(ProfileTraitDefinition def) async {
    switch (def.type) {
      case TraitType.singleSelect:
        await _editSingle(def);
        break;
      case TraitType.multiSelect:
        if (def.options.isEmpty) {
          await _editFreeList(def);
        } else {
          await _editMulti(def);
        }
        break;
      case TraitType.text:
        await _editText(def, number: false);
        break;
      case TraitType.number:
        await _editText(def, number: true);
        break;
    }
  }

  Future<void> _editSingle(ProfileTraitDefinition def) async {
    final Object? current = _value(def);
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.clear),
              title: const Text('Quitar / borrar'),
              onTap: () => Navigator.of(context).pop('__clear__'),
            ),
            const Divider(height: 1),
            for (final TraitOption o in def.options)
              ListTile(
                title: Text(o.label),
                trailing: current == o.value ? const Icon(Icons.check) : null,
                onTap: () => Navigator.of(context).pop(o.value),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    await _save(def, picked == '__clear__' ? null : picked);
  }

  Future<void> _editMulti(ProfileTraitDefinition def) async {
    final Set<String> selected = <String>{
      ...(_value(def) is List
          ? (_value(def)! as List).whereType<String>()
          : const <String>[]),
    };
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => StatefulBuilder(
        builder:
            (BuildContext context, void Function(void Function()) setLocal) {
          return AlertDialog(
            title: Text(def.label),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final TraitOption o in def.options)
                    CheckboxListTile(
                      value: selected.contains(o.value),
                      title: Text(o.label),
                      onChanged: (bool? v) => setLocal(() {
                        if (v == true) {
                          selected.add(o.value);
                        } else {
                          selected.remove(o.value);
                        }
                      }),
                    ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Guardar')),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    await _save(def, selected.toList(growable: false));
  }

  Future<void> _editFreeList(ProfileTraitDefinition def) async {
    final Object? v = _value(def);
    final TextEditingController c = TextEditingController(
        text: v is List ? v.whereType<String>().join(', ') : '');
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(def.label),
        content: TextField(
          controller: c,
          decoration: const InputDecoration(
              helperText: 'Separa con comas', border: OutlineInputBorder()),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Guardar')),
        ],
      ),
    );
    if (ok != true) return;
    final List<String> list = c.text
        .split(',')
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList(growable: false);
    await _save(def, list);
  }

  Future<void> _editText(ProfileTraitDefinition def,
      {required bool number}) async {
    final Object? v = _value(def);
    final TextEditingController c =
        TextEditingController(text: v == null ? '' : '$v');
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(def.label),
        content: TextField(
          controller: c,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Guardar')),
        ],
      ),
    );
    if (ok != true) return;
    final String text = c.text.trim();
    if (number) {
      await _save(def, text.isEmpty ? null : int.tryParse(text));
    } else {
      await _save(def, text.isEmpty ? null : text);
    }
  }

  Future<void> _setVis(ProfileTraitDefinition def, FieldVisibility v) async {
    await widget.onSetVisibility(
      def.key,
      visibleInProfile: v.visibleInProfile,
      useForMatching: v.useForMatching,
      useForFilters: v.useForFilters,
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: AttraWaiting()));
    }
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Completar perfil',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 24,
                    letterSpacing: -.5))),
      ),
      body: Center(
          child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
              14, 14, 14, 28 + MediaQuery.paddingOf(context).bottom),
          children: <Widget>[
            Material(
              borderRadius: BorderRadius.circular(22),
              color:
                  Theme.of(context).colorScheme.primary.withValues(alpha: .10),
              clipBehavior: Clip.antiAlias,
              child: _interestedInTile(),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
              child: Text(
                  'Elige qué contar y quién puede verlo. Puedes volver a cambiarlo cuando quieras.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.4)),
            ),
            for (final ProfileSection section in ProfileTraitsCatalog.sections)
              _sectionTile(section),
          ],
        ),
      )),
    );
  }

  List<String> _interestedIn() {
    final Object? v = _value(InterestedIn.trait);
    return v is List
        ? v.whereType<String>().toList(growable: false)
        : const <String>[];
  }

  /// "Me interesan": junto al selector de modo, el único sitio donde se puede
  /// cambiar `preferences.interestedIn` después del onboarding. Sin él, quien
  /// lo dejó vacío (se registró en amistad/grupos) o eligió una sola casilla no
  /// tenía cómo corregirlo: el filtro "Mostrarme" solo estrecha, nunca amplía.
  Widget _interestedInTile() {
    final ThemeData theme = Theme.of(context);
    final List<String> current = _interestedIn();
    final String summary = InterestedIn.describe(current);
    // En citas, vacío no es "sin preferencia": es emparejar con todos los
    // géneros en los dos sentidos. Se avisa para que no pase desapercibido.
    final bool missing = InterestedIn.requiredFor(
        IntentMode.fromValue(_group('profile')['intentMode']), current);
    return ListTile(
      key: const ValueKey<String>('edit-interested-in'),
      leading: Icon(Icons.favorite_border, color: theme.colorScheme.primary),
      title: const Text('Me interesan'),
      subtitle: Text(
        summary.isNotEmpty
            ? summary
            : missing
                ? 'Sin elegir: en citas te emparejamos con todos los géneros'
                : 'Añadir',
        style: TextStyle(
          color: missing
              ? theme.colorScheme.error
              : summary.isNotEmpty
                  ? theme.colorScheme.primary
                  : context.colors.textMuted,
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: _editInterestedIn,
    );
  }

  Future<void> _editInterestedIn() async {
    final List<String>? picked =
        await InterestedInSheet.show(context, initial: _interestedIn());
    if (picked == null || !mounted) return;
    try {
      await _save(InterestedIn.trait, picked);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No se pudo guardar. Inténtalo otra vez.')),
      );
    }
  }

  Widget _sectionTile(ProfileSection section) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (section.key) {
      'identity' => Icons.person_outline_rounded,
      'vitals' => Icons.badge_outlined,
      'appearance' => Icons.face_outlined,
      'relationship' => Icons.favorite_outline_rounded,
      'lifestyle' => Icons.local_cafe_outlined,
      'work' => Icons.work_outline_rounded,
      'interests' => Icons.auto_awesome_outlined,
      'origin' => Icons.public_rounded,
      _ => Icons.tune_rounded,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: PageStorageKey(section.key),
          shape: const RoundedRectangleBorder(),
          collapsedShape: const RoundedRectangleBorder(),
          leading: Icon(icon, color: scheme.primary),
          title: Text(section.title,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          childrenPadding: const EdgeInsets.only(bottom: 8),
          children: <Widget>[
            for (final ProfileTraitDefinition def in section.definitions)
              _traitTile(def),
          ],
        ),
      ),
    );
  }

  Widget _traitTile(ProfileTraitDefinition def) {
    final ThemeData theme = Theme.of(context);
    final FieldVisibility vis = _visibility.effectiveFor(def);
    final bool isSet = _displayValue(def) != 'Añadir';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ListTile(
          title: Row(
            children: <Widget>[
              Flexible(child: Text(def.label)),
              if (def.sensitive)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.lock_outline,
                      size: 15, color: context.colors.textMuted),
                ),
            ],
          ),
          subtitle: Text(_displayValue(def),
              style: TextStyle(
                  color: isSet
                      ? theme.colorScheme.primary
                      : context.colors.textMuted)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _edit(def),
        ),
        if (def.sensitive && isSet)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              children: <Widget>[
                _visSwitch(
                    'Mostrar en mi perfil',
                    vis.visibleInProfile,
                    (bool b) =>
                        _setVis(def, vis.copyWith(visibleInProfile: b))),
                _visSwitch('Usar en recomendaciones', vis.useForMatching,
                    (bool b) => _setVis(def, vis.copyWith(useForMatching: b))),
                _visSwitch('Usar en filtros', vis.useForFilters,
                    (bool b) => _setVis(def, vis.copyWith(useForFilters: b))),
              ],
            ),
          ),
        const Divider(height: 1),
      ],
    );
  }

  Widget _visSwitch(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(fontSize: 13)),
      value: value,
      onChanged: onChanged,
    );
  }
}
