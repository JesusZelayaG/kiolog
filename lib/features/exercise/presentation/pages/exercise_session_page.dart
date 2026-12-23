import 'package:flutter/material.dart';
import 'package:kiolog/core/theme/app_theme.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kiolog/core/database/app_database.dart';
import 'package:kiolog/features/exercise/domain/set_plan.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:kiolog/shared/widgets/exercise_reference.dart';
import 'package:kiolog/shared/widgets/vitality_card.dart';
import 'package:kiolog/shared/widgets/vitality_progress_bar.dart';
import '../bloc/exercise_bloc.dart';
import '../bloc/exercise_event.dart';
import '../bloc/exercise_state.dart';
import '../cubit/exercise_weight_unit_cubit.dart';

class ExerciseSessionPage extends StatefulWidget {
  final int sessionId;
  const ExerciseSessionPage({super.key, required this.sessionId});

  @override
  State<ExerciseSessionPage> createState() => _ExerciseSessionPageState();
}

class _ExerciseSessionPageState extends State<ExerciseSessionPage> {
  // ID del ítem actualmente expandido; null = ninguno
  int? _expandedItemId;

  // Filas de series por item.id. Se inicializan la primera vez que se expande.
  final Map<int, List<_SetGroupRow>> _itemRows = {};

  @override
  void initState() {
    super.initState();
    context
        .read<ExerciseBloc>()
        .add(ExerciseSessionResumed(sessionId: widget.sessionId));
  }

  @override
  void dispose() {
    for (final groups in _itemRows.values) {
      for (final g in groups) {
        g.dispose();
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ExerciseBloc, ExerciseState>(
      listenWhen: (prev, curr) =>
          prev.sessionSets.length != curr.sessionSets.length,
      listener: (context, state) => _syncSavedRows(state),
      builder: (context, state) {
        final session = state.activeSession;
        if (session == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final routine = state.routineById(session.routineId);
        final items = state.activeRoutineItems;
        final completed = state.completedRoutineItemIds;
        final total = items.length;
        final doneCount = completed.length;

        return Scaffold(
          appBar: AppBar(
            title: Text(routine?.routineName ?? 'Sesión activa'),
            leading: const BackButton(),
          ),
          body: Column(
            children: [
              _buildHeader(context, session, doneCount, total),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: items.length,
                  itemBuilder: (ctx, i) => _buildItemTile(ctx, state, items[i]),
                ),
              ),
            ],
          ),
          bottomNavigationBar: _buildFinishBar(context),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ExerciseSessionLog session,
    int doneCount,
    int total,
  ) {
    final startTime = TimeOfDay.fromDateTime(session.gymArrivedAt);
    final startStr =
        '${startTime.hour}:${startTime.minute.toString().padLeft(2, '0')}';
    final progress = total == 0 ? 0.0 : doneCount / total;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Iniciada a las $startStr',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          VitalityProgressBar(value: progress),
          const SizedBox(height: 4),
          Text('$doneCount / $total ejercicios',
              style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }

  Widget _buildItemTile(
    BuildContext context,
    ExerciseState state,
    ExerciseRoutineItem item,
  ) {
    final isCompleted = state.completedRoutineItemIds.contains(item.id);
    final isExpanded = _expandedItemId == item.id && !isCompleted;

    IconData icon;
    if (isCompleted) {
      icon = Icons.check_circle;
    } else if (isExpanded) {
      icon = Icons.radio_button_checked;
    } else {
      icon = Icons.radio_button_unchecked;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: VitalityCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            ListTile(
              leading: Icon(
                icon,
                color: isCompleted
                    ? Theme.of(context).colorScheme.tertiary
                    : isExpanded
                        ? Theme.of(context).colorScheme.primary
                        : null,
              ),
              title: Text(
                item.exerciseName,
                style: isCompleted
                    ? const TextStyle(decoration: TextDecoration.lineThrough)
                    : null,
              ),
              subtitle: BlocBuilder<ExerciseWeightUnitCubit, String>(
                builder: (ctx, unit) => Text(
                  setPlanSummary(itemSets(item, state.sessionSetDefs[item.id]), unit, repsLabel: item.repsLabel) +
                      (item.notes == null ? '' : '\n${item.notes}'),
                ),
              ),
              trailing: (item.referenceUrl == null && item.mediaId == null) || isExpanded
                  ? null
                  : IconButton(
                      tooltip: 'Ver cómo se hace',
                      icon: Icon(IconsaxPlusBold.video_play, color: Theme.of(context).colorScheme.primary),
                      onPressed: () => showReferenceSheet(
                        context,
                        item.exerciseName,
                        url: item.referenceUrl,
                        mediaId: item.mediaId,
                      ),
                    ),
              onTap: isCompleted
                  ? null
                  : () {
                      if (!isExpanded) {
                        _initRowsIfNeeded(item, state);
                      }
                      setState(() {
                        _expandedItemId = isExpanded ? null : item.id;
                      });
                    },
            ),
            if (isExpanded) _buildExpandedPanel(context, state, item),
          ],
        ),
      ),
    );
  }

  Widget _buildFinishBar(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ElevatedButton.icon(
          onPressed: () {
            context
                .read<ExerciseBloc>()
                .add(ExerciseSessionEnded(sessionId: widget.sessionId));
            Navigator.of(context).pop();
          },
          icon: const Icon(Icons.flag),
          label: const Text('Finalizar sesión'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
        ),
      ),
    );
  }

  // ── Lógica de filas ────────────────────────────────────────────────────────

  /// Las series de la sesión para un ejercicio: del plan (con sus bajadas)
  /// y, si se retoma la sesión, lo que ya se guardó, unido por número de serie.
  void _initRowsIfNeeded(ExerciseRoutineItem item, ExerciseState state) {
    if (_itemRows.containsKey(item.id)) return;

    final defs = [...state.sessionSetDefs[item.id] ?? <ExerciseRoutineSetDef>[]]
      ..sort((a, b) => a.setNumber.compareTo(b.setNumber));
    final saved = {
      for (final s in state.sessionSets.where((s) => s.exerciseName == item.exerciseName)) s.setNumber: s,
    };
    final mainType = item.setType.startsWith('pyramid') ? 'pyramid' : 'normal';

    _SetRow row(int number, int reps, double? weight) {
      final log = saved[number];
      return _SetRow(
        setNumber: number,
        reps: log != null ? '${log.reps}' : (reps > 0 ? '$reps' : ''),
        weight: formatWeight(log != null ? log.weightKg : weight),
        savedId: log?.id,
      );
    }

    final groups = <_SetGroupRow>[];
    if (defs.isNotEmpty) {
      for (final def in defs) {
        final r = row(def.setNumber, def.reps, def.weightKg);
        if (def.dropOfSetNumber == null) {
          groups.add(_SetGroupRow(r, setType: mainType));
        } else if (groups.isNotEmpty) {
          groups.last.drops.add(r);
        }
      }
    } else {
      for (var i = 1; i <= item.sets; i++) {
        groups.add(_SetGroupRow(row(i, item.reps, item.weightKg), setType: mainType));
      }
    }

    // Series o bajadas extra que se guardaron fuera del plan.
    final known = {for (final g in groups) ...[g.main.setNumber, ...g.drops.map((d) => d.setNumber)]};
    final extras = saved.values.where((s) => !known.contains(s.setNumber)).toList()
      ..sort((a, b) => a.setNumber.compareTo(b.setNumber));
    for (final log in extras) {
      final r = row(log.setNumber, log.reps, log.weightKg);
      final parent = log.dropOfSetId == null
          ? null
          : groups.cast<_SetGroupRow?>().firstWhere((g) => g!.main.savedId == log.dropOfSetId, orElse: () => null);
      if (parent != null) {
        parent.drops.add(r);
      } else {
        groups.add(_SetGroupRow(r, setType: log.setType == 'drop' ? 'normal' : log.setType));
      }
    }

    _itemRows[item.id] = groups;
  }

  /// Marca como guardadas las filas que ya están en la base.
  void _syncSavedRows(ExerciseState state) {
    final routineId = state.activeSession?.routineId;
    if (routineId == null) return;
    final items = state.routineItemsByRoutine[routineId] ?? [];
    for (final entry in _itemRows.entries) {
      final item = items.cast<ExerciseRoutineItem?>().firstWhere((i) => i?.id == entry.key, orElse: () => null);
      if (item == null) continue;
      final saved = {
        for (final s in state.sessionSets.where((s) => s.exerciseName == item.exerciseName)) s.setNumber: s.id,
      };
      final pending = [
        for (final g in entry.value) ...[g.main, ...g.drops],
      ].where((r) => !r.saved && saved.containsKey(r.setNumber)).toList();
      if (pending.isEmpty) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          for (final r in pending) {
            r.savedId = saved[r.setNumber];
          }
        });
      });
    }
  }

  // ── Acciones ───────────────────────────────────────────────────────────────

  /// El siguiente número libre: series y bajadas se guardan numeradas en orden.
  int _nextSetNumber(List<_SetGroupRow> groups) {
    var max = 0;
    for (final g in groups) {
      for (final r in [g.main, ...g.drops]) {
        if (r.setNumber > max) max = r.setNumber;
      }
    }
    return max + 1;
  }

  /// Una serie extra igual a la última.
  void _addSet(ExerciseRoutineItem item) {
    final groups = _itemRows[item.id] ??= [];
    final last = groups.isEmpty ? null : groups.last.main;
    setState(() {
      groups.add(_SetGroupRow(
        _SetRow(
          setNumber: _nextSetNumber(groups),
          reps: last?.repsCtrl.text ?? '',
          weight: last?.weightCtrl.text ?? '',
        ),
        setType: groups.isEmpty ? 'normal' : groups.last.setType,
      ));
    });
  }

  /// Una bajada en la serie: 3 reps más y ~25 % menos peso que la fila
  /// anterior, como sugerencia que se corrige al hacerla.
  void _addDrop(List<_SetGroupRow> groups, _SetGroupRow group) {
    final prev = group.drops.isEmpty ? group.main : group.drops.last;
    final reps = int.tryParse(prev.repsCtrl.text.trim());
    final weight = _parseWeight(prev.weightCtrl.text);
    final step = context.read<ExerciseWeightUnitCubit>().state == 'kg' ? 2.5 : 5.0;
    setState(() {
      group.drops.add(_SetRow(
        setNumber: _nextSetNumber(groups),
        reps: reps == null ? '' : '${reps + 3}',
        weight: weight == null ? '' : formatWeight((weight * 0.75 / step).round() * step),
      ));
    });
  }

  /// Guarda la serie y sus bajadas con un solo toque. Si la serie ya estaba
  /// guardada, guarda las bajadas que se le agregaron después.
  void _saveGroup(ExerciseRoutineItem item, _SetGroupRow group) {
    final bloc = context.read<ExerciseBloc>();
    final drops = group.drops.where((d) => !d.saved).toList();
    if (!group.main.saved) {
      final reps = int.tryParse(group.main.repsCtrl.text.trim());
      if (reps == null) return;
      bloc.add(ExerciseSetLogged(
        sessionId: widget.sessionId,
        exerciseName: item.exerciseName,
        setNumber: group.main.setNumber,
        reps: reps,
        weightKg: _parseWeight(group.main.weightCtrl.text),
        setType: group.setType,
        drops: [
          for (final d in drops)
            (setNumber: d.setNumber, reps: int.parse(d.repsCtrl.text.trim()), weightKg: _parseWeight(d.weightCtrl.text)),
        ],
      ));
    } else {
      for (final d in drops) {
        bloc.add(ExerciseSetLogged(
          sessionId: widget.sessionId,
          exerciseName: item.exerciseName,
          setNumber: d.setNumber,
          reps: int.parse(d.repsCtrl.text.trim()),
          weightKg: _parseWeight(d.weightCtrl.text),
          setType: 'drop',
          dropOfSetId: group.main.savedId,
        ));
      }
    }
  }

  void _markItemCompleted(BuildContext context, ExerciseRoutineItem item) {
    context
        .read<ExerciseBloc>()
        .add(ExerciseItemCompleted(routineItemId: item.id));
    setState(() => _expandedItemId = null);
  }

  // ── Serie con sus bajadas ──────────────────────────────────────────────────

  Widget _buildGroup(
    BuildContext context,
    ExerciseRoutineItem item,
    List<_SetGroupRow> groups,
    int index,
    String unit,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final group = groups[index];
    final done = group.done;
    final canSave = !done &&
        (group.main.saved || int.tryParse(group.main.repsCtrl.text.trim()) != null) &&
        group.drops.where((d) => !d.saved).every((d) => int.tryParse(d.repsCtrl.text.trim()) != null);

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 4),
      decoration: BoxDecoration(
        color: done ? context.kc.gymWash : null,
        border: done ? null : Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: group.main.saved ? context.kc.success : cs.surfaceContainerHighest,
                child: Text(
                  '${index + 1}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: group.main.saved ? cs.onPrimary : cs.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _numberField(group.main.repsCtrl, readOnly: group.main.saved, label: 'Reps de la serie ${index + 1}')),
              const SizedBox(width: 8),
              Expanded(
                child: _numberField(group.main.weightCtrl,
                    readOnly: group.main.saved, decimal: true, label: 'Peso de la serie ${index + 1} en $unit'),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 48,
                height: 48,
                child: done
                    ? Icon(Icons.check_circle, color: context.kc.success, size: 28)
                    : IconButton(
                        tooltip: group.main.saved ? 'Guardar bajadas' : 'Marcar serie ${index + 1} como hecha',
                        onPressed: canSave ? () => _saveGroup(item, group) : null,
                        icon: const Icon(Icons.check_circle_outline, size: 28),
                        color: cs.primary,
                      ),
              ),
            ],
          ),
          for (final drop in group.drops)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 16),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    child: Icon(IconsaxPlusLinear.arrow_down_2, size: 16, color: context.kc.warning),
                  ),
                  Expanded(child: _numberField(drop.repsCtrl, readOnly: drop.saved, label: 'Reps de la bajada')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _numberField(drop.weightCtrl, readOnly: drop.saved, decimal: true, label: 'Peso de la bajada en $unit'),
                  ),
                  SizedBox(
                    width: 52,
                    child: drop.saved || done
                        ? null
                        : IconButton(
                            tooltip: 'Quitar bajada',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close, size: 18, color: cs.onSurfaceVariant),
                            onPressed: () {
                              setState(() => group.drops.remove(drop));
                              WidgetsBinding.instance.addPostFrameCallback((_) => drop.dispose());
                            },
                          ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: context.kc.warning, visualDensity: VisualDensity.compact),
              onPressed: () => _addDrop(groups, group),
              icon: const Icon(IconsaxPlusLinear.arrow_down_2, size: 16),
              label: const Text('Bajada'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _numberField(TextEditingController c, {required bool readOnly, required String label, bool decimal = false}) {
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      child: TextField(
        controller: c,
        readOnly: readOnly,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface),
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  // ── Panel expandido ────────────────────────────────────────────────────────

  Widget _buildExpandedPanel(
    BuildContext context,
    ExerciseState state,
    ExerciseRoutineItem item,
  ) {
    final groups = _itemRows[item.id] ?? [];
    final historical = [...state.sessionHistorical[item.exerciseName] ?? <ExerciseSetLog>[]]
      ..sort((a, b) => a.setNumber.compareTo(b.setNumber));
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: BlocBuilder<ExerciseWeightUnitCubit, String>(
        builder: (ctx, unit) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Cómo se hace: el video o la imagen que puso el usuario ──
            if (item.referenceUrl != null || item.mediaId != null) ...[
              const SizedBox(height: 4),
              ExerciseReference(url: item.referenceUrl, mediaId: item.mediaId),
              const SizedBox(height: 8),
            ],
            // ── Última sesión: cada serie con sus bajadas debajo ──
            const Divider(),
            if (historical.isNotEmpty) ...[
              Text('Última sesión', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              ..._historyLines(historical, unit, theme),
            ] else
              Text(
                'Primera vez con este ejercicio',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            const SizedBox(height: 8),
            if (groups.isEmpty)
              Text('Sin series configuradas', style: theme.textTheme.bodySmall)
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 4, 0),
                child: Row(
                  children: [
                    const SizedBox(width: 36, child: _ColumnLabel('Serie')),
                    const Expanded(child: _ColumnLabel('Reps')),
                    const SizedBox(width: 8),
                    Expanded(child: _ColumnLabel('Peso $unit')),
                    const SizedBox(width: 52, child: _ColumnLabel('Hecho')),
                  ],
                ),
              ),
              for (var i = 0; i < groups.length; i++) _buildGroup(context, item, groups, i, unit),
            ],

            // ── Botones de acción ─────────────────────────────────────────
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => _addSet(item),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Serie extra'),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: () => _markItemCompleted(context, item),
                  icon: const Icon(Icons.flag, size: 16),
                  label: const Text('Listo'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// "Serie 1: 10 × 60 kg" y, debajo, "↓ 12 × 45 kg" por cada bajada.
  List<Widget> _historyLines(List<ExerciseSetLog> sets, String unit, ThemeData theme) {
    String one(ExerciseSetLog s) => '${s.reps} reps${s.weightKg != null ? ' × ${formatWeight(s.weightKg)} $unit' : ''}';
    final mains = sets.where((s) => s.dropOfSetId == null && s.setType != 'drop').toList();
    final lines = <Widget>[];
    for (var i = 0; i < mains.length; i++) {
      lines.add(Text('Serie ${i + 1}: ${one(mains[i])}', style: theme.textTheme.bodySmall));
      for (final d in sets.where((s) => s.dropOfSetId == mains[i].id)) {
        lines.add(Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Text('↓ ${one(d)}', style: theme.textTheme.bodySmall?.copyWith(color: context.kc.warning)),
        ));
      }
    }
    return lines;
  }
}

double? _parseWeight(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

// ── Modelo local de filas ───────────────────────────────────────────────────

/// Una fila de la sesión: una serie o una bajada.
class _SetRow {
  _SetRow({required this.setNumber, String reps = '', String weight = '', this.savedId})
      : repsCtrl = TextEditingController(text: reps),
        weightCtrl = TextEditingController(text: weight);

  /// El número con que se guarda; las bajadas también llevan uno.
  final int setNumber;
  final TextEditingController repsCtrl;
  final TextEditingController weightCtrl;
  int? savedId;

  bool get saved => savedId != null;

  void dispose() {
    repsCtrl.dispose();
    weightCtrl.dispose();
  }
}

/// Una serie con las bajadas que salen de ella.
class _SetGroupRow {
  _SetGroupRow(this.main, {required this.setType});

  final _SetRow main;
  final String setType;
  final List<_SetRow> drops = [];

  bool get done => main.saved && drops.every((d) => d.saved);

  void dispose() {
    main.dispose();
    for (final d in drops) {
      d.dispose();
    }
  }
}

// ── Widgets auxiliares ──────────────────────────────────────────────────────

class _ColumnLabel extends StatelessWidget {
  final String text;
  const _ColumnLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        textAlign: TextAlign.center,
      );
}
