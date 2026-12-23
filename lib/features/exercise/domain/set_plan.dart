import 'package:kiolog/core/database/app_database.dart';

/// Una serie del plan, o una bajada (drop) que cuelga de la serie anterior.
class PlannedSet {
  const PlannedSet({required this.reps, this.weight, this.isDrop = false});

  final int reps;
  final double? weight;
  final bool isDrop;

  @override
  bool operator ==(Object other) =>
      other is PlannedSet && other.reps == reps && other.weight == weight && other.isDrop == isDrop;

  @override
  int get hashCode => Object.hash(reps, weight, isDrop);

  @override
  String toString() => '${isDrop ? 'drop ' : ''}$reps@$weight';
}

/// Una serie con las bajadas que salen de ella.
typedef SetGroup = ({PlannedSet main, List<PlannedSet> drops});

typedef SetDef = ({int setNumber, int? dropOfSetNumber, int reps, double? weightKg});

/// Agrupa la lista plana: cada bajada queda con la serie que la precede. Una
/// bajada sin serie antes se ignora.
List<SetGroup> groupSets(List<PlannedSet> sets) {
  final groups = <SetGroup>[];
  for (final s in sets) {
    if (!s.isDrop) {
      groups.add((main: s, drops: <PlannedSet>[]));
    } else if (groups.isNotEmpty) {
      groups.last.drops.add(s);
    }
  }
  return groups;
}

/// normal | pyramid | drop | pyramid_drop, según cómo quedaron las series.
/// Es lo que se guarda; para mostrar, [setPatternLabel].
String setTypeFor(List<PlannedSet> sets) {
  final mains = sets.where((s) => !s.isDrop).toList();
  final pyramid = mains.length > 1 && mains.any((s) => s.reps != mains.first.reps || s.weight != mains.first.weight);
  final drops = sets.any((s) => s.isDrop);
  return switch ((pyramid, drops)) {
    (true, true) => 'pyramid_drop',
    (true, false) => 'pyramid',
    (false, true) => 'drop',
    _ => 'normal',
  };
}

/// Lo que se ve junto al ejercicio: "Pirámide", "Pirámide invertida",
/// "Series distintas", con " + drop" si hay bajadas, o null si todas las
/// series son iguales y no hay bajadas.
String? setPatternLabel(List<PlannedSet> sets) {
  final mains = sets.where((s) => !s.isDrop).toList();
  final hasDrops = sets.any((s) => s.isDrop);
  final uniform = mains.every((s) => s.reps == mains.first.reps && s.weight == mains.first.weight);
  String? base;
  if (mains.length > 1 && !uniform) {
    final weights = mains.map((s) => s.weight).toList();
    final allWeighted = weights.every((w) => w != null);
    bool monotonic(bool Function(double a, double b) ok) {
      for (var i = 1; i < weights.length; i++) {
        if (!ok(weights[i - 1]!, weights[i]!)) return false;
      }
      return weights.toSet().length > 1;
    }

    if (allWeighted && monotonic((a, b) => b >= a)) {
      base = 'Pirámide';
    } else if (allWeighted && monotonic((a, b) => b <= a)) {
      base = 'Pirámide invertida';
    } else {
      base = 'Series distintas';
    }
  }
  if (!hasDrops) return base;
  return base == null ? 'Con drop' : '$base + drop';
}

/// Las series como se guardan: cada una con su número y, las bajadas, con el
/// número de la serie de la que salen. Una bajada sin serie antes se ignora.
List<SetDef> toSetDefs(List<PlannedSet> sets) {
  final defs = <SetDef>[];
  int? parent;
  var number = 0;
  for (final s in sets) {
    if (s.isDrop && parent == null) continue;
    number++;
    if (!s.isDrop) parent = number;
    defs.add((setNumber: number, dropOfSetNumber: s.isDrop ? parent : null, reps: s.reps, weightKg: s.weight));
  }
  return defs;
}

List<PlannedSet> fromSetDefs(List<ExerciseRoutineSetDef> defs) => [
      for (final d in [...defs]..sort((a, b) => a.setNumber.compareTo(b.setNumber)))
        PlannedSet(reps: d.reps, weight: d.weightKg, isDrop: d.dropOfSetNumber != null),
    ];

/// Las series de un ejercicio guardado sin series por separado.
List<PlannedSet> uniformSets(ExerciseRoutineItem item) =>
    [for (var i = 0; i < item.sets; i++) PlannedSet(reps: item.reps, weight: item.weightKg)];

/// Las series de un ejercicio: por separado si las tiene, si no, iguales.
List<PlannedSet> itemSets(ExerciseRoutineItem item, List<ExerciseRoutineSetDef>? defs) =>
    defs == null || defs.isEmpty ? uniformSets(item) : fromSetDefs(defs);

/// El peso sin ".0": 60, 22.5.
String formatWeight(double? w) {
  if (w == null) return '';
  return w == w.roundToDouble() ? w.toStringAsFixed(0) : w.toString();
}

String _one(PlannedSet s) => s.weight == null ? '${s.reps}' : '${s.reps} × ${formatWeight(s.weight)}';

/// "3 × 10 @ 60 kg · bajada en la 3: 45 → 30" o
/// "12 × 20 → 10 × 22.5 → 8 × 25 kg". [repsLabel] reemplaza las reps cuando
/// todas las series son iguales ("6-8", "Las que salgan").
String setPlanSummary(List<PlannedSet> sets, String unit, {String? repsLabel}) {
  final groups = groupSets(sets);
  if (groups.isEmpty) return 'Sin series';
  final mains = [for (final g in groups) g.main];
  final uniform = mains.every((s) => s.reps == mains.first.reps && s.weight == mains.first.weight);
  final first = mains.first;
  final String base;
  if (uniform) {
    final reps = repsLabel ?? '${first.reps}';
    base = '${mains.length} × $reps${first.weight != null ? ' @ ${formatWeight(first.weight)} $unit' : ''}';
  } else {
    final anyWeight = mains.any((s) => s.weight != null);
    base = '${mains.map(_one).join(' → ')}${anyWeight ? ' $unit' : ''}';
  }

  // Cada bajada dice de qué serie sale; con peso se lee el peso, sin él las reps.
  final parts = [base];
  for (var i = 0; i < groups.length; i++) {
    final drops = groups[i].drops;
    if (drops.isEmpty) continue;
    final steps = drops.map((d) => d.weight != null ? formatWeight(d.weight) : '${d.reps} reps').join(' → ');
    parts.add('${drops.length == 1 ? 'bajada' : 'bajadas'} en la ${i + 1}: $steps');
  }
  return parts.join(' · ');
}
