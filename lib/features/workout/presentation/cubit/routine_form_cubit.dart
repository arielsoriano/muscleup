import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../settings/data/training_defaults_repository.dart';
import '../../domain/entities/workout_entities.dart';
import '../../domain/repositories/workout_repository.dart';
import '../../domain/usecases/save_routine_usecase.dart';
import 'routine_form_state.dart';

class RoutineFormCubit extends Cubit<RoutineFormState> {
  RoutineFormCubit({
    WorkoutRoutine? routine,
    required SaveRoutineUseCase saveRoutineUseCase,
    required WorkoutRepository repository,
    required TrainingDefaultsRepository trainingDefaultsRepository,
  })  : _saveRoutineUseCase = saveRoutineUseCase,
        _repository = repository,
        _trainingDefaultsRepository = trainingDefaultsRepository,
        super(
          RoutineFormState.editing(
            routine: routine ??
                WorkoutRoutine(
                  id: const Uuid().v4(),
                  name: '',
                  sortOrder: 0,
                  exercises: [],
                ),
            isNew: routine == null,
          ),
        );

  final TrainingDefaultsRepository _trainingDefaultsRepository;

  final SaveRoutineUseCase _saveRoutineUseCase;
  final WorkoutRepository _repository;
  final _uuid = const Uuid();

  void updateName(String name) {
    final currentRoutine = state.routine;
    emit(
      RoutineFormState.editing(
        routine: currentRoutine.copyWith(name: name),
        isNew: state.isNew,
      ),
    );
  }

  /// Adds an exercise to the routine being edited.
  ///
  /// [canonicalName] links the exercise to its catalog entry so its name can be
  /// re-rendered in whatever language the app is set to later. It is null for
  /// an exercise the user typed in themselves, which keeps [exerciseName] as
  /// written.
  Future<void> addExercise(String exerciseName, {String? canonicalName}) async {
    final defaults = await _trainingDefaultsRepository.getLocalDefaults();
    final newExercise = WorkoutExercise(
      id: _uuid.v4(),
      name: exerciseName,
      canonicalName: canonicalName,
      sortOrder: state.routine.exercises.length,
      notes: null,
      restTimeSeconds: defaults.defaultRestSeconds ?? 0,
      templateSets: [
        WorkoutSet(
          id: _uuid.v4(),
          sortOrder: 0,
          targetValue1: defaults.defaultWeight,
          targetValue2: defaults.defaultRepetitions?.toDouble(),
          unit1: WorkoutUnit.kilograms,
          unit2: WorkoutUnit.repetitions,
        ),
      ],
    );

    final updatedExercises = List<WorkoutExercise>.from(state.routine.exercises)
      ..add(newExercise);

    emit(
      RoutineFormState.editing(
        routine: state.routine.copyWith(exercises: updatedExercises),
        isNew: state.isNew,
      ),
    );

    _repository.saveLibraryExercise(exerciseName);
  }

  void removeExercise(String exerciseId) {
    final currentRoutine = state.routine;
    final updatedExercises = currentRoutine.exercises
        .where((exercise) => exercise.id != exerciseId)
        .toList();

    final reorderedExercises = _reorderList(updatedExercises);

    emit(
      RoutineFormState.editing(
        routine: currentRoutine.copyWith(exercises: reorderedExercises),
        isNew: state.isNew,
      ),
    );
  }

  void reorderExercises(int oldIndex, int newIndex) {
    final currentRoutine = state.routine;
    final exercises = List<WorkoutExercise>.from(currentRoutine.exercises);
    if (oldIndex < 0 || oldIndex >= exercises.length) return;
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    if (newIndex < 0 || newIndex >= exercises.length) return;
    if (oldIndex == newIndex) return;

    final moved = exercises.removeAt(oldIndex);
    exercises.insert(newIndex, moved);
    final reorderedExercises = _reorderList(exercises);

    emit(
      RoutineFormState.editing(
        routine: currentRoutine.copyWith(exercises: reorderedExercises),
        isNew: state.isNew,
      ),
    );
  }

  void updateExercise(
    String exerciseId, {
    String? name,
    String? notes,
    int? restTimeSeconds,
  }) {
    final currentRoutine = state.routine;
    final updatedExercises = currentRoutine.exercises.map((exercise) {
      if (exercise.id == exerciseId) {
        return exercise.copyWith(
          name: name ?? exercise.name,
          notes: notes ?? exercise.notes,
          restTimeSeconds: restTimeSeconds ?? exercise.restTimeSeconds,
        );
      }
      return exercise;
    }).toList();

    emit(
      RoutineFormState.editing(
        routine: currentRoutine.copyWith(exercises: updatedExercises),
        isNew: state.isNew,
      ),
    );
  }

  Future<void> addSet(String exerciseId) async {
    final defaults = await _trainingDefaultsRepository.getLocalDefaults();
    final currentRoutine = state.routine;
    final updatedExercises = currentRoutine.exercises.map((exercise) {
      if (exercise.id == exerciseId) {
        final previousSet =
            exercise.templateSets.isNotEmpty ? exercise.templateSets.last : null;

        final newSet = WorkoutSet(
          id: _uuid.v4(),
          sortOrder: exercise.templateSets.length,
          targetValue1: previousSet?.targetValue1 ?? defaults.defaultWeight,
          targetValue2:
              previousSet?.targetValue2 ?? defaults.defaultRepetitions?.toDouble(),
          unit1: previousSet?.unit1 ?? WorkoutUnit.kilograms,
          unit2: previousSet?.unit2 ?? WorkoutUnit.repetitions,
        );
        return exercise.copyWith(
          templateSets: [...exercise.templateSets, newSet],
        );
      }
      return exercise;
    }).toList();

    emit(
      RoutineFormState.editing(
        routine: currentRoutine.copyWith(exercises: updatedExercises),
        isNew: state.isNew,
      ),
    );
  }

  void removeSet(String exerciseId, String setId) {
    final currentRoutine = state.routine;
    final updatedExercises = currentRoutine.exercises.map((exercise) {
      if (exercise.id == exerciseId) {
        final updatedSets =
            exercise.templateSets.where((set) => set.id != setId).toList();
        final reorderedSets = _reorderList(updatedSets);
        return exercise.copyWith(templateSets: reorderedSets);
      }
      return exercise;
    }).toList();

    emit(
      RoutineFormState.editing(
        routine: currentRoutine.copyWith(exercises: updatedExercises),
        isNew: state.isNew,
      ),
    );
  }

  void updateSetValues({
    required String exerciseId,
    required String setId,
    double? targetValue1,
    double? targetValue2,
    WorkoutUnit? unit1,
    WorkoutUnit? unit2,
    bool clearTargetValue1 = false,
    bool clearTargetValue2 = false,
  }) {
    final currentRoutine = state.routine;
    final updatedExercises = currentRoutine.exercises.map((exercise) {
      if (exercise.id == exerciseId) {
        final updatedSets = exercise.templateSets.map((set) {
          if (set.id == setId) {
            return set.copyWith(
              targetValue1: clearTargetValue1
                  ? null
                  : (targetValue1 ?? set.targetValue1),
              targetValue2: clearTargetValue2
                  ? null
                  : (targetValue2 ?? set.targetValue2),
              unit1: unit1 ?? set.unit1,
              unit2: unit2 ?? set.unit2,
            );
          }
          return set;
        }).toList();
        return exercise.copyWith(templateSets: updatedSets);
      }
      return exercise;
    }).toList();

    emit(
      RoutineFormState.editing(
        routine: currentRoutine.copyWith(exercises: updatedExercises),
        isNew: state.isNew,
      ),
    );
  }

  Future<String?> saveRoutine() async {
    if (state.routine.name.trim().isEmpty) {
      return 'validation.emptyName';
    }

    if (state.routine.exercises.isEmpty) {
      return 'validation.noExercises';
    }

    emit(
      RoutineFormState.saving(
        routine: state.routine,
        isNew: state.isNew,
      ),
    );

    final result = await _saveRoutineUseCase(
      SaveRoutineParams(routine: state.routine),
    );

    result.fold(
      (failure) {
        emit(
          RoutineFormState.error(
            routine: state.routine,
            isNew: state.isNew,
            message: _mapFailureToMessage(failure),
          ),
        );
      },
      (_) {
        emit(
          RoutineFormState.success(
            routine: state.routine,
          ),
        );
      },
    );

    return null;
  }

  Future<Either<Failure, List<LibraryExerciseEntity>>>
      getLibraryExercises() async {
    return await _repository.getLibraryExercises();
  }

  Future<Either<Failure, List<LibraryExerciseEntity>>> searchLibraryExercises(
    String query,
    String languageCode,
  ) async {
    return await _repository.searchLibraryExercises(
      query,
      languageCode,
    );
  }

  List<T> _reorderList<T>(List<T> items) {
    return items.asMap().entries.map((entry) {
      final index = entry.key;
      final item = entry.value;

      if (item is WorkoutExercise) {
        return item.copyWith(sortOrder: index) as T;
      } else if (item is WorkoutSet) {
        return item.copyWith(sortOrder: index) as T;
      }
      return item;
    }).toList();
  }

  String _mapFailureToMessage(Failure failure) {
    if (failure is DatabaseFailure) {
      return failure.message;
    } else if (failure is UnexpectedFailure) {
      return failure.message;
    } else {
      return 'An unexpected error occurred';
    }
  }
}
