import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/exercise_library.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/l10n_extension.dart';
import '../../../../core/utils/ui_helpers.dart';
import '../../domain/entities/workout_entities.dart';
import '../cubit/routine_form_cubit.dart';
import '../cubit/routine_form_state.dart';

class RoutineFormPage extends StatelessWidget {
  const RoutineFormPage({
    this.routine,
    super.key,
  });

  final WorkoutRoutine? routine;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => serviceLocator<RoutineFormCubit>(
        param1: routine,
      ),
      child: const _RoutineFormPageContent(),
    );
  }
}

class _RoutineFormPageContent extends StatefulWidget {
  const _RoutineFormPageContent();

  @override
  State<_RoutineFormPageContent> createState() =>
      _RoutineFormPageContentState();
}

class _RoutineFormPageContentState extends State<_RoutineFormPageContent> {
  late final TextEditingController _routineNameController;

  @override
  void initState() {
    super.initState();
    final initialRoutine = context.read<RoutineFormCubit>().state.routine;
    _routineNameController = TextEditingController(text: initialRoutine.name);
  }

  @override
  void dispose() {
    _routineNameController.dispose();
    super.dispose();
  }

  String _translateValidationError(BuildContext context, String errorKey) {
    switch (errorKey) {
      case 'validation.emptyName':
        return context.l10n.errorEmptyName;
      case 'validation.noExercises':
        return context.l10n.errorNoExercises;
      case 'validation.emptySets':
        return context.l10n.errorEmptySets;
      default:
        return errorKey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RoutineFormCubit, RoutineFormState>(
      listener: (context, state) {
        if (state is RoutineFormStateSuccess) {
          context.showAppSnackBar(
            message: context.l10n.saveRoutineSuccess,
            type: SnackBarType.success,
          );
          context.pop();
        } else if (state is RoutineFormStateError) {
          context.showAppSnackBar(
            message: state.message,
            type: SnackBarType.error,
          );
        }
      },
      builder: (context, state) {
        final isSaving = state is RoutineFormStateSaving;

        return PopScope(
          canPop: !isSaving,
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                state.isNew
                    ? context.l10n.addRoutine
                    : context.l10n.editRoutine,
              ),
            ),
            body: isSaving
                ? const Center(child: CircularProgressIndicator())
                : _buildFormContent(context, state),
            floatingActionButton: isSaving
                ? null
                : FloatingActionButton.extended(
                    onPressed: () async {
                      final validationError =
                          await context.read<RoutineFormCubit>().saveRoutine();
                      if (validationError != null && context.mounted) {
                        final message = _translateValidationError(
                          context,
                          validationError,
                        );
                        context.showAppSnackBar(
                          message: message,
                          type: SnackBarType.error,
                        );
                      }
                    },
                    icon: const Icon(Icons.check_rounded),
                    label: Text(context.l10n.save),
                  ),
          ),
        );
      },
    );
  }

  Widget _buildFormContent(BuildContext context, RoutineFormState state) {
    final routine = state.routine;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          sliver: SliverToBoxAdapter(
            child: _buildRoutineNameField(context, routine),
          ),
        ),
        if (routine.exercises.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: _buildEmptyExercisesState(context),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverReorderableList(
              itemCount: routine.exercises.length,
              onReorder: (oldIndex, newIndex) {
                context
                    .read<RoutineFormCubit>()
                    .reorderExercises(oldIndex, newIndex);
              },
              proxyDecorator: (child, index, animation) {
                return Material(
                  color: Colors.transparent,
                  child: child,
                );
              },
              itemBuilder: (context, index) {
                final exercise = routine.exercises[index];
                return _ExerciseFormItem(
                  key: ValueKey(exercise.id),
                  exercise: exercise,
                  index: index,
                );
              },
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          sliver: SliverToBoxAdapter(
            child: _buildAddExerciseButton(context),
          ),
        ),
      ],
    );
  }

  Widget _buildRoutineNameField(BuildContext context, WorkoutRoutine routine) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return TextField(
      controller: _routineNameController,
      style: textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.bold,
      ),
      decoration: InputDecoration(
        labelText: context.l10n.routineName,
        hintText: context.l10n.routineNameHint,
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
      ),
      textCapitalization: TextCapitalization.sentences,
      onChanged: (value) => context.read<RoutineFormCubit>().updateName(value),
    );
  }

  Widget _buildEmptyExercisesState(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Icon(
              Icons.fitness_center_outlined,
              size: 48,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.noExercisesAdded,
              style: textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddExerciseButton(BuildContext context) {
    return FilledButton.tonal(
      onPressed: () => _showAddExerciseModal(context),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.add_rounded),
          const SizedBox(width: 8),
          Text(context.l10n.addExercise),
        ],
      ),
    );
  }

  void _showAddExerciseModal(BuildContext context) {
    final cubit = context.read<RoutineFormCubit>();
    final languageCode = Localizations.localeOf(context).languageCode;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (modalContext) {
        return _ExerciseSelectionModal(
          cubit: cubit,
          languageCode: languageCode,
        );
      },
    );
  }
}

class _ExerciseFormItem extends StatefulWidget {
  const _ExerciseFormItem({
    required this.exercise,
    required this.index,
    super.key,
  });

  final WorkoutExercise exercise;
  final int index;

  @override
  State<_ExerciseFormItem> createState() => _ExerciseFormItemState();
}

class _ExerciseFormItemState extends State<_ExerciseFormItem> {
  bool _isExpanded = true;
  late final TextEditingController _restTimeController;

  @override
  void initState() {
    super.initState();
    _restTimeController = TextEditingController(
      text: widget.exercise.restTimeSeconds == 0
          ? ''
          : widget.exercise.restTimeSeconds.toString(),
    );
  }

  @override
  void dispose() {
    _restTimeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            title: Text(
              widget.exercise.displayName(
                Localizations.localeOf(context).languageCode,
              ),
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.exercise.templateSets.isEmpty
                      ? context.l10n.noSetsAdded
                      : context.l10n.setsCount(widget.exercise.templateSets.length),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (widget.exercise.notes != null &&
                    widget.exercise.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.sticky_note_2_outlined,
                        size: 14,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          widget.exercise.notes!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon:
                      Icon(_isExpanded ? Icons.expand_less : Icons.expand_more),
                  onPressed: () {
                    setState(() {
                      _isExpanded = !_isExpanded;
                    });
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => _showDeleteExerciseConfirmation(context),
                ),
                ReorderableDragStartListener(
                  index: widget.index,
                  child: const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Icon(Icons.drag_handle_rounded),
                  ),
                ),
              ],
            ),
          ),
          if (_isExpanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildExerciseNotesField(context),
                  const SizedBox(height: 12),
                  _buildRestTimeField(context),
                  const SizedBox(height: 16),
                  if (widget.exercise.templateSets.isNotEmpty)
                    _buildSetsTable(context),
                  const SizedBox(height: 12),
                  _buildAddSetButton(context),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRestTimeField(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Icon(
          Icons.timer_outlined,
          size: 20,
          color: colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _restTimeController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: context.l10n.restTimeSeconds,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onChanged: (value) {
              final trimmedValue = value.trim();
              if (trimmedValue.isEmpty) {
                context.read<RoutineFormCubit>().updateExercise(
                      widget.exercise.id,
                      restTimeSeconds: 0,
                    );
                return;
              }

              final seconds = int.tryParse(value);
              if (seconds != null) {
                context.read<RoutineFormCubit>().updateExercise(
                      widget.exercise.id,
                      restTimeSeconds: seconds,
                    );
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildExerciseNotesField(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return TextFormField(
      key: ValueKey('exercise-notes-${widget.exercise.id}'),
      initialValue: widget.exercise.notes ?? '',
      textCapitalization: TextCapitalization.sentences,
      minLines: 2,
      maxLines: 4,
      decoration: InputDecoration(
        labelText: context.l10n.exerciseNotesLabel,
        hintText: context.l10n.exerciseNotesHint,
        alignLabelWithHint: true,
        prefixIcon: Icon(
          Icons.sticky_note_2_outlined,
          color: colorScheme.onSurfaceVariant,
        ),
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      onChanged: (value) {
        final trimmedValue = value.trim();
        context.read<RoutineFormCubit>().updateExercise(
              widget.exercise.id,
              notes: trimmedValue.isEmpty ? null : value,
            );
      },
    );
  }

  Widget _buildSetsTable(BuildContext context) {
    return Column(
      children: widget.exercise.templateSets.asMap().entries.map((entry) {
        final index = entry.key;
        final set = entry.value;
        return _SetFormRow(
          key: ValueKey(set.id),
          setNumber: index + 1,
          set: set,
          exerciseId: widget.exercise.id,
          totalSetsCount: widget.exercise.templateSets.length,
        );
      }).toList(),
    );
  }

  Widget _buildAddSetButton(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () {
        context.read<RoutineFormCubit>().addSet(widget.exercise.id);
      },
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text(context.l10n.addSet),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        textStyle: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }

  Future<void> _showDeleteExerciseConfirmation(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.removeExercise),
        content: Text(
          context.l10n.removeConfirmation(
            widget.exercise.displayName(
              Localizations.localeOf(context).languageCode,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.remove),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      context.read<RoutineFormCubit>().removeExercise(widget.exercise.id);
    }
  }
}

class _SetFormRow extends StatefulWidget {
  const _SetFormRow({
    required this.setNumber,
    required this.set,
    required this.exerciseId,
    required this.totalSetsCount,
    super.key,
  });

  final int setNumber;
  final WorkoutSet set;
  final String exerciseId;
  final int totalSetsCount;

  @override
  State<_SetFormRow> createState() => _SetFormRowState();
}

class _SetFormRowState extends State<_SetFormRow> {
  late final TextEditingController _value1Controller;
  late final TextEditingController _value2Controller;

  @override
  void initState() {
    super.initState();
    _value1Controller = TextEditingController(
      text: _formatControllerValue(widget.set.targetValue1),
    );
    _value2Controller = TextEditingController(
      text: _formatControllerValue(widget.set.targetValue2),
    );
  }

  @override
  void didUpdateWidget(covariant _SetFormRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController(_value1Controller, widget.set.targetValue1, widget.set.unit1);
    _syncController(_value2Controller, widget.set.targetValue2, widget.set.unit2);
  }

  @override
  void dispose() {
    _value1Controller.dispose();
    _value2Controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                widget.setNumber.toString(),
                style: textTheme.labelLarge?.copyWith(
                  color: colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _buildValueField(
                    context,
                    controller: _value1Controller,
                    label: 'Value 1',
                    value: widget.set.targetValue1,
                    unit: widget.set.unit1,
                    onValueChanged: (value) {
                      context.read<RoutineFormCubit>().updateSetValues(
                            exerciseId: widget.exerciseId,
                            setId: widget.set.id,
                            targetValue1: value,
                          );
                    },
                    onValueCleared: () {
                      context.read<RoutineFormCubit>().updateSetValues(
                            exerciseId: widget.exerciseId,
                            setId: widget.set.id,
                            clearTargetValue1: true,
                          );
                    },
                    onUnitChanged: (unit) {
                      context.read<RoutineFormCubit>().updateSetValues(
                            exerciseId: widget.exerciseId,
                            setId: widget.set.id,
                            unit1: unit,
                          );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildValueField(
                    context,
                    controller: _value2Controller,
                    label: 'Value 2',
                    value: widget.set.targetValue2,
                    unit: widget.set.unit2,
                    onValueChanged: (value) {
                      context.read<RoutineFormCubit>().updateSetValues(
                            exerciseId: widget.exerciseId,
                            setId: widget.set.id,
                            targetValue2: value,
                          );
                    },
                    onValueCleared: () {
                      context.read<RoutineFormCubit>().updateSetValues(
                            exerciseId: widget.exerciseId,
                            setId: widget.set.id,
                            clearTargetValue2: true,
                          );
                    },
                    onUnitChanged: (unit) {
                      context.read<RoutineFormCubit>().updateSetValues(
                            exerciseId: widget.exerciseId,
                            setId: widget.set.id,
                            unit2: unit,
                          );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: () {
              context
                  .read<RoutineFormCubit>()
                  .removeSet(widget.exerciseId, widget.set.id);
            },
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildValueField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required double? value,
    required WorkoutUnit? unit,
    required ValueChanged<double> onValueChanged,
    required VoidCallback onValueCleared,
    required ValueChanged<WorkoutUnit> onUnitChanged,
  }) {
    final isNoneUnit = unit == WorkoutUnit.none;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          enabled: !isNoneUnit,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            isDense: true,
            labelText: isNoneUnit ? null : _formatUnit(unit ?? WorkoutUnit.none),
            hintText: isNoneUnit ? '' : '0',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 8,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          onChanged: (text) {
            if (text.trim().isEmpty) {
              onValueCleared();
              return;
            }

            final parsedValue = double.tryParse(text);
            if (parsedValue != null) {
              onValueChanged(parsedValue);
            }
          },
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<WorkoutUnit>(
          initialValue: unit,
          isDense: true,
          isExpanded: true,
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 4,
              vertical: 4,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          items: _orderedWorkoutUnits.map((unit) {
            return DropdownMenuItem(
              value: unit,
              child: Text(
                _formatUnit(unit),
                style: Theme.of(context).textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (newUnit) {
            if (newUnit != null) {
              if (newUnit == WorkoutUnit.none) {
                controller.clear();
                onValueCleared();
              }
              onUnitChanged(newUnit);
            }
          },
        ),
      ],
    );
  }

  String _formatControllerValue(double? value) {
    if (value == null || value == 0) {
      return '';
    }

    return value.formatClean();
  }

  void _syncController(
    TextEditingController controller,
    double? value,
    WorkoutUnit? unit,
  ) {
    final nextText = unit == WorkoutUnit.none ? '' : _formatControllerValue(value);

    if (controller.text != nextText) {
      controller.value = controller.value.copyWith(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
        composing: TextRange.empty,
      );
    }
  }

  List<WorkoutUnit> get _orderedWorkoutUnits {
    return [
      ...WorkoutUnit.values.where((unit) => unit != WorkoutUnit.none),
      WorkoutUnit.none,
    ];
  }

  String _formatUnit(WorkoutUnit unit) {
    switch (unit) {
      case WorkoutUnit.kilograms:
        return context.l10n.unitKg;
      case WorkoutUnit.pounds:
        return context.l10n.unitLb;
      case WorkoutUnit.repetitions:
        return context.l10n.unitReps;
      case WorkoutUnit.seconds:
        return context.l10n.unitSeconds;
      case WorkoutUnit.minutes:
        return context.l10n.unitMinutes;
      case WorkoutUnit.kilometers:
        return context.l10n.unitKm;
      case WorkoutUnit.meters:
        return context.l10n.unitMeters;
      case WorkoutUnit.none:
        return context.l10n.unitNone;
      case WorkoutUnit.level:
        return context.l10n.unitLevel;
      case WorkoutUnit.incline:
        return context.l10n.unitIncline;
    }
  }
}

class _ExerciseSelectionModal extends StatefulWidget {
  const _ExerciseSelectionModal({
    required this.cubit,
    required this.languageCode,
  });

  final RoutineFormCubit cubit;
  final String languageCode;

  @override
  State<_ExerciseSelectionModal> createState() =>
      _ExerciseSelectionModalState();
}

class _ExerciseSelectionModalState extends State<_ExerciseSelectionModal> {
  late final TextEditingController _searchController;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: screenHeight * 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SearchBar(
                controller: _searchController,
                hintText: context.l10n.searchExercises,
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 16),
                ),
                backgroundColor: WidgetStatePropertyAll(
                  colorScheme.surfaceContainerHighest,
                ),
                surfaceTintColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                elevation: const WidgetStatePropertyAll(0),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                hintStyle: WidgetStatePropertyAll(
                  textTheme.bodyLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                textStyle: WidgetStatePropertyAll(
                  textTheme.bodyLarge?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
                leading: Icon(
                  Icons.search_rounded,
                  color: colorScheme.onSurfaceVariant,
                ),
                trailing: [
                  if (_searchQuery.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        setState(() {
                          _searchController.clear();
                          _searchQuery = '';
                        });
                      },
                    ),
                ],
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value.trim();
                  });
                },
              ),
            ),
            Expanded(
              child: FutureBuilder(
                future: _searchQuery.isEmpty
                    ? widget.cubit.getLibraryExercises()
                    : widget.cubit.searchLibraryExercises(
                        _searchQuery,
                        widget.languageCode,
                      ),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }

                  final exercises = snapshot.data?.fold(
                        (failure) => <dynamic>[],
                        (exercises) => exercises,
                      ) ??
                      [];

                  final items = <Widget>[];

                  if (_searchQuery.isNotEmpty) {
                    items.add(
                      ListTile(
                        leading: Icon(
                          Icons.add_circle_outline_rounded,
                          color: colorScheme.primary,
                        ),
                        title: Text(
                          context.l10n.addCustomExercise(_searchQuery),
                          style: TextStyle(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onTap: () {
                          widget.cubit.addExercise(_searchQuery);
                          Navigator.pop(context);
                        },
                      ),
                    );

                    if (exercises.isNotEmpty) {
                      items.add(
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: Text(
                            context.l10n.searchHelper,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                      );
                    }
                  }

                  items.addAll(
                    exercises.map((exercise) {
                      final exerciseName =
                          exercise.getLocalizedName(widget.languageCode);
                      return ListTile(
                        leading: Icon(
                          Icons.fitness_center_rounded,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        title: Text(exerciseName),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onTap: () {
                          // The canonical name is what makes this exercise
                          // follow the app's language later; the displayed text
                          // is only a snapshot of how it looked when added.
                          widget.cubit.addExercise(
                            exerciseName,
                            canonicalName: ExerciseLibrary.canonicalNameFor(
                              exercise.name,
                            ),
                          );
                          Navigator.pop(context);
                        },
                      );
                    }),
                  );

                  if (items.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            size: 64,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _searchQuery.isEmpty
                                ? context.l10n.searchHelper
                                : context.l10n.noExercisesAdded,
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: items,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
