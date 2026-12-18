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
  /// **'White Cloud Supermarket'**
  String get appTitle;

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

  /// No description provided for @tabHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get tabHome;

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

  /// No description provided for @shopRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get shopRetry;

  /// No description provided for @shopContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get shopContinue;

  /// No description provided for @shopWorking.
  ///
  /// In en, this message translates to:
  /// **'Please wait…'**
  String get shopWorking;

  /// No description provided for @shopOffline.
  ///
  /// In en, this message translates to:
  /// **'Connection unavailable. Check your network and try again.'**
  String get shopOffline;

  /// No description provided for @shopUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This request could not be completed. Try again.'**
  String get shopUnavailable;

  /// No description provided for @restoreUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Your session could not be restored. Check your connection and try again.'**
  String get restoreUnavailable;

  /// No description provided for @restoringSession.
  ///
  /// In en, this message translates to:
  /// **'Restoring your session'**
  String get restoringSession;

  /// No description provided for @onboardHeading.
  ///
  /// In en, this message translates to:
  /// **'Groceries delivered to you'**
  String get onboardHeading;

  /// No description provided for @onboardBody.
  ///
  /// In en, this message translates to:
  /// **'Check your delivery area, browse available products, and track your orders in one place.'**
  String get onboardBody;

  /// No description provided for @loginHeading.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your mobile'**
  String get loginHeading;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to'**
  String get welcomeTitle;

  /// No description provided for @newToWhiteCloud.
  ///
  /// In en, this message translates to:
  /// **'New to White Cloud?'**
  String get newToWhiteCloud;

  /// No description provided for @createCustomerAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get createCustomerAccount;

  /// No description provided for @continueAsGuest.
  ///
  /// In en, this message translates to:
  /// **'Continue as Guest'**
  String get continueAsGuest;

  /// No description provided for @authOr.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get authOr;

  /// No description provided for @signInAction.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signInAction;

  /// No description provided for @featureFastDelivery.
  ///
  /// In en, this message translates to:
  /// **'Fast Delivery'**
  String get featureFastDelivery;

  /// No description provided for @featureBestPrices.
  ///
  /// In en, this message translates to:
  /// **'Best Prices'**
  String get featureBestPrices;

  /// No description provided for @featureWideSelection.
  ///
  /// In en, this message translates to:
  /// **'Wide Selection'**
  String get featureWideSelection;

  /// No description provided for @brandFooterTagline.
  ///
  /// In en, this message translates to:
  /// **'Groceries Made Simple, Anytime, Anywhere.'**
  String get brandFooterTagline;

  /// No description provided for @welcomeTagline.
  ///
  /// In en, this message translates to:
  /// **'Your everyday supermarket in the cloud.'**
  String get welcomeTagline;

  /// No description provided for @homeHeroTitle.
  ///
  /// In en, this message translates to:
  /// **'Fresh groceries'**
  String get homeHeroTitle;

  /// No description provided for @homeHeroLine.
  ///
  /// In en, this message translates to:
  /// **'for your everyday'**
  String get homeHeroLine;

  /// No description provided for @homeHeroBody.
  ///
  /// In en, this message translates to:
  /// **'Daily essentials, fresh produce and more.'**
  String get homeHeroBody;

  /// No description provided for @homeShopNow.
  ///
  /// In en, this message translates to:
  /// **'Shop now'**
  String get homeShopNow;

  /// No description provided for @homeBestOffers.
  ///
  /// In en, this message translates to:
  /// **'Today’s best offers'**
  String get homeBestOffers;

  /// No description provided for @homeDeals.
  ///
  /// In en, this message translates to:
  /// **'Great deals'**
  String get homeDeals;

  /// No description provided for @homeSelection.
  ///
  /// In en, this message translates to:
  /// **'Wide selection'**
  String get homeSelection;

  /// No description provided for @homeCategories.
  ///
  /// In en, this message translates to:
  /// **'Shop by category'**
  String get homeCategories;

  /// No description provided for @homeViewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get homeViewAll;

  /// No description provided for @homeAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get homeAdd;

  /// No description provided for @homeViewCart.
  ///
  /// In en, this message translates to:
  /// **'View cart'**
  String get homeViewCart;

  /// No description provided for @homeDiscount.
  ///
  /// In en, this message translates to:
  /// **'{percent}% OFF'**
  String homeDiscount(int percent);

  /// No description provided for @loginBody.
  ///
  /// In en, this message translates to:
  /// **'We’ll send a one-time code to verify your number.'**
  String get loginBody;

  /// No description provided for @verifyHeading.
  ///
  /// In en, this message translates to:
  /// **'Verify your mobile number'**
  String get verifyHeading;

  /// No description provided for @verifyBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the six-digit code sent to the number ending in {digits}.'**
  String verifyBody(String digits);

  /// No description provided for @otpField.
  ///
  /// In en, this message translates to:
  /// **'OTP / Password'**
  String get otpField;

  /// No description provided for @otpHint.
  ///
  /// In en, this message translates to:
  /// **'Enter OTP or password'**
  String get otpHint;

  /// No description provided for @otpValidation.
  ///
  /// In en, this message translates to:
  /// **'Enter all six digits.'**
  String get otpValidation;

  /// No description provided for @mobileField.
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get mobileField;

  /// No description provided for @mobileHint.
  ///
  /// In en, this message translates to:
  /// **'+91 987 654 3210'**
  String get mobileHint;

  /// No description provided for @mobileHintFocused.
  ///
  /// In en, this message translates to:
  /// **'987 654 3210'**
  String get mobileHintFocused;

  /// No description provided for @showSecret.
  ///
  /// In en, this message translates to:
  /// **'Show code'**
  String get showSecret;

  /// No description provided for @hideSecret.
  ///
  /// In en, this message translates to:
  /// **'Hide code'**
  String get hideSecret;

  /// No description provided for @mobileValidation.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid 10-digit Indian mobile number.'**
  String get mobileValidation;

  /// No description provided for @otpExpired.
  ///
  /// In en, this message translates to:
  /// **'This code has expired. Request a new code.'**
  String get otpExpired;

  /// No description provided for @authThrottled.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait before trying again.'**
  String get authThrottled;

  /// No description provided for @otpRejected.
  ///
  /// In en, this message translates to:
  /// **'Check the code or request another one.'**
  String get otpRejected;

  /// No description provided for @verifyAction.
  ///
  /// In en, this message translates to:
  /// **'Verify and sign in'**
  String get verifyAction;

  /// No description provided for @sendCode.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get sendCode;

  /// No description provided for @resendCode.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get resendCode;

  /// No description provided for @resendTimer.
  ///
  /// In en, this message translates to:
  /// **'Resend in {seconds}s'**
  String resendTimer(int seconds);

  /// No description provided for @editMobile.
  ///
  /// In en, this message translates to:
  /// **'Change number'**
  String get editMobile;

  /// No description provided for @tabCategories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get tabCategories;

  /// No description provided for @tabCart.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get tabCart;

  /// No description provided for @tabOrders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get tabOrders;

  /// No description provided for @tabAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get tabAccount;

  /// No description provided for @shopChanged.
  ///
  /// In en, this message translates to:
  /// **'Details have changed. Refresh and confirm the latest information.'**
  String get shopChanged;

  /// No description provided for @priceChanged.
  ///
  /// In en, this message translates to:
  /// **'The price changed. Review the latest total before continuing.'**
  String get priceChanged;

  /// No description provided for @productsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Some products are unavailable. Review your cart.'**
  String get productsUnavailable;

  /// No description provided for @capacityUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No delivery capacity is available for this request.'**
  String get capacityUnavailable;

  /// No description provided for @storeClosed.
  ///
  /// In en, this message translates to:
  /// **'The serving store is closed.'**
  String get storeClosed;

  /// No description provided for @quoteExpired.
  ///
  /// In en, this message translates to:
  /// **'This quote has expired. Request a new total.'**
  String get quoteExpired;

  /// No description provided for @chooseCartAddress.
  ///
  /// In en, this message translates to:
  /// **'Select a delivery address for this cart.'**
  String get chooseCartAddress;

  /// No description provided for @sessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Your session expired. Sign in again.'**
  String get sessionExpired;

  /// No description provided for @shopDenied.
  ///
  /// In en, this message translates to:
  /// **'This item is unavailable for your account.'**
  String get shopDenied;

  /// No description provided for @shopInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the information and try again.'**
  String get shopInvalid;

  /// No description provided for @shopDeliverTo.
  ///
  /// In en, this message translates to:
  /// **'Deliver to'**
  String get shopDeliverTo;

  /// No description provided for @shopAddress.
  ///
  /// In en, this message translates to:
  /// **'Delivery address'**
  String get shopAddress;

  /// No description provided for @chooseAddress.
  ///
  /// In en, this message translates to:
  /// **'Choose delivery address'**
  String get chooseAddress;

  /// No description provided for @savedAddresses.
  ///
  /// In en, this message translates to:
  /// **'Saved addresses'**
  String get savedAddresses;

  /// No description provided for @addAddress.
  ///
  /// In en, this message translates to:
  /// **'Add an address'**
  String get addAddress;

  /// No description provided for @editAddress.
  ///
  /// In en, this message translates to:
  /// **'Edit address'**
  String get editAddress;

  /// No description provided for @archiveAddress.
  ///
  /// In en, this message translates to:
  /// **'Archive address'**
  String get archiveAddress;

  /// No description provided for @archivePrompt.
  ///
  /// In en, this message translates to:
  /// **'Remove this address from your saved list?'**
  String get archivePrompt;

  /// No description provided for @setDefault.
  ///
  /// In en, this message translates to:
  /// **'Set as default'**
  String get setDefault;

  /// No description provided for @defaultAddress.
  ///
  /// In en, this message translates to:
  /// **'Default address'**
  String get defaultAddress;

  /// No description provided for @selectAddress.
  ///
  /// In en, this message translates to:
  /// **'Deliver here'**
  String get selectAddress;

  /// No description provided for @addressEmpty.
  ///
  /// In en, this message translates to:
  /// **'You have no saved addresses.'**
  String get addressEmpty;

  /// No description provided for @postalCode.
  ///
  /// In en, this message translates to:
  /// **'PIN code'**
  String get postalCode;

  /// No description provided for @postalInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid six-digit PIN code.'**
  String get postalInvalid;

  /// No description provided for @checkArea.
  ///
  /// In en, this message translates to:
  /// **'Check delivery area'**
  String get checkArea;

  /// No description provided for @areaUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Delivery is unavailable in this area.'**
  String get areaUnsupported;

  /// No description provided for @areaSupported.
  ///
  /// In en, this message translates to:
  /// **'Delivery is available in this area.'**
  String get areaSupported;

  /// No description provided for @feeEstimate.
  ///
  /// In en, this message translates to:
  /// **'Estimated delivery fee'**
  String get feeEstimate;

  /// No description provided for @deliveryWindow.
  ///
  /// In en, this message translates to:
  /// **'Delivery window'**
  String get deliveryWindow;

  /// No description provided for @chooseDelivery.
  ///
  /// In en, this message translates to:
  /// **'Choose a delivery area to see products.'**
  String get chooseDelivery;

  /// No description provided for @addressLabel.
  ///
  /// In en, this message translates to:
  /// **'Address label'**
  String get addressLabel;

  /// No description provided for @addressRecipient.
  ///
  /// In en, this message translates to:
  /// **'Recipient name'**
  String get addressRecipient;

  /// No description provided for @addressBuilding.
  ///
  /// In en, this message translates to:
  /// **'Building and number'**
  String get addressBuilding;

  /// No description provided for @addressStreet.
  ///
  /// In en, this message translates to:
  /// **'Street'**
  String get addressStreet;

  /// No description provided for @addressLocality.
  ///
  /// In en, this message translates to:
  /// **'Locality'**
  String get addressLocality;

  /// No description provided for @addressCity.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get addressCity;

  /// No description provided for @addressState.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get addressState;

  /// No description provided for @addressLandmark.
  ///
  /// In en, this message translates to:
  /// **'Landmark (optional)'**
  String get addressLandmark;

  /// No description provided for @addressInstructions.
  ///
  /// In en, this message translates to:
  /// **'Delivery instructions (optional)'**
  String get addressInstructions;

  /// No description provided for @requiredField.
  ///
  /// In en, this message translates to:
  /// **'Enter a value.'**
  String get requiredField;

  /// No description provided for @shopSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get shopSave;

  /// No description provided for @shopCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get shopCancel;

  /// No description provided for @shopArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get shopArchive;

  /// No description provided for @shopSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get shopSignIn;

  /// No description provided for @shopBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse groceries'**
  String get shopBrowse;

  /// No description provided for @catalogueHeading.
  ///
  /// In en, this message translates to:
  /// **'Shop groceries'**
  String get catalogueHeading;

  /// No description provided for @catalogueSearch.
  ///
  /// In en, this message translates to:
  /// **'Search products'**
  String get catalogueSearch;

  /// No description provided for @catalogueEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching products were found.'**
  String get catalogueEmpty;

  /// No description provided for @catalogueMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get catalogueMore;

  /// No description provided for @catalogueCached.
  ///
  /// In en, this message translates to:
  /// **'Offline. Showing products last checked {checkedAt}. Prices and availability may have changed.'**
  String catalogueCached(String checkedAt);

  /// No description provided for @catalogueBrands.
  ///
  /// In en, this message translates to:
  /// **'Browse categories'**
  String get catalogueBrands;

  /// No description provided for @catalogueAll.
  ///
  /// In en, this message translates to:
  /// **'All products'**
  String get catalogueAll;

  /// No description provided for @productAvailability.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get productAvailability;

  /// No description provided for @productUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get productUnavailable;

  /// No description provided for @productAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to cart'**
  String get productAdd;

  /// No description provided for @productAdded.
  ///
  /// In en, this message translates to:
  /// **'Cart updated'**
  String get productAdded;

  /// No description provided for @productQuantity.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get productQuantity;

  /// No description provided for @productIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase quantity'**
  String get productIncrease;

  /// No description provided for @productDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease quantity'**
  String get productDecrease;

  /// No description provided for @productDeclarations.
  ///
  /// In en, this message translates to:
  /// **'Product information'**
  String get productDeclarations;

  /// No description provided for @productUnknownAllergens.
  ///
  /// In en, this message translates to:
  /// **'Allergen information unavailable.'**
  String get productUnknownAllergens;

  /// No description provided for @productMrp.
  ///
  /// In en, this message translates to:
  /// **'MRP'**
  String get productMrp;

  /// No description provided for @productIngredients.
  ///
  /// In en, this message translates to:
  /// **'Ingredients'**
  String get productIngredients;

  /// No description provided for @productNutrition.
  ///
  /// In en, this message translates to:
  /// **'Nutrition'**
  String get productNutrition;

  /// No description provided for @productAllergens.
  ///
  /// In en, this message translates to:
  /// **'Allergens'**
  String get productAllergens;

  /// No description provided for @productMayContain.
  ///
  /// In en, this message translates to:
  /// **'May contain'**
  String get productMayContain;

  /// No description provided for @productStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get productStorage;

  /// No description provided for @productMaker.
  ///
  /// In en, this message translates to:
  /// **'Manufacturer'**
  String get productMaker;

  /// No description provided for @productOrigin.
  ///
  /// In en, this message translates to:
  /// **'Country of origin'**
  String get productOrigin;

  /// No description provided for @productNutritionBasis.
  ///
  /// In en, this message translates to:
  /// **'Nutrition basis'**
  String get productNutritionBasis;

  /// No description provided for @productServing.
  ///
  /// In en, this message translates to:
  /// **'Serving size'**
  String get productServing;

  /// No description provided for @productImporter.
  ///
  /// In en, this message translates to:
  /// **'Importer'**
  String get productImporter;

  /// No description provided for @productCare.
  ///
  /// In en, this message translates to:
  /// **'Consumer care'**
  String get productCare;

  /// No description provided for @productClassification.
  ///
  /// In en, this message translates to:
  /// **'Food classification'**
  String get productClassification;

  /// No description provided for @productFssai.
  ///
  /// In en, this message translates to:
  /// **'FSSAI'**
  String get productFssai;

  /// No description provided for @productNotDeclared.
  ///
  /// In en, this message translates to:
  /// **'Not declared on the approved label'**
  String get productNotDeclared;

  /// No description provided for @productNetQuantity.
  ///
  /// In en, this message translates to:
  /// **'Net quantity'**
  String get productNetQuantity;

  /// No description provided for @shopRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get shopRemove;

  /// No description provided for @cartEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your cart is empty.'**
  String get cartEmpty;

  /// No description provided for @cartEstSubtotal.
  ///
  /// In en, this message translates to:
  /// **'Estimated product subtotal'**
  String get cartEstSubtotal;

  /// No description provided for @cartAvailability.
  ///
  /// In en, this message translates to:
  /// **'Prices and availability are checked at checkout.'**
  String get cartAvailability;

  /// No description provided for @cartUnknownProduct.
  ///
  /// In en, this message translates to:
  /// **'Product'**
  String get cartUnknownProduct;

  /// No description provided for @checkoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Checkout'**
  String get checkoutTitle;

  /// No description provided for @checkoutReview.
  ///
  /// In en, this message translates to:
  /// **'Get current quote'**
  String get checkoutReview;

  /// No description provided for @checkoutPlace.
  ///
  /// In en, this message translates to:
  /// **'Confirm and place order'**
  String get checkoutPlace;

  /// No description provided for @checkoutSubtotal.
  ///
  /// In en, this message translates to:
  /// **'Product subtotal'**
  String get checkoutSubtotal;

  /// No description provided for @checkoutDelivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery charge'**
  String get checkoutDelivery;

  /// No description provided for @checkoutTax.
  ///
  /// In en, this message translates to:
  /// **'Total tax'**
  String get checkoutTax;

  /// No description provided for @checkoutTaxAdded.
  ///
  /// In en, this message translates to:
  /// **'Tax added to listed prices'**
  String get checkoutTaxAdded;

  /// No description provided for @checkoutPayable.
  ///
  /// In en, this message translates to:
  /// **'Total payable'**
  String get checkoutPayable;

  /// No description provided for @checkoutExpires.
  ///
  /// In en, this message translates to:
  /// **'Quote valid until'**
  String get checkoutExpires;

  /// No description provided for @checkoutRetryOrder.
  ///
  /// In en, this message translates to:
  /// **'Check order submission'**
  String get checkoutRetryOrder;

  /// No description provided for @checkoutUnknown.
  ///
  /// In en, this message translates to:
  /// **'Order submission is uncertain. Retry this request or check your orders.'**
  String get checkoutUnknown;

  /// No description provided for @orderHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your orders will appear here.'**
  String get orderHistoryEmpty;

  /// No description provided for @orderTitle.
  ///
  /// In en, this message translates to:
  /// **'Order details'**
  String get orderTitle;

  /// No description provided for @orderTimeline.
  ///
  /// In en, this message translates to:
  /// **'Tracking history'**
  String get orderTimeline;

  /// No description provided for @orderConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Order confirmed'**
  String get orderConfirmed;

  /// No description provided for @trackingAwaitingPayment.
  ///
  /// In en, this message translates to:
  /// **'Awaiting payment'**
  String get trackingAwaitingPayment;

  /// No description provided for @trackingPaymentExpired.
  ///
  /// In en, this message translates to:
  /// **'Payment window expired'**
  String get trackingPaymentExpired;

  /// No description provided for @trackingCancelled.
  ///
  /// In en, this message translates to:
  /// **'Order cancelled'**
  String get trackingCancelled;

  /// No description provided for @trackingPicking.
  ///
  /// In en, this message translates to:
  /// **'Picking your items'**
  String get trackingPicking;

  /// No description provided for @trackingPacked.
  ///
  /// In en, this message translates to:
  /// **'Packed for delivery'**
  String get trackingPacked;

  /// No description provided for @trackingCancelRequested.
  ///
  /// In en, this message translates to:
  /// **'Cancellation requested'**
  String get trackingCancelRequested;

  /// No description provided for @trackingOutForDelivery.
  ///
  /// In en, this message translates to:
  /// **'Out for delivery'**
  String get trackingOutForDelivery;

  /// No description provided for @trackingDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get trackingDelivered;

  /// No description provided for @trackingDeliveryFailed.
  ///
  /// In en, this message translates to:
  /// **'Delivery attempt unsuccessful'**
  String get trackingDeliveryFailed;

  /// No description provided for @trackingReturnReceived.
  ///
  /// In en, this message translates to:
  /// **'Return received'**
  String get trackingReturnReceived;

  /// No description provided for @trackingClosedFailed.
  ///
  /// In en, this message translates to:
  /// **'Order closed after unsuccessful delivery'**
  String get trackingClosedFailed;

  /// No description provided for @orderRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh status'**
  String get orderRefresh;

  /// No description provided for @orderCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel order'**
  String get orderCancel;

  /// No description provided for @orderCancelPrompt.
  ///
  /// In en, this message translates to:
  /// **'Do you want to request cancellation of this order?'**
  String get orderCancelPrompt;

  /// No description provided for @orderInvoice.
  ///
  /// In en, this message translates to:
  /// **'Invoice and credit notes'**
  String get orderInvoice;

  /// No description provided for @orderInvoicePending.
  ///
  /// In en, this message translates to:
  /// **'The invoice is not available yet.'**
  String get orderInvoicePending;

  /// No description provided for @orderCredits.
  ///
  /// In en, this message translates to:
  /// **'Credit notes'**
  String get orderCredits;

  /// No description provided for @creditOriginalInvoice.
  ///
  /// In en, this message translates to:
  /// **'Original invoice'**
  String get creditOriginalInvoice;

  /// No description provided for @creditTotal.
  ///
  /// In en, this message translates to:
  /// **'Total credit'**
  String get creditTotal;

  /// No description provided for @orderCreditsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No credit notes have been issued.'**
  String get orderCreditsEmpty;

  /// No description provided for @paymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get paymentTitle;

  /// No description provided for @paymentOpen.
  ///
  /// In en, this message translates to:
  /// **'Open secure checkout'**
  String get paymentOpen;

  /// No description provided for @paymentRetry.
  ///
  /// In en, this message translates to:
  /// **'Start a new payment attempt'**
  String get paymentRetry;

  /// No description provided for @paymentPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for verified payment'**
  String get paymentPending;

  /// No description provided for @paymentFailed.
  ///
  /// In en, this message translates to:
  /// **'Payment attempt failed. You can retry while the reservation is active.'**
  String get paymentFailed;

  /// No description provided for @paymentExpired.
  ///
  /// In en, this message translates to:
  /// **'The reservation expired. Refresh to see any late-payment update.'**
  String get paymentExpired;

  /// No description provided for @paymentLaunchFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the hosted checkout.'**
  String get paymentLaunchFailed;

  /// No description provided for @paymentHold.
  ///
  /// In en, this message translates to:
  /// **'Reservation valid until'**
  String get paymentHold;

  /// No description provided for @paymentRefunds.
  ///
  /// In en, this message translates to:
  /// **'Refunds'**
  String get paymentRefunds;

  /// No description provided for @paymentTest.
  ///
  /// In en, this message translates to:
  /// **'The local adapter uses a simulated checkout link. Use the test payment workflow and refresh status.'**
  String get paymentTest;

  /// No description provided for @accountTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account'**
  String get accountTitle;

  /// No description provided for @accountAbout.
  ///
  /// In en, this message translates to:
  /// **'About White Cloud'**
  String get accountAbout;

  /// No description provided for @accountSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get accountSignOut;

  /// No description provided for @accountNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notification preferences'**
  String get accountNotifications;

  /// No description provided for @notificationInfo.
  ///
  /// In en, this message translates to:
  /// **'Choose optional messages. Essential order updates may still be sent.'**
  String get notificationInfo;

  /// No description provided for @notificationEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable optional messages'**
  String get notificationEnable;

  /// No description provided for @notificationDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable optional messages'**
  String get notificationDisable;

  /// No description provided for @notificationSaved.
  ///
  /// In en, this message translates to:
  /// **'Preference saved'**
  String get notificationSaved;

  /// No description provided for @supportTitle.
  ///
  /// In en, this message translates to:
  /// **'Support cases'**
  String get supportTitle;

  /// No description provided for @supportCreate.
  ///
  /// In en, this message translates to:
  /// **'Contact order support'**
  String get supportCreate;

  /// No description provided for @supportEmpty.
  ///
  /// In en, this message translates to:
  /// **'You have no support cases.'**
  String get supportEmpty;

  /// No description provided for @supportCategory.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get supportCategory;

  /// No description provided for @supportMessage.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get supportMessage;

  /// No description provided for @supportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter at least three characters.'**
  String get supportInvalid;

  /// No description provided for @supportSend.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get supportSend;

  /// No description provided for @supportOpen.
  ///
  /// In en, this message translates to:
  /// **'Open case'**
  String get supportOpen;

  /// No description provided for @supportConversation.
  ///
  /// In en, this message translates to:
  /// **'Conversation'**
  String get supportConversation;

  /// No description provided for @supportNoMessages.
  ///
  /// In en, this message translates to:
  /// **'There are no messages yet.'**
  String get supportNoMessages;

  /// No description provided for @invoiceSeller.
  ///
  /// In en, this message translates to:
  /// **'Seller'**
  String get invoiceSeller;

  /// No description provided for @invoiceDelivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery address'**
  String get invoiceDelivery;

  /// No description provided for @invoiceSupply.
  ///
  /// In en, this message translates to:
  /// **'Place of supply'**
  String get invoiceSupply;

  /// No description provided for @invoiceIssued.
  ///
  /// In en, this message translates to:
  /// **'Issued'**
  String get invoiceIssued;

  /// No description provided for @accountName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get accountName;

  /// No description provided for @accountPhoneVerified.
  ///
  /// In en, this message translates to:
  /// **'Phone verified'**
  String get accountPhoneVerified;

  /// No description provided for @profileChanged.
  ///
  /// In en, this message translates to:
  /// **'Your profile changed. Close this form and reopen it to review the current profile.'**
  String get profileChanged;

  /// No description provided for @notificationInbox.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get notificationInbox;

  /// No description provided for @notificationEmpty.
  ///
  /// In en, this message translates to:
  /// **'No order updates yet.'**
  String get notificationEmpty;

  /// No description provided for @preferenceEnabled.
  ///
  /// In en, this message translates to:
  /// **'Optional messages enabled'**
  String get preferenceEnabled;

  /// No description provided for @preferenceDisabled.
  ///
  /// In en, this message translates to:
  /// **'Optional messages disabled'**
  String get preferenceDisabled;

  /// No description provided for @noticeOrderConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Order confirmed'**
  String get noticeOrderConfirmed;

  /// No description provided for @noticeDispatched.
  ///
  /// In en, this message translates to:
  /// **'Order dispatched'**
  String get noticeDispatched;

  /// No description provided for @noticeDeliveryFailed.
  ///
  /// In en, this message translates to:
  /// **'Delivery unsuccessful'**
  String get noticeDeliveryFailed;

  /// No description provided for @noticeCancelled.
  ///
  /// In en, this message translates to:
  /// **'Order cancelled'**
  String get noticeCancelled;

  /// No description provided for @noticePaid.
  ///
  /// In en, this message translates to:
  /// **'Payment confirmed'**
  String get noticePaid;

  /// No description provided for @noticeRefundStarted.
  ///
  /// In en, this message translates to:
  /// **'Refund requested'**
  String get noticeRefundStarted;

  /// No description provided for @noticeRefundSettled.
  ///
  /// In en, this message translates to:
  /// **'Refund settled'**
  String get noticeRefundSettled;

  /// No description provided for @documentPrint.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get documentPrint;

  /// No description provided for @documentSaveShare.
  ///
  /// In en, this message translates to:
  /// **'Save or share PDF'**
  String get documentSaveShare;

  /// No description provided for @documentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unable to open the document action.'**
  String get documentUnavailable;

  /// No description provided for @redesignSplash.
  ///
  /// In en, this message translates to:
  /// **'Everyday essentials, delivered.'**
  String get redesignSplash;

  /// No description provided for @redesignWelcome.
  ///
  /// In en, this message translates to:
  /// **'Everyday\nessentials.'**
  String get redesignWelcome;

  /// No description provided for @redesignEffortless.
  ///
  /// In en, this message translates to:
  /// **'Made effortless.'**
  String get redesignEffortless;

  /// No description provided for @redesignDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover groceries'**
  String get redesignDiscover;

  /// No description provided for @redesignDiscoverBody.
  ///
  /// In en, this message translates to:
  /// **'Browse approved products near you'**
  String get redesignDiscoverBody;

  /// No description provided for @redesignConfidence.
  ///
  /// In en, this message translates to:
  /// **'Shop with confidence'**
  String get redesignConfidence;

  /// No description provided for @redesignConfidenceBody.
  ///
  /// In en, this message translates to:
  /// **'Clear prices and order updates'**
  String get redesignConfidenceBody;

  /// No description provided for @redesignGetStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get redesignGetStarted;

  /// No description provided for @redesignBrowseGuest.
  ///
  /// In en, this message translates to:
  /// **'Browse as guest'**
  String get redesignBrowseGuest;

  /// No description provided for @redesignWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get redesignWelcomeBack;

  /// No description provided for @redesignBack.
  ///
  /// In en, this message translates to:
  /// **'back.'**
  String get redesignBack;

  /// No description provided for @redesignLoginPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter your mobile number to continue.'**
  String get redesignLoginPrompt;

  /// No description provided for @redesignMobile.
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get redesignMobile;

  /// No description provided for @redesignSendOtp.
  ///
  /// In en, this message translates to:
  /// **'Send OTP'**
  String get redesignSendOtp;

  /// No description provided for @redesignVerifyNumber.
  ///
  /// In en, this message translates to:
  /// **'Verify your number'**
  String get redesignVerifyNumber;

  /// No description provided for @redesignCheckPhone.
  ///
  /// In en, this message translates to:
  /// **'Check your phone'**
  String get redesignCheckPhone;

  /// No description provided for @redesignVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify & continue'**
  String get redesignVerify;

  /// No description provided for @redesignChangeNumber.
  ///
  /// In en, this message translates to:
  /// **'Change mobile number'**
  String get redesignChangeNumber;

  /// No description provided for @redesignContinueGuest.
  ///
  /// In en, this message translates to:
  /// **'Continue as guest'**
  String get redesignContinueGuest;

  /// No description provided for @redesignDeliveryLocation.
  ///
  /// In en, this message translates to:
  /// **'Delivery location'**
  String get redesignDeliveryLocation;

  /// No description provided for @redesignDeliveringTo.
  ///
  /// In en, this message translates to:
  /// **'Delivering to'**
  String get redesignDeliveringTo;

  /// No description provided for @redesignWhereDelivery.
  ///
  /// In en, this message translates to:
  /// **'Where should we deliver?'**
  String get redesignWhereDelivery;

  /// No description provided for @redesignPinHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter your PIN code to check whether your address is serviceable.'**
  String get redesignPinHelp;

  /// No description provided for @redesignServiceable.
  ///
  /// In en, this message translates to:
  /// **'Good news, we deliver here.'**
  String get redesignServiceable;

  /// No description provided for @redesignAddressHelp.
  ///
  /// In en, this message translates to:
  /// **'Add your delivery address to continue.'**
  String get redesignAddressHelp;

  /// No description provided for @redesignAddDeliveryAddress.
  ///
  /// In en, this message translates to:
  /// **'Add delivery address'**
  String get redesignAddDeliveryAddress;

  /// No description provided for @redesignEveryday.
  ///
  /// In en, this message translates to:
  /// **'Everyday'**
  String get redesignEveryday;

  /// No description provided for @redesignEssentials.
  ///
  /// In en, this message translates to:
  /// **'Everyday essentials'**
  String get redesignEssentials;

  /// No description provided for @redesignStockUp.
  ///
  /// In en, this message translates to:
  /// **'Stock up on essentials.'**
  String get redesignStockUp;

  /// No description provided for @redesignSearch.
  ///
  /// In en, this message translates to:
  /// **'Search groceries and essentials'**
  String get redesignSearch;

  /// No description provided for @redesignExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore the aisles'**
  String get redesignExplore;

  /// No description provided for @redesignExploreBody.
  ///
  /// In en, this message translates to:
  /// **'All the essentials, neatly organized.'**
  String get redesignExploreBody;

  /// No description provided for @redesignCategorySearch.
  ///
  /// In en, this message translates to:
  /// **'Find a category'**
  String get redesignCategorySearch;

  /// No description provided for @redesignBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get redesignBrowse;

  /// No description provided for @redesignCurrentStore.
  ///
  /// In en, this message translates to:
  /// **'Current store'**
  String get redesignCurrentStore;

  /// No description provided for @redesignSave.
  ///
  /// In en, this message translates to:
  /// **'Save {amount}'**
  String redesignSave(String amount);

  /// No description provided for @redesignMyCart.
  ///
  /// In en, this message translates to:
  /// **'My cart'**
  String get redesignMyCart;

  /// No description provided for @redesignBill.
  ///
  /// In en, this message translates to:
  /// **'Bill summary'**
  String get redesignBill;

  /// No description provided for @redesignCheckout.
  ///
  /// In en, this message translates to:
  /// **'Proceed to checkout'**
  String get redesignCheckout;

  /// No description provided for @redesignCheckoutStep.
  ///
  /// In en, this message translates to:
  /// **'STEP {step} OF 3'**
  String redesignCheckoutStep(int step);

  /// No description provided for @redesignReviewOrder.
  ///
  /// In en, this message translates to:
  /// **'Review order'**
  String get redesignReviewOrder;

  /// No description provided for @redesignEstimate.
  ///
  /// In en, this message translates to:
  /// **'Delivery estimate'**
  String get redesignEstimate;

  /// No description provided for @redesignEstimateBody.
  ///
  /// In en, this message translates to:
  /// **'The earliest window is calculated by the store. It is an estimate, not a booked slot.'**
  String get redesignEstimateBody;

  /// No description provided for @redesignPaySecurely.
  ///
  /// In en, this message translates to:
  /// **'Pay securely'**
  String get redesignPaySecurely;

  /// No description provided for @redesignPaymentPartner.
  ///
  /// In en, this message translates to:
  /// **'Complete payment using our payment partner.'**
  String get redesignPaymentPartner;

  /// No description provided for @redesignAmountToPay.
  ///
  /// In en, this message translates to:
  /// **'Amount to pay'**
  String get redesignAmountToPay;

  /// No description provided for @redesignOnlinePayment.
  ///
  /// In en, this message translates to:
  /// **'Online payment'**
  String get redesignOnlinePayment;

  /// No description provided for @redesignPaymentOptions.
  ///
  /// In en, this message translates to:
  /// **'UPI, card or other options at the provider.'**
  String get redesignPaymentOptions;

  /// No description provided for @redesignPaymentVerification.
  ///
  /// In en, this message translates to:
  /// **'Payment is confirmed only after verification by White Cloud.'**
  String get redesignPaymentVerification;

  /// No description provided for @redesignSecurePage.
  ///
  /// In en, this message translates to:
  /// **'Open secure payment page'**
  String get redesignSecurePage;

  /// No description provided for @redesignAllSet.
  ///
  /// In en, this message translates to:
  /// **'You\'re all set!'**
  String get redesignAllSet;

  /// No description provided for @redesignConfirmedBody.
  ///
  /// In en, this message translates to:
  /// **'Your order has been confirmed. We’ll keep you updated as it moves through the store.'**
  String get redesignConfirmedBody;

  /// No description provided for @redesignOrderReference.
  ///
  /// In en, this message translates to:
  /// **'Order reference'**
  String get redesignOrderReference;

  /// No description provided for @redesignTrackOrder.
  ///
  /// In en, this message translates to:
  /// **'Track order'**
  String get redesignTrackOrder;

  /// No description provided for @redesignContinueShopping.
  ///
  /// In en, this message translates to:
  /// **'Continue shopping'**
  String get redesignContinueShopping;

  /// No description provided for @redesignMyOrders.
  ///
  /// In en, this message translates to:
  /// **'My orders'**
  String get redesignMyOrders;

  /// No description provided for @redesignAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get redesignAll;

  /// No description provided for @redesignActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get redesignActive;

  /// No description provided for @redesignCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get redesignCompleted;

  /// No description provided for @redesignViewInvoice.
  ///
  /// In en, this message translates to:
  /// **'View invoice'**
  String get redesignViewInvoice;

  /// No description provided for @redesignOnItsWay.
  ///
  /// In en, this message translates to:
  /// **'On its way'**
  String get redesignOnItsWay;

  /// No description provided for @redesignEditProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get redesignEditProfile;

  /// No description provided for @redesignVerifiedMobile.
  ///
  /// In en, this message translates to:
  /// **'Verified mobile'**
  String get redesignVerifiedMobile;

  /// No description provided for @redesignLogOut.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get redesignLogOut;

  /// No description provided for @redesignIngredients.
  ///
  /// In en, this message translates to:
  /// **'Ingredients & allergens'**
  String get redesignIngredients;

  /// No description provided for @redesignIngredientsBody.
  ///
  /// In en, this message translates to:
  /// **'See approved label declarations'**
  String get redesignIngredientsBody;

  /// No description provided for @redesignNutrition.
  ///
  /// In en, this message translates to:
  /// **'Nutrition information'**
  String get redesignNutrition;

  /// No description provided for @redesignStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage & manufacturer'**
  String get redesignStorage;

  /// No description provided for @redesignStorageBody.
  ///
  /// In en, this message translates to:
  /// **'Product and package details'**
  String get redesignStorageBody;

  /// No description provided for @redesignItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String redesignItems(int count);

  /// No description provided for @redesignProductCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 product} other{{count} products}}'**
  String redesignProductCount(int count);

  /// No description provided for @redesignEstimatedTotal.
  ///
  /// In en, this message translates to:
  /// **'Estimated total'**
  String get redesignEstimatedTotal;

  /// No description provided for @redesignPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get redesignPaid;

  /// No description provided for @redesignOrderHold.
  ///
  /// In en, this message translates to:
  /// **'Your order is on hold. Check order details or contact support.'**
  String get redesignOrderHold;

  /// No description provided for @redesignCloudSupermarket.
  ///
  /// In en, this message translates to:
  /// **'Cloud Supermarket'**
  String get redesignCloudSupermarket;

  /// No description provided for @redesignBrowsingLabel.
  ///
  /// In en, this message translates to:
  /// **'Browsing'**
  String get redesignBrowsingLabel;

  /// No description provided for @redesignAllStores.
  ///
  /// In en, this message translates to:
  /// **'All stores · Enter PIN code'**
  String get redesignAllStores;

  /// No description provided for @redesignAllStoresShort.
  ///
  /// In en, this message translates to:
  /// **'All stores'**
  String get redesignAllStoresShort;

  /// No description provided for @redesignAllStoresNote.
  ///
  /// In en, this message translates to:
  /// **'Showing products across all stores. Enter your PIN code for store inventory.'**
  String get redesignAllStoresNote;

  /// No description provided for @redesignBrowseAllStores.
  ///
  /// In en, this message translates to:
  /// **'Browse all stores'**
  String get redesignBrowseAllStores;

  /// No description provided for @auroraBrand.
  ///
  /// In en, this message translates to:
  /// **'White Cloud'**
  String get auroraBrand;

  /// No description provided for @auroraSupermarket.
  ///
  /// In en, this message translates to:
  /// **'Supermarket'**
  String get auroraSupermarket;

  /// No description provided for @auroraGreeting.
  ///
  /// In en, this message translates to:
  /// **'Welcome to White Cloud'**
  String get auroraGreeting;

  /// No description provided for @auroraGreetingName.
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}!'**
  String auroraGreetingName(String name);

  /// No description provided for @auroraGreetingBody.
  ///
  /// In en, this message translates to:
  /// **'Let\'s stock up on freshness.'**
  String get auroraGreetingBody;

  /// No description provided for @auroraHeroTitle.
  ///
  /// In en, this message translates to:
  /// **'Freshness has a new'**
  String get auroraHeroTitle;

  /// No description provided for @auroraHeroAccent.
  ///
  /// In en, this message translates to:
  /// **'address.'**
  String get auroraHeroAccent;

  /// No description provided for @auroraHeroBody.
  ///
  /// In en, this message translates to:
  /// **'Everyday essentials with a little White Cloud magic.'**
  String get auroraHeroBody;

  /// No description provided for @auroraExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore now'**
  String get auroraExplore;

  /// No description provided for @auroraFarmTitle.
  ///
  /// In en, this message translates to:
  /// **'Farm fresh picks'**
  String get auroraFarmTitle;

  /// No description provided for @auroraFarmBody.
  ///
  /// In en, this message translates to:
  /// **'Explore fruits and vegetables.'**
  String get auroraFarmBody;

  /// No description provided for @auroraPicked.
  ///
  /// In en, this message translates to:
  /// **'Picked for you'**
  String get auroraPicked;

  /// No description provided for @auroraBreakfastTitle.
  ///
  /// In en, this message translates to:
  /// **'Breakfast essentials'**
  String get auroraBreakfastTitle;

  /// No description provided for @auroraBreakfastBody.
  ///
  /// In en, this message translates to:
  /// **'Start your day the fresh way.'**
  String get auroraBreakfastBody;

  /// No description provided for @auroraQuickActions.
  ///
  /// In en, this message translates to:
  /// **'Quick actions'**
  String get auroraQuickActions;

  /// No description provided for @auroraStockTitle.
  ///
  /// In en, this message translates to:
  /// **'Stock up & save'**
  String get auroraStockTitle;

  /// No description provided for @auroraStockBody.
  ///
  /// In en, this message translates to:
  /// **'Browse everyday pantry essentials.'**
  String get auroraStockBody;

  /// No description provided for @cartPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your items are saved'**
  String get cartPendingTitle;

  /// No description provided for @cartPendingBody.
  ///
  /// In en, this message translates to:
  /// **'An online order is awaiting payment or final confirmation. Resume or cancel it from the order page. Unpurchased items stay in your cart.'**
  String get cartPendingBody;

  /// No description provided for @cartResumeOrder.
  ///
  /// In en, this message translates to:
  /// **'View pending order'**
  String get cartResumeOrder;

  /// No description provided for @checkoutPaymentMethod.
  ///
  /// In en, this message translates to:
  /// **'Payment method'**
  String get checkoutPaymentMethod;

  /// No description provided for @checkoutCashOnDelivery.
  ///
  /// In en, this message translates to:
  /// **'Cash on Delivery (COD)'**
  String get checkoutCashOnDelivery;

  /// No description provided for @checkoutCashOnDeliveryBody.
  ///
  /// In en, this message translates to:
  /// **'Pay the delivery partner when your order arrives.'**
  String get checkoutCashOnDeliveryBody;

  /// No description provided for @checkoutPlaceCod.
  ///
  /// In en, this message translates to:
  /// **'Place order ? Cash on delivery'**
  String get checkoutPlaceCod;

  /// No description provided for @checkoutCodUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Cash on Delivery is not available for this store or order total. Review your order again.'**
  String get checkoutCodUnavailable;

  /// No description provided for @noticeDeliveryRescheduled.
  ///
  /// In en, this message translates to:
  /// **'Your delivery has been rescheduled. Open your order to see the new delivery window.'**
  String get noticeDeliveryRescheduled;

  /// No description provided for @supportChatYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get supportChatYou;

  /// No description provided for @supportChatTeam.
  ///
  /// In en, this message translates to:
  /// **'White Cloud support'**
  String get supportChatTeam;

  /// No description provided for @cloudNameHint.
  ///
  /// In en, this message translates to:
  /// **'This name appears on your account.'**
  String get cloudNameHint;

  /// No description provided for @cloudPin.
  ///
  /// In en, this message translates to:
  /// **'6-digit PIN code'**
  String get cloudPin;

  /// No description provided for @cloudRecipient.
  ///
  /// In en, this message translates to:
  /// **'Recipient details'**
  String get cloudRecipient;

  /// No description provided for @cloudRecipientHint.
  ///
  /// In en, this message translates to:
  /// **'Address label, name and phone'**
  String get cloudRecipientHint;

  /// No description provided for @cloudNotes.
  ///
  /// In en, this message translates to:
  /// **'Delivery notes'**
  String get cloudNotes;

  /// No description provided for @cloudNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Landmark and instructions (optional)'**
  String get cloudNotesHint;

  /// No description provided for @cloudSaveAddress.
  ///
  /// In en, this message translates to:
  /// **'Save address'**
  String get cloudSaveAddress;

  /// No description provided for @cloudNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get cloudNotifications;

  /// No description provided for @cloudAlerts.
  ///
  /// In en, this message translates to:
  /// **'Phone alerts'**
  String get cloudAlerts;

  /// No description provided for @cloudRequested.
  ///
  /// In en, this message translates to:
  /// **'Phone alerts requested on this device'**
  String get cloudRequested;

  /// No description provided for @cloudPush.
  ///
  /// In en, this message translates to:
  /// **'Get push notifications on this device.'**
  String get cloudPush;

  /// No description provided for @cloudUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Phone alerts are unavailable in this build. Your inbox still works.'**
  String get cloudUnavailable;

  /// No description provided for @cloudDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get cloudDisable;

  /// No description provided for @cloudEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get cloudEnable;

  /// No description provided for @cloudNoAlerts.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get cloudNoAlerts;

  /// No description provided for @cloudOrderUpdates.
  ///
  /// In en, this message translates to:
  /// **'Your order updates will appear here.'**
  String get cloudOrderUpdates;

  /// No description provided for @appearancePreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get appearancePreferences;

  /// No description provided for @appearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceTitle;

  /// No description provided for @appearanceBody.
  ///
  /// In en, this message translates to:
  /// **'Choose how White Cloud looks on this device.'**
  String get appearanceBody;

  /// No description provided for @appearanceLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get appearanceLight;

  /// No description provided for @appearanceDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get appearanceDark;

  /// No description provided for @appearanceSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get appearanceSystem;

  /// No description provided for @appearanceSwitchLight.
  ///
  /// In en, this message translates to:
  /// **'Switch to light mode'**
  String get appearanceSwitchLight;

  /// No description provided for @appearanceSwitchDark.
  ///
  /// In en, this message translates to:
  /// **'Switch to dark mode'**
  String get appearanceSwitchDark;

  /// No description provided for @appearanceSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save your appearance preference. Try again.'**
  String get appearanceSaveFailed;

  /// No description provided for @appearanceLightHint.
  ///
  /// In en, this message translates to:
  /// **'Bright surfaces and dark text'**
  String get appearanceLightHint;

  /// No description provided for @appearanceDarkHint.
  ///
  /// In en, this message translates to:
  /// **'Dark surfaces and softer contrast'**
  String get appearanceDarkHint;

  /// No description provided for @appearanceSystemHint.
  ///
  /// In en, this message translates to:
  /// **'Follow your device appearance'**
  String get appearanceSystemHint;

  /// No description provided for @preferencesSummary.
  ///
  /// In en, this message translates to:
  /// **'Appearance and notifications'**
  String get preferencesSummary;

  /// No description provided for @preferencesAppearanceSummary.
  ///
  /// In en, this message translates to:
  /// **'Light, Dark, System default'**
  String get preferencesAppearanceSummary;

  /// No description provided for @preferencesNotificationsSummary.
  ///
  /// In en, this message translates to:
  /// **'Manage notification preferences'**
  String get preferencesNotificationsSummary;

  /// No description provided for @notificationStayConnected.
  ///
  /// In en, this message translates to:
  /// **'Stay connected'**
  String get notificationStayConnected;

  /// No description provided for @notificationOptionalIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose how you receive optional messages from White Cloud.'**
  String get notificationOptionalIntro;

  /// No description provided for @notificationPushLabel.
  ///
  /// In en, this message translates to:
  /// **'Push notifications'**
  String get notificationPushLabel;

  /// No description provided for @notificationPushHint.
  ///
  /// In en, this message translates to:
  /// **'Optional updates directly on your device'**
  String get notificationPushHint;

  /// No description provided for @notificationSmsLabel.
  ///
  /// In en, this message translates to:
  /// **'SMS'**
  String get notificationSmsLabel;

  /// No description provided for @notificationSmsHint.
  ///
  /// In en, this message translates to:
  /// **'Optional updates by text message'**
  String get notificationSmsHint;

  /// No description provided for @notificationEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get notificationEmailLabel;

  /// No description provided for @notificationEmailHint.
  ///
  /// In en, this message translates to:
  /// **'Optional updates in your email inbox'**
  String get notificationEmailHint;

  /// No description provided for @notificationDeviceSection.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get notificationDeviceSection;

  /// No description provided for @notificationDeviceHint.
  ///
  /// In en, this message translates to:
  /// **'Allow phone alerts on this device. Separate from optional messages.'**
  String get notificationDeviceHint;

  /// No description provided for @notificationAllUpdates.
  ///
  /// In en, this message translates to:
  /// **'All updates'**
  String get notificationAllUpdates;

  /// No description provided for @notificationUnread.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get notificationUnread;

  /// No description provided for @notificationEarlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier updates'**
  String get notificationEarlier;

  /// No description provided for @notificationNoMatching.
  ///
  /// In en, this message translates to:
  /// **'No matching updates in the loaded notifications.'**
  String get notificationNoMatching;

  /// No description provided for @notificationRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get notificationRefresh;

  /// No description provided for @notificationLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get notificationLoadMore;

  /// No description provided for @notificationMarkRead.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get notificationMarkRead;

  /// No description provided for @notificationInvoiceHint.
  ///
  /// In en, this message translates to:
  /// **'Your order invoice is available.'**
  String get notificationInvoiceHint;

  /// No description provided for @notificationDeliveredHint.
  ///
  /// In en, this message translates to:
  /// **'Your groceries have arrived.'**
  String get notificationDeliveredHint;

  /// No description provided for @notificationDispatchedHint.
  ///
  /// In en, this message translates to:
  /// **'Your order is on its way.'**
  String get notificationDispatchedHint;

  /// No description provided for @notificationConfirmedHint.
  ///
  /// In en, this message translates to:
  /// **'We have received your order.'**
  String get notificationConfirmedHint;

  /// No description provided for @welcomeMascotBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome to White Cloud.'**
  String get welcomeMascotBack;

  /// No description provided for @welcomeMascotPrompt.
  ///
  /// In en, this message translates to:
  /// **'What can I get fresh for you today?'**
  String get welcomeMascotPrompt;

  /// No description provided for @welcomeMascotShop.
  ///
  /// In en, this message translates to:
  /// **'Start shopping'**
  String get welcomeMascotShop;

  /// No description provided for @similarProducts.
  ///
  /// In en, this message translates to:
  /// **'Similar products'**
  String get similarProducts;

  /// No description provided for @similarProductsBody.
  ///
  /// In en, this message translates to:
  /// **'Swipe for close matches and more recommendations'**
  String get similarProductsBody;

  /// No description provided for @feedForYou.
  ///
  /// In en, this message translates to:
  /// **'Recommended for you'**
  String get feedForYou;

  /// No description provided for @feedEnd.
  ///
  /// In en, this message translates to:
  /// **'You\'ve reached the end. Refresh to discover more.'**
  String get feedEnd;

  /// No description provided for @feedPersonalization.
  ///
  /// In en, this message translates to:
  /// **'Personalized recommendations'**
  String get feedPersonalization;

  /// No description provided for @feedPrivacyBody.
  ///
  /// In en, this message translates to:
  /// **'Use your browsing interests on this device and recent purchases to rank products. Turn off to browse without personalization.'**
  String get feedPrivacyBody;

  /// No description provided for @feedClear.
  ///
  /// In en, this message translates to:
  /// **'Clear browsing interests'**
  String get feedClear;

  /// No description provided for @feedClearBody.
  ///
  /// In en, this message translates to:
  /// **'Removes local browsing signals. Recent purchases may still inform recommendations.'**
  String get feedClearBody;

  /// No description provided for @comboManufacturer.
  ///
  /// In en, this message translates to:
  /// **'Multipack'**
  String get comboManufacturer;

  /// No description provided for @comboCustom.
  ///
  /// In en, this message translates to:
  /// **'Combo'**
  String get comboCustom;

  /// No description provided for @comboPromotion.
  ///
  /// In en, this message translates to:
  /// **'Special offer'**
  String get comboPromotion;

  /// No description provided for @comboPreassembled.
  ///
  /// In en, this message translates to:
  /// **'Gift pack'**
  String get comboPreassembled;

  /// No description provided for @comboContents.
  ///
  /// In en, this message translates to:
  /// **'Included in this combo'**
  String get comboContents;

  /// No description provided for @comboOverlap.
  ///
  /// In en, this message translates to:
  /// **'This basket contains the same item separately and in a combo. Remove one before checkout.'**
  String get comboOverlap;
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
