// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'White Cloud Staff';

  @override
  String get homeTitle => 'Home';

  @override
  String get homeWelcome => 'Welcome to White Cloud';

  @override
  String get homeSubtitle => 'A production-ready starting point.';

  @override
  String get homeCounterSubtitle => 'A simple synchronous state example.';

  @override
  String get homeComponentsSubtitle => 'Browse the shared widget kit.';

  @override
  String get counterTitle => 'Counter';

  @override
  String counterValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count times',
      one: 'once',
      zero: 'no times',
    );
    return 'You have pushed the button $_temp0';
  }

  @override
  String get postsTitle => 'Posts';

  @override
  String get postDetailTitle => 'Post detail';

  @override
  String postAuthor(int userId) {
    return 'Author #$userId';
  }

  @override
  String get retry => 'Retry';

  @override
  String get cancel => 'Cancel';

  @override
  String get comingSoon => 'Coming soon.';

  @override
  String get emptyPosts => 'No posts to show yet.';

  @override
  String routeNotFound(String location) {
    return 'Page not found: $location';
  }

  @override
  String get tabHome => 'Home';

  @override
  String get tabPosts => 'Posts';

  @override
  String get tabProfile => 'Profile';

  @override
  String get loginTitle => 'Welcome back';

  @override
  String get loginSubtitle => 'Sign in to continue.';

  @override
  String get emailLabel => 'Email';

  @override
  String get emailInvalid => 'Enter a valid email address.';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordTooShort => 'Password is too short.';

  @override
  String get loginButton => 'Sign in';

  @override
  String get logout => 'Log out';

  @override
  String get logoutConfirmTitle => 'Log out?';

  @override
  String get logoutConfirmMessage => 'You will need to sign in again.';

  @override
  String get guestName => 'Demo User';

  @override
  String get guestEmail => 'demo@example.com';

  @override
  String get profileAccountSection => 'Account';

  @override
  String get profileNotifications => 'Notifications';

  @override
  String get profileAbout => 'About';

  @override
  String get componentsTitle => 'Components';

  @override
  String get componentsButtons => 'Buttons';

  @override
  String get componentsInputs => 'Inputs';

  @override
  String get componentsFeedback => 'Feedback';

  @override
  String get componentsData => 'Data display';

  @override
  String get componentsCardExample => 'Cards group related content.';

  @override
  String get errorNetwork => 'No internet connection. Please try again.';

  @override
  String get errorServer =>
      'Something went wrong on our end. Please try again later.';

  @override
  String get errorData => 'We received unexpected data. Please try again.';

  @override
  String get errorCache => 'Could not read local data.';

  @override
  String get errorUnknown => 'An unexpected error occurred.';

  @override
  String get staffRole => 'Staff';
}
