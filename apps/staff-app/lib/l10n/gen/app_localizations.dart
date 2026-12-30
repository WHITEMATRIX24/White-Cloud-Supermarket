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

  /// No description provided for @gs1Missing.
  ///
  /// In en, this message translates to:
  /// **'No matching details available. Continue with the package label.'**
  String get gs1Missing;

  /// No description provided for @gs1Front.
  ///
  /// In en, this message translates to:
  /// **'Front'**
  String get gs1Front;

  /// No description provided for @gs1Back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get gs1Back;

  /// No description provided for @gs1NoPhoto.
  ///
  /// In en, this message translates to:
  /// **'No product photo available'**
  String get gs1NoPhoto;

  /// No description provided for @gs1PhotoFailed.
  ///
  /// In en, this message translates to:
  /// **'Photo could not load. Tap refresh to retry.'**
  String get gs1PhotoFailed;

  /// No description provided for @gs1PhotoDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Same image as the front'**
  String get gs1PhotoDuplicate;

  /// No description provided for @gs1Use.
  ///
  /// In en, this message translates to:
  /// **'Review in draft'**
  String get gs1Use;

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
  /// **'Sign-in failed. Check your credentials or authenticator code.'**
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
  /// **'Prepare for submission'**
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
  /// **'Recent sessions'**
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

  /// No description provided for @staffCancelCall.
  ///
  /// In en, this message translates to:
  /// **'Cancel session'**
  String get staffCancelCall;

  /// No description provided for @staffCancelCallMessage.
  ///
  /// In en, this message translates to:
  /// **'End this call and discard the unfinished cart? Placed orders are unaffected.'**
  String get staffCancelCallMessage;

  /// No description provided for @staffKeepCall.
  ///
  /// In en, this message translates to:
  /// **'Keep session'**
  String get staffKeepCall;

  /// No description provided for @staffCallEnded.
  ///
  /// In en, this message translates to:
  /// **'Session cancelled'**
  String get staffCallEnded;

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
  /// **'Return to stock'**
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
  /// **'Supplier'**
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
  /// **'Printed MRP (₹)'**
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
  /// **'Send to manager'**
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

  /// No description provided for @staffBadgeLabel.
  ///
  /// In en, this message translates to:
  /// **'STAFF APP'**
  String get staffBadgeLabel;

  /// No description provided for @staffAppTagline.
  ///
  /// In en, this message translates to:
  /// **'Staff app'**
  String get staffAppTagline;

  /// No description provided for @staffSignInHeadline.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get staffSignInHeadline;

  /// No description provided for @staffSignInHighlight.
  ///
  /// In en, this message translates to:
  /// **'sign in'**
  String get staffSignInHighlight;

  /// No description provided for @staffSignInBody.
  ///
  /// In en, this message translates to:
  /// **'Use your assigned staff credentials.'**
  String get staffSignInBody;

  /// No description provided for @staffCredentialLabel.
  ///
  /// In en, this message translates to:
  /// **'Staff ID or work email'**
  String get staffCredentialLabel;

  /// No description provided for @staffPasswordShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get staffPasswordShow;

  /// No description provided for @staffPasswordHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get staffPasswordHide;

  /// No description provided for @staffSignInSecurely.
  ///
  /// In en, this message translates to:
  /// **'Sign in securely'**
  String get staffSignInSecurely;

  /// No description provided for @staffRoleAccessNote.
  ///
  /// In en, this message translates to:
  /// **'Access follows your role and assigned store.'**
  String get staffRoleAccessNote;

  /// No description provided for @staffNeedHelpSignIn.
  ///
  /// In en, this message translates to:
  /// **'Need help signing in?'**
  String get staffNeedHelpSignIn;

  /// No description provided for @staffHelpSignInBody.
  ///
  /// In en, this message translates to:
  /// **'Contact your store manager or platform administrator to reset your password or authenticator.'**
  String get staffHelpSignInBody;

  /// No description provided for @staffVerificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Verification'**
  String get staffVerificationTitle;

  /// No description provided for @staffAuthStepSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your role requires a second step. Enter the six-digit code from your authenticator app.'**
  String get staffAuthStepSubtitle;

  /// No description provided for @staffCodesRefreshHint.
  ///
  /// In en, this message translates to:
  /// **'Codes refresh every 30 seconds.'**
  String get staffCodesRefreshHint;

  /// No description provided for @staffVerifyContinue.
  ///
  /// In en, this message translates to:
  /// **'Verify & continue'**
  String get staffVerifyContinue;

  /// No description provided for @staffBackToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get staffBackToSignIn;

  /// No description provided for @staffWorkspaceHeading.
  ///
  /// In en, this message translates to:
  /// **'Where are you working today?'**
  String get staffWorkspaceHeading;

  /// No description provided for @staffWorkspaceSubheading.
  ///
  /// In en, this message translates to:
  /// **'Only assignments you are authorized for are shown.'**
  String get staffWorkspaceSubheading;

  /// No description provided for @staffContinueWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Continue to workspace'**
  String get staffContinueWorkspace;

  /// No description provided for @staffOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get staffOnline;

  /// No description provided for @staffOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get staffOffline;

  /// No description provided for @staffSessionExpiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Session expired'**
  String get staffSessionExpiredTitle;

  /// No description provided for @staffSessionExpiredBody.
  ///
  /// In en, this message translates to:
  /// **'For your security, please sign in again. Unsent work stays protected on this device.'**
  String get staffSessionExpiredBody;

  /// No description provided for @staffSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get staffSignInAgain;

  /// No description provided for @staffNavHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get staffNavHome;

  /// No description provided for @staffNavScan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get staffNavScan;

  /// No description provided for @staffNavActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get staffNavActivity;

  /// No description provided for @staffNavTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get staffNavTasks;

  /// No description provided for @staffNavDeliveries.
  ///
  /// In en, this message translates to:
  /// **'Deliveries'**
  String get staffNavDeliveries;

  /// No description provided for @staffNavCash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get staffNavCash;

  /// No description provided for @staffNavSessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get staffNavSessions;

  /// No description provided for @staffNavExceptions.
  ///
  /// In en, this message translates to:
  /// **'Exceptions'**
  String get staffNavExceptions;

  /// No description provided for @staffNavReviews.
  ///
  /// In en, this message translates to:
  /// **'Reviews'**
  String get staffNavReviews;

  /// No description provided for @staffNavAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get staffNavAccount;

  /// No description provided for @staffProductIntake.
  ///
  /// In en, this message translates to:
  /// **'PRODUCT INTAKE'**
  String get staffProductIntake;

  /// No description provided for @staffScanToReceive.
  ///
  /// In en, this message translates to:
  /// **'Scan to receive'**
  String get staffScanToReceive;

  /// No description provided for @staffReceiverHeroBody.
  ///
  /// In en, this message translates to:
  /// **'Identify a product or start a new draft.'**
  String get staffReceiverHeroBody;

  /// No description provided for @staffOpenScanner.
  ///
  /// In en, this message translates to:
  /// **'Open scanner'**
  String get staffOpenScanner;

  /// No description provided for @staffPendingSync.
  ///
  /// In en, this message translates to:
  /// **'Pending sync'**
  String get staffPendingSync;

  /// No description provided for @staffYourOperations.
  ///
  /// In en, this message translates to:
  /// **'Your operations'**
  String get staffYourOperations;

  /// No description provided for @staffReceiveStock.
  ///
  /// In en, this message translates to:
  /// **'Receive stock'**
  String get staffReceiveStock;

  /// No description provided for @staffApprovedVersions.
  ///
  /// In en, this message translates to:
  /// **'Approved versions'**
  String get staffApprovedVersions;

  /// No description provided for @staffCountByBin.
  ///
  /// In en, this message translates to:
  /// **'Count by bin'**
  String get staffCountByBin;

  /// No description provided for @staffItemsAwaitingSync.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item awaiting sync} other{{count} items awaiting sync}}'**
  String staffItemsAwaitingSync(int count);

  /// No description provided for @staffReviewQueueHint.
  ///
  /// In en, this message translates to:
  /// **'Review the protected queue before switching stores.'**
  String get staffReviewQueueHint;

  /// No description provided for @staffIdentifyProduct.
  ///
  /// In en, this message translates to:
  /// **'Identify product'**
  String get staffIdentifyProduct;

  /// No description provided for @staffIdentifySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scan a product or enter its barcode.'**
  String get staffIdentifySubtitle;

  /// No description provided for @staffScanProductBarcode.
  ///
  /// In en, this message translates to:
  /// **'Scan product barcode'**
  String get staffScanProductBarcode;

  /// No description provided for @staffCenterCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Center the code inside the frame'**
  String get staffCenterCodeHint;

  /// No description provided for @staffManualBarcode.
  ///
  /// In en, this message translates to:
  /// **'Manual barcode'**
  String get staffManualBarcode;

  /// No description provided for @staffCameraFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Camera unavailable?'**
  String get staffCameraFallbackTitle;

  /// No description provided for @staffCameraFallbackBody.
  ///
  /// In en, this message translates to:
  /// **'You can enter the barcode manually.'**
  String get staffCameraFallbackBody;

  /// No description provided for @staffLookupResultTitle.
  ///
  /// In en, this message translates to:
  /// **'Lookup result'**
  String get staffLookupResultTitle;

  /// No description provided for @staffBarcodeMatch.
  ///
  /// In en, this message translates to:
  /// **'Barcode match'**
  String get staffBarcodeMatch;

  /// No description provided for @staffConfirmProductMatch.
  ///
  /// In en, this message translates to:
  /// **'Confirm this is the product in front of you.'**
  String get staffConfirmProductMatch;

  /// No description provided for @staffUseApprovedVersion.
  ///
  /// In en, this message translates to:
  /// **'Use approved version'**
  String get staffUseApprovedVersion;

  /// No description provided for @staffNewProductDraft.
  ///
  /// In en, this message translates to:
  /// **'New product draft'**
  String get staffNewProductDraft;

  /// No description provided for @staffOfflineQueue.
  ///
  /// In en, this message translates to:
  /// **'Offline queue'**
  String get staffOfflineQueue;

  /// No description provided for @staffWaitingToSync.
  ///
  /// In en, this message translates to:
  /// **'Waiting to sync'**
  String get staffWaitingToSync;

  /// No description provided for @staffSavedSecurelyHint.
  ///
  /// In en, this message translates to:
  /// **'Your work is saved securely on this device.'**
  String get staffSavedSecurelyHint;

  /// No description provided for @staffProtectedQueueTitle.
  ///
  /// In en, this message translates to:
  /// **'Protected queue'**
  String get staffProtectedQueueTitle;

  /// No description provided for @staffTrySyncNow.
  ///
  /// In en, this message translates to:
  /// **'Try sync now'**
  String get staffTrySyncNow;

  /// No description provided for @staffRecordObservation.
  ///
  /// In en, this message translates to:
  /// **'Record an observation'**
  String get staffRecordObservation;

  /// No description provided for @staffCountBinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Count what is physically in the bin.'**
  String get staffCountBinSubtitle;

  /// No description provided for @staffUnitsCounted.
  ///
  /// In en, this message translates to:
  /// **'Units counted'**
  String get staffUnitsCounted;

  /// No description provided for @staffObservationNote.
  ///
  /// In en, this message translates to:
  /// **'Observation note'**
  String get staffObservationNote;

  /// No description provided for @staffObservationOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Observation only'**
  String get staffObservationOnlyTitle;

  /// No description provided for @staffObservationOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'Any adjustment needs an independent review.'**
  String get staffObservationOnlyBody;

  /// No description provided for @staffSubmitObservation.
  ///
  /// In en, this message translates to:
  /// **'Submit observation'**
  String get staffSubmitObservation;

  /// No description provided for @staffFulfilment.
  ///
  /// In en, this message translates to:
  /// **'FULFILMENT'**
  String get staffFulfilment;

  /// No description provided for @staffReadyToPick.
  ///
  /// In en, this message translates to:
  /// **'Ready to pick'**
  String get staffReadyToPick;

  /// No description provided for @staffPickerHeroBody.
  ///
  /// In en, this message translates to:
  /// **'Claim a confirmed order from your store queue.'**
  String get staffPickerHeroBody;

  /// No description provided for @staffViewTasks.
  ///
  /// In en, this message translates to:
  /// **'View tasks'**
  String get staffViewTasks;

  /// No description provided for @staffAvailableTasks.
  ///
  /// In en, this message translates to:
  /// **'Available tasks'**
  String get staffAvailableTasks;

  /// No description provided for @staffActiveTask.
  ///
  /// In en, this message translates to:
  /// **'Active task'**
  String get staffActiveTask;

  /// No description provided for @staffContinueWorking.
  ///
  /// In en, this message translates to:
  /// **'Continue working'**
  String get staffContinueWorking;

  /// No description provided for @staffPackBags.
  ///
  /// In en, this message translates to:
  /// **'Pack bags'**
  String get staffPackBags;

  /// No description provided for @staffCurrentOrder.
  ///
  /// In en, this message translates to:
  /// **'Current order'**
  String get staffCurrentOrder;

  /// No description provided for @staffExceptionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Exceptions'**
  String get staffExceptionsTitle;

  /// No description provided for @staffShortageSafety.
  ///
  /// In en, this message translates to:
  /// **'Shortage, safety'**
  String get staffShortageSafety;

  /// No description provided for @staffFilterAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get staffFilterAvailable;

  /// No description provided for @staffFilterMyTasks.
  ///
  /// In en, this message translates to:
  /// **'My tasks'**
  String get staffFilterMyTasks;

  /// No description provided for @staffFilterPacked.
  ///
  /// In en, this message translates to:
  /// **'Packed'**
  String get staffFilterPacked;

  /// No description provided for @staffGoToBin.
  ///
  /// In en, this message translates to:
  /// **'GO TO BIN'**
  String get staffGoToBin;

  /// No description provided for @staffDeliveryWorkspace.
  ///
  /// In en, this message translates to:
  /// **'DELIVERY WORKSPACE'**
  String get staffDeliveryWorkspace;

  /// No description provided for @staffNextDelivery.
  ///
  /// In en, this message translates to:
  /// **'Your next delivery'**
  String get staffNextDelivery;

  /// No description provided for @staffRiderHeroBody.
  ///
  /// In en, this message translates to:
  /// **'Accept assigned deliveries and complete proof.'**
  String get staffRiderHeroBody;

  /// No description provided for @staffViewDeliveries.
  ///
  /// In en, this message translates to:
  /// **'View deliveries'**
  String get staffViewDeliveries;

  /// No description provided for @staffAssignedCount.
  ///
  /// In en, this message translates to:
  /// **'Assigned'**
  String get staffAssignedCount;

  /// No description provided for @staffInProgressCount.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get staffInProgressCount;

  /// No description provided for @staffTodaysCollection.
  ///
  /// In en, this message translates to:
  /// **'Today\'s collection'**
  String get staffTodaysCollection;

  /// No description provided for @staffPhysicalCashLabel.
  ///
  /// In en, this message translates to:
  /// **'PHYSICAL CASH'**
  String get staffPhysicalCashLabel;

  /// No description provided for @staffViewSettlement.
  ///
  /// In en, this message translates to:
  /// **'View settlement'**
  String get staffViewSettlement;

  /// No description provided for @staffActiveAssignment.
  ///
  /// In en, this message translates to:
  /// **'Active assignment'**
  String get staffActiveAssignment;

  /// No description provided for @staffPhoneAssistedEyebrow.
  ///
  /// In en, this message translates to:
  /// **'PHONE-ASSISTED ORDERING'**
  String get staffPhoneAssistedEyebrow;

  /// No description provided for @staffTakeCallOrder.
  ///
  /// In en, this message translates to:
  /// **'Take a call order'**
  String get staffTakeCallOrder;

  /// No description provided for @staffStartNewSession.
  ///
  /// In en, this message translates to:
  /// **'Start new session'**
  String get staffStartNewSession;

  /// No description provided for @staffOrdersToday.
  ///
  /// In en, this message translates to:
  /// **'Orders today'**
  String get staffOrdersToday;

  /// No description provided for @staffConsentFirst.
  ///
  /// In en, this message translates to:
  /// **'Consent first'**
  String get staffConsentFirst;

  /// No description provided for @staffConsentFirstBody.
  ///
  /// In en, this message translates to:
  /// **'Capture customer consent before placing an order.'**
  String get staffConsentFirstBody;

  /// No description provided for @staffExactNumbersOnly.
  ///
  /// In en, this message translates to:
  /// **'Exact numbers only'**
  String get staffExactNumbersOnly;

  /// No description provided for @staffExactNumbersBody.
  ///
  /// In en, this message translates to:
  /// **'Searching by name or partial number is not available.'**
  String get staffExactNumbersBody;

  /// No description provided for @staffReadItBack.
  ///
  /// In en, this message translates to:
  /// **'Read it back'**
  String get staffReadItBack;

  /// No description provided for @staffStoreOpsEyebrow.
  ///
  /// In en, this message translates to:
  /// **'STORE OPERATIONS'**
  String get staffStoreOpsEyebrow;

  /// No description provided for @staffKeepOpsMoving.
  ///
  /// In en, this message translates to:
  /// **'Keep operations moving'**
  String get staffKeepOpsMoving;

  /// No description provided for @staffViewExceptions.
  ///
  /// In en, this message translates to:
  /// **'View exceptions'**
  String get staffViewExceptions;

  /// No description provided for @staffPickExceptions.
  ///
  /// In en, this message translates to:
  /// **'Pick exceptions'**
  String get staffPickExceptions;

  /// No description provided for @staffDeliveryFailures.
  ///
  /// In en, this message translates to:
  /// **'Delivery failures'**
  String get staffDeliveryFailures;

  /// No description provided for @staffNeedsDecision.
  ///
  /// In en, this message translates to:
  /// **'Needs a decision'**
  String get staffNeedsDecision;

  /// No description provided for @staffIndependentDecisions.
  ///
  /// In en, this message translates to:
  /// **'Independent decisions'**
  String get staffIndependentDecisions;

  /// No description provided for @staffIndependentDecisionsBody.
  ///
  /// In en, this message translates to:
  /// **'You cannot review your own submitted request.'**
  String get staffIndependentDecisionsBody;

  /// No description provided for @staffSafetyHoldTitle.
  ///
  /// In en, this message translates to:
  /// **'Inventory safety hold'**
  String get staffSafetyHoldTitle;

  /// No description provided for @staffDispatchBlockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Dispatch blocked'**
  String get staffDispatchBlockedTitle;

  /// No description provided for @staffDispatchBlockedBody.
  ///
  /// In en, this message translates to:
  /// **'Affected picked units must be physically unpicked.'**
  String get staffDispatchBlockedBody;

  /// No description provided for @staffNoRepeatDeductionTitle.
  ///
  /// In en, this message translates to:
  /// **'No repeated deduction'**
  String get staffNoRepeatDeductionTitle;

  /// No description provided for @staffNoRepeatDeductionBody.
  ///
  /// In en, this message translates to:
  /// **'A reattempt does not dispatch the same stock again.'**
  String get staffNoRepeatDeductionBody;

  /// No description provided for @staffPickTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'Pick'**
  String get staffPickTaskTitle;

  /// No description provided for @staffDeliveryTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get staffDeliveryTaskTitle;

  /// No description provided for @staffResumePicking.
  ///
  /// In en, this message translates to:
  /// **'Resume picking'**
  String get staffResumePicking;

  /// No description provided for @staffDeliveryCashConfirmNote.
  ///
  /// In en, this message translates to:
  /// **'After recording the cash, verify the customer\'s delivery code.'**
  String get staffDeliveryCashConfirmNote;

  /// No description provided for @staffConsentedLabel.
  ///
  /// In en, this message translates to:
  /// **'Consented'**
  String get staffConsentedLabel;

  /// No description provided for @staffDecisionRequestsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adjustment requests'**
  String get staffDecisionRequestsSubtitle;

  /// No description provided for @staffConnectionErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection unavailable'**
  String get staffConnectionErrorTitle;

  /// No description provided for @staffChangedLabel.
  ///
  /// In en, this message translates to:
  /// **'The package label changed'**
  String get staffChangedLabel;

  /// No description provided for @staffChooseReceiptOption.
  ///
  /// In en, this message translates to:
  /// **'Tap to select'**
  String get staffChooseReceiptOption;

  /// No description provided for @staffLabelPhoto.
  ///
  /// In en, this message translates to:
  /// **'Label photo {number}'**
  String staffLabelPhoto(int number);

  /// No description provided for @staffNoSupplierMatch.
  ///
  /// In en, this message translates to:
  /// **'No supplier found. Check the name or ask the person who sets up suppliers.'**
  String get staffNoSupplierMatch;

  /// No description provided for @staffPickAccepted.
  ///
  /// In en, this message translates to:
  /// **'Pick recorded'**
  String get staffPickAccepted;

  /// No description provided for @staffNextPick.
  ///
  /// In en, this message translates to:
  /// **'Next item to pick'**
  String get staffNextPick;

  /// No description provided for @staffReadyForRider.
  ///
  /// In en, this message translates to:
  /// **'Packed and ready for rider assignment'**
  String get staffReadyForRider;

  /// No description provided for @staffBagsLeft.
  ///
  /// In en, this message translates to:
  /// **'Bags left to scan: {count}'**
  String staffBagsLeft(int count);

  /// No description provided for @staffWaitingForReattempt.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the manager to review this delivery'**
  String get staffWaitingForReattempt;

  /// No description provided for @staffReturnToReceiving.
  ///
  /// In en, this message translates to:
  /// **'Bring the bags back to Receiving'**
  String get staffReturnToReceiving;

  /// No description provided for @staffDeliveryVerified.
  ///
  /// In en, this message translates to:
  /// **'Delivery verified'**
  String get staffDeliveryVerified;

  /// No description provided for @staffOpenDelivery.
  ///
  /// In en, this message translates to:
  /// **'Open delivery'**
  String get staffOpenDelivery;

  /// No description provided for @staffAdminWeb.
  ///
  /// In en, this message translates to:
  /// **'Platform work in Admin Web'**
  String get staffAdminWeb;

  /// No description provided for @staffAdminHandoff.
  ///
  /// In en, this message translates to:
  /// **'Use Admin Web to manage stores, staff access and policies.'**
  String get staffAdminHandoff;

  /// No description provided for @staffUpiPending.
  ///
  /// In en, this message translates to:
  /// **'Payment is still pending. Check again after the customer pays.'**
  String get staffUpiPending;

  /// No description provided for @staffRefreshExpiredQuote.
  ///
  /// In en, this message translates to:
  /// **'The quote expired. Get a fresh quote and read it back to the customer.'**
  String get staffRefreshExpiredQuote;

  /// No description provided for @staffScanPackage.
  ///
  /// In en, this message translates to:
  /// **'Scan package'**
  String get staffScanPackage;

  /// No description provided for @staffPackagePhotoHelp.
  ///
  /// In en, this message translates to:
  /// **'Add clear photos of the packaging and printed label. Read the label with the available extraction service or enter details manually.'**
  String get staffPackagePhotoHelp;

  /// No description provided for @staffCheckProduct.
  ///
  /// In en, this message translates to:
  /// **'Check product details'**
  String get staffCheckProduct;

  /// No description provided for @staffEnterStock.
  ///
  /// In en, this message translates to:
  /// **'Enter stock quantity'**
  String get staffEnterStock;

  /// No description provided for @staffSendToManager.
  ///
  /// In en, this message translates to:
  /// **'Send to manager'**
  String get staffSendToManager;

  /// No description provided for @staffLabelRead.
  ///
  /// In en, this message translates to:
  /// **'Label scanned. Check the suggested details.'**
  String get staffLabelRead;

  /// No description provided for @staffLabelReadUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The app could not read this label. Enter the details manually.'**
  String get staffLabelReadUnavailable;

  /// No description provided for @staffNeedsValue.
  ///
  /// In en, this message translates to:
  /// **'Missing'**
  String get staffNeedsValue;

  /// No description provided for @staffMoreProductDetails.
  ///
  /// In en, this message translates to:
  /// **'More product details'**
  String get staffMoreProductDetails;

  /// No description provided for @staffResolveProductConflicts.
  ///
  /// In en, this message translates to:
  /// **'Some label values differ. Check the details against the package.'**
  String get staffResolveProductConflicts;

  /// No description provided for @staffStockReviewHelp.
  ///
  /// In en, this message translates to:
  /// **'Check the details against the package, then enter the stock quantity and send everything to the manager.'**
  String get staffStockReviewHelp;

  /// No description provided for @staffCheckedAgainstPackage.
  ///
  /// In en, this message translates to:
  /// **'Receiver checked the details against the package before entering stock.'**
  String get staffCheckedAgainstPackage;

  /// No description provided for @staffNeedPackagePhoto.
  ///
  /// In en, this message translates to:
  /// **'Scan or upload a clear label photo first.'**
  String get staffNeedPackagePhoto;

  /// No description provided for @staffNeedProductBasics.
  ///
  /// In en, this message translates to:
  /// **'Open Check product details and enter the product name and whether it is packaged food.'**
  String get staffNeedProductBasics;

  /// No description provided for @staffDraftStockInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the supplier, storage bin, and purchase reference before sending.'**
  String get staffDraftStockInvalid;

  /// No description provided for @staffFieldPhotoMismatch.
  ///
  /// In en, this message translates to:
  /// **'Use a clear label or back-of-pack photo to confirm the product details.'**
  String get staffFieldPhotoMismatch;

  /// No description provided for @staffDraftValuesInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the product details. A pack size needs both an amount and a unit.'**
  String get staffDraftValuesInvalid;

  /// No description provided for @staffPurchaseDoesNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Check that the purchase reference matches the supplier and product.'**
  String get staffPurchaseDoesNotMatch;

  /// No description provided for @receiverNavReceive.
  ///
  /// In en, this message translates to:
  /// **'Receive'**
  String get receiverNavReceive;

  /// No description provided for @receiverReceiveProducts.
  ///
  /// In en, this message translates to:
  /// **'Receive products'**
  String get receiverReceiveProducts;

  /// No description provided for @receiverReceiveHint.
  ///
  /// In en, this message translates to:
  /// **'Scan incoming products and record each batch.'**
  String get receiverReceiveHint;

  /// No description provided for @receiverStartDelivery.
  ///
  /// In en, this message translates to:
  /// **'Start receiving'**
  String get receiverStartDelivery;

  /// No description provided for @receiverContinueDelivery.
  ///
  /// In en, this message translates to:
  /// **'Continue receiving'**
  String get receiverContinueDelivery;

  /// No description provided for @receiverFinishDelivery.
  ///
  /// In en, this message translates to:
  /// **'Finish receiving'**
  String get receiverFinishDelivery;

  /// No description provided for @receiverReceiptsRecorded.
  ///
  /// In en, this message translates to:
  /// **'Accepted receipts'**
  String get receiverReceiptsRecorded;

  /// No description provided for @receiverSavedWorkRemains.
  ///
  /// In en, this message translates to:
  /// **'Saved registrations remain available in Activity.'**
  String get receiverSavedWorkRemains;

  /// No description provided for @receiverAddPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get receiverAddPhoto;

  /// No description provided for @receiverCameraLabel.
  ///
  /// In en, this message translates to:
  /// **'Camera — label photo (saved securely)'**
  String get receiverCameraLabel;

  /// No description provided for @receiverGalleryOnline.
  ///
  /// In en, this message translates to:
  /// **'Gallery — upload online'**
  String get receiverGalleryOnline;

  /// No description provided for @receiverSubmissionWarning.
  ///
  /// In en, this message translates to:
  /// **'Confirm the printed product information and evidence before submitting. Submission is not approval or release for sale.'**
  String get receiverSubmissionWarning;

  /// No description provided for @receiverInventory.
  ///
  /// In en, this message translates to:
  /// **'Inventory'**
  String get receiverInventory;

  /// No description provided for @receiverInventoryHint.
  ///
  /// In en, this message translates to:
  /// **'View batches and stock quantities'**
  String get receiverInventoryHint;

  /// No description provided for @receiverMySubmissions.
  ///
  /// In en, this message translates to:
  /// **'Product submissions'**
  String get receiverMySubmissions;

  /// No description provided for @receiverSubmissionsHint.
  ///
  /// In en, this message translates to:
  /// **'Resume work or check review results'**
  String get receiverSubmissionsHint;

  /// No description provided for @receiverSync.
  ///
  /// In en, this message translates to:
  /// **'Synchronization'**
  String get receiverSync;

  /// No description provided for @receiverReceiptSuccess.
  ///
  /// In en, this message translates to:
  /// **'Stock received'**
  String get receiverReceiptSuccess;

  /// No description provided for @receiverBarcodeOptions.
  ///
  /// In en, this message translates to:
  /// **'Barcode type / manual options'**
  String get receiverBarcodeOptions;

  /// No description provided for @receiverManufacturerCode.
  ///
  /// In en, this message translates to:
  /// **'Manufacturer barcode (GTIN)'**
  String get receiverManufacturerCode;

  /// No description provided for @receiverStoreCode.
  ///
  /// In en, this message translates to:
  /// **'Store barcode'**
  String get receiverStoreCode;

  /// No description provided for @receiverFindProduct.
  ///
  /// In en, this message translates to:
  /// **'Find a product manually'**
  String get receiverFindProduct;

  /// No description provided for @receiverMatchAndReceive.
  ///
  /// In en, this message translates to:
  /// **'Product matches — receive stock'**
  String get receiverMatchAndReceive;

  /// No description provided for @receiverRegisterProduct.
  ///
  /// In en, this message translates to:
  /// **'Register product'**
  String get receiverRegisterProduct;

  /// No description provided for @receiverVerifyDetails.
  ///
  /// In en, this message translates to:
  /// **'Verify printed details'**
  String get receiverVerifyDetails;

  /// No description provided for @receiverVerifyHint.
  ///
  /// In en, this message translates to:
  /// **'Select each observed value and confirm it against the actual packaging.'**
  String get receiverVerifyHint;

  /// No description provided for @receiverSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted for approval'**
  String get receiverSubmitted;

  /// No description provided for @receiverSubmittedHint.
  ///
  /// In en, this message translates to:
  /// **'The registration is submitted. If stock is received, it remains on hold until independent verification and release.'**
  String get receiverSubmittedHint;

  /// No description provided for @receiverReceiveOnHold.
  ///
  /// In en, this message translates to:
  /// **'Receive stock on hold'**
  String get receiverReceiveOnHold;

  /// No description provided for @receiverScanNext.
  ///
  /// In en, this message translates to:
  /// **'Scan next product'**
  String get receiverScanNext;

  /// No description provided for @receiverNoPendingUploads.
  ///
  /// In en, this message translates to:
  /// **'No uploads waiting'**
  String get receiverNoPendingUploads;

  /// No description provided for @receiverRecentUploads.
  ///
  /// In en, this message translates to:
  /// **'Accepted uploads'**
  String get receiverRecentUploads;

  /// No description provided for @receiverNeedsAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get receiverNeedsAttention;

  /// No description provided for @receiverUnfinished.
  ///
  /// In en, this message translates to:
  /// **'Unfinished'**
  String get receiverUnfinished;

  /// No description provided for @receiverNeedsChanges.
  ///
  /// In en, this message translates to:
  /// **'Needs changes'**
  String get receiverNeedsChanges;

  /// No description provided for @receiverReadyToSubmit.
  ///
  /// In en, this message translates to:
  /// **'Ready for submission'**
  String get receiverReadyToSubmit;

  /// No description provided for @receiverApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get receiverApproved;

  /// No description provided for @receiverRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get receiverRejected;

  /// No description provided for @receiverClosedDraft.
  ///
  /// In en, this message translates to:
  /// **'Closed registration'**
  String get receiverClosedDraft;

  /// No description provided for @receiverInventoryLimited.
  ///
  /// In en, this message translates to:
  /// **'Showing up to 200 matching batches. Refine your search to find a specific product or location.'**
  String get receiverInventoryLimited;

  /// No description provided for @receiverAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get receiverAvailable;

  /// No description provided for @receiverOnHold.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get receiverOnHold;

  /// No description provided for @receiverExpiry.
  ///
  /// In en, this message translates to:
  /// **'Expiry'**
  String get receiverExpiry;

  /// No description provided for @receiverSynced.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get receiverSynced;

  /// No description provided for @receiverConfirmBeforeReview.
  ///
  /// In en, this message translates to:
  /// **'Confirm the product name and whether it is packaged food, and resolve any conflicting label values before continuing.'**
  String get receiverConfirmBeforeReview;

  /// No description provided for @receiverMrpRupees.
  ///
  /// In en, this message translates to:
  /// **'Printed MRP per pack (₹)'**
  String get receiverMrpRupees;

  /// No description provided for @receiverSelectBatch.
  ///
  /// In en, this message translates to:
  /// **'Find product or batch'**
  String get receiverSelectBatch;

  /// No description provided for @receiverAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced options'**
  String get receiverAdvanced;

  /// No description provided for @receiverUnknownLocation.
  ///
  /// In en, this message translates to:
  /// **'Location unavailable'**
  String get receiverUnknownLocation;

  /// No description provided for @receiverDamageHint.
  ///
  /// In en, this message translates to:
  /// **'Choose the affected batch and bin, enter the quantity and attach a photo.'**
  String get receiverDamageHint;

  /// No description provided for @receiverRetryDamage.
  ///
  /// In en, this message translates to:
  /// **'Retry same damage report'**
  String get receiverRetryDamage;

  /// No description provided for @receiverRetryDamageHint.
  ///
  /// In en, this message translates to:
  /// **'The report is saved securely before submission. Retry the same report if the response is interrupted; do not create a duplicate.'**
  String get receiverRetryDamageHint;

  /// No description provided for @receiverDamageRecorded.
  ///
  /// In en, this message translates to:
  /// **'Damage report recorded'**
  String get receiverDamageRecorded;

  /// No description provided for @receiverDamageRecordedHint.
  ///
  /// In en, this message translates to:
  /// **'The server accepted the report. Follow the stock safety and review instructions.'**
  String get receiverDamageRecordedHint;

  /// No description provided for @receiverStartCount.
  ///
  /// In en, this message translates to:
  /// **'Start stock count'**
  String get receiverStartCount;

  /// No description provided for @receiverResumeCount.
  ///
  /// In en, this message translates to:
  /// **'View or resume last count'**
  String get receiverResumeCount;

  /// No description provided for @receiverPhysical.
  ///
  /// In en, this message translates to:
  /// **'Physical'**
  String get receiverPhysical;

  /// No description provided for @receiverSellable.
  ///
  /// In en, this message translates to:
  /// **'Sellable'**
  String get receiverSellable;

  /// No description provided for @receiverReserved.
  ///
  /// In en, this message translates to:
  /// **'Reserved'**
  String get receiverReserved;

  /// No description provided for @receiverPicked.
  ///
  /// In en, this message translates to:
  /// **'Picked'**
  String get receiverPicked;

  /// No description provided for @receiverOriginalBin.
  ///
  /// In en, this message translates to:
  /// **'Original receiving bin'**
  String get receiverOriginalBin;

  /// No description provided for @receiverViewBins.
  ///
  /// In en, this message translates to:
  /// **'View current bins'**
  String get receiverViewBins;

  /// No description provided for @receiverSearchInventory.
  ///
  /// In en, this message translates to:
  /// **'Search product, batch or bin'**
  String get receiverSearchInventory;

  /// No description provided for @receiverAllBatches.
  ///
  /// In en, this message translates to:
  /// **'All results'**
  String get receiverAllBatches;

  /// No description provided for @receiverHeldBatches.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get receiverHeldBatches;

  /// No description provided for @receiverExpiryBatches.
  ///
  /// In en, this message translates to:
  /// **'With expiry date'**
  String get receiverExpiryBatches;

  /// No description provided for @receiverBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get receiverBack;

  /// No description provided for @receiverContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get receiverContinue;

  /// No description provided for @receiverStepPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get receiverStepPhotos;

  /// No description provided for @receiverStepDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get receiverStepDetails;

  /// No description provided for @receiverStepVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get receiverStepVerify;

  /// No description provided for @receiverStepSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get receiverStepSubmit;

  /// No description provided for @receiverSessionRestored.
  ///
  /// In en, this message translates to:
  /// **'Continue the saved delivery'**
  String get receiverSessionRestored;

  /// No description provided for @receiverCountQuantityRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the physical quantity counted before submitting.'**
  String get receiverCountQuantityRequired;

  /// No description provided for @receiverCountNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'This saved count needs attention. Review the last count before starting another.'**
  String get receiverCountNeedsReview;

  /// No description provided for @receiverBatchStatus.
  ///
  /// In en, this message translates to:
  /// **'Batch status'**
  String get receiverBatchStatus;

  /// No description provided for @receiverHeld.
  ///
  /// In en, this message translates to:
  /// **'Safety hold'**
  String get receiverHeld;

  /// No description provided for @receiverLive.
  ///
  /// In en, this message translates to:
  /// **'Released batch'**
  String get receiverLive;

  /// No description provided for @receiverExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get receiverExpired;

  /// No description provided for @receiverPending.
  ///
  /// In en, this message translates to:
  /// **'Awaiting verification'**
  String get receiverPending;

  /// No description provided for @receiverRejectedLot.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get receiverRejectedLot;

  /// No description provided for @receiverNewPhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get receiverNewPhoto;

  /// No description provided for @receiverSyncCaution.
  ///
  /// In en, this message translates to:
  /// **'Only saved drafts and evidence are retried automatically. Stock receipts and damage reports require confirmation.'**
  String get receiverSyncCaution;

  /// No description provided for @receiverGalleryPhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get receiverGalleryPhoto;

  /// No description provided for @receiverReturnConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm physical return'**
  String get receiverReturnConfirm;

  /// No description provided for @receiverReviewedCount.
  ///
  /// In en, this message translates to:
  /// **'Reviewed'**
  String get receiverReviewedCount;

  /// No description provided for @receiverDiscardRejected.
  ///
  /// In en, this message translates to:
  /// **'Clear rejected report'**
  String get receiverDiscardRejected;

  /// No description provided for @receiverDiscardRejectedHint.
  ///
  /// In en, this message translates to:
  /// **'Clear this saved report only after checking the rejected result. This does not change any server inventory.'**
  String get receiverDiscardRejectedHint;

  /// No description provided for @receiver3Review.
  ///
  /// In en, this message translates to:
  /// **'Review product information'**
  String get receiver3Review;

  /// No description provided for @receiver3ReviewHint.
  ///
  /// In en, this message translates to:
  /// **'Check each value against its packaging photo. Edit anything incorrect before confirming.'**
  String get receiver3ReviewHint;

  /// No description provided for @receiver3Food.
  ///
  /// In en, this message translates to:
  /// **'Packaged food'**
  String get receiver3Food;

  /// No description provided for @receiver3NonFood.
  ///
  /// In en, this message translates to:
  /// **'Non-food product'**
  String get receiver3NonFood;

  /// No description provided for @receiver3Classify.
  ///
  /// In en, this message translates to:
  /// **'Choose the product type'**
  String get receiver3Classify;

  /// No description provided for @receiver3FoodHint.
  ///
  /// In en, this message translates to:
  /// **'Ingredients, nutrition and allergens'**
  String get receiver3FoodHint;

  /// No description provided for @receiver3NonFoodHint.
  ///
  /// In en, this message translates to:
  /// **'Personal care, cleaning and household products'**
  String get receiver3NonFoodHint;

  /// No description provided for @receiver3SelectReviewed.
  ///
  /// In en, this message translates to:
  /// **'Select all reviewable values'**
  String get receiver3SelectReviewed;

  /// No description provided for @receiver3Attest.
  ///
  /// In en, this message translates to:
  /// **'I checked the selected values against their indicated packaging photos.'**
  String get receiver3Attest;

  /// No description provided for @receiver3ConfirmSelected.
  ///
  /// In en, this message translates to:
  /// **'Confirm selected fields'**
  String get receiver3ConfirmSelected;

  /// No description provided for @receiver3Conflict.
  ///
  /// In en, this message translates to:
  /// **'Conflicting values — choose the correct one'**
  String get receiver3Conflict;

  /// No description provided for @receiver3PickEvidence.
  ///
  /// In en, this message translates to:
  /// **'Choose the photo that proves this value'**
  String get receiver3PickEvidence;

  /// No description provided for @receiver3EvidenceMissing.
  ///
  /// In en, this message translates to:
  /// **'Add the appropriate packaging or batch photo before confirming.'**
  String get receiver3EvidenceMissing;

  /// No description provided for @receiver3Verified.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get receiver3Verified;

  /// No description provided for @receiver3Unverified.
  ///
  /// In en, this message translates to:
  /// **'Needs verification'**
  String get receiver3Unverified;

  /// No description provided for @receiver3AuditReason.
  ///
  /// In en, this message translates to:
  /// **'Verified against product packaging'**
  String get receiver3AuditReason;

  /// No description provided for @receiver3ReviewReason.
  ///
  /// In en, this message translates to:
  /// **'Receiver reviewed and confirmed the product label.'**
  String get receiver3ReviewReason;

  /// No description provided for @receiver3ReviewRequired.
  ///
  /// In en, this message translates to:
  /// **'Review these fields before continuing:'**
  String get receiver3ReviewRequired;

  /// No description provided for @receiver3Photos.
  ///
  /// In en, this message translates to:
  /// **'Packaging photos'**
  String get receiver3Photos;

  /// No description provided for @receiver3Front.
  ///
  /// In en, this message translates to:
  /// **'Front packaging'**
  String get receiver3Front;

  /// No description provided for @receiver3Back.
  ///
  /// In en, this message translates to:
  /// **'Back / product label'**
  String get receiver3Back;

  /// No description provided for @receiver3LotPhoto.
  ///
  /// In en, this message translates to:
  /// **'Batch, dates and stamped MRP'**
  String get receiver3LotPhoto;

  /// No description provided for @receiver3OtherPhoto.
  ///
  /// In en, this message translates to:
  /// **'Other label photo'**
  String get receiver3OtherPhoto;

  /// No description provided for @receiver3PhotoAttached.
  ///
  /// In en, this message translates to:
  /// **'Attached — not yet extracted'**
  String get receiver3PhotoAttached;

  /// No description provided for @receiver3PhotoSuccess.
  ///
  /// In en, this message translates to:
  /// **'Extraction completed'**
  String get receiver3PhotoSuccess;

  /// No description provided for @receiver3PhotoEmpty.
  ///
  /// In en, this message translates to:
  /// **'No readable fields — use a clearer photo or enter manually.'**
  String get receiver3PhotoEmpty;

  /// No description provided for @receiver3PhotoTimeout.
  ///
  /// In en, this message translates to:
  /// **'Extraction timed out — retry'**
  String get receiver3PhotoTimeout;

  /// No description provided for @receiver3PhotoDisabled.
  ///
  /// In en, this message translates to:
  /// **'OCR service is not configured'**
  String get receiver3PhotoDisabled;

  /// No description provided for @receiver3PhotoFailed.
  ///
  /// In en, this message translates to:
  /// **'Extraction failed — retry or check server logs'**
  String get receiver3PhotoFailed;

  /// No description provided for @receiver3ExtractAll.
  ///
  /// In en, this message translates to:
  /// **'Read all pending / failed photos'**
  String get receiver3ExtractAll;

  /// No description provided for @receiver3Processing.
  ///
  /// In en, this message translates to:
  /// **'Reading label…'**
  String get receiver3Processing;

  /// No description provided for @receiver3PhotoRetention.
  ///
  /// In en, this message translates to:
  /// **'Attached evidence is retained for audit. Add a clearer photo to correct it.'**
  String get receiver3PhotoRetention;

  /// No description provided for @receiver3Required.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get receiver3Required;

  /// No description provided for @receiver3Optional.
  ///
  /// In en, this message translates to:
  /// **'Additional details'**
  String get receiver3Optional;

  /// No description provided for @receiver3SupplierNeeded.
  ///
  /// In en, this message translates to:
  /// **'Supplier not listed?'**
  String get receiver3SupplierNeeded;

  /// No description provided for @receiver3SupplierHandoff.
  ///
  /// In en, this message translates to:
  /// **'Prepare supplier registration request'**
  String get receiver3SupplierHandoff;

  /// No description provided for @receiver3SupplierNote.
  ///
  /// In en, this message translates to:
  /// **'New suppliers must be registered and approved by a Manager before stock can be received. This prepares a request to share with your Manager; it does not create a supplier record.'**
  String get receiver3SupplierNote;

  /// No description provided for @receiver3SupplierName.
  ///
  /// In en, this message translates to:
  /// **'Supplier company name'**
  String get receiver3SupplierName;

  /// No description provided for @receiver3SupplierPhone.
  ///
  /// In en, this message translates to:
  /// **'Contact number'**
  String get receiver3SupplierPhone;

  /// No description provided for @receiver3SupplierGst.
  ///
  /// In en, this message translates to:
  /// **'GSTIN (if applicable)'**
  String get receiver3SupplierGst;

  /// No description provided for @receiver3SupplierAddress.
  ///
  /// In en, this message translates to:
  /// **'Business address'**
  String get receiver3SupplierAddress;

  /// No description provided for @receiver3SupplierCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy request for Manager'**
  String get receiver3SupplierCopy;

  /// No description provided for @receiver3SupplierCopied.
  ///
  /// In en, this message translates to:
  /// **'Request copied. Send it to your Manager with the supporting invoice.'**
  String get receiver3SupplierCopied;

  /// No description provided for @receiver3Quantity.
  ///
  /// In en, this message translates to:
  /// **'Received units'**
  String get receiver3Quantity;

  /// No description provided for @receiver3DamagePackaging.
  ///
  /// In en, this message translates to:
  /// **'Packaging damaged'**
  String get receiver3DamagePackaging;

  /// No description provided for @receiver3DamageLeak.
  ///
  /// In en, this message translates to:
  /// **'Leakage'**
  String get receiver3DamageLeak;

  /// No description provided for @receiver3DamageExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get receiver3DamageExpired;

  /// No description provided for @receiver3DamageBroken.
  ///
  /// In en, this message translates to:
  /// **'Broken product'**
  String get receiver3DamageBroken;

  /// No description provided for @receiver3DamageSeal.
  ///
  /// In en, this message translates to:
  /// **'Seal broken'**
  String get receiver3DamageSeal;

  /// No description provided for @receiver3Other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get receiver3Other;

  /// No description provided for @receiver3PrintedDate.
  ///
  /// In en, this message translates to:
  /// **'Printed date (as shown on packaging)'**
  String get receiver3PrintedDate;

  /// No description provided for @receiver3Category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get receiver3Category;

  /// No description provided for @receiver3Tax.
  ///
  /// In en, this message translates to:
  /// **'Tax classification'**
  String get receiver3Tax;

  /// No description provided for @receiver3Change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get receiver3Change;

  /// No description provided for @receiver3PickSupplier.
  ///
  /// In en, this message translates to:
  /// **'Choose supplier'**
  String get receiver3PickSupplier;

  /// No description provided for @receiver3Set.
  ///
  /// In en, this message translates to:
  /// **'Assigned — tap to view or change'**
  String get receiver3Set;

  /// No description provided for @receiver3Source.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get receiver3Source;

  /// No description provided for @receiver3NoValue.
  ///
  /// In en, this message translates to:
  /// **'Not captured'**
  String get receiver3NoValue;

  /// No description provided for @receiver3ContinueReview.
  ///
  /// In en, this message translates to:
  /// **'Continue to submission'**
  String get receiver3ContinueReview;

  /// No description provided for @receiver3Submit.
  ///
  /// In en, this message translates to:
  /// **'Send for manager approval'**
  String get receiver3Submit;

  /// No description provided for @receiver3FinishReview.
  ///
  /// In en, this message translates to:
  /// **'Confirm the required fields and resolve conflicts first.'**
  String get receiver3FinishReview;

  /// No description provided for @receiver3Correction.
  ///
  /// In en, this message translates to:
  /// **'Correct value'**
  String get receiver3Correction;

  /// No description provided for @receiver3CorrectionReason.
  ///
  /// In en, this message translates to:
  /// **'Reason for correction or conflict resolution'**
  String get receiver3CorrectionReason;

  /// No description provided for @receiver3Manual.
  ///
  /// In en, this message translates to:
  /// **'Enter or edit missing values'**
  String get receiver3Manual;

  /// No description provided for @receiver3EvidenceType.
  ///
  /// In en, this message translates to:
  /// **'Photo type'**
  String get receiver3EvidenceType;

  /// No description provided for @receiver3SelectBin.
  ///
  /// In en, this message translates to:
  /// **'Select a storage bin'**
  String get receiver3SelectBin;

  /// No description provided for @receiver3DamageReason.
  ///
  /// In en, this message translates to:
  /// **'Select damage reason'**
  String get receiver3DamageReason;

  /// No description provided for @receiver3FoodOnly.
  ///
  /// In en, this message translates to:
  /// **'Food-specific declarations'**
  String get receiver3FoodOnly;

  /// No description provided for @receiver3NotApplicable.
  ///
  /// In en, this message translates to:
  /// **'Not applicable'**
  String get receiver3NotApplicable;

  /// No description provided for @receiver3MissingEvidence.
  ///
  /// In en, this message translates to:
  /// **'No matching evidence'**
  String get receiver3MissingEvidence;

  /// No description provided for @receiver3ImageSource.
  ///
  /// In en, this message translates to:
  /// **'Choose camera or gallery'**
  String get receiver3ImageSource;

  /// No description provided for @receiver3PendingUpload.
  ///
  /// In en, this message translates to:
  /// **'Photo queued for secure upload. Retry from Sync if offline.'**
  String get receiver3PendingUpload;

  /// No description provided for @receiver3ChooseUnit.
  ///
  /// In en, this message translates to:
  /// **'Choose quantity unit'**
  String get receiver3ChooseUnit;

  /// No description provided for @receiver3ManualConflict.
  ///
  /// In en, this message translates to:
  /// **'A correction creates a new observation. Select it in the conflict section and record the reason.'**
  String get receiver3ManualConflict;

  /// No description provided for @receiver3ViewPhoto.
  ///
  /// In en, this message translates to:
  /// **'View evidence photo'**
  String get receiver3ViewPhoto;

  /// No description provided for @receiver3PackMrp.
  ///
  /// In en, this message translates to:
  /// **'Lot-stamped MRP (₹)'**
  String get receiver3PackMrp;

  /// No description provided for @receiverDeleteEntry.
  ///
  /// In en, this message translates to:
  /// **'Delete entry'**
  String get receiverDeleteEntry;

  /// No description provided for @receiverDeleteEntryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {product} from your active submissions? Its audit history and photos will be retained. Entries with received stock or Manager decisions cannot be deleted.'**
  String receiverDeleteEntryConfirm(String product);

  /// No description provided for @receiverEntryDeleted.
  ///
  /// In en, this message translates to:
  /// **'Entry removed.'**
  String get receiverEntryDeleted;

  /// No description provided for @receiverDeleteSyncFirst.
  ///
  /// In en, this message translates to:
  /// **'Sync pending photos before deleting an entry.'**
  String get receiverDeleteSyncFirst;

  /// No description provided for @receiverDeleteManagerDecision.
  ///
  /// In en, this message translates to:
  /// **'This product already has a Manager decision or listing. Ask your Manager to handle changes.'**
  String get receiverDeleteManagerDecision;

  /// No description provided for @receiverDeleteStockReceived.
  ///
  /// In en, this message translates to:
  /// **'Stock has already been received for this product. Ask your Manager to resolve it through inventory.'**
  String get receiverDeleteStockReceived;

  /// No description provided for @staffDeleteBag.
  ///
  /// In en, this message translates to:
  /// **'Delete bag'**
  String get staffDeleteBag;

  /// No description provided for @staffDeleteBagConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this unsealed bag? Take any products out of it. They will remain picked and can be packed into another bag. The old label cannot be reused.'**
  String get staffDeleteBagConfirm;

  /// No description provided for @staffKeepBag.
  ///
  /// In en, this message translates to:
  /// **'Keep bag'**
  String get staffKeepBag;

  /// No description provided for @staffOrderProgress.
  ///
  /// In en, this message translates to:
  /// **'Order progress'**
  String get staffOrderProgress;

  /// No description provided for @staffAwaitManager.
  ///
  /// In en, this message translates to:
  /// **'Waiting for manager review'**
  String get staffAwaitManager;

  /// No description provided for @staffSealAllBags.
  ///
  /// In en, this message translates to:
  /// **'Seal every active bag before completing packing.'**
  String get staffSealAllBags;

  /// No description provided for @staffBagContentsIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Pack all collected products before completing packing.'**
  String get staffBagContentsIncomplete;

  /// No description provided for @staffDeliveryDelayTitle.
  ///
  /// In en, this message translates to:
  /// **'Delivery window unavailable'**
  String get staffDeliveryDelayTitle;

  /// No description provided for @staffDeliveryDelayBody.
  ///
  /// In en, this message translates to:
  /// **'Awaiting Manager resolution. Your Manager can reschedule or cancel this order. Refresh after the decision.'**
  String get staffDeliveryDelayBody;

  /// No description provided for @staffReturnCancellation.
  ///
  /// In en, this message translates to:
  /// **'Cancellation requested'**
  String get staffReturnCancellation;

  /// No description provided for @staffReturnCancellationBody.
  ///
  /// In en, this message translates to:
  /// **'Return the listed products before the Manager finalizes cancellation.'**
  String get staffReturnCancellationBody;

  /// No description provided for @staffReturnAwaitManager.
  ///
  /// In en, this message translates to:
  /// **'Awaiting Manager review. Refresh to see the latest status.'**
  String get staffReturnAwaitManager;

  /// No description provided for @staffReturnReasonSafety.
  ///
  /// In en, this message translates to:
  /// **'Stock safety return'**
  String get staffReturnReasonSafety;

  /// No description provided for @staffReturnReasonCancel.
  ///
  /// In en, this message translates to:
  /// **'Order cancellation'**
  String get staffReturnReasonCancel;

  /// No description provided for @staffReturnQuantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity to return'**
  String get staffReturnQuantity;

  /// No description provided for @staffReturnShelf.
  ///
  /// In en, this message translates to:
  /// **'Original inventory location'**
  String get staffReturnShelf;

  /// No description provided for @staffReturnBatch.
  ///
  /// In en, this message translates to:
  /// **'Batch'**
  String get staffReturnBatch;

  /// No description provided for @staffReturnVerifyBag.
  ///
  /// In en, this message translates to:
  /// **'1. Verify bag labels'**
  String get staffReturnVerifyBag;

  /// No description provided for @staffReturnNoBag.
  ///
  /// In en, this message translates to:
  /// **'No bag label is required for this return.'**
  String get staffReturnNoBag;

  /// No description provided for @staffReturnScanBag.
  ///
  /// In en, this message translates to:
  /// **'Scan bag label'**
  String get staffReturnScanBag;

  /// No description provided for @staffReturnWrongBag.
  ///
  /// In en, this message translates to:
  /// **'This label does not belong to the required bags.'**
  String get staffReturnWrongBag;

  /// No description provided for @staffReturnAllBags.
  ///
  /// In en, this message translates to:
  /// **'All required bag labels verified'**
  String get staffReturnAllBags;

  /// No description provided for @staffReturnInspect.
  ///
  /// In en, this message translates to:
  /// **'2. Inspect the product'**
  String get staffReturnInspect;

  /// No description provided for @staffReturnIntact.
  ///
  /// In en, this message translates to:
  /// **'Intact and undamaged'**
  String get staffReturnIntact;

  /// No description provided for @staffReturnDamaged.
  ///
  /// In en, this message translates to:
  /// **'Damaged or unsafe'**
  String get staffReturnDamaged;

  /// No description provided for @staffReturnIntactNote.
  ///
  /// In en, this message translates to:
  /// **'Return to the indicated shelf only if eligible. The server checks eligibility again.'**
  String get staffReturnIntactNote;

  /// No description provided for @staffReturnDamagedNote.
  ///
  /// In en, this message translates to:
  /// **'Keep damaged or unsafe items separate from sellable stock at the indicated inventory location. The system records blocked stock.'**
  String get staffReturnDamagedNote;

  /// No description provided for @staffReturnPhysical.
  ///
  /// In en, this message translates to:
  /// **'3. Confirm physical return'**
  String get staffReturnPhysical;

  /// No description provided for @staffReturnPhysicalCheck.
  ///
  /// In en, this message translates to:
  /// **'I verified the product, batch and quantity and physically returned the items as instructed.'**
  String get staffReturnPhysicalCheck;

  /// No description provided for @staffReturnSubmit.
  ///
  /// In en, this message translates to:
  /// **'Confirm return'**
  String get staffReturnSubmit;

  /// No description provided for @staffReturnBagMismatch.
  ///
  /// In en, this message translates to:
  /// **'Bag verification failed. Refresh the return task and scan the required labels again.'**
  String get staffReturnBagMismatch;

  /// No description provided for @staffReturnStockMismatch.
  ///
  /// In en, this message translates to:
  /// **'Stock details changed. Refresh the return task before trying again.'**
  String get staffReturnStockMismatch;

  /// No description provided for @receiverVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Check product details'**
  String get receiverVerifyTitle;

  /// No description provided for @receiverVerifyIntro.
  ///
  /// In en, this message translates to:
  /// **'Review required issues first. Compare the suggested value with the actual packaging.'**
  String get receiverVerifyIntro;

  /// No description provided for @receiverVerifyProgress.
  ///
  /// In en, this message translates to:
  /// **'Verification progress'**
  String get receiverVerifyProgress;

  /// No description provided for @receiverVerifyRequiredRemaining.
  ///
  /// In en, this message translates to:
  /// **'required fields to resolve'**
  String get receiverVerifyRequiredRemaining;

  /// No description provided for @receiverVerifyOptionalRemaining.
  ///
  /// In en, this message translates to:
  /// **'additional fields to check'**
  String get receiverVerifyOptionalRemaining;

  /// No description provided for @receiverVerifyPriority.
  ///
  /// In en, this message translates to:
  /// **'Start with the required checks'**
  String get receiverVerifyPriority;

  /// No description provided for @receiverVerifyPriorityHint.
  ///
  /// In en, this message translates to:
  /// **'Resolve conflicting values and missing required details. You can review additional fields before submitting.'**
  String get receiverVerifyPriorityHint;

  /// No description provided for @receiverVerifyRequired.
  ///
  /// In en, this message translates to:
  /// **'Required check'**
  String get receiverVerifyRequired;

  /// No description provided for @receiverVerifyAdditional.
  ///
  /// In en, this message translates to:
  /// **'Additional check'**
  String get receiverVerifyAdditional;

  /// No description provided for @receiverVerifyChooseField.
  ///
  /// In en, this message translates to:
  /// **'Choose a field to review'**
  String get receiverVerifyChooseField;

  /// No description provided for @receiverVerifyChooseValue.
  ///
  /// In en, this message translates to:
  /// **'Choose the value printed on the package.'**
  String get receiverVerifyChooseValue;

  /// No description provided for @receiverVerifyCompareHint.
  ///
  /// In en, this message translates to:
  /// **'Compare this value with the evidence photo.'**
  String get receiverVerifyCompareHint;

  /// No description provided for @receiverVerifyEnteredValue.
  ///
  /// In en, this message translates to:
  /// **'Recorded value'**
  String get receiverVerifyEnteredValue;

  /// No description provided for @receiverVerifyEditValue.
  ///
  /// In en, this message translates to:
  /// **'Edit value'**
  String get receiverVerifyEditValue;

  /// No description provided for @receiverVerifyProof.
  ///
  /// In en, this message translates to:
  /// **'Packaging evidence'**
  String get receiverVerifyProof;

  /// No description provided for @receiverVerifyConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'Confirm only after checking this value against the packaging photo.'**
  String get receiverVerifyConfirmHint;

  /// No description provided for @receiverVerifyConfirmMatch.
  ///
  /// In en, this message translates to:
  /// **'Confirm packaging match'**
  String get receiverVerifyConfirmMatch;

  /// No description provided for @receiverVerifyConflictReason.
  ///
  /// In en, this message translates to:
  /// **'Receiver selected the matching value after comparing conflicting observations against packaging evidence.'**
  String get receiverVerifyConflictReason;

  /// No description provided for @receiverVerifyBatchTitle.
  ///
  /// In en, this message translates to:
  /// **'Review other values on this photo'**
  String get receiverVerifyBatchTitle;

  /// No description provided for @receiverVerifyBatchHint.
  ///
  /// In en, this message translates to:
  /// **'Check every value listed below against this same photo. Edit any incorrect value before confirming the group.'**
  String get receiverVerifyBatchHint;

  /// No description provided for @receiverVerifyConfirmBatch.
  ///
  /// In en, this message translates to:
  /// **'Confirm all listed values match'**
  String get receiverVerifyConfirmBatch;

  /// No description provided for @receiverVerifyFields.
  ///
  /// In en, this message translates to:
  /// **'fields'**
  String get receiverVerifyFields;

  /// No description provided for @receiverVerifyNextField.
  ///
  /// In en, this message translates to:
  /// **'Next field'**
  String get receiverVerifyNextField;

  /// No description provided for @receiverVerifyCompleted.
  ///
  /// In en, this message translates to:
  /// **'Verified fields'**
  String get receiverVerifyCompleted;

  /// No description provided for @receiverVerifyReady.
  ///
  /// In en, this message translates to:
  /// **'Required checks complete'**
  String get receiverVerifyReady;

  /// No description provided for @receiverVerifyReadyHint.
  ///
  /// In en, this message translates to:
  /// **'You can continue to submission. Manager approval is still required.'**
  String get receiverVerifyReadyHint;

  /// No description provided for @receiverVerifyMissingHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the value as printed on the product. Then verify it against evidence.'**
  String get receiverVerifyMissingHint;

  /// No description provided for @receiverVerifyPurchaseHint.
  ///
  /// In en, this message translates to:
  /// **'Check the purchase reference and supplier against the receiving session.'**
  String get receiverVerifyPurchaseHint;

  /// No description provided for @receiverVerifyClassificationHint.
  ///
  /// In en, this message translates to:
  /// **'Select a valid registered classification using Edit value.'**
  String get receiverVerifyClassificationHint;

  /// No description provided for @receiverVerifyPhotoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Photo unavailable. Retry or open the original photo.'**
  String get receiverVerifyPhotoUnavailable;

  /// No description provided for @receiverVerifyPhotoZoom.
  ///
  /// In en, this message translates to:
  /// **'Open / zoom photo'**
  String get receiverVerifyPhotoZoom;

  /// No description provided for @receiverVerifyPhotoRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry photo'**
  String get receiverVerifyPhotoRetry;

  /// No description provided for @receiverVerifyDeclarationHint.
  ///
  /// In en, this message translates to:
  /// **'Choose what the package actually declares. Do not guess missing information.'**
  String get receiverVerifyDeclarationHint;

  /// No description provided for @receiverVerifyNutrient.
  ///
  /// In en, this message translates to:
  /// **'Nutrient name'**
  String get receiverVerifyNutrient;

  /// No description provided for @receiverVerifyNutrientValue.
  ///
  /// In en, this message translates to:
  /// **'Amount printed'**
  String get receiverVerifyNutrientValue;

  /// No description provided for @receiverVerifyRda.
  ///
  /// In en, this message translates to:
  /// **'% RDA (optional)'**
  String get receiverVerifyRda;

  /// No description provided for @receiverVerifyAddNutrient.
  ///
  /// In en, this message translates to:
  /// **'Add nutrient'**
  String get receiverVerifyAddNutrient;

  /// No description provided for @receiverVerifyRemoveNutrient.
  ///
  /// In en, this message translates to:
  /// **'Remove nutrient'**
  String get receiverVerifyRemoveNutrient;

  /// No description provided for @receiverVerifyListHint.
  ///
  /// In en, this message translates to:
  /// **'Enter one item per line. You can paste the printed list.'**
  String get receiverVerifyListHint;

  /// No description provided for @supplierNew.
  ///
  /// In en, this message translates to:
  /// **'Register new supplier'**
  String get supplierNew;

  /// No description provided for @supplierHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the supplier information and attach the actual supporting invoice. Your Manager will review this request.'**
  String get supplierHint;

  /// No description provided for @supplierInvoice.
  ///
  /// In en, this message translates to:
  /// **'Supporting invoice photo (required)'**
  String get supplierInvoice;

  /// No description provided for @supplierAttached.
  ///
  /// In en, this message translates to:
  /// **'Photo selected'**
  String get supplierAttached;

  /// No description provided for @supplierCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get supplierCamera;

  /// No description provided for @supplierGallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get supplierGallery;

  /// No description provided for @supplierPhotoError.
  ///
  /// In en, this message translates to:
  /// **'Unable to use this photo. Select a JPEG or PNG up to 8 MiB.'**
  String get supplierPhotoError;

  /// No description provided for @supplierSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit for approval'**
  String get supplierSubmit;

  /// No description provided for @supplierSending.
  ///
  /// In en, this message translates to:
  /// **'Submitting…'**
  String get supplierSending;

  /// No description provided for @supplierSent.
  ///
  /// In en, this message translates to:
  /// **'Supplier request submitted to your Manager.'**
  String get supplierSent;

  /// No description provided for @supplierHistory.
  ///
  /// In en, this message translates to:
  /// **'My supplier requests'**
  String get supplierHistory;

  /// No description provided for @supplierRequests.
  ///
  /// In en, this message translates to:
  /// **'Supplier requests'**
  String get supplierRequests;

  /// No description provided for @supplierPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get supplierPending;

  /// No description provided for @supplierApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get supplierApproved;

  /// No description provided for @supplierRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get supplierRejected;

  /// No description provided for @supplierReview.
  ///
  /// In en, this message translates to:
  /// **'Review supplier'**
  String get supplierReview;

  /// No description provided for @supplierApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve supplier'**
  String get supplierApprove;

  /// No description provided for @supplierReject.
  ///
  /// In en, this message translates to:
  /// **'Reject supplier'**
  String get supplierReject;

  /// No description provided for @supplierReason.
  ///
  /// In en, this message translates to:
  /// **'Review reason'**
  String get supplierReason;

  /// No description provided for @supplierReviewHint.
  ///
  /// In en, this message translates to:
  /// **'Check the supplier details and supporting invoice before approving.'**
  String get supplierReviewHint;

  /// No description provided for @supplierNoRequests.
  ///
  /// In en, this message translates to:
  /// **'No requests in this category.'**
  String get supplierNoRequests;

  /// No description provided for @supplierRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh requests'**
  String get supplierRefresh;

  /// No description provided for @supplierNext.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get supplierNext;

  /// No description provided for @supplierBack.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get supplierBack;

  /// No description provided for @supplierInvoiceOpen.
  ///
  /// In en, this message translates to:
  /// **'View supporting invoice'**
  String get supplierInvoiceOpen;

  /// No description provided for @supplierInvoiceFailed.
  ///
  /// In en, this message translates to:
  /// **'Invoice photo could not be loaded.'**
  String get supplierInvoiceFailed;

  /// No description provided for @supplierDecisionSaved.
  ///
  /// In en, this message translates to:
  /// **'Supplier decision saved.'**
  String get supplierDecisionSaved;

  /// No description provided for @supplierDuplicate.
  ///
  /// In en, this message translates to:
  /// **'This supplier already exists or a request is pending. Search the supplier list or check request history.'**
  String get supplierDuplicate;

  /// No description provided for @staffPickPhysicalCheck.
  ///
  /// In en, this message translates to:
  /// **'Check the physical product and batch at the assigned bin. Confirm only the quantity you actually picked. If anything is missing, damaged or different, use Report short pick.'**
  String get staffPickPhysicalCheck;

  /// No description provided for @staffPickConfirmQuantity.
  ///
  /// In en, this message translates to:
  /// **'Confirm picked quantity'**
  String get staffPickConfirmQuantity;

  /// No description provided for @receiverReturnsSection.
  ///
  /// In en, this message translates to:
  /// **'Returns'**
  String get receiverReturnsSection;

  /// No description provided for @receiverFailedDeliveryReturns.
  ///
  /// In en, this message translates to:
  /// **'Failed delivery returns'**
  String get receiverFailedDeliveryReturns;

  /// No description provided for @receiverFailedDeliveryReturnsHint.
  ///
  /// In en, this message translates to:
  /// **'Receive undelivered bags'**
  String get receiverFailedDeliveryReturnsHint;

  /// No description provided for @receiverCustomerProductReturns.
  ///
  /// In en, this message translates to:
  /// **'Customer product returns'**
  String get receiverCustomerProductReturns;

  /// No description provided for @receiverCustomerProductReturnsHint.
  ///
  /// In en, this message translates to:
  /// **'Receive products after delivery'**
  String get receiverCustomerProductReturnsHint;

  /// No description provided for @receiverGridDamageHint.
  ///
  /// In en, this message translates to:
  /// **'Report damaged stock'**
  String get receiverGridDamageHint;

  /// No description provided for @receiverGridSubmissionsHint.
  ///
  /// In en, this message translates to:
  /// **'Resume or review submissions'**
  String get receiverGridSubmissionsHint;

  /// No description provided for @receiverProductType.
  ///
  /// In en, this message translates to:
  /// **'Product type'**
  String get receiverProductType;

  /// No description provided for @receiverStandardProduct.
  ///
  /// In en, this message translates to:
  /// **'Standard product'**
  String get receiverStandardProduct;

  /// No description provided for @receiverManufacturerPack.
  ///
  /// In en, this message translates to:
  /// **'Manufacturer pack'**
  String get receiverManufacturerPack;

  /// No description provided for @receiverPackInstructions.
  ///
  /// In en, this message translates to:
  /// **'Use the barcode and MRP on the sealed outer pack. Count each pack as one unit.'**
  String get receiverPackInstructions;

  /// No description provided for @receiverPackHint.
  ///
  /// In en, this message translates to:
  /// **'Choose Manufacturer pack for a sealed multipack sold as one product.'**
  String get receiverPackHint;

  /// No description provided for @expiredStock.
  ///
  /// In en, this message translates to:
  /// **'Expired Stock'**
  String get expiredStock;

  /// No description provided for @expiredHint.
  ///
  /// In en, this message translates to:
  /// **'Review expired batches and request disposal'**
  String get expiredHint;

  /// No description provided for @expiredEmpty.
  ///
  /// In en, this message translates to:
  /// **'No expired stock is waiting for a disposal request.'**
  String get expiredEmpty;

  /// No description provided for @expiredRequest.
  ///
  /// In en, this message translates to:
  /// **'Request disposal'**
  String get expiredRequest;

  /// No description provided for @expiredSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit for approval'**
  String get expiredSubmit;

  /// No description provided for @expiredSent.
  ///
  /// In en, this message translates to:
  /// **'Sent for approval. Keep the stock separate until approved.'**
  String get expiredSent;

  /// No description provided for @expiredChanged.
  ///
  /// In en, this message translates to:
  /// **'Stock or request status changed. Refresh the list before continuing.'**
  String get expiredChanged;

  /// No description provided for @expiredPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photograph the batch and expiry label.'**
  String get expiredPhoto;

  /// No description provided for @expiredBatch.
  ///
  /// In en, this message translates to:
  /// **'Batch'**
  String get expiredBatch;

  /// No description provided for @expiredBin.
  ///
  /// In en, this message translates to:
  /// **'Bin'**
  String get expiredBin;

  /// No description provided for @expiredDate.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get expiredDate;

  /// No description provided for @expiredCount.
  ///
  /// In en, this message translates to:
  /// **'Confirm the physical count'**
  String get expiredCount;

  /// No description provided for @expiredInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a positive quantity up to the blocked amount.'**
  String get expiredInvalid;

  /// No description provided for @expiredPhotoError.
  ///
  /// In en, this message translates to:
  /// **'Use a clear JPEG or PNG photo and try again.'**
  String get expiredPhotoError;

  /// No description provided for @expiredRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh expired stock'**
  String get expiredRefresh;

  /// No description provided for @packReview.
  ///
  /// In en, this message translates to:
  /// **'Review pack'**
  String get packReview;

  /// No description provided for @packDismantle.
  ///
  /// In en, this message translates to:
  /// **'Dismantle and recover'**
  String get packDismantle;

  /// No description provided for @packWhole.
  ///
  /// In en, this message translates to:
  /// **'Dispose entire pack'**
  String get packWhole;

  /// No description provided for @packHint.
  ///
  /// In en, this message translates to:
  /// **'Select intact items for inspection. Unchecked items will be discarded after approval. Keep recovered units separate until verified.'**
  String get packHint;

  /// No description provided for @packWholeHint.
  ///
  /// In en, this message translates to:
  /// **'All contents will be discarded after approval.'**
  String get packWholeHint;

  /// No description provided for @packRecover.
  ///
  /// In en, this message translates to:
  /// **'Keep for inspection'**
  String get packRecover;

  /// No description provided for @packDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get packDiscard;

  /// No description provided for @packChoose.
  ///
  /// In en, this message translates to:
  /// **'Select an item or choose whole pack disposal.'**
  String get packChoose;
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
