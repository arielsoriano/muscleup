import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:muscleup/features/settings/data/training_defaults_repository.dart';
import 'package:muscleup/features/workout/data/datasources/local/workout_database.dart';
import 'package:muscleup/features/workout/data/datasources/remote/firestore_workout_remote_data_source.dart';
import 'package:muscleup/features/workout/data/repositories/workout_repository_impl.dart';
import 'package:muscleup/features/workout/domain/entities/workout_entities.dart';
import 'package:muscleup/features/workout/domain/usecases/delete_session_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/get_logs_for_session_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/get_routine_by_id_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/get_session_by_id_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/save_routine_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/save_session_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/save_set_log_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/update_routine_order_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/watch_routines_usecase.dart';
import 'package:muscleup/features/workout/domain/usecases/watch_sessions_usecase.dart';
import 'package:muscleup/features/workout/presentation/cubit/active_workout_cubit.dart';
import 'package:muscleup/features/workout/presentation/cubit/active_workout_state.dart';
import 'package:muscleup/features/workout/presentation/cubit/dashboard_cubit.dart';
import 'package:muscleup/features/workout/presentation/cubit/dashboard_state.dart';
import 'package:muscleup/features/workout/presentation/cubit/routine_form_cubit.dart';
import 'package:muscleup/features/workout/presentation/services/rest_timer_service.dart';

void main() {
  late AppDatabase database;
  late WorkoutRepositoryImpl repository;
  late TrainingDefaultsRepository defaultsRepository;

  setUp(() async {
    database = AppDatabase.forExecutor(NativeDatabase.memory());
    repository = WorkoutRepositoryImpl(database);
    await database.select(database.libraryExercises).get();

    defaultsRepository = TrainingDefaultsRepository(
      database: database,
      workoutRemoteDataSource: NoopWorkoutRemoteDataSource(),
    );
  });

  tearDown(() async {
    await database.close();
  });

  WorkoutRoutine buildSampleRoutine() {
    return const WorkoutRoutine(
      id: 'routine-1',
      name: 'Push Day',
      sortOrder: 0,
      exercises: [
        WorkoutExercise(
          id: 'ex-1',
          name: 'Bench Press',
          canonicalName: 'Bench Press',
          sortOrder: 0,
          restTimeSeconds: 120,
          templateSets: [
            WorkoutSet(
              id: 'set-1',
              sortOrder: 0,
              targetValue1: 80,
              targetValue2: 8,
              unit1: WorkoutUnit.kilograms,
              unit2: WorkoutUnit.repetitions,
            ),
          ],
        ),
        WorkoutExercise(
          id: 'ex-2',
          name: 'Incline Dumbbell Press',
          canonicalName: 'Incline Dumbbell Press',
          sortOrder: 1,
          restTimeSeconds: 90,
          templateSets: [
            WorkoutSet(
              id: 'set-2',
              sortOrder: 0,
              targetValue1: 24,
              targetValue2: 10,
              unit1: WorkoutUnit.kilograms,
              unit2: WorkoutUnit.repetitions,
            ),
          ],
        ),
        WorkoutExercise(
          id: 'ex-3',
          name: 'Tricep Pushdown',
          canonicalName: 'Tricep Pushdown',
          sortOrder: 2,
          restTimeSeconds: 60,
          templateSets: [
            WorkoutSet(
              id: 'set-3',
              sortOrder: 0,
              targetValue1: 30,
              targetValue2: 12,
              unit1: WorkoutUnit.kilograms,
              unit2: WorkoutUnit.repetitions,
            ),
          ],
        ),
      ],
    );
  }

  test(
    'updateExerciseOrder persists new sortOrder locally, keeps sets intact, and enqueues outbox updates',
    () async {
      final routine = buildSampleRoutine();
      await repository.saveRoutine(routine);
      await database.delete(database.outboxChanges).go();

      final reordered = [
        routine.exercises[2],
        routine.exercises[0],
        routine.exercises[1],
      ];

      final updateResult = await repository.updateExerciseOrder(
        routine.id,
        reordered,
      );
      expect(updateResult.isLeft, isFalse);

      final loadedResult = await repository.getRoutineById(routine.id);
      final loaded = loadedResult.fold(
        (failure) => throw Exception(failure),
        (r) => r,
      );

      expect(
        loaded.exercises.map((e) => e.id).toList(),
        ['ex-3', 'ex-1', 'ex-2'],
      );
      expect(
        loaded.exercises.map((e) => e.sortOrder).toList(),
        [0, 1, 2],
      );
      expect(loaded.exercises[0].templateSets.single.targetValue1, 30);
      expect(loaded.exercises[1].templateSets.single.targetValue1, 80);
      expect(loaded.exercises[2].templateSets.single.targetValue1, 24);

      final outboxRows = await database.select(database.outboxChanges).get();
      expect(outboxRows, hasLength(3));
      expect(
        outboxRows.every(
          (row) => row.entityType == 'exercise' && row.operation == 'update',
        ),
        isTrue,
      );

      final sortOrderById = <String, int>{
        for (final row in outboxRows)
          row.entityId:
              (jsonDecode(row.payloadJson) as Map<String, dynamic>)['sortOrder']
                  as int,
      };
      expect(sortOrderById, {'ex-3': 0, 'ex-1': 1, 'ex-2': 2});
    },
  );

  test(
    'RoutineFormCubit.reorderExercises reorders exercises, normalizes sortOrder, and saves',
    () async {
      final routine = buildSampleRoutine();
      final cubit = RoutineFormCubit(
        routine: routine,
        saveRoutineUseCase: SaveRoutineUseCase(repository),
        repository: repository,
        trainingDefaultsRepository: defaultsRepository,
      );
      addTearDown(cubit.close);

      cubit.reorderExercises(0, 3);

      expect(
        cubit.state.routine.exercises.map((e) => e.id).toList(),
        ['ex-2', 'ex-3', 'ex-1'],
      );
      expect(
        cubit.state.routine.exercises.map((e) => e.sortOrder).toList(),
        [0, 1, 2],
      );

      final validationError = await cubit.saveRoutine();
      expect(validationError, isNull);

      final loadedResult = await repository.getRoutineById(routine.id);
      final loaded = loadedResult.fold(
        (failure) => throw Exception(failure),
        (r) => r,
      );
      expect(
        loaded.exercises.map((e) => e.id).toList(),
        ['ex-2', 'ex-3', 'ex-1'],
      );
    },
  );

  test(
    'ActiveWorkoutCubit.reorderExercises reorders pending exercises and persists to Drift and outbox',
    () async {
      final routine = buildSampleRoutine();
      await repository.saveRoutine(routine);
      await database.delete(database.outboxChanges).go();

      final restTimerService = RestTimerService();
      addTearDown(restTimerService.dispose);

      final cubit = ActiveWorkoutCubit(
        routineId: routine.id,
        routine: routine,
        repository: repository,
        getRoutineByIdUseCase: GetRoutineByIdUseCase(repository),
        getSessionByIdUseCase: GetSessionByIdUseCase(repository),
        saveSessionUseCase: SaveSessionUseCase(repository),
        saveSetLogUseCase: SaveSetLogUseCase(repository),
        getLogsForSessionUseCase: GetLogsForSessionUseCase(repository),
        restTimerService: restTimerService,
      );
      addTearDown(cubit.close);

      // Wait until initial session creation completes.
      await expectLater(
        cubit.stream,
        emitsThrough(isA<ActiveWorkoutStateTracking>()),
      );

      // Complete ex-2 so pending list is [ex-1, ex-3] and completed is [ex-2].
      final trackingBefore = cubit.state as ActiveWorkoutStateTracking;
      final ex2Log = trackingBefore.setLogs.firstWhere(
        (log) => log.workoutExerciseId == 'ex-2',
      );
      cubit.updateSetLog(ex2Log.copyWith(isCompleted: true));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await database.delete(database.outboxChanges).go();

      // Reorder pending exercises: move ex-3 (index 1) before ex-1 (index 0).
      await cubit.reorderExercises(1, 0);

      final trackingAfter = cubit.state as ActiveWorkoutStateTracking;
      expect(
        trackingAfter.routine.exercises.map((e) => e.id).toList(),
        ['ex-3', 'ex-2', 'ex-1'],
      );
      expect(
        trackingAfter.routine.exercises.map((e) => e.sortOrder).toList(),
        [0, 1, 2],
      );

      final loadedResult = await repository.getRoutineById(routine.id);
      final loaded = loadedResult.fold(
        (failure) => throw Exception(failure),
        (r) => r,
      );
      expect(
        loaded.exercises.map((e) => e.id).toList(),
        ['ex-3', 'ex-2', 'ex-1'],
      );

      final outboxRows = await database.select(database.outboxChanges).get();
      expect(
        outboxRows
            .where((row) => row.entityType == 'exercise' && row.operation == 'update')
            .length,
        3,
      );
    },
  );

  test(
    'DashboardCubit.reorderRoutines reorders routines, persists to Drift, and enqueues outbox updates',
    () async {
      await repository.saveRoutine(
        const WorkoutRoutine(
          id: 'r-1',
          name: 'Push',
          sortOrder: 0,
          exercises: [],
        ),
      );
      await repository.saveRoutine(
        const WorkoutRoutine(
          id: 'r-2',
          name: 'Pull',
          sortOrder: 1,
          exercises: [],
        ),
      );
      await repository.saveRoutine(
        const WorkoutRoutine(
          id: 'r-3',
          name: 'Legs',
          sortOrder: 2,
          exercises: [],
        ),
      );
      await database.delete(database.outboxChanges).go();

      final cubit = DashboardCubit(
        watchRoutinesUseCase: WatchRoutinesUseCase(repository),
        watchSessionsUseCase: WatchSessionsUseCase(repository),
        deleteSessionUseCase: DeleteSessionUseCase(repository),
        updateRoutineOrderUseCase: UpdateRoutineOrderUseCase(repository),
      );
      addTearDown(cubit.close);

      await expectLater(
        cubit.stream,
        emitsThrough(
          isA<DashboardStateSuccess>().having(
            (s) => s.routines.length,
            'routines.length',
            3,
          ),
        ),
      );

      await cubit.reorderRoutines(2, 0);

      expect(
        cubit.state.routines.map((r) => r.id).toList(),
        ['r-3', 'r-1', 'r-2'],
      );
      expect(
        cubit.state.routines.map((r) => r.sortOrder).toList(),
        [0, 1, 2],
      );

      final persisted = (await repository.watchRoutines().first).fold(
        (failure) => throw Exception(failure),
        (routines) => routines,
      );
      expect(
        persisted.map((r) => r.id).toList(),
        ['r-3', 'r-1', 'r-2'],
      );
      expect(
        persisted.map((r) => r.sortOrder).toList(),
        [0, 1, 2],
      );

      final outboxRows = await database.select(database.outboxChanges).get();
      final routineUpdates = outboxRows
          .where((row) => row.entityType == 'routine' && row.operation == 'update')
          .toList();
      expect(routineUpdates, hasLength(3));

      final sortOrderById = <String, int>{
        for (final row in routineUpdates)
          row.entityId:
              (jsonDecode(row.payloadJson) as Map<String, dynamic>)['sortOrder']
                  as int,
      };
      expect(sortOrderById, {'r-3': 0, 'r-1': 1, 'r-2': 2});
    },
  );
}
