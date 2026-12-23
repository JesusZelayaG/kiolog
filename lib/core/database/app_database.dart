import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables/nutrition_tables.dart';
import 'tables/exercise_tables.dart';
import 'tables/water_sleep_tables.dart';
import 'tables/measurements_tables.dart';
import 'tables/achievements_tables.dart';
import 'tables/config_tables.dart';
import 'tables/user_modules_table.dart';
import 'tables/rewards_tables.dart';
import 'tables/shopping_tables.dart';

import '../dao/nutrition_dao.dart';
import '../dao/exercise_dao.dart';
import '../dao/water_sleep_dao.dart';
import '../dao/measurements_dao.dart';
import '../dao/config_dao.dart';
import '../dao/achievements_dao.dart';
import '../dao/user_profile_dao.dart';
import '../dao/user_modules_dao.dart';
import '../dao/rewards_dao.dart';
import '../dao/shopping_dao.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    // Nutrition
    MealPlans,
    MealPlanOptions,
    DailyMealLogs,
    MealPhotos,
    // Exercise
    ExercisePlans,
    ExerciseRoutines,
    ExerciseRoutineItems,
    ExerciseMedia,
    ExerciseRoutineSetDefs,
    DailyExerciseLogs,
    ExerciseSessionLogs,
    ExerciseSetLogs,
    CardioLogs,
    ExerciseConfig,
    // Water & Sleep
    DailyWaterLogs,
    SleepLogs,
    // Measurements
    WeightLogs,
    Measurements,
    ProgressMedia,
    Achievements,
    // Config
    WaterConfig,
    GymConfig,
    NotificationSettings,
    AiConfig,
    UserProfiles,
    // Modules
    UserModules,
    // Rewards
    MonthlyRewards,
    RewardSettings,
    // Lista de compras
    ShoppingStores,
    PantryProducts,
    ShoppingTrips,
    PurchaseItems,
    PriceSightings,
    StockEvents,
    ShoppingConfig,
  ],
  daos: [
    NutritionDao,
    ExerciseDao,
    WaterSleepDao,
    MeasurementsDao,
    ConfigDao,
    AchievementsDao,
    UserProfileDao,
    UserModulesDao,
    RewardsDao,
    ShoppingDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 20;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
      },
      onUpgrade: (m, from, to) async {
        if (from < 2) {
          await m.createTable(userProfiles);
        }
        if (from < 3) {
          await m.deleteTable('exercise_set_logs');
          await m.deleteTable('exercise_session_logs');
          await m.deleteTable('daily_exercise_logs');
          await m.deleteTable('exercise_routine_items');
          await m.deleteTable('exercise_routines');
          await m.createTable(exerciseRoutines);
          await m.createTable(exerciseRoutineItems);
          await m.createTable(dailyExerciseLogs);
          await m.createTable(exerciseSessionLogs);
          await m.createTable(exerciseSetLogs);
        }
        if (from < 4) {
          if (from >= 3) {
            await m.addColumn(
                exerciseRoutineItems, exerciseRoutineItems.setType);
            await m.addColumn(
                exerciseRoutineItems, exerciseRoutineItems.orderIndex);
            await m.addColumn(exerciseSetLogs, exerciseSetLogs.setType);
            await m.addColumn(
                exerciseSetLogs, exerciseSetLogs.dropOfSetId);
          }
          await m.createTable(exerciseRoutineSetDefs);
          await m.createTable(cardioLogs);
          await m.createTable(exerciseConfig);
        }
        if (from < 5) {
          await m.addColumn(mealPlans, mealPlans.periodStart);
          await m.addColumn(mealPlans, mealPlans.periodEnd);
          await m.addColumn(mealPlans, mealPlans.dailyMealGoal);
        }
        if (from < 6) {
          await m.createTable(userModules);
        }
        if (from < 7) {
          await m.addColumn(sleepLogs, sleepLogs.type);
        }
        if (from < 8) {
          await m.addColumn(exercisePlans, exercisePlans.periodStart);
          await m.addColumn(exercisePlans, exercisePlans.periodEnd);
          // Backfill periodStart from createdAt for existing rows
          await customStatement(
            'UPDATE exercise_plans SET period_start = created_at WHERE period_start IS NULL',
          );
        }
        if (from < 9) {
          await m.addColumn(exercisePlans, exercisePlans.weightUnit);
        }
        if (from < 10) {
          await m.addColumn(userProfiles, userProfiles.bodySex);
        }
        if (from < 11) {
          await m.addColumn(userProfiles, userProfiles.nextConsultationAt);
        }
        if (from < 12) {
          await m.addColumn(exerciseRoutineItems, exerciseRoutineItems.repsLabel);
          await m.addColumn(exerciseRoutineItems, exerciseRoutineItems.notes);
        }
        if (from < 13) {
          await m.createTable(monthlyRewards);
        }
        if (from < 14) {
          await m.createTable(rewardSettings);
        }
        if (from < 15) {
          await m.createTable(mealPhotos);
          await m.addColumn(mealPlanOptions, mealPlanOptions.photoId);
          await m.addColumn(dailyMealLogs, dailyMealLogs.photoId);
        }
        if (from < 16) {
          await m.addColumn(mealPlanOptions, mealPlanOptions.mealIcon);
        }
        if (from < 17) {
          await m.addColumn(exerciseRoutineItems, exerciseRoutineItems.referenceUrl);
        }
        if (from < 18) {
          await m.createTable(exerciseMedia);
          await m.addColumn(exerciseRoutineItems, exerciseRoutineItems.mediaId);
        }
        if (from < 19) {
          await m.createTable(progressMedia);
        }
        if (from < 20) {
          await m.createTable(shoppingStores);
          await m.createTable(pantryProducts);
          await m.createTable(shoppingTrips);
          await m.createTable(purchaseItems);
          await m.createTable(priceSightings);
          await m.createTable(stockEvents);
          await m.createTable(shoppingConfig);
        }
      },
    );
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'kiolog.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
