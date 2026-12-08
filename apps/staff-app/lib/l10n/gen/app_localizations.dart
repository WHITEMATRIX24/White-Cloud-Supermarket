import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
  ];

  /// The application title
  ///
  /// In en, this message translates to:
  /// **'White Cloud Staff'**
  String get appTitle;

  /// No description provided for @homeTitle.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homeTitle;

  /// No description provided for @homeWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to White Cloud'**
  String get homeWelcome;

  /// No description provided for @homeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A production-ready starting point.'**
  String get homeSubtitle;

  /// No description provided for @homeCounterSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A simple synchronous state example.'**
  String get homeCounterSubtitle;

  /// No description provided for @homeComponentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse the shared widget kit.'**
  String get homeComponentsSubtitle;

  /// No description provided for @counterTitle.
  ///
  /// In en, this message translates to:
  /// **'Counter'**
  String get counterTitle;

  /// Counter value with pluralization
  ///
  /// In en, this message translates to:
  /// **'You have pushed the button {count, plural, =0{no times} =1{once} other{{count} times}}'**
  String counterValue(int count);

  /// No description provided for @postsTitle.
  ///
  /// In en, this message translates to:
  /// **'Posts'**
  String get postsTitle;

  /// No description provided for @postDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Post detail'**
  String get postDetailTitle;

  /// Author label on the post detail screen
  ///
  /// In en, this message translates to:
  /// **'Author #{userId}'**
  String postAuthor(int userId);

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon.'**
  String get comingSoon;

  /// No description provided for @emptyPosts.
  ///
  /// In en, this message translates to:
  /// **'No posts to show yet.'**
  String get emptyPosts;

  /// Shown when a route cannot be resolved
  ///
  /// In en, this message translates to:
  /// **'Page not found: {location}'**
  String routeNotFound(String location);

  /// No description provided for @tabHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get tabHome;

  /// No description provided for @tabPosts.
  ///
  /// In en, this message translates to:
  /// **'Posts'**
  String get tabPosts;

  /// No description provided for @tabProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get tabProfile;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Secure Staff Access'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to White Cloud Staff Operations.'**
  String get loginSubtitle;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @emailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get emailInvalid;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password is too short.'**
  String get passwordTooShort;

  /// No description provided for @loginButton.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get loginButton;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @logoutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Log out?'**
  String get logoutConfirmTitle;

  /// No description provided for @logoutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You will need to sign in again.'**
  String get logoutConfirmMessage;

  /// No description provided for @guestName.
  ///
  /// In en, this message translates to:
  /// **'Demo User'**
  String get guestName;

  /// No description provided for @guestEmail.
  ///
  /// In en, this message translates to:
  /// **'demo@example.com'**
  String get guestEmail;

  /// No description provided for @profileAccountSection.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get profileAccountSection;

  /// No description provided for @profileNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get profileNotifications;

  /// No description provided for @profileAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get profileAbout;

  /// No description provided for @componentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Components'**
  String get componentsTitle;

  /// No description provided for @componentsButtons.
  ///
  /// In en, this message translates to:
  /// **'Buttons'**
  String get componentsButtons;

  /// No description provided for @componentsInputs.
  ///
  /// In en, this message translates to:
  /// **'Inputs'**
  String get componentsInputs;

  /// No description provided for @componentsFeedback.
  ///
  /// In en, this message translates to:
  /// **'Feedback'**
  String get componentsFeedback;

  /// No description provided for @componentsData.
  ///
  /// In en, this message translates to:
  /// **'Data display'**
  String get componentsData;

  /// No description provided for @componentsCardExample.
  ///
  /// In en, this message translates to:
  /// **'Cards group related content.'**
  String get componentsCardExample;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Please try again.'**
  String get errorNetwork;

  /// No description provided for @errorServer.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong on our end. Please try again later.'**
  String get errorServer;

  /// No description provided for @errorData.
  ///
  /// In en, this message translates to:
  /// **'We received unexpected data. Please try again.'**
  String get errorData;

  /// No description provided for @errorCache.
  ///
  /// In en, this message translates to:
  /// **'Could not read local data.'**
  String get errorCache;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred.'**
  String get errorUnknown;

  /// No description provided for @staffRole.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get staffRole;

  /// No description provided for @staffOperations.
  ///
  /// In en, this message translates to:
  /// **'Staff Operations'**
  String get staffOperations;

  /// No description provided for @workspaceWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome, {name}'**
  String workspaceWelcome(String name);

  /// No description provided for @workspaceReceiving.
  ///
  /// In en, this message translates to:
  /// **'Receive and verify incoming stock.'**
  String get workspaceReceiving;

  /// No description provided for @workspacePicking.
  ///
  /// In en, this message translates to:
  /// **'Pick items and pack orders for delivery.'**
  String get workspacePicking;

  /// No description provided for @workspaceRider.
  ///
  /// In en, this message translates to:
  /// **'Verify bags and complete deliveries.'**
  String get workspaceRider;

  /// No description provided for @workspaceCallDesk.
  ///
  /// In en, this message translates to:
  /// **'Help customers place orders by phone.'**
  String get workspaceCallDesk;

  /// No description provided for @workspaceManager.
  ///
  /// In en, this message translates to:
  /// **'Review exceptions and inventory decisions.'**
  String get workspaceManager;

  /// No description provided for @workspaceAdmin.
  ///
  /// In en, this message translates to:
  /// **'View your platform assignment.'**
  String get workspaceAdmin;

  /// No description provided for @staffLoginName.
  ///
  /// In en, this message translates to:
  /// **'Staff username'**
  String get staffLoginName;

  /// No description provided for @staffLoginNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter your staff username.'**
  String get staffLoginNameInvalid;

  /// No description provided for @staffPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your password.'**
  String get staffPasswordRequired;

  /// No description provided for @staffMfaCode.
  ///
  /// In en, this message translates to:
  /// **'Authenticator code'**
  String get staffMfaCode;

  /// No description provided for @staffMfaHint.
  ///
  /// In en, this message translates to:
  /// **'If your account uses MFA, enter the six-digit code from your authenticator app.'**
  String get staffMfaHint;

  /// No description provided for @staffMfaInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter the six-digit authenticator code.'**
  String get staffMfaInvalid;

  /// No description provided for @staffUseAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Use an authenticator code'**
  String get staffUseAuthenticator;

  /// No description provided for @staffCredentialsRejected.
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed. Check your credentials and enter an authenticator code if your role requires one.'**
  String get staffCredentialsRejected;

  /// No description provided for @staffThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many sign-in attempts. Wait five minutes and try again.'**
  String get staffThrottled;

  /// No description provided for @staffApiRequired.
  ///
  /// In en, this message translates to:
  /// **'Configure the White Cloud API address for this build.'**
  String get staffApiRequired;

  /// No description provided for @staffMfaVerified.
  ///
  /// In en, this message translates to:
  /// **'Authenticator verified'**
  String get staffMfaVerified;

  /// No description provided for @staffRestoring.
  ///
  /// In en, this message translates to:
  /// **'Checking staff session'**
  String get staffRestoring;

  /// No description provided for @staffChooseWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Choose a workspace'**
  String get staffChooseWorkspace;

  /// No description provided for @staffAssignmentChanged.
  ///
  /// In en, this message translates to:
  /// **'This assignment is no longer available.'**
  String get staffAssignmentChanged;

  /// No description provided for @staffNoAssignments.
  ///
  /// In en, this message translates to:
  /// **'No Staff workspace is assigned to this account.'**
  String get staffNoAssignments;

  /// No description provided for @staffAssignedStore.
  ///
  /// In en, this message translates to:
  /// **'Assigned store'**
  String get staffAssignedStore;

  /// No description provided for @staffStoreActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get staffStoreActive;

  /// No description provided for @staffStoreInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get staffStoreInactive;

  /// No description provided for @staffPickingSafetyHold.
  ///
  /// In en, this message translates to:
  /// **'Stock safety hold. Picking and packing are paused.'**
  String get staffPickingSafetyHold;

  /// No description provided for @staffPickScanCustody.
  ///
  /// In en, this message translates to:
  /// **'In custody: {held} · Unpicked: {unpicked} · Dispatched: {dispatched}'**
  String staffPickScanCustody(int held, int unpicked, int dispatched);

  /// No description provided for @staffExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get staffExpires;

  /// No description provided for @staffSearchOptions.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get staffSearchOptions;

  /// No description provided for @staffVariant.
  ///
  /// In en, this message translates to:
  /// **'Variant'**
  String get staffVariant;

  /// No description provided for @staffNetQuantity.
  ///
  /// In en, this message translates to:
  /// **'Net quantity'**
  String get staffNetQuantity;

  /// No description provided for @staffQuantityUnit.
  ///
  /// In en, this message translates to:
  /// **'Net quantity unit'**
  String get staffQuantityUnit;

  /// No description provided for @staffPackagedFood.
  ///
  /// In en, this message translates to:
  /// **'Packaged food'**
  String get staffPackagedFood;

  /// No description provided for @staffManufacturer.
  ///
  /// In en, this message translates to:
  /// **'Manufacturer'**
  String get staffManufacturer;

  /// No description provided for @staffImporter.
  ///
  /// In en, this message translates to:
  /// **'Importer'**
  String get staffImporter;

  /// No description provided for @staffOrigin.
  ///
  /// In en, this message translates to:
  /// **'Country of origin'**
  String get staffOrigin;

  /// No description provided for @staffStorageInstructions.
  ///
  /// In en, this message translates to:
  /// **'Storage instructions'**
  String get staffStorageInstructions;

  /// No description provided for @staffConsumerCare.
  ///
  /// In en, this message translates to:
  /// **'Consumer care'**
  String get staffConsumerCare;

  /// No description provided for @staffIngredients.
  ///
  /// In en, this message translates to:
  /// **'Ingredients'**
  String get staffIngredients;

  /// No description provided for @staffNutrition.
  ///
  /// In en, this message translates to:
  /// **'Nutrition'**
  String get staffNutrition;

  /// No description provided for @staffNutritionBasis.
  ///
  /// In en, this message translates to:
  /// **'Nutrition basis'**
  String get staffNutritionBasis;

  /// No description provided for @staffServingSize.
  ///
  /// In en, this message translates to:
  /// **'Serving size'**
  String get staffServingSize;

  /// No description provided for @staffAllergens.
  ///
  /// In en, this message translates to:
  /// **'Allergens'**
  String get staffAllergens;

  /// No description provided for @staffMayContain.
  ///
  /// In en, this message translates to:
  /// **'May contain'**
  String get staffMayContain;

  /// No description provided for @staffVegDeclaration.
  ///
  /// In en, this message translates to:
  /// **'Vegetarian declaration'**
  String get staffVegDeclaration;

  /// No description provided for @staffLabelDeclarations.
  ///
  /// In en, this message translates to:
  /// **'Label declarations'**
  String get staffLabelDeclarations;

  /// No description provided for @staffProductImage.
  ///
  /// In en, this message translates to:
  /// **'Product image'**
  String get staffProductImage;

  /// No description provided for @staffDraftClassification.
  ///
  /// In en, this message translates to:
  /// **'Supplier and classification'**
  String get staffDraftClassification;

  /// No description provided for @staffProductCategory.
  ///
  /// In en, this message translates to:
  /// **'Product category'**
  String get staffProductCategory;

  /// No description provided for @staffTaxClassification.
  ///
  /// In en, this message translates to:
  /// **'Tax classification'**
  String get staffTaxClassification;

  /// No description provided for @staffRequestDraftReview.
  ///
  /// In en, this message translates to:
  /// **'Send draft to review'**
  String get staffRequestDraftReview;

  /// No description provided for @staffYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get staffYes;

  /// No description provided for @staffNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get staffNo;

  /// No description provided for @staffDeclared.
  ///
  /// In en, this message translates to:
  /// **'Capture printed declaration'**
  String get staffDeclared;

  /// No description provided for @staffNotDeclared.
  ///
  /// In en, this message translates to:
  /// **'Not declared'**
  String get staffNotDeclared;

  /// No description provided for @staffNotApplicable.
  ///
  /// In en, this message translates to:
  /// **'Not applicable'**
  String get staffNotApplicable;

  /// No description provided for @staffUncaptured.
  ///
  /// In en, this message translates to:
  /// **'Uncaptured'**
  String get staffUncaptured;

  /// No description provided for @staffNutritionEntries.
  ///
  /// In en, this message translates to:
  /// **'Name | value | unit | optional % RDA. Separate entries with a semicolon.'**
  String get staffNutritionEntries;

  /// No description provided for @staffListEntries.
  ///
  /// In en, this message translates to:
  /// **'Separate entries with a semicolon.'**
  String get staffListEntries;

  /// No description provided for @staffInventoryExceptions.
  ///
  /// In en, this message translates to:
  /// **'Inventory exceptions'**
  String get staffInventoryExceptions;

  /// No description provided for @staffInventoryCounts.
  ///
  /// In en, this message translates to:
  /// **'Count reviews'**
  String get staffInventoryCounts;

  /// No description provided for @staffInventoryDecisions.
  ///
  /// In en, this message translates to:
  /// **'Inventory decisions'**
  String get staffInventoryDecisions;

  /// No description provided for @staffAcknowledgeException.
  ///
  /// In en, this message translates to:
  /// **'Acknowledge'**
  String get staffAcknowledgeException;

  /// No description provided for @staffRequestRecount.
  ///
  /// In en, this message translates to:
  /// **'Request recount'**
  String get staffRequestRecount;

  /// No description provided for @staffApproveAction.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get staffApproveAction;

  /// No description provided for @staffRejectAction.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get staffRejectAction;

  /// No description provided for @staffCaptureOfflineLabel.
  ///
  /// In en, this message translates to:
  /// **'Capture label for sync'**
  String get staffCaptureOfflineLabel;

  /// No description provided for @staffExportBagLabel.
  ///
  /// In en, this message translates to:
  /// **'Export label PDF'**
  String get staffExportBagLabel;

  /// No description provided for @staffPendingPhotos.
  ///
  /// In en, this message translates to:
  /// **'Label photos awaiting sync: {count}'**
  String staffPendingPhotos(int count);

  /// No description provided for @staffAssistedMonitoring.
  ///
  /// In en, this message translates to:
  /// **'Load assisted sessions and orders'**
  String get staffAssistedMonitoring;

  /// No description provided for @staffAssistedLimits.
  ///
  /// In en, this message translates to:
  /// **'Sessions last {minutes} minutes · Limit {amount} · {door}'**
  String staffAssistedLimits(int minutes, Object amount, Object door);

  /// No description provided for @staffAtDoorEnabled.
  ///
  /// In en, this message translates to:
  /// **'Pay at door available'**
  String get staffAtDoorEnabled;

  /// No description provided for @staffAtDoorDisabled.
  ///
  /// In en, this message translates to:
  /// **'Pay at door unavailable'**
  String get staffAtDoorDisabled;

  /// No description provided for @staffActiveCall.
  ///
  /// In en, this message translates to:
  /// **'Active assisted session'**
  String get staffActiveCall;

  /// No description provided for @staffPaymentLink.
  ///
  /// In en, this message translates to:
  /// **'Payment link'**
  String get staffPaymentLink;

  /// No description provided for @staffReturnHandoff.
  ///
  /// In en, this message translates to:
  /// **'Receive a returned bag'**
  String get staffReturnHandoff;

  /// No description provided for @staffReviewReturn.
  ///
  /// In en, this message translates to:
  /// **'Review returned units for blocked custody'**
  String get staffReviewReturn;

  /// No description provided for @staffConfirmReturnReview.
  ///
  /// In en, this message translates to:
  /// **'Confirm support review and close return'**
  String get staffConfirmReturnReview;

  /// No description provided for @staffCallRecipient.
  ///
  /// In en, this message translates to:
  /// **'Call recipient'**
  String get staffCallRecipient;

  /// No description provided for @staffAttempt.
  ///
  /// In en, this message translates to:
  /// **'Delivery attempt'**
  String get staffAttempt;

  /// No description provided for @staffBagsReturned.
  ///
  /// In en, this message translates to:
  /// **'Returned bags'**
  String get staffBagsReturned;

  /// No description provided for @staffAuthorizeReattempt.
  ///
  /// In en, this message translates to:
  /// **'Authorize reattempt'**
  String get staffAuthorizeReattempt;

  /// No description provided for @staffReattemptAuthorized.
  ///
  /// In en, this message translates to:
  /// **'Reattempt authorized by a manager'**
  String get staffReattemptAuthorized;

  /// No description provided for @staffCashSettlements.
  ///
  /// In en, this message translates to:
  /// **'Cash settlements'**
  String get staffCashSettlements;

  /// No description provided for @staffDraftHistory.
  ///
  /// In en, this message translates to:
  /// **'Server draft history'**
  String get staffDraftHistory;

  /// No description provided for @staffReceiptHistory.
  ///
  /// In en, this message translates to:
  /// **'Recent receipts'**
  String get staffReceiptHistory;

  /// No description provided for @staffReceiptCustody.
  ///
  /// In en, this message translates to:
  /// **'{lots} lots · {blocked} units blocked'**
  String staffReceiptCustody(int lots, int blocked);

  /// No description provided for @staffGlobal.
  ///
  /// In en, this message translates to:
  /// **'Global assignment'**
  String get staffGlobal;

  /// No description provided for @staffReceiver.
  ///
  /// In en, this message translates to:
  /// **'Receiving'**
  String get staffReceiver;

  /// No description provided for @staffPicker.
  ///
  /// In en, this message translates to:
  /// **'Picking and packing'**
  String get staffPicker;

  /// No description provided for @staffRider.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get staffRider;

  /// No description provided for @staffCallDesk.
  ///
  /// In en, this message translates to:
  /// **'Call desk'**
  String get staffCallDesk;

  /// No description provided for @staffManager.
  ///
  /// In en, this message translates to:
  /// **'Store operations'**
  String get staffManager;

  /// No description provided for @staffSuperAdmin.
  ///
  /// In en, this message translates to:
  /// **'Super Admin'**
  String get staffSuperAdmin;

  /// No description provided for @staffChangeWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Change workspace'**
  String get staffChangeWorkspace;

  /// No description provided for @staffWorkQueue.
  ///
  /// In en, this message translates to:
  /// **'Work queue'**
  String get staffWorkQueue;

  /// No description provided for @staffNoWork.
  ///
  /// In en, this message translates to:
  /// **'There is no work in this queue.'**
  String get staffNoWork;

  /// No description provided for @staffReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get staffReload;

  /// No description provided for @staffTasks.
  ///
  /// In en, this message translates to:
  /// **'Pick tasks'**
  String get staffTasks;

  /// No description provided for @staffDeliveries.
  ///
  /// In en, this message translates to:
  /// **'Delivery tasks'**
  String get staffDeliveries;

  /// No description provided for @staffClaim.
  ///
  /// In en, this message translates to:
  /// **'Claim task'**
  String get staffClaim;

  /// No description provided for @staffAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept assignment'**
  String get staffAccept;

  /// No description provided for @staffConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get staffConfirm;

  /// No description provided for @staffScanBag.
  ///
  /// In en, this message translates to:
  /// **'Record bag scan'**
  String get staffScanBag;

  /// No description provided for @staffBagCode.
  ///
  /// In en, this message translates to:
  /// **'Bag label code'**
  String get staffBagCode;

  /// No description provided for @staffDispatch.
  ///
  /// In en, this message translates to:
  /// **'Confirm dispatch'**
  String get staffDispatch;

  /// No description provided for @staffCollectionDue.
  ///
  /// In en, this message translates to:
  /// **'Collection due'**
  String get staffCollectionDue;

  /// No description provided for @staffCollectCash.
  ///
  /// In en, this message translates to:
  /// **'Confirm exact cash collection'**
  String get staffCollectCash;

  /// No description provided for @staffCashPrompt.
  ///
  /// In en, this message translates to:
  /// **'Count the cash and confirm it exactly matches the displayed amount.'**
  String get staffCashPrompt;

  /// No description provided for @staffRequestProof.
  ///
  /// In en, this message translates to:
  /// **'Send delivery code'**
  String get staffRequestProof;

  /// No description provided for @staffVerifyProof.
  ///
  /// In en, this message translates to:
  /// **'Verify delivery code'**
  String get staffVerifyProof;

  /// No description provided for @staffDeliveryCode.
  ///
  /// In en, this message translates to:
  /// **'Recipient’s delivery code'**
  String get staffDeliveryCode;

  /// No description provided for @staffReportFailure.
  ///
  /// In en, this message translates to:
  /// **'Report failed delivery'**
  String get staffReportFailure;

  /// No description provided for @staffFailures.
  ///
  /// In en, this message translates to:
  /// **'Select a reason'**
  String get staffFailures;

  /// No description provided for @staffEnterBarcode.
  ///
  /// In en, this message translates to:
  /// **'Barcode'**
  String get staffEnterBarcode;

  /// No description provided for @staffLookup.
  ///
  /// In en, this message translates to:
  /// **'Look up barcode'**
  String get staffLookup;

  /// No description provided for @staffInvalidBarcode.
  ///
  /// In en, this message translates to:
  /// **'Enter a barcode in the format selected.'**
  String get staffInvalidBarcode;

  /// No description provided for @staffSaveDraft.
  ///
  /// In en, this message translates to:
  /// **'Save offline draft'**
  String get staffSaveDraft;

  /// No description provided for @staffSync.
  ///
  /// In en, this message translates to:
  /// **'Synchronize drafts'**
  String get staffSync;

  /// No description provided for @staffSavedDrafts.
  ///
  /// In en, this message translates to:
  /// **'Saved drafts'**
  String get staffSavedDrafts;

  /// No description provided for @staffLocalDraft.
  ///
  /// In en, this message translates to:
  /// **'Local draft'**
  String get staffLocalDraft;

  /// No description provided for @staffPendingUpload.
  ///
  /// In en, this message translates to:
  /// **'Pending upload'**
  String get staffPendingUpload;

  /// No description provided for @staffSyncing.
  ///
  /// In en, this message translates to:
  /// **'Synchronizing'**
  String get staffSyncing;

  /// No description provided for @staffAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get staffAccepted;

  /// No description provided for @staffConflict.
  ///
  /// In en, this message translates to:
  /// **'Conflict'**
  String get staffConflict;

  /// No description provided for @staffSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get staffSyncFailed;

  /// No description provided for @staffReviewRequired.
  ///
  /// In en, this message translates to:
  /// **'Requires review'**
  String get staffReviewRequired;

  /// No description provided for @staffDraftReference.
  ///
  /// In en, this message translates to:
  /// **'Draft reference'**
  String get staffDraftReference;

  /// No description provided for @staffResumeDraft.
  ///
  /// In en, this message translates to:
  /// **'Open draft'**
  String get staffResumeDraft;

  /// No description provided for @staffTrustTier.
  ///
  /// In en, this message translates to:
  /// **'Trust tier'**
  String get staffTrustTier;

  /// No description provided for @staffNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No candidate matched. You can save an unverified draft.'**
  String get staffNoMatch;

  /// No description provided for @staffBarcodeScheme.
  ///
  /// In en, this message translates to:
  /// **'Barcode type'**
  String get staffBarcodeScheme;

  /// No description provided for @staffPickScan.
  ///
  /// In en, this message translates to:
  /// **'Confirm pick'**
  String get staffPickScan;

  /// No description provided for @staffSku.
  ///
  /// In en, this message translates to:
  /// **'SKU reference'**
  String get staffSku;

  /// No description provided for @staffLot.
  ///
  /// In en, this message translates to:
  /// **'Lot reference'**
  String get staffLot;

  /// No description provided for @staffBin.
  ///
  /// In en, this message translates to:
  /// **'Bin reference'**
  String get staffBin;

  /// No description provided for @staffQuantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get staffQuantity;

  /// No description provided for @staffPickRemaining.
  ///
  /// In en, this message translates to:
  /// **'Remaining to pick'**
  String get staffPickRemaining;

  /// No description provided for @staffPaymentCollection.
  ///
  /// In en, this message translates to:
  /// **'Payment collection'**
  String get staffPaymentCollection;

  /// No description provided for @staffDeliveryProof.
  ///
  /// In en, this message translates to:
  /// **'Delivery confirmation'**
  String get staffDeliveryProof;

  /// No description provided for @staffAssistedCart.
  ///
  /// In en, this message translates to:
  /// **'Customer cart'**
  String get staffAssistedCart;

  /// No description provided for @staffAssistedReadBack.
  ///
  /// In en, this message translates to:
  /// **'Quote and customer read-back'**
  String get staffAssistedReadBack;

  /// No description provided for @staffShortPick.
  ///
  /// In en, this message translates to:
  /// **'Report short pick'**
  String get staffShortPick;

  /// No description provided for @staffScanRef.
  ///
  /// In en, this message translates to:
  /// **'Confirmed scan reference'**
  String get staffScanRef;

  /// No description provided for @staffNewBag.
  ///
  /// In en, this message translates to:
  /// **'Create bag'**
  String get staffNewBag;

  /// No description provided for @staffPack.
  ///
  /// In en, this message translates to:
  /// **'Complete packing'**
  String get staffPack;

  /// No description provided for @staffAddToBag.
  ///
  /// In en, this message translates to:
  /// **'Add pick to bag'**
  String get staffAddToBag;

  /// No description provided for @staffSealBag.
  ///
  /// In en, this message translates to:
  /// **'Seal bag'**
  String get staffSealBag;

  /// No description provided for @staffUnpick.
  ///
  /// In en, this message translates to:
  /// **'Unpick work'**
  String get staffUnpick;

  /// No description provided for @staffAssignedStock.
  ///
  /// In en, this message translates to:
  /// **'Assigned stock'**
  String get staffAssignedStock;

  /// No description provided for @staffOrderReference.
  ///
  /// In en, this message translates to:
  /// **'Order reference'**
  String get staffOrderReference;

  /// No description provided for @staffTaskReference.
  ///
  /// In en, this message translates to:
  /// **'Task reference'**
  String get staffTaskReference;

  /// No description provided for @staffUnknownWork.
  ///
  /// In en, this message translates to:
  /// **'This operation is not available for the current task state.'**
  String get staffUnknownWork;

  /// No description provided for @staffPhone.
  ///
  /// In en, this message translates to:
  /// **'Customer phone with country code'**
  String get staffPhone;

  /// No description provided for @staffLookupCustomer.
  ///
  /// In en, this message translates to:
  /// **'Find customer'**
  String get staffLookupCustomer;

  /// No description provided for @staffConsent.
  ///
  /// In en, this message translates to:
  /// **'Record identity and consent'**
  String get staffConsent;

  /// No description provided for @staffConfirmIdentity.
  ///
  /// In en, this message translates to:
  /// **'I confirmed the customer’s identity'**
  String get staffConfirmIdentity;

  /// No description provided for @staffConfirmConsent.
  ///
  /// In en, this message translates to:
  /// **'The customer agreed to assisted ordering'**
  String get staffConfirmConsent;

  /// No description provided for @staffCallReference.
  ///
  /// In en, this message translates to:
  /// **'Call reference'**
  String get staffCallReference;

  /// No description provided for @staffChooseAddress.
  ///
  /// In en, this message translates to:
  /// **'Choose a saved address'**
  String get staffChooseAddress;

  /// No description provided for @staffQuote.
  ///
  /// In en, this message translates to:
  /// **'Get current quote'**
  String get staffQuote;

  /// No description provided for @staffOrderPlace.
  ///
  /// In en, this message translates to:
  /// **'Confirm and place order'**
  String get staffOrderPlace;

  /// No description provided for @staffHostedLink.
  ///
  /// In en, this message translates to:
  /// **'Send secure payment link'**
  String get staffHostedLink;

  /// No description provided for @staffPayDoor.
  ///
  /// In en, this message translates to:
  /// **'Pay at the door'**
  String get staffPayDoor;

  /// No description provided for @staffReadBack.
  ///
  /// In en, this message translates to:
  /// **'I read back the items, total, and delivery estimate and the customer confirmed them'**
  String get staffReadBack;

  /// No description provided for @staffAddItem.
  ///
  /// In en, this message translates to:
  /// **'Set item quantity'**
  String get staffAddItem;

  /// No description provided for @staffRemoveItem.
  ///
  /// In en, this message translates to:
  /// **'Remove item'**
  String get staffRemoveItem;

  /// No description provided for @staffSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'The assisted session expired. Find the customer again.'**
  String get staffSessionExpired;

  /// No description provided for @staffGetCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Browse store catalogue'**
  String get staffGetCatalogue;

  /// No description provided for @staffApprovedEvidenceId.
  ///
  /// In en, this message translates to:
  /// **'Uploaded evidence reference'**
  String get staffApprovedEvidenceId;

  /// No description provided for @staffLots.
  ///
  /// In en, this message translates to:
  /// **'Stock lots'**
  String get staffLots;

  /// No description provided for @staffReceipt.
  ///
  /// In en, this message translates to:
  /// **'Post receipt'**
  String get staffReceipt;

  /// No description provided for @staffReceiptBlocked.
  ///
  /// In en, this message translates to:
  /// **'New received stock is held for authorized verification.'**
  String get staffReceiptBlocked;

  /// No description provided for @staffSupplier.
  ///
  /// In en, this message translates to:
  /// **'Supplier reference'**
  String get staffSupplier;

  /// No description provided for @staffVersion.
  ///
  /// In en, this message translates to:
  /// **'Approved product version reference'**
  String get staffVersion;

  /// No description provided for @staffBatch.
  ///
  /// In en, this message translates to:
  /// **'Batch or lot number'**
  String get staffBatch;

  /// No description provided for @staffPrintedMrp.
  ///
  /// In en, this message translates to:
  /// **'Printed MRP in paise'**
  String get staffPrintedMrp;

  /// No description provided for @staffExpiry.
  ///
  /// In en, this message translates to:
  /// **'Expiry date (YYYY-MM-DD)'**
  String get staffExpiry;

  /// No description provided for @staffManufactured.
  ///
  /// In en, this message translates to:
  /// **'Manufacture date (YYYY-MM-DD)'**
  String get staffManufactured;

  /// No description provided for @staffPurchase.
  ///
  /// In en, this message translates to:
  /// **'Purchase reference'**
  String get staffPurchase;

  /// No description provided for @staffCount.
  ///
  /// In en, this message translates to:
  /// **'Stock count'**
  String get staffCount;

  /// No description provided for @staffObserved.
  ///
  /// In en, this message translates to:
  /// **'Observed units'**
  String get staffObserved;

  /// No description provided for @staffRemarks.
  ///
  /// In en, this message translates to:
  /// **'Remarks'**
  String get staffRemarks;

  /// No description provided for @staffDamage.
  ///
  /// In en, this message translates to:
  /// **'Report damage'**
  String get staffDamage;

  /// No description provided for @staffReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get staffReason;

  /// No description provided for @staffRecount.
  ///
  /// In en, this message translates to:
  /// **'Recount'**
  String get staffRecount;

  /// No description provided for @staffCountReference.
  ///
  /// In en, this message translates to:
  /// **'Count session reference'**
  String get staffCountReference;

  /// No description provided for @staffOperationalPending.
  ///
  /// In en, this message translates to:
  /// **'This assignment has no operational actions in the Staff app.'**
  String get staffOperationalPending;

  /// No description provided for @staffConflictMessage.
  ///
  /// In en, this message translates to:
  /// **'The server rejected a stale or conflicting change. Reload before trying again.'**
  String get staffConflictMessage;

  /// No description provided for @staffForbidden.
  ///
  /// In en, this message translates to:
  /// **'This operation is unavailable for the current assignment.'**
  String get staffForbidden;

  /// No description provided for @staffInvalidInput.
  ///
  /// In en, this message translates to:
  /// **'Check the value and try again.'**
  String get staffInvalidInput;

  /// No description provided for @staffRetryUncertain.
  ///
  /// In en, this message translates to:
  /// **'The outcome could not be confirmed. Retrying the same action keeps its original request ID.'**
  String get staffRetryUncertain;

  /// No description provided for @staffProductName.
  ///
  /// In en, this message translates to:
  /// **'Product name'**
  String get staffProductName;

  /// No description provided for @staffProductBrand.
  ///
  /// In en, this message translates to:
  /// **'Product brand'**
  String get staffProductBrand;

  /// No description provided for @staffConfirmField.
  ///
  /// In en, this message translates to:
  /// **'Confirm observed field'**
  String get staffConfirmField;

  /// No description provided for @staffAttachEvidence.
  ///
  /// In en, this message translates to:
  /// **'Attach evidence'**
  String get staffAttachEvidence;

  /// No description provided for @staffEditDraft.
  ///
  /// In en, this message translates to:
  /// **'Edit draft'**
  String get staffEditDraft;

  /// No description provided for @staffSubmitDraft.
  ///
  /// In en, this message translates to:
  /// **'Submit for review'**
  String get staffSubmitDraft;

  /// No description provided for @staffUseCamera.
  ///
  /// In en, this message translates to:
  /// **'Use camera'**
  String get staffUseCamera;

  /// No description provided for @staffCameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Camera unavailable. Enter the barcode manually.'**
  String get staffCameraUnavailable;

  /// No description provided for @staffManualEntry.
  ///
  /// In en, this message translates to:
  /// **'Enter manually'**
  String get staffManualEntry;

  /// No description provided for @staffChooseScan.
  ///
  /// In en, this message translates to:
  /// **'Scan the label or enter its code manually.'**
  String get staffChooseScan;

  /// No description provided for @staffStartUpi.
  ///
  /// In en, this message translates to:
  /// **'Request UPI payment'**
  String get staffStartUpi;

  /// No description provided for @staffVerifyUpi.
  ///
  /// In en, this message translates to:
  /// **'Verify UPI payment'**
  String get staffVerifyUpi;

  /// No description provided for @staffLinkQueued.
  ///
  /// In en, this message translates to:
  /// **'Payment link queued'**
  String get staffLinkQueued;

  /// No description provided for @staffCatalogueSearch.
  ///
  /// In en, this message translates to:
  /// **'Search loaded products'**
  String get staffCatalogueSearch;

  /// No description provided for @staffMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get staffMore;

  /// No description provided for @staffDeliveryFee.
  ///
  /// In en, this message translates to:
  /// **'Delivery fee'**
  String get staffDeliveryFee;

  /// No description provided for @staffTax.
  ///
  /// In en, this message translates to:
  /// **'Tax'**
  String get staffTax;

  /// No description provided for @staffPayable.
  ///
  /// In en, this message translates to:
  /// **'Total payable'**
  String get staffPayable;

  /// No description provided for @staffQuoteExpires.
  ///
  /// In en, this message translates to:
  /// **'Quote expires'**
  String get staffQuoteExpires;

  /// No description provided for @staffUploadLabel.
  ///
  /// In en, this message translates to:
  /// **'Upload label photo'**
  String get staffUploadLabel;

  /// No description provided for @staffExtract.
  ///
  /// In en, this message translates to:
  /// **'Request OCR suggestions'**
  String get staffExtract;

  /// No description provided for @staffEvidenceTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Choose a JPEG or PNG up to 8 MB.'**
  String get staffEvidenceTooLarge;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
