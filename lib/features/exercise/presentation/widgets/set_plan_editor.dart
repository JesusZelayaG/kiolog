import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:kiolog/features/exercise/domain/reps.dart';
import 'package:kiolog/features/exercise/domain/set_plan.dart';

double? _parseWeight(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

/// Reps y peso de una fila mientras se edita.
class _Fields {
  _Fields({String reps = '', String weight = ''})
      : reps = TextEditingController(text: reps),
        weight = TextEditingController(text: weight);

  final TextEditingController reps;
  final TextEditingController weight;

  void dispose() {
    reps.dispose();
    weight.dispose();
  }
}

/// Una serie del editor con sus bajadas.
class SetDraft extends _Fields {
  SetDraft({super.reps, super.weight});

  final List<DropDraft> drops = [];

  @override
  void dispose() {
    super.dispose();
    for (final d in drops) {
      d.dispose();
    }
  }
}

/// Una bajada: reps (solo número) y peso.
class DropDraft extends _Fields {
  DropDraft({super.reps, super.weight});
}

/// Lo que sale del editor, listo para guardar el ejercicio.
typedef SetPlanResult = ({
  int sets,
  int reps,
  double? weight,
  String? repsLabel,
  String setType,
  List<SetDef> defs,
});

/// Las series de un ejercicio mientras se editan: una lista, y cada serie
/// con las bajadas (drops) que salen de ella. No hay modos: la pirámide es
/// lo que queda cuando las series tienen distinto peso.
class SetPlanDraft {
  /// [count] series con las mismas reps y peso; con reps vacías, por llenar.
  SetPlanDraft({int count = 3, String reps = '10', String weight = ''}) {
    for (var i = 0; i < count; i++) {
      sets.add(SetDraft(reps: reps, weight: weight));
    }
  }

  /// Desde un ejercicio guardado y sus series por separado.
  factory SetPlanDraft.fromItem(ExerciseRoutineItem item, List<ExerciseRoutineSetDef> defs) {
    final draft = SetPlanDraft(count: 0);
    final groups = groupSets(itemSets(item, defs));
    // Un rango de reps ("6-8") se guarda una vez para el ejercicio; vuelve a
    // las series que tienen ese número.
    String repsText(PlannedSet s) => item.repsLabel != null && s.reps == item.reps ? item.repsLabel! : '${s.reps}';
    for (final g in groups) {
      final set = SetDraft(reps: repsText(g.main), weight: formatWeight(g.main.weight));
      for (final d in g.drops) {
        set.drops.add(DropDraft(reps: '${d.reps}', weight: formatWeight(d.weight)));
      }
      draft.sets.add(set);
    }
    return draft;
  }

  final List<SetDraft> sets = [];

  /// La lista plana, o null si alguna serie o bajada no tiene reps.
  List<PlannedSet>? get planned {
    if (sets.isEmpty) return null;
    final out = <PlannedSet>[];
    for (final s in sets) {
      final parsed = parseReps(s.reps.text);
      if (parsed == null) return null;
      out.add(PlannedSet(reps: parsed.$1, weight: _parseWeight(s.weight.text)));
      for (final d in s.drops) {
        final reps = int.tryParse(d.reps.text.trim());
        if (reps == null) return null;
        out.add(PlannedSet(reps: reps, weight: _parseWeight(d.weight.text), isDrop: true));
      }
    }
    return out;
  }

  /// El rango de reps ("6-8") si todas las series lo escriben igual.
  String? get repsLabel {
    if (sets.isEmpty) return null;
    final texts = sets.map((s) => s.reps.text.trim()).toSet();
    if (texts.length != 1) return null;
    return parseReps(texts.first)?.$2;
  }

  /// Null si falta algo (alguna serie o bajada sin reps).
  SetPlanResult? build() {
    final flat = planned;
    if (flat == null) return null;
    final mains = flat.where((s) => !s.isDrop).toList();
    final type = setTypeFor(flat);
    return (
      sets: mains.length,
      reps: mains.first.reps,
      weight: mains.first.weight,
      repsLabel: repsLabel,
      setType: type,
      // Series iguales sin bajadas no necesitan guardarse una por una.
      defs: type == 'normal' ? const [] : toSetDefs(flat),
    );
  }

  /// Otra serie igual a la última (sin sus bajadas).
  void addSet() {
    final last = sets.isEmpty ? null : sets.last;
    sets.add(SetDraft(reps: last?.reps.text ?? '10', weight: last?.weight.text ?? ''));
  }

  void removeSet(int i) => sets.removeAt(i).dispose();

  /// Una bajada en la serie [i]: un 25 % menos de peso y 3 reps más que la
  /// fila anterior, como sugerencia.
  void addDrop(int i, {required double step}) {
    final set = sets[i];
    final _Fields prev = set.drops.isEmpty ? set : set.drops.last;
    final weight = _parseWeight(prev.weight.text);
    final reps = parseReps(prev.reps.text)?.$1;
    set.drops.add(DropDraft(
      reps: reps == null || reps == 0 ? '12' : '${reps + 3}',
      weight: weight == null ? '' : formatWeight((weight * 0.75 / step).round() * step),
    ));
  }

  void removeDrop(int i, int j) => sets[i].drops.removeAt(j).dispose();

  /// Copia reps y peso de la serie 1 a las demás. Las bajadas se quedan.
  void equalize() {
    if (sets.length < 2) return;
    for (final s in sets.skip(1)) {
      s.reps.text = sets.first.reps.text;
      s.weight.text = sets.first.weight.text;
    }
  }

  /// Si todas las series ya son iguales a la primera.
  bool get isUniform => sets.every((s) =>
      s.reps.text.trim() == sets.first.reps.text.trim() && s.weight.text.trim() == sets.first.weight.text.trim());

  void dispose() {
    for (final s in sets) {
      s.dispose();
    }
  }
}

/// Las series de un ejercicio, cada una con sus bajadas, y el resumen al pie.
class SetPlanEditor extends StatefulWidget {
  const SetPlanEditor({super.key, required this.draft, required this.unit, this.dense = false});

  final SetPlanDraft draft;
  final String unit;
  final bool dense;

  @override
  State<SetPlanEditor> createState() => _SetPlanEditorState();
}

class _SetPlanEditorState extends State<SetPlanEditor> {
  SetPlanDraft get d => widget.draft;

  /// El salto de peso con que se redondea la sugerencia de una bajada.
  double get _step => widget.unit == 'kg' ? 2.5 : 5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final planned = d.planned;
    final pattern = planned == null ? null : setPatternLabel(planned);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Series', style: theme.textTheme.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
            const Spacer(),
            if (pattern != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: cs.tertiary, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  pattern.toUpperCase(),
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: cs.onTertiary, fontWeight: FontWeight.w800, letterSpacing: 0.4),
                ),
              ),
          ],
        ),
        for (var i = 0; i < d.sets.length; i++) _setCard(i),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => setState(d.addSet),
                icon: const Icon(IconsaxPlusLinear.add, size: 16),
                label: const Text('Serie'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextButton(
                onPressed: d.sets.length < 2 || d.isUniform ? null : () => setState(d.equalize),
                child: const Text('Igualar todas'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: context.kc.gymWash, borderRadius: BorderRadius.circular(14)),
          child: Text(
            planned == null
                ? (d.sets.isEmpty ? 'Agrega al menos una serie' : 'Completa las reps de cada serie y bajada')
                : setPlanSummary(planned, widget.unit, repsLabel: d.repsLabel),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: planned == null ? cs.error : context.kc.gymInk, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _setCard(int i) {
    final set = d.sets[i];
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: EdgeInsets.fromLTRB(8, widget.dense ? 6 : 8, 0, 2),
      decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: cs.primaryContainer,
                child: Text('${i + 1}',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Expanded(child: _field(set.reps, 'Reps', hint: '8 o 6-8')),
              const SizedBox(width: 8),
              Expanded(child: _field(set.weight, widget.unit, decimal: true)),
              IconButton(
                tooltip: 'Quitar serie ${i + 1}',
                visualDensity: VisualDensity.compact,
                icon: Icon(IconsaxPlusLinear.minus_cirlce, size: 18, color: cs.error),
                onPressed: () => setState(() => d.removeSet(i)),
              ),
            ],
          ),
          for (var j = 0; j < set.drops.length; j++) _dropRow(i, j),
          Padding(
            padding: const EdgeInsets.only(left: 26),
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: context.kc.warning, visualDensity: VisualDensity.compact),
              onPressed: () => setState(() => d.addDrop(i, step: _step)),
              icon: const Icon(IconsaxPlusLinear.arrow_down_2, size: 16),
              label: const Text('Bajada'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dropRow(int i, int j) {
    final drop = d.sets[i].drops[j];
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 20),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Icon(IconsaxPlusLinear.arrow_down_2, size: 16, color: context.kc.warning),
          ),
          Expanded(child: _field(drop.reps, 'Reps', number: true)),
          const SizedBox(width: 8),
          Expanded(child: _field(drop.weight, widget.unit, decimal: true)),
          IconButton(
            tooltip: 'Quitar bajada',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: () => setState(() => d.removeDrop(i, j)),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {String? hint, bool number = false, bool decimal = false}) =>
      TextField(
        controller: c,
        onChanged: (_) => setState(() {}),
        keyboardType: number || decimal ? TextInputType.numberWithOptions(decimal: decimal) : TextInputType.text,
        decoration: InputDecoration(labelText: label, hintText: hint, isDense: true),
      );
}
