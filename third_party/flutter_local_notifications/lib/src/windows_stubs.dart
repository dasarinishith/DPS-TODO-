import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:timezone/timezone.dart' as tz;

/// Internal no-op Windows surface for this local fork.
///
/// The upstream `flutter_local_notifications_windows` package is not a
/// dependency of this fork, so these classes keep the parent plugin's
/// Dart code compiling. The fork declares no Windows plugin platform,
/// therefore no native Windows code is built and these members are never
/// reached through platform resolution.

class WindowsInitializationSettings {
  const WindowsInitializationSettings({
    required this.appName,
    required this.appUserModelId,
    required this.guid,
  });

  final String appName;
  final String appUserModelId;
  final String guid;
}

class WindowsNotificationDetails {
  const WindowsNotificationDetails();
}

class FlutterLocalNotificationsWindows extends FlutterLocalNotificationsPlatform {
  FlutterLocalNotificationsWindows();

  /// Not an override — the base platform interface has no initialize
  /// member. The parent plugin's Windows dispatch calls this directly.
  Future<bool?> initialize({
    required WindowsInitializationSettings settings,
    DidReceiveNotificationResponseCallback?
        onDidReceiveNotificationResponse,
  }) async {
    return true;
  }

  @override
  Future<NotificationAppLaunchDetails?> getNotificationAppLaunchDetails() {
    return Future.value(const NotificationAppLaunchDetails(false));
  }

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    String? payload,
  }) async {}

  @override
  Future<void> cancel({required int id}) async {}

  @override
  Future<void> zonedSchedule({
    required int id,
    String? title,
    String? body,
    required tz.TZDateTime scheduledDate,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {}

  @override
  Future<void> periodicallyShow({
    required int id,
    String? title,
    String? body,
    required RepeatInterval repeatInterval,
  }) async {}
}
