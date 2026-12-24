import '../../design/design.dart';
import '../config/app_config.dart';
import '../repositories/industry_repository.dart';
import '../router/app_router.dart';
import 'phone_messages.dart';
import 'push_notices.dart';

/// Notifications of this app. Starts with the tabs and stops at sign-out.
final appPush = PushNotices(
  AppConfig.useSampleData ? null : FirebaseMessages.orNull(),
  save: (token) => industryRepository.savePushPhone(token),
  forget: (token) => industryRepository.forgetPushPhone(token),
  open: (news) {
    industryDataChanged.value++;
    final route = news.route;
    if (route != null && route.startsWith('/m/')) appRouter.push(route);
  },
  arrived: (news) {
    industryDataChanged.value++;
    final context = rootKey.currentContext;
    if (context != null) showF1Toast(context, '${news.title}. ${news.body}');
  },
);
