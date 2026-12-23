import 'package:kiolog/core/domain/day.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:kiolog/core/dao/nutrition_dao.dart';
import 'package:kiolog/core/dao/shopping_dao.dart';
import 'package:kiolog/core/di/injection.dart';
import 'package:kiolog/features/shopping/presentation/pages/shopping_page.dart';
import 'package:kiolog/features/shopping/presentation/shopping_cubit.dart';
import '../theme/motion.dart';
import '../../features/achievements/presentation/pages/achievements_page.dart';
import '../../features/rewards/presentation/rewards_page.dart';
import '../../features/exercise/presentation/pages/exercise_config_page.dart';
import '../../features/history/presentation/pages/day_detail_page.dart';
import '../../features/history/presentation/pages/history_page.dart';
import '../../features/home/presentation/pages/home_page.dart';
import '../../features/nutrition/presentation/pages/nutrition_config_page.dart';
import '../../features/nutrition/presentation/pages/nutrition_page.dart';
import '../../features/exercise/presentation/pages/exercise_page.dart';
import '../../features/onboarding/presentation/pages/onboarding_page.dart';
import '../../features/progress/presentation/pages/consultations_page.dart';
import '../../features/progress/presentation/pages/progress_page.dart';
import '../../features/reports/presentation/pages/report_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/sleep/presentation/pages/sleep_page.dart';
import '../../features/water/presentation/pages/water_config_page.dart';
import '../../features/water/presentation/pages/water_page.dart';
import '../../shared/widgets/app_scaffold.dart';

GoRouter createRouter({String initialLocation = '/'}) => GoRouter(
      initialLocation: initialLocation,
      routes: [
        ShellRoute(
          builder: (context, state, child) => AppScaffold(child: child),
          routes: [
            GoRoute(
              path: '/',
              pageBuilder: (context, state) => tabSlidePage(state, 0, const HomePage()),
            ),
            GoRoute(
              path: '/nutrition',
              pageBuilder: (context, state) => tabSlidePage(state, 1, const NutritionPage()),
            ),
            GoRoute(
              path: '/exercise',
              pageBuilder: (context, state) => tabSlidePage(state, 2, const ExercisePage()),
            ),
            GoRoute(
              path: '/progress',
              pageBuilder: (context, state) => tabSlidePage(state, 3, const ProgressPage()),
            ),
            GoRoute(
              path: '/settings',
              pageBuilder: (context, state) => tabSlidePage(state, 4, const SettingsPage()),
            ),
          ],
        ),
        GoRoute(
          path: '/shopping',
          builder: (context, state) => BlocProvider(
            create: (_) => ShoppingCubit(getIt<ShoppingDao>(), getIt<NutritionDao>())..load(),
            child: const ShoppingPage(),
          ),
        ),
        GoRoute(
          path: '/water',
          builder: (context, state) => const WaterPage(),
        ),
        GoRoute(
          path: '/sleep',
          builder: (context, state) => const SleepPage(),
        ),
        GoRoute(
          path: '/history',
          builder: (context, state) => const HistoryPage(),
          routes: [
            GoRoute(
              path: 'day/:date',
              builder: (context, state) {
                final parts =
                    state.pathParameters['date']!.split('-');
                final y = parts.length == 3 ? int.tryParse(parts[0]) : null;
                final m = parts.length == 3 ? int.tryParse(parts[1]) : null;
                final d = parts.length == 3 ? int.tryParse(parts[2]) : null;
                final date = (y != null && m != null && d != null)
                    ? DateTime.utc(y, m, d)
                    : todayUtcDay();
                return DayDetailPage(date: date);
              },
            ),
          ],
        ),
        GoRoute(
          path: '/consultations',
          builder: (context, state) => const ConsultationsPage(),
        ),
        GoRoute(
          path: '/rewards',
          builder: (context, state) => const RewardsPage(),
        ),
        GoRoute(
          path: '/achievements',
          builder: (context, state) => const AchievementsPage(),
        ),
        GoRoute(
          path: '/report',
          builder: (context, state) => const ReportPage(),
        ),
        GoRoute(
          path: '/onboarding',
          builder: (context, state) => const OnboardingPage(),
        ),
        GoRoute(
          path: '/config/water',
          builder: (_, __) => WaterConfigPage(onComplete: () {}),
        ),
        GoRoute(
          path: '/config/nutrition',
          builder: (_, __) => NutritionConfigPage(onComplete: () {}),
        ),
        GoRoute(
          path: '/config/exercise',
          builder: (_, __) => ExerciseConfigPage(onComplete: () {}),
        ),
      ],
    );
