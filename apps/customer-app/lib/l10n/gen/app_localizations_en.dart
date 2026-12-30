// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get productSwipeUp => 'Swipe up for details';

  @override
  String get productHighlights => 'Highlights';

  @override
  String get productViewDetails => 'View details';

  @override
  String get productKeyInfo => 'Key information';

  @override
  String get productBrand => 'Brand';

  @override
  String get productMoreFrom => 'More from';

  @override
  String get language => 'Language';

  @override
  String get chooseLanguage => 'Choose your language';

  @override
  String get languageSaveFailed =>
      'Could not save your language choice. Please try again.';

  @override
  String get newCloudUpdate => 'You have a new update from White Cloud.';

  @override
  String get viewUpdate => 'View';

  @override
  String get appTitle => 'White Cloud Supermarket';

  @override
  String get retry => 'Retry';

  @override
  String get cancel => 'Cancel';

  @override
  String get tabHome => 'Home';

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
  String get shopRetry => 'Try again';

  @override
  String get shopContinue => 'Continue';

  @override
  String get shopWorking => 'Please wait…';

  @override
  String get shopOffline =>
      'Connection unavailable. Check your network and try again.';

  @override
  String get shopUnavailable =>
      'This request could not be completed. Try again.';

  @override
  String get restoreUnavailable =>
      'Your session could not be restored. Check your connection and try again.';

  @override
  String get restoringSession => 'Restoring your session';

  @override
  String get onboardHeading => 'Groceries delivered to you';

  @override
  String get onboardBody =>
      'Check your delivery area, browse available products, and track your orders in one place.';

  @override
  String get loginHeading => 'Sign in with your mobile';

  @override
  String get welcomeTitle => 'Welcome to';

  @override
  String get newToWhiteCloud => 'New to White Cloud?';

  @override
  String get createCustomerAccount => 'Create Account';

  @override
  String get continueAsGuest => 'Continue as Guest';

  @override
  String get authOr => 'or';

  @override
  String get signInAction => 'Sign In';

  @override
  String get featureFastDelivery => 'Fast Delivery';

  @override
  String get featureBestPrices => 'Best Prices';

  @override
  String get featureWideSelection => 'Wide Selection';

  @override
  String get brandFooterTagline => 'Groceries Made Simple, Anytime, Anywhere.';

  @override
  String get welcomeTagline => 'Your everyday supermarket in the cloud.';

  @override
  String get homeHeroTitle => 'Fresh groceries';

  @override
  String get homeHeroLine => 'for your everyday';

  @override
  String get homeHeroBody => 'Daily essentials, fresh produce and more.';

  @override
  String get homeShopNow => 'Shop now';

  @override
  String get homeBestOffers => 'Today’s best offers';

  @override
  String get homeDeals => 'Great deals';

  @override
  String get homeSelection => 'Wide selection';

  @override
  String get homeCategories => 'Shop by category';

  @override
  String get homeViewAll => 'View all';

  @override
  String get homeAdd => 'Add';

  @override
  String get homeViewCart => 'View cart';

  @override
  String homeDiscount(int percent) {
    return '$percent% OFF';
  }

  @override
  String get loginBody => 'We’ll send a one-time code to verify your number.';

  @override
  String get verifyHeading => 'Verify your mobile number';

  @override
  String verifyBody(String digits) {
    return 'Enter the six-digit code sent to the number ending in $digits.';
  }

  @override
  String get otpField => 'OTP / Password';

  @override
  String get otpHint => 'Enter OTP or password';

  @override
  String get otpValidation => 'Enter all six digits.';

  @override
  String get mobileField => 'Phone Number';

  @override
  String get mobileHint => '+91 987 654 3210';

  @override
  String get mobileHintFocused => '987 654 3210';

  @override
  String get showSecret => 'Show code';

  @override
  String get hideSecret => 'Hide code';

  @override
  String get mobileValidation => 'Enter a valid 10-digit Indian mobile number.';

  @override
  String get otpExpired => 'This code has expired. Request a new code.';

  @override
  String get authThrottled => 'Too many attempts. Wait before trying again.';

  @override
  String get otpRejected => 'Check the code or request another one.';

  @override
  String get verifyAction => 'Verify and sign in';

  @override
  String get sendCode => 'Send code';

  @override
  String get resendCode => 'Resend code';

  @override
  String resendTimer(int seconds) {
    return 'Resend in ${seconds}s';
  }

  @override
  String get editMobile => 'Change number';

  @override
  String get tabCategories => 'Categories';

  @override
  String get tabCart => 'Cart';

  @override
  String get tabOrders => 'Orders';

  @override
  String get tabAccount => 'Account';

  @override
  String get shopChanged =>
      'Details have changed. Refresh and confirm the latest information.';

  @override
  String get priceChanged =>
      'The price changed. Review the latest total before continuing.';

  @override
  String get productsUnavailable =>
      'Some products are unavailable. Review your cart.';

  @override
  String get capacityUnavailable =>
      'No delivery capacity is available for this request.';

  @override
  String get storeClosed => 'The serving store is closed.';

  @override
  String get quoteExpired => 'This quote has expired. Request a new total.';

  @override
  String get chooseCartAddress => 'Select a delivery address for this cart.';

  @override
  String get sessionExpired => 'Your session expired. Sign in again.';

  @override
  String get shopDenied => 'This item is unavailable for your account.';

  @override
  String get shopInvalid => 'Check the information and try again.';

  @override
  String get shopDeliverTo => 'Deliver to';

  @override
  String get shopAddress => 'Delivery address';

  @override
  String get chooseAddress => 'Choose delivery address';

  @override
  String get savedAddresses => 'Saved addresses';

  @override
  String get addAddress => 'Add an address';

  @override
  String get editAddress => 'Edit address';

  @override
  String get archiveAddress => 'Archive address';

  @override
  String get archivePrompt => 'Remove this address from your saved list?';

  @override
  String get setDefault => 'Set as default';

  @override
  String get defaultAddress => 'Default address';

  @override
  String get selectAddress => 'Deliver here';

  @override
  String get addressEmpty => 'You have no saved addresses.';

  @override
  String get postalCode => 'PIN code';

  @override
  String get postalInvalid => 'Enter a valid six-digit PIN code.';

  @override
  String get checkArea => 'Check delivery area';

  @override
  String get areaUnsupported => 'Delivery is unavailable in this area.';

  @override
  String get areaSupported => 'Delivery is available in this area.';

  @override
  String get feeEstimate => 'Estimated delivery fee';

  @override
  String get deliveryWindow => 'Delivery window';

  @override
  String get chooseDelivery => 'Choose a delivery area to see products.';

  @override
  String get addressLabel => 'Address label';

  @override
  String get addressRecipient => 'Recipient name';

  @override
  String get addressBuilding => 'Building and number';

  @override
  String get addressStreet => 'Street';

  @override
  String get addressLocality => 'Locality';

  @override
  String get addressCity => 'City';

  @override
  String get addressState => 'State';

  @override
  String get addressLandmark => 'Landmark (optional)';

  @override
  String get addressInstructions => 'Delivery instructions (optional)';

  @override
  String get requiredField => 'Enter a value.';

  @override
  String get shopSave => 'Save';

  @override
  String get shopCancel => 'Cancel';

  @override
  String get shopArchive => 'Archive';

  @override
  String get shopSignIn => 'Sign in';

  @override
  String get shopBrowse => 'Browse groceries';

  @override
  String get catalogueHeading => 'Shop groceries';

  @override
  String get catalogueSearch => 'Search products';

  @override
  String get catalogueEmpty => 'No matching products were found.';

  @override
  String get catalogueMore => 'Load more';

  @override
  String catalogueCached(String checkedAt) {
    return 'Offline. Showing products last checked $checkedAt. Prices and availability may have changed.';
  }

  @override
  String get catalogueBrands => 'Browse categories';

  @override
  String get catalogueAll => 'All products';

  @override
  String get productAvailability => 'Available';

  @override
  String get productUnavailable => 'Unavailable';

  @override
  String get productAdd => 'Add to cart';

  @override
  String get productAdded => 'Cart updated';

  @override
  String get productQuantity => 'Quantity';

  @override
  String get productIncrease => 'Increase quantity';

  @override
  String get productDecrease => 'Decrease quantity';

  @override
  String get productDeclarations => 'Product information';

  @override
  String get productUnknownAllergens => 'Allergen information unavailable.';

  @override
  String get productMrp => 'MRP';

  @override
  String get productIngredients => 'Ingredients';

  @override
  String get productNutrition => 'Nutrition';

  @override
  String get productAllergens => 'Allergens';

  @override
  String get productMayContain => 'May contain';

  @override
  String get productStorage => 'Storage';

  @override
  String get productMaker => 'Manufacturer';

  @override
  String get productOrigin => 'Country of origin';

  @override
  String get productNutritionBasis => 'Nutrition basis';

  @override
  String get productServing => 'Serving size';

  @override
  String get productImporter => 'Importer';

  @override
  String get productCare => 'Consumer care';

  @override
  String get productClassification => 'Food classification';

  @override
  String get productFssai => 'FSSAI';

  @override
  String get productNotDeclared => 'Not declared on the approved label';

  @override
  String get productNetQuantity => 'Net quantity';

  @override
  String get shopRemove => 'Remove';

  @override
  String get cartMoveFavourite => 'Move to favourites';

  @override
  String get cartEmpty => 'Your cart is empty.';

  @override
  String get cartEstSubtotal => 'Estimated product subtotal';

  @override
  String get cartCurrentlyUnavailable => 'Currently unavailable';

  @override
  String get cartSavedForLater =>
      'Unavailable items stay in your cart and are excluded from your total.';

  @override
  String get cartCheckoutAvailable => 'Checkout available items';

  @override
  String get cartSimilar => 'View similar products';

  @override
  String cartUseStock(int count) {
    return 'Use $count available';
  }

  @override
  String get cartAvailability =>
      'Prices and availability are checked at checkout.';

  @override
  String get cartUnknownProduct => 'Product';

  @override
  String get checkoutTitle => 'Checkout';

  @override
  String get checkoutReview => 'Get current quote';

  @override
  String get checkoutPlace => 'Confirm and place order';

  @override
  String get checkoutSubtotal => 'Product subtotal';

  @override
  String get checkoutDelivery => 'Delivery charge';

  @override
  String get checkoutTax => 'Total tax';

  @override
  String get checkoutTaxAdded => 'Tax added to listed prices';

  @override
  String get checkoutPayable => 'Total payable';

  @override
  String get checkoutExpires => 'Quote valid until';

  @override
  String get checkoutRetryOrder => 'Check order submission';

  @override
  String get checkoutUnknown =>
      'Order submission is uncertain. Retry this request or check your orders.';

  @override
  String arrivalMinutes(int n) {
    return 'Delivered in $n min';
  }

  @override
  String get orderSummaryTitle => 'Order summary';

  @override
  String get orderDiscount => 'Product discount';

  @override
  String get orderPlacedAt => 'Order placed';

  @override
  String get orderHelp => 'Need help with your order?';

  @override
  String get orderRepeat => 'Repeat order';

  @override
  String get orderRepeatHint => 'Choose items and review cart';

  @override
  String get searchOrders => 'Search orders or products';

  @override
  String get removeOrderHistory => 'Remove from history';

  @override
  String get clearOrderHistory => 'Clear completed history';

  @override
  String get removeHistoryPrompt =>
      'Remove from My orders on this device? Store records and invoices stay available.';

  @override
  String get noOrdersFound => 'No matching orders';

  @override
  String get orderHistoryEmpty => 'Your orders will appear here.';

  @override
  String get orderTitle => 'Order details';

  @override
  String get orderTimeline => 'Tracking history';

  @override
  String get orderConfirmed => 'Order confirmed';

  @override
  String get trackingAwaitingPayment => 'Awaiting payment';

  @override
  String get trackingPaymentExpired => 'Payment window expired';

  @override
  String get trackingCancelled => 'Order cancelled';

  @override
  String get trackingPicking => 'Picking your items';

  @override
  String get trackingPacked => 'Packed for delivery';

  @override
  String get trackingCancelRequested => 'Cancellation requested';

  @override
  String get trackingOutForDelivery => 'Out for delivery';

  @override
  String get trackingDelivered => 'Delivered';

  @override
  String get trackingDeliveryFailed => 'Delivery attempt unsuccessful';

  @override
  String get trackingReturnReceived => 'Return received';

  @override
  String get trackingClosedFailed => 'Order closed after unsuccessful delivery';

  @override
  String get orderRefresh => 'Refresh status';

  @override
  String get orderCancel => 'Cancel order';

  @override
  String get orderCancelPrompt =>
      'Do you want to request cancellation of this order?';

  @override
  String get orderInvoice => 'Invoice and credit notes';

  @override
  String get orderInvoicePending => 'The invoice is not available yet.';

  @override
  String get orderCredits => 'Credit notes';

  @override
  String get creditOriginalInvoice => 'Original invoice';

  @override
  String get creditTotal => 'Total credit';

  @override
  String get orderCreditsEmpty => 'No credit notes have been issued.';

  @override
  String get paymentTitle => 'Payment';

  @override
  String get paymentOpen => 'Open secure checkout';

  @override
  String get paymentRetry => 'Start a new payment attempt';

  @override
  String get paymentPending => 'Waiting for verified payment';

  @override
  String get paymentFailed =>
      'Payment attempt failed. You can retry while the reservation is active.';

  @override
  String get paymentExpired =>
      'The reservation expired. Refresh to see any late-payment update.';

  @override
  String get paymentLaunchFailed => 'Could not open the hosted checkout.';

  @override
  String get paymentHold => 'Reservation valid until';

  @override
  String get paymentRefunds => 'Refunds';

  @override
  String get paymentTest =>
      'The local adapter uses a simulated checkout link. Use the test payment workflow and refresh status.';

  @override
  String get accountTitle => 'Your account';

  @override
  String get accountAbout => 'About White Cloud';

  @override
  String get accountSignOut => 'Sign out';

  @override
  String get accountNotifications => 'Notification preferences';

  @override
  String get notificationInfo =>
      'Choose optional messages. Essential order updates may still be sent.';

  @override
  String get notificationEnable => 'Enable optional messages';

  @override
  String get notificationDisable => 'Disable optional messages';

  @override
  String get notificationSaved => 'Preference saved';

  @override
  String get supportTitle => 'Support cases';

  @override
  String get supportCreate => 'Contact order support';

  @override
  String get supportEmpty => 'You have no support cases.';

  @override
  String get supportCategory => 'Reason';

  @override
  String get supportMessage => 'Message';

  @override
  String get supportInvalid => 'Enter at least three characters.';

  @override
  String get supportSend => 'Send message';

  @override
  String get supportOpen => 'Open case';

  @override
  String get supportConversation => 'Conversation';

  @override
  String get supportNoMessages => 'There are no messages yet.';

  @override
  String get invoiceSeller => 'Seller';

  @override
  String get invoiceDelivery => 'Delivery address';

  @override
  String get invoiceSupply => 'Place of supply';

  @override
  String get invoiceIssued => 'Issued';

  @override
  String get accountName => 'Display name';

  @override
  String get accountPhoneVerified => 'Phone verified';

  @override
  String get profileChanged =>
      'Your profile changed. Close this form and reopen it to review the current profile.';

  @override
  String get notificationInbox => 'Inbox';

  @override
  String get notificationEmpty => 'No order updates yet.';

  @override
  String get preferenceEnabled => 'Optional messages enabled';

  @override
  String get preferenceDisabled => 'Optional messages disabled';

  @override
  String get noticeOrderConfirmed => 'Order confirmed';

  @override
  String get noticeDispatched => 'Order dispatched';

  @override
  String get noticeDeliveryFailed => 'Delivery unsuccessful';

  @override
  String get noticeCancelled => 'Order cancelled';

  @override
  String get noticePaid => 'Payment confirmed';

  @override
  String get noticeRefundStarted => 'Refund requested';

  @override
  String get noticeRefundSettled => 'Refund settled';

  @override
  String get documentPrint => 'Print';

  @override
  String get documentSaveShare => 'Save or share PDF';

  @override
  String get documentUnavailable => 'Unable to open the document action.';

  @override
  String get redesignSplash => 'Everyday essentials, delivered.';

  @override
  String get redesignWelcome => 'Everyday\nessentials.';

  @override
  String get redesignEffortless => 'Made effortless.';

  @override
  String get redesignDiscover => 'Discover groceries';

  @override
  String get redesignDiscoverBody => 'Browse approved products near you';

  @override
  String get redesignConfidence => 'Shop with confidence';

  @override
  String get redesignConfidenceBody => 'Clear prices and order updates';

  @override
  String get redesignGetStarted => 'Get started';

  @override
  String get redesignBrowseGuest => 'Browse as guest';

  @override
  String get redesignWelcomeBack => 'Welcome';

  @override
  String get redesignBack => 'back.';

  @override
  String get redesignLoginPrompt => 'Enter your mobile number to continue.';

  @override
  String get redesignMobile => 'Mobile number';

  @override
  String get redesignSendOtp => 'Send OTP';

  @override
  String get redesignVerifyNumber => 'Verify your number';

  @override
  String get redesignCheckPhone => 'Check your phone';

  @override
  String get redesignVerify => 'Verify & continue';

  @override
  String get redesignChangeNumber => 'Change mobile number';

  @override
  String get redesignContinueGuest => 'Continue as guest';

  @override
  String get redesignDeliveryLocation => 'Delivery location';

  @override
  String get redesignDeliveringTo => 'Delivering to';

  @override
  String get redesignWhereDelivery => 'Where should we deliver?';

  @override
  String get redesignPinHelp =>
      'Enter your PIN code to check whether your address is serviceable.';

  @override
  String get redesignServiceable => 'Good news, we deliver here.';

  @override
  String get redesignAddressHelp => 'Add your delivery address to continue.';

  @override
  String get redesignAddDeliveryAddress => 'Add delivery address';

  @override
  String get redesignEveryday => 'Everyday';

  @override
  String get redesignEssentials => 'Everyday essentials';

  @override
  String get redesignStockUp => 'Stock up on essentials.';

  @override
  String get redesignSearch => 'Search groceries and essentials';

  @override
  String get redesignExplore => 'Explore the aisles';

  @override
  String get redesignExploreBody => 'All the essentials, neatly organized.';

  @override
  String get redesignCategorySearch => 'Find a category';

  @override
  String get redesignBrowse => 'Browse';

  @override
  String get redesignCurrentStore => 'Current store';

  @override
  String redesignSave(String amount) {
    return 'Save $amount';
  }

  @override
  String get redesignMyCart => 'My cart';

  @override
  String get redesignBill => 'Bill summary';

  @override
  String get redesignCheckout => 'Proceed to checkout';

  @override
  String redesignCheckoutStep(int step) {
    return 'STEP $step OF 3';
  }

  @override
  String get redesignReviewOrder => 'Review order';

  @override
  String get redesignEstimate => 'Delivery estimate';

  @override
  String get redesignEstimateBody =>
      'The earliest window is calculated by the store. It is an estimate, not a booked slot.';

  @override
  String get redesignPaySecurely => 'Pay securely';

  @override
  String get redesignPaymentPartner =>
      'Complete payment using our payment partner.';

  @override
  String get redesignAmountToPay => 'Amount to pay';

  @override
  String get redesignOnlinePayment => 'Online payment';

  @override
  String get redesignPaymentOptions =>
      'UPI, card or other options at the provider.';

  @override
  String get redesignPaymentVerification =>
      'Payment is confirmed only after verification by White Cloud.';

  @override
  String get redesignSecurePage => 'Open secure payment page';

  @override
  String get redesignAllSet => 'You\'re all set!';

  @override
  String get redesignConfirmedBody =>
      'Your order has been confirmed. We’ll keep you updated as it moves through the store.';

  @override
  String get redesignOrderReference => 'Order reference';

  @override
  String get redesignTrackOrder => 'Track order';

  @override
  String get redesignContinueShopping => 'Continue shopping';

  @override
  String get redesignMyOrders => 'My orders';

  @override
  String get redesignAll => 'All';

  @override
  String get redesignActive => 'Active';

  @override
  String get redesignCompleted => 'Completed';

  @override
  String get redesignViewInvoice => 'View invoice';

  @override
  String get redesignOnItsWay => 'On its way';

  @override
  String get redesignEditProfile => 'Edit profile';

  @override
  String get redesignVerifiedMobile => 'Verified mobile';

  @override
  String get redesignLogOut => 'Log out';

  @override
  String get redesignIngredients => 'Ingredients & allergens';

  @override
  String get redesignIngredientsBody => 'See approved label declarations';

  @override
  String get redesignNutrition => 'Nutrition information';

  @override
  String get redesignStorage => 'Storage & manufacturer';

  @override
  String get redesignStorageBody => 'Product and package details';

  @override
  String redesignItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String redesignProductCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count products',
      one: '1 product',
    );
    return '$_temp0';
  }

  @override
  String get redesignEstimatedTotal => 'Estimated total';

  @override
  String get redesignPaid => 'Paid';

  @override
  String get redesignOrderHold =>
      'Your order is on hold. Check order details or contact support.';

  @override
  String get redesignCloudSupermarket => 'Cloud Supermarket';

  @override
  String get redesignBrowsingLabel => 'Browsing';

  @override
  String get redesignAllStores => 'All stores · Enter PIN code';

  @override
  String get redesignAllStoresShort => 'All stores';

  @override
  String get redesignAllStoresNote =>
      'Showing products across all stores. Enter your PIN code for store inventory.';

  @override
  String get redesignBrowseAllStores => 'Browse all stores';

  @override
  String get auroraBrand => 'White Cloud';

  @override
  String get auroraSupermarket => 'Supermarket';

  @override
  String get auroraGreeting => 'Welcome to White Cloud';

  @override
  String auroraGreetingName(String name) {
    return 'Hello, $name!';
  }

  @override
  String get auroraGreetingBody => 'Let\'s stock up on freshness.';

  @override
  String get auroraHeroTitle => 'Freshness has a new';

  @override
  String get auroraHeroAccent => 'address.';

  @override
  String get auroraHeroBody =>
      'Everyday essentials with a little White Cloud magic.';

  @override
  String get auroraExplore => 'Explore now';

  @override
  String get auroraFarmTitle => 'Farm fresh picks';

  @override
  String get auroraFarmBody => 'Explore fruits and vegetables.';

  @override
  String get auroraPicked => 'Picked for you';

  @override
  String get auroraBreakfastTitle => 'Breakfast essentials';

  @override
  String get auroraBreakfastBody => 'Start your day the fresh way.';

  @override
  String get auroraQuickActions => 'Quick actions';

  @override
  String get auroraStockTitle => 'Stock up & save';

  @override
  String get auroraStockBody => 'Browse everyday pantry essentials.';

  @override
  String get cartPendingTitle => 'Your items are saved';

  @override
  String get cartPendingBody =>
      'An online order is awaiting payment or final confirmation. Resume or cancel it from the order page. Unpurchased items stay in your cart.';

  @override
  String get cartResumeOrder => 'View pending order';

  @override
  String get checkoutPaymentMethod => 'Payment method';

  @override
  String get checkoutCashOnDelivery => 'Cash on Delivery (COD)';

  @override
  String get checkoutCashOnDeliveryBody =>
      'Pay the delivery partner when your order arrives.';

  @override
  String get checkoutPlaceCod => 'Place order ? Cash on delivery';

  @override
  String get checkoutCodUnavailable =>
      'Cash on Delivery is not available for this store or order total. Review your order again.';

  @override
  String get noticeDeliveryRescheduled =>
      'Your delivery has been rescheduled. Open your order to see the new delivery window.';

  @override
  String get supportChatYou => 'You';

  @override
  String get supportChatTeam => 'White Cloud support';

  @override
  String get cloudNameHint => 'This name appears on your account.';

  @override
  String get cloudPin => '6-digit PIN code';

  @override
  String get cloudRecipient => 'Recipient details';

  @override
  String get cloudRecipientHint => 'Address label, name and phone';

  @override
  String get cloudNotes => 'Delivery notes';

  @override
  String get cloudNotesHint => 'Landmark and instructions (optional)';

  @override
  String get cloudSaveAddress => 'Save address';

  @override
  String get cloudNotifications => 'Notifications';

  @override
  String get cloudAlerts => 'Phone alerts';

  @override
  String get cloudRequested => 'Phone alerts requested on this device';

  @override
  String get cloudPush => 'Get push notifications on this device.';

  @override
  String get cloudUnavailable =>
      'Phone alerts are unavailable in this build. Your inbox still works.';

  @override
  String get cloudDisable => 'Disable';

  @override
  String get cloudEnable => 'Enable';

  @override
  String get cloudNoAlerts => 'No notifications yet';

  @override
  String get cloudOrderUpdates => 'Your order updates will appear here.';

  @override
  String get appearancePreferences => 'Preferences';

  @override
  String get appearanceTitle => 'Appearance';

  @override
  String get appearanceBody => 'Choose how White Cloud looks on this device.';

  @override
  String get appearanceLight => 'Light';

  @override
  String get appearanceDark => 'Dark';

  @override
  String get appearanceSystem => 'System default';

  @override
  String get appearanceSwitchLight => 'Switch to light mode';

  @override
  String get appearanceSwitchDark => 'Switch to dark mode';

  @override
  String get appearanceSaveFailed =>
      'Could not save your appearance preference. Try again.';

  @override
  String get appearanceLightHint => 'Bright surfaces and dark text';

  @override
  String get appearanceDarkHint => 'Dark surfaces and softer contrast';

  @override
  String get appearanceSystemHint => 'Follow your device appearance';

  @override
  String get preferencesSummary => 'Appearance and notifications';

  @override
  String get preferencesAppearanceSummary => 'Light, Dark, System default';

  @override
  String get preferencesNotificationsSummary =>
      'Manage notification preferences';

  @override
  String get notificationStayConnected => 'Stay connected';

  @override
  String get notificationOptionalIntro =>
      'Choose how you receive optional messages from White Cloud.';

  @override
  String get notificationPushLabel => 'Push notifications';

  @override
  String get notificationPushHint => 'Optional updates directly on your device';

  @override
  String get notificationSmsLabel => 'SMS';

  @override
  String get notificationSmsHint => 'Optional updates by text message';

  @override
  String get notificationEmailLabel => 'Email';

  @override
  String get notificationEmailHint => 'Optional updates in your email inbox';

  @override
  String get notificationDeviceSection => 'On this device';

  @override
  String get notificationDeviceHint =>
      'Allow phone alerts on this device. Separate from optional messages.';

  @override
  String get notificationAllUpdates => 'All updates';

  @override
  String get notificationUnread => 'Unread';

  @override
  String get notificationEarlier => 'Earlier updates';

  @override
  String get notificationNoMatching =>
      'No matching updates in the loaded notifications.';

  @override
  String get notificationRefresh => 'Refresh';

  @override
  String get notificationLoadMore => 'Load more';

  @override
  String get notificationMarkRead => 'Mark as read';

  @override
  String get notificationInvoiceHint => 'Your order invoice is available.';

  @override
  String get notificationDeliveredHint => 'Your groceries have arrived.';

  @override
  String get notificationDispatchedHint => 'Your order is on its way.';

  @override
  String get notificationConfirmedHint => 'We have received your order.';

  @override
  String get welcomeMascotBack => 'Welcome to White Cloud.';

  @override
  String get welcomeMascotPrompt => 'What can I get fresh for you today?';

  @override
  String get welcomeMascotShop => 'Start shopping';

  @override
  String get similarProducts => 'Similar products';

  @override
  String get similarProductsBody =>
      'Swipe for close matches and more recommendations';

  @override
  String get pickTune => 'Tune picks';

  @override
  String get pickChoose => 'Choose categories you like';

  @override
  String get pickIntro => 'Choose categories to see more of what you like.';

  @override
  String get pickRestore => 'Restore hidden suggestions';

  @override
  String get pickHide => 'Hide this suggestion';

  @override
  String get pickFavourite => 'In your favourites';

  @override
  String get pickList => 'On your shopping list';

  @override
  String get pickPurchased => 'Bought before';

  @override
  String get pickPreferred => 'A category you chose';

  @override
  String get pickRecent => 'Recently viewed';

  @override
  String get pickInterest => 'Based on your activity';

  @override
  String get pickCategory => 'A category you explored';

  @override
  String get pickPreferences => 'Manage personalisation';

  @override
  String get feedForYou => 'Recommended for you';

  @override
  String get feedEnd => 'You\'ve reached the end. Refresh to discover more.';

  @override
  String get feedPersonalization => 'Personalized recommendations';

  @override
  String get feedPrivacyBody =>
      'Use browsing activity, recent purchases, favourites, lists and chosen categories to suggest products. Turning this off clears browsing activity and recommendation preferences on this device. Your lists and favourites stay saved.';

  @override
  String get feedClear => 'Clear browsing interests';

  @override
  String get feedClearBody =>
      'Clear recently viewed products and browsing signals. Your chosen categories, hidden suggestions, purchases and saved items are unaffected.';

  @override
  String get comboManufacturer => 'Multipack';

  @override
  String get comboCustom => 'Combo';

  @override
  String get comboPromotion => 'Special offer';

  @override
  String get comboPreassembled => 'Gift pack';

  @override
  String get comboContents => 'Included in this combo';

  @override
  String get buyAgain => 'Buy again';

  @override
  String get myFavourites => 'Favourites';

  @override
  String get shoppingLists => 'Shopping lists';

  @override
  String get recentViews => 'Recently viewed';

  @override
  String get myShopping => 'My shopping';

  @override
  String get newShoppingList => 'New list';

  @override
  String get listName => 'List name';

  @override
  String get listExists => 'Choose a different name';

  @override
  String get deleteListPrompt => 'Delete this list and its saved items?';

  @override
  String get saveToList => 'Save to list';

  @override
  String get addFavourite => 'Add to favourites';

  @override
  String get removeFavourite => 'Remove from favourites';

  @override
  String get emptyFavourites => 'Tap the heart on a product to save it here.';

  @override
  String get emptyList =>
      'Open a product and tap the list icon to save it here.';

  @override
  String get emptyPurchases =>
      'Products from your last five delivered orders will appear here.';

  @override
  String get emptyRecent => 'Products you open will appear here.';

  @override
  String get disabledRecent =>
      'Recently viewed is off in your personalization settings.';

  @override
  String get savedLocal => 'Saved on this device';

  @override
  String get saveItemsFailed => 'Could not save your changes. Try again.';

  @override
  String get zoomPhoto => 'Enlarge product photo';

  @override
  String get giftPacks => 'Gift hampers';

  @override
  String get comboOverlap =>
      'This basket contains the same item separately and in a combo. Remove one before checkout.';

  @override
  String get categoryDairyBakery => 'Dairy & Bakery';

  @override
  String get categoryStaplesPantry => 'Staples & Pantry';

  @override
  String get categorySpreadsBeverages => 'Spreads & Beverages';

  @override
  String get categoryFreshProduce => 'Fresh Produce';

  @override
  String get categorySnacksDryFruits => 'Snacks & Dry Fruits';

  @override
  String get categoryHomeKitchen => 'Home & Kitchen';

  @override
  String get categoryPersonalCare => 'Personal Care';

  @override
  String get categoryStationeryOffice => 'Stationery & Office';

  @override
  String get categoryAdhesives => 'Adhesives';

  @override
  String get stateMissingProduct => 'Missing product';

  @override
  String get stateWrongProduct => 'Wrong product';

  @override
  String get stateDamagedGoods => 'Damaged goods';

  @override
  String get statePayment => 'Payment';

  @override
  String get stateDelivery => 'Delivery';

  @override
  String get stateCancellation => 'Cancellation';

  @override
  String get stateRefund => 'Refund';

  @override
  String get stateProductReturn => 'Product return';

  @override
  String get stateOpen => 'Open';

  @override
  String get stateUnderReview => 'Under review';

  @override
  String get stateAwaitingYourReply => 'Awaiting your reply';

  @override
  String get stateProposedSolution => 'Proposed solution';

  @override
  String get stateEscalated => 'Escalated';

  @override
  String get stateResolved => 'Resolved';

  @override
  String get stateClosed => 'Closed';

  @override
  String get stateApproved => 'Approved';

  @override
  String get stateCollected => 'Collected';

  @override
  String get stateReceived => 'Received';

  @override
  String get stateReviewed => 'Reviewed';

  @override
  String get stateCancelled => 'Cancelled';

  @override
  String get statePending => 'Pending';

  @override
  String get stateFailed => 'Failed';

  @override
  String get statePaid => 'Paid';

  @override
  String get stateExpired => 'Expired';

  @override
  String get stateVoided => 'Voided';

  @override
  String get stateRefundPending => 'Refund pending';

  @override
  String get statePartiallyRefunded => 'Partially refunded';

  @override
  String get stateRefunded => 'Refunded';

  @override
  String get stateRefundFailed => 'Refund failed';

  @override
  String get statePaymentDue => 'Payment due';

  @override
  String get statePaymentCollectionFailed => 'Payment collection failed';

  @override
  String get stateRequested => 'Requested';

  @override
  String get stateProcessing => 'Processing';

  @override
  String get stateSettled => 'Settled';

  @override
  String get stateCash => 'Cash';

  @override
  String get displayChooseProductsAndReturnQuantities =>
      'Choose products and return quantities';

  @override
  String get displayReturnsAreAvailableAfterDelivery =>
      'Returns are available after delivery.';

  @override
  String get displayLocalTest => 'Local test';

  @override
  String get displayTestDataOnlyUnverified => 'Test data only, unverified';

  @override
  String get displayIndia => 'India';

  @override
  String get displayFront => 'Front';

  @override
  String get displayBack => 'Back';

  @override
  String get displayPack => 'pack';

  @override
  String get displayPieces => 'pieces';

  @override
  String get displayKilogram => 'kilogram';

  @override
  String get displayGram => 'gram';

  @override
  String get displayLitre => 'litre';

  @override
  String get displayMillilitre => 'millilitre';

  @override
  String get itemTomatoPickle => 'Tomato pickle';

  @override
  String get itemVathaKulambuRicePaste => 'Vatha Kulambu rice paste';

  @override
  String get itemChocolate => 'Chocolate';

  @override
  String get itemAntisepticLiquid => 'Antiseptic liquid';

  @override
  String get itemWildForestHoney => 'Wild forest honey';

  @override
  String get itemCowGhee => 'Cow ghee';

  @override
  String get itemMasalaWafers => 'Masala wafers';

  @override
  String get itemSaltedWafers => 'Salted wafers';

  @override
  String get itemSaltedChips => 'Salted chips';

  @override
  String get itemChilliAndLemon => 'Chilli and lemon';

  @override
  String get itemMintChips => 'Mint chips';

  @override
  String get itemMasalaSnack => 'Masala snack';

  @override
  String get itemKeralaBananaChipsWithSpices =>
      'Kerala banana chips with spices';

  @override
  String get itemClassicBiscuits => 'Classic biscuits';

  @override
  String get itemChocolateCoatedBiscuits => 'Chocolate coated biscuits';

  @override
  String get itemSandalwoodSoap => 'Sandalwood soap';

  @override
  String get itemToothpaste => 'Toothpaste';

  @override
  String get itemHerbalToothpaste => 'Herbal toothpaste';

  @override
  String get itemToothpasteForChildren => 'Toothpaste for children';

  @override
  String get itemStrawberryToothpasteForChildren =>
      'Strawberry toothpaste for children';

  @override
  String get itemMouthwash => 'Mouthwash';

  @override
  String get itemPeppermintMouthwash => 'Peppermint mouthwash';

  @override
  String get itemToothPowder => 'Tooth powder';

  @override
  String get itemCharcoalToothpaste => 'Charcoal toothpaste';

  @override
  String get itemSkinCareSoap => 'Skin care soap';

  @override
  String get itemHandWashRefill => 'Hand wash refill';

  @override
  String get itemLiquidHandWash => 'Liquid hand wash';

  @override
  String get itemToiletCleaner => 'Toilet cleaner';

  @override
  String get itemCreamSoap => 'Cream soap';

  @override
  String get itemSerumSoap => 'Serum soap';

  @override
  String get itemDeodorantSpray => 'Deodorant spray';

  @override
  String get itemChaatMasala => 'Chaat masala';

  @override
  String get itemCholeMasala => 'Chole masala';

  @override
  String get itemDryMangoPowder => 'Dry mango powder';

  @override
  String get itemGaramMasala => 'Garam masala';

  @override
  String get itemSaffron => 'Saffron';

  @override
  String get itemSambarPowder => 'Sambar powder';

  @override
  String get itemShahiBiryaniMasala => 'Shahi biryani masala';

  @override
  String get itemCheddarCheeseFlavouredFoxNuts =>
      'Cheddar cheese flavoured fox nuts';

  @override
  String get itemBodySpray => 'Body spray';

  @override
  String get itemSpecialBasmatiRiceForBiryani =>
      'Special basmati rice for biryani';

  @override
  String get itemDetergentPowder => 'Detergent powder';

  @override
  String get itemGheePouch => 'Ghee pouch';

  @override
  String get itemCashewBiscuits => 'Cashew biscuits';

  @override
  String get itemBhujiaSev => 'Bhujia sev';

  @override
  String get itemTwinPack => 'Twin pack';

  @override
  String get itemGelToothpaste => 'Gel toothpaste';

  @override
  String get itemAntiHairFallShampoo => 'Anti hair fall shampoo';

  @override
  String get itemFootCareCream => 'Foot care cream';

  @override
  String get itemGentleBabyShampoo => 'Gentle baby shampoo';

  @override
  String get itemNeemFaceWash => 'Neem face wash';

  @override
  String get itemAmlaJuice => 'Amla juice';

  @override
  String get itemStrawberryCornFlakes => 'Strawberry corn flakes';

  @override
  String get itemSoap => 'Soap';

  @override
  String get itemSpecialMasalaNoodles => 'Special masala noodles';

  @override
  String get itemCheesePasta => 'Cheese pasta';

  @override
  String get itemCheeseAndTomatoPasta => 'Cheese and tomato pasta';

  @override
  String get itemVegetableWheatNoodles => 'Vegetable wheat noodles';

  @override
  String get itemDarkSoySauce => 'Dark soy sauce';

  @override
  String get itemCheeseWafer => 'Cheese wafer';

  @override
  String get itemAlmondAndAmlaHairOil => 'Almond and amla hair oil';

  @override
  String get itemCoffeePouch => 'Coffee pouch';

  @override
  String get itemMosquitoRepellentGel => 'Mosquito repellent gel';

  @override
  String get itemJaggeryPowder => 'Jaggery powder';

  @override
  String get itemSeaMineralHandWash => 'Sea mineral hand wash';

  @override
  String get itemBasmatiRice => 'Basmati rice';

  @override
  String get itemChocolateBiscuits => 'Chocolate biscuits';

  @override
  String get itemGlucoseBiscuits => 'Glucose biscuits';

  @override
  String get itemMarieBiscuits => 'Marie biscuits';

  @override
  String get itemSoapValuePack => 'Soap value pack';

  @override
  String get itemAppleDrink => 'Apple drink';

  @override
  String get itemPureCTCTea => 'Pure CTC tea';

  @override
  String get itemMouthFreshener => 'Mouth freshener';

  @override
  String get itemLiquidDetergentForFrontLoadingMachines =>
      'Liquid detergent for front loading machines';

  @override
  String get itemLiquidDetergentForTopLoadingMachines =>
      'Liquid detergent for top loading machines';

  @override
  String get itemWater => 'Water';

  @override
  String get itemMixOfSevenSeedsAndNuts => 'Mix of seven seeds and nuts';

  @override
  String get itemCardamomTea => 'Cardamom tea';

  @override
  String get itemSesameOil => 'Sesame oil';

  @override
  String get itemMasalaNoodles => 'Masala noodles';

  @override
  String get itemPeppermintToothpaste => 'Peppermint toothpaste';

  @override
  String get itemSachet => 'Sachet';

  @override
  String get itemStainRemovalPowder => 'Stain removal powder';

  @override
  String get itemDishwashingLiquidRefill => 'Dishwashing liquid refill';

  @override
  String get itemLemonDishwashingLiquid => 'Lemon dishwashing liquid';

  @override
  String get itemLavenderFloorCleaner => 'Lavender floor cleaner';

  @override
  String get itemLemonFloorCleaner => 'Lemon floor cleaner';

  @override
  String get itemEnglishRoseBodyLotion => 'English rose body lotion';

  @override
  String get alertsPermissionDenied =>
      'Notifications are disabled in device settings.';

  @override
  String get alertsSignIn => 'Sign in to change alerts.';

  @override
  String get alertsEnabled => 'Phone alerts enabled.';

  @override
  String get alertsDisabled => 'Phone alerts disabled.';

  @override
  String get alertsUpdateFailed => 'Could not update phone alerts. Try again.';

  @override
  String get inboxReadFailed => 'Could not mark as read. Try again.';
}
