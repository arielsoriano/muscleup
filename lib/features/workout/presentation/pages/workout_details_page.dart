import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/utils/l10n_extension.dart';
import '../../../../core/utils/ui_helpers.dart';
import '../../domain/entities/workout_entities.dart';
import '../../domain/repositories/workout_repository.dart';
import '../../domain/usecases/get_routine_by_id_usecase.dart';

class WorkoutDetailsPage extends StatefulWidget {
  const WorkoutDetailsPage({
    required this.routineId,
    super.key,
  });

  final String routineId;

  @override
  State<WorkoutDetailsPage> createState() => _WorkoutDetailsPageState();
}

class _WorkoutDetailsPageState extends State<WorkoutDetailsPage> {
  WorkoutRoutine? _routine;
  bool _isLoading = true;
  bool _hasError = false;
  final Set<String> _expandedExerciseIds = <String>{};

  @override
  void initState() {
    super.initState();
    _loadRoutine();
  }

  Future<void> _loadRoutine() async {
    final result = await serviceLocator<GetRoutineByIdUseCase>()(
      GetRoutineByIdParams(id: widget.routineId),
    );

    if (!mounted) return;

    result.fold(
      (failure) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      },
      (routine) {
        setState(() {
          _routine = routine;
          _isLoading = false;
          _hasError = false;
        });
      },
    );
  }

  Future<void> _onReorderExercises(int oldIndex, int newIndex) async {
    final routine = _routine;
    if (routine == null) return;

    final exercises = List<WorkoutExercise>.from(routine.exercises);
    if (oldIndex < 0 || oldIndex >= exercises.length) return;
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    if (newIndex < 0 || newIndex >= exercises.length) return;
    if (oldIndex == newIndex) return;

    final moved = exercises.removeAt(oldIndex);
    exercises.insert(newIndex, moved);
    final normalized = List<WorkoutExercise>.generate(
      exercises.length,
      (index) => exercises[index].copyWith(sortOrder: index),
    );

    setState(() {
      _routine = routine.copyWith(exercises: normalized);
    });

    await serviceLocator<WorkoutRepository>().updateExerciseOrder(
      routine.id,
      normalized,
    );
  }

  Future<void> _startRoutine(
    BuildContext context,
    WorkoutRoutine routine,
  ) async {
    final result = await serviceLocator<WorkoutRepository>()
        .getLatestActiveSessionForRoutine(routine.id);

    if (!context.mounted) return;

    result.fold(
      (_) {
        context.push(
          AppRoutes.activeWorkout,
          extra: {'routine': routine},
        );
      },
      (activeSession) {
        if (activeSession != null) {
          context.showAppSnackBar(
            message: context.l10n.routineAlreadyActive(routine.name),
            type: SnackBarType.info,
          );

          context.push(
            AppRoutes.activeWorkout,
            extra: {
              'routine': routine,
              'sessionId': activeSession.id,
            },
          );
          return;
        }

        context.push(
          AppRoutes.activeWorkout,
          extra: {'routine': routine},
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.routineDetailsTitle),
        ),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    final routine = _routine;
    if (_hasError || routine == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.routineDetailsTitle),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                context.l10n.errorLoading,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.pop(),
                child: Text(context.l10n.back),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(routine.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_rounded),
            onPressed: () async {
              await context.push(
                AppRoutes.editRoutinePath(routine.id),
                extra: routine,
              );
              if (mounted) {
                await _loadRoutine();
              }
            },
            tooltip: context.l10n.editRoutine,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: routine.exercises.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.fitness_center_outlined,
                            size: 64,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            context.l10n.noExercisesInRoutine,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: routine.exercises.length,
                    buildDefaultDragHandles: false,
                    proxyDecorator: (child, index, animation) {
                      return Material(
                        color: Colors.transparent,
                        child: child,
                      );
                    },
                    onReorder: _onReorderExercises,
                    itemBuilder: (context, index) {
                      final exercise = routine.exercises[index];
                      return Card(
                        key: ValueKey('detail-exercise-${exercise.id}'),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ExpansionTile(
                          initiallyExpanded:
                              _expandedExerciseIds.contains(exercise.id),
                          onExpansionChanged: (expanded) {
                            setState(() {
                              if (expanded) {
                                _expandedExerciseIds.add(exercise.id);
                              } else {
                                _expandedExerciseIds.remove(exercise.id);
                              }
                            });
                          },
                          title: Text(
                            exercise.displayName(
                              Localizations.localeOf(context).languageCode,
                            ),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          subtitle: Text(
                            '${exercise.templateSets.length} ${context.l10n.sets}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _expandedExerciseIds.contains(exercise.id)
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                              ),
                              const SizedBox(width: 8),
                              ReorderableDragStartListener(
                                index: index,
                                child: const Padding(
                                  padding: EdgeInsets.only(left: 4),
                                  child: Icon(Icons.drag_handle_rounded),
                                ),
                              ),
                            ],
                          ),
                          children: [
                            if (exercise.notes != null &&
                                exercise.notes!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outlineVariant,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        context.l10n.notes,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        exercise.notes!,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (exercise.templateSets.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Column(
                                  children: exercise.templateSets
                                      .asMap()
                                      .entries
                                      .map((entry) {
                                    final setIndex = entry.key + 1;
                                    final set = entry.value;
                                    return Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 8,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 32,
                                            height: 32,
                                            decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primaryContainer,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Center(
                                              child: Text(
                                                setIndex.toString(),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelLarge
                                                    ?.copyWith(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onPrimaryContainer,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Builder(
                                            builder: (context) {
                                              final parts = <String>[];

                                              if (set.unit1 != null &&
                                                  set.unit1 !=
                                                      WorkoutUnit.none) {
                                                final value = set.targetValue1
                                                        ?.formatClean() ??
                                                    '0';
                                                final unit = _formatUnit(
                                                  set.unit1,
                                                );
                                                parts.add('$value $unit');
                                              }

                                              if (set.unit2 != null &&
                                                  set.unit2 !=
                                                      WorkoutUnit.none) {
                                                final value = set.targetValue2
                                                        ?.formatClean() ??
                                                    '0';
                                                final unit = _formatUnit(
                                                  set.unit2,
                                                );
                                                parts.add('$value $unit');
                                              }

                                              return Text(
                                                parts.isEmpty
                                                    ? '-'
                                                    : parts.join(' \u00d7 '),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyLarge,
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                8,
                                16,
                                0,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () => context.push(
                                    AppRoutes.exerciseProgress,
                                    extra: {
                                      'workoutExerciseId': exercise.id,
                                      'exerciseName': exercise.displayName(
                                        Localizations.localeOf(context)
                                            .languageCode,
                                      ),
                                    },
                                  ),
                                  icon: const Icon(
                                    Icons.show_chart_rounded,
                                    size: 18,
                                  ),
                                  label: Text(context.l10n.viewProgress),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.tonal(
                onPressed: routine.exercises.isEmpty
                    ? null
                    : () => _startRoutine(context, routine),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 56),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.play_arrow_rounded),
                    const SizedBox(width: 8),
                    // The routine name is user input and the surrounding
                    // wording is longer in several languages, so the label
                    // has to be allowed to shrink instead of overflowing
                    // the row.
                    Flexible(
                      child: Text(
                        context.l10n.startRoutineName(routine.name),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatUnit(WorkoutUnit? unit) {
    if (unit == null) return '';

    switch (unit) {
      case WorkoutUnit.kilograms:
        return 'kg';
      case WorkoutUnit.pounds:
        return 'lb';
      case WorkoutUnit.repetitions:
        return 'reps';
      case WorkoutUnit.seconds:
        return 's';
      case WorkoutUnit.minutes:
        return 'min';
      case WorkoutUnit.kilometers:
        return 'km';
      case WorkoutUnit.meters:
        return 'm';
      case WorkoutUnit.none:
        return '';
      case WorkoutUnit.level:
        return 'level';
      case WorkoutUnit.incline:
        return 'incline';
    }
  }
}
