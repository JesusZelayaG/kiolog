import 'package:flutter_test/flutter_test.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/features/exercise/presentation/widgets/set_plan_editor.dart';

ExerciseRoutineItem item({String setType = 'normal', String? repsLabel, int sets = 4, int reps = 12}) => ExerciseRoutineItem(
      id: 1,
      routineId: 1,
      exerciseName: 'Jalones al pecho',
      sets: sets,
      reps: reps,
      weightKg: 40,
      setType: setType,
      orderIndex: 0,
      repsLabel: repsLabel,
    );

ExerciseRoutineSetDef def(int n, int reps, double? w, {int? dropOf}) =>
    ExerciseRoutineSetDef(id: n, routineItemId: 1, setNumber: n, dropOfSetNumber: dropOf, reps: reps, weightKg: w);

void main() {
  test('las bajadas se abren dentro de su serie y el rango de reps vuelve', () {
    final draft = SetPlanDraft.fromItem(item(setType: 'drop', repsLabel: '10-12'), [
      def(1, 12, 40),
      def(2, 12, 40),
      def(3, 12, 30, dropOf: 2),
      def(4, 15, 20, dropOf: 2),
    ]);

    expect(draft.sets.length, 2);
    expect(draft.sets[0].drops, isEmpty);
    expect(draft.sets[1].drops.map((d) => d.weight.text), ['30', '20']);
    expect(draft.sets.map((s) => s.reps.text), ['10-12', '10-12']);
    final result = draft.build()!;
    expect(result.setType, 'drop');
    expect(result.repsLabel, '10-12');
    expect(result.defs.map((d) => d.dropOfSetNumber), [null, null, 2, 2]);
  });

  test('una pirámide queda serie por serie', () {
    final draft = SetPlanDraft.fromItem(item(setType: 'pyramid'), [def(1, 12, 20), def(2, 10, 22.5), def(3, 8, 25)]);

    final result = draft.build()!;
    expect(result.setType, 'pyramid');
    expect(result.sets, 3);
    expect(result.defs.map((d) => d.weightKg), [20, 22.5, 25]);
  });

  test('sin series por separado son series iguales y no guarda filas', () {
    final draft = SetPlanDraft.fromItem(item(), const []);
    expect(draft.sets.length, 4);

    final result = draft.build()!;
    expect(result.setType, 'normal');
    expect(result.sets, 4);
    expect(result.defs, isEmpty);
  });

  test('una bajada en la serie del medio se guarda colgada de ella', () {
    final draft = SetPlanDraft(count: 3, reps: '10', weight: '60')..addDrop(1, step: 2.5);

    expect(draft.sets[1].drops.single.reps.text, '13');
    expect(draft.sets[1].drops.single.weight.text, '45');
    final result = draft.build()!;
    expect(result.setType, 'drop');
    expect(result.defs.map((d) => d.dropOfSetNumber), [null, null, 2, null]);
  });

  test('otra serie copia la última e igualar copia la primera', () {
    final draft = SetPlanDraft(count: 1, reps: '12', weight: '20')..addSet();
    expect(draft.sets.map((s) => s.reps.text), ['12', '12']);

    draft.sets[1].weight.text = '25';
    expect(draft.isUniform, isFalse);
    draft.equalize();
    expect(draft.isUniform, isTrue);
    expect(draft.sets[1].weight.text, '20');
  });

  test('sin reps no se puede guardar', () {
    expect(SetPlanDraft(count: 3, reps: '').build(), isNull);
    expect(SetPlanDraft(count: 0).build(), isNull);
    final withEmptyDrop = SetPlanDraft(count: 1)..addDrop(0, step: 2.5);
    withEmptyDrop.sets[0].drops[0].reps.text = '';
    expect(withEmptyDrop.build(), isNull);
  });
}
