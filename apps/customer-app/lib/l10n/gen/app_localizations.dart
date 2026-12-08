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
  /// **'Create account'**
  String get createCustomerAccount;

  /// No description provided for @continueAsGuest.
  ///
  /// In en, this message translates to:
  /// **'Continue as guest'**
  String get continueAsGuest;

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
  /// **'Verification code'**
  String get otpField;

  /// No description provided for @otpValidation.
  ///
  /// In en, this message translates to:
  /// **'Enter all six digits.'**
  String get otpValidation;

  /// No description provided for @mobileField.
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get mobileField;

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
