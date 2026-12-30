// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get productSwipeUp => 'विवरण के लिए ऊपर स्वाइप करें';

  @override
  String get productHighlights => 'खास बातें';

  @override
  String get productViewDetails => 'विवरण देखें';

  @override
  String get productKeyInfo => 'मुख्य जानकारी';

  @override
  String get productBrand => 'ब्रांड';

  @override
  String get productMoreFrom => 'अन्य उत्पाद';

  @override
  String get language => 'भाषा';

  @override
  String get chooseLanguage => 'अपनी भाषा चुनें';

  @override
  String get languageSaveFailed =>
      'अपनी भाषा का विकल्प सहेजा नहीं जा सका। कृपया फिर से प्रयास करें।';

  @override
  String get newCloudUpdate => 'आपके पास व्हाइट क्लाउड से एक नया अपडेट है।';

  @override
  String get viewUpdate => 'देखें';

  @override
  String get appTitle => 'White Cloud Supermarket';

  @override
  String get retry => 'पुनः प्रयास करें';

  @override
  String get cancel => 'रद्द करें';

  @override
  String get tabHome => 'होम';

  @override
  String get errorNetwork =>
      'कोई इंटरनेट कनेक्शन नहीं है। कृपया फिर से प्रयास करें।';

  @override
  String get errorServer =>
      'हमारी ओर से कुछ गड़बड़ हुई। कृपया बाद में फिर से कोशिश करें।';

  @override
  String get errorData =>
      'हमें अप्रत्याशित जानकारी मिली। कृपया फिर से प्रयास करें।';

  @override
  String get errorCache => 'स्थानीय आँकड़ा नहीं पढ़ सका।';

  @override
  String get errorUnknown => 'एक अप्रत्याशित त्रुटि हुई।';

  @override
  String get shopRetry => 'फिर से कोशिश करें';

  @override
  String get shopContinue => 'जारी रखें';

  @override
  String get shopWorking => 'कृपया प्रतीक्षा करें';

  @override
  String get shopOffline =>
      'कनेक्शन उपलब्ध नहीं है। अपने नेटवर्क की जाँच करें और फिर से प्रयास करें।';

  @override
  String get shopUnavailable =>
      'यह अनुरोध पूरा नहीं किया जा सका। फिर से प्रयास करें।';

  @override
  String get restoreUnavailable =>
      'आपका सत्र बहाल नहीं किया जा सका। अपने कनेक्शन की जाँच करें और फिर से प्रयास करें।';

  @override
  String get restoringSession => 'अपने सत्र को पुनर्स्थापित कर रहे हैं';

  @override
  String get onboardHeading => 'आपको किराने का सामान दिया गया';

  @override
  String get onboardBody =>
      'अपने वितरण क्षेत्र की जाँच करें-उपलब्ध उत्पादों को ब्राउज़ करें और अपने ऑर्डर को एक ही स्थान पर ट्रैक करें।';

  @override
  String get loginHeading => 'अपने मोबाइल से साइन इन करें';

  @override
  String get welcomeTitle => 'आपका स्वागत है';

  @override
  String get newToWhiteCloud => 'सफेद बादल में नया';

  @override
  String get createCustomerAccount => 'खाता बनाएँ';

  @override
  String get continueAsGuest => 'गेस्ट के रूप में आगे बढ़ें';

  @override
  String get authOr => 'या';

  @override
  String get signInAction => 'साइन इन करें';

  @override
  String get featureFastDelivery => 'तेजी से डिलीवरी';

  @override
  String get featureBestPrices => 'सबसे अच्छी कीमतें';

  @override
  String get featureWideSelection => 'व्यापक चयन';

  @override
  String get brandFooterTagline => 'किराने का सामान कहीं भी कभी भी सरल बना।';

  @override
  String get welcomeTagline => 'बादल में आपका रोज का सुपरमार्केट।';

  @override
  String get homeHeroTitle => 'ताजा किराने का सामान';

  @override
  String get homeHeroLine => 'अपने रोजमर्रा के लिए';

  @override
  String get homeHeroBody => 'दैनिक आवश्यक वस्तुएँ ताजा उत्पाद और बहुत कुछ।';

  @override
  String get homeShopNow => 'अभी खरीदारी करें';

  @override
  String get homeBestOffers => 'आज के सबसे अच्छे ऑफर';

  @override
  String get homeDeals => 'शानदार सौदे';

  @override
  String get homeSelection => 'व्यापक चयन';

  @override
  String get homeCategories => 'श्रेणी के अनुसार खरीदारी करें';

  @override
  String get homeViewAll => 'सब देखें';

  @override
  String get homeAdd => 'जोड़ें';

  @override
  String get homeViewCart => 'कार्ट देखें';

  @override
  String homeDiscount(int percent) {
    return '$percent% छूट';
  }

  @override
  String get loginBody => 'आपके नंबर की पुष्टि के लिए हम OTP भेजेंगे।';

  @override
  String get verifyHeading => 'नंबर की पुष्टि करें';

  @override
  String verifyBody(String digits) {
    return '$digits पर खत्म होने वाले नंबर पर भेजा गया 6 अंकों का OTP दर्ज करें।';
  }

  @override
  String get otpField => 'ओ. टी. पी. / पासवर्ड';

  @override
  String get otpHint => 'OTP दर्ज करें';

  @override
  String get otpValidation => 'सभी 6 अंक दर्ज करें।';

  @override
  String get mobileField => 'मोबाइल नंबर';

  @override
  String get mobileHint => '+91 987 654 3210';

  @override
  String get mobileHintFocused => '987 654 3210';

  @override
  String get showSecret => 'कोड दिखाएँ';

  @override
  String get hideSecret => 'कोड छुपाएँ';

  @override
  String get mobileValidation =>
      'भारत का मान्य 10 अंकों का मोबाइल नंबर दर्ज करें।';

  @override
  String get otpExpired => 'यह कोड समाप्त हो गया है। एक नए कोड का अनुरोध करें।';

  @override
  String get authThrottled =>
      'बहुत सारे प्रयास। फिर से प्रयास करने से पहले प्रतीक्षा करें।';

  @override
  String get otpRejected => 'कोड की जाँच करें या किसी और से अनुरोध करें।';

  @override
  String get verifyAction => 'पुष्टि करके आगे बढ़ें';

  @override
  String get sendCode => 'कोड भेजें';

  @override
  String get resendCode => 'फिर से भेजें';

  @override
  String resendTimer(int seconds) {
    return '$seconds सेकंड बाद फिर भेजें';
  }

  @override
  String get editMobile => 'मोबाइल नंबर बदलें';

  @override
  String get tabCategories => 'श्रेणियाँ';

  @override
  String get tabCart => 'कार्ट';

  @override
  String get tabOrders => 'ऑर्डर';

  @override
  String get tabAccount => 'खाता';

  @override
  String get shopChanged =>
      'विवरण बदल गया है। ताज़ा करें और नवीनतम जानकारी की पुष्टि करें।';

  @override
  String get priceChanged =>
      'कीमत बदल गई है। जारी रखने से पहले नवीनतम कुल की समीक्षा करें।';

  @override
  String get productsUnavailable =>
      'कुछ उत्पाद अनुपलब्ध हैं। अपने कार्ट की समीक्षा करें।';

  @override
  String get capacityUnavailable =>
      'इस अनुरोध के लिए कोई वितरण क्षमता उपलब्ध नहीं है।';

  @override
  String get storeClosed => 'सेवा की दुकान बंद है।';

  @override
  String get quoteExpired =>
      'यह उद्धरण समाप्त हो गया है। एक नए कुल का अनुरोध करें।';

  @override
  String get chooseCartAddress => 'इस कार्ट के लिए डिलीवरी पता चुनें।';

  @override
  String get sessionExpired =>
      'आपका सत्र समाप्त हो गया है। फिर से साइन इन करें।';

  @override
  String get shopDenied => 'यह वस्तु आपके खाते के लिए उपलब्ध नहीं है।';

  @override
  String get shopInvalid => 'जानकारी की जाँच करें और फिर से प्रयास करें।';

  @override
  String get shopDeliverTo => 'उसे भेजें';

  @override
  String get shopAddress => 'डिलीवरी का पता';

  @override
  String get chooseAddress => 'डिलीवरी का पता चुनें';

  @override
  String get savedAddresses => 'सहेजे गए पते';

  @override
  String get addAddress => 'एक पता जोड़ें';

  @override
  String get editAddress => 'पता संपादित करें';

  @override
  String get archiveAddress => 'अभिलेखीय पता';

  @override
  String get archivePrompt => 'इस पते को अपनी सहेजी गई सूची से हटा दें';

  @override
  String get setDefault => 'पूर्वनिर्धारित के रूप में सेट करें';

  @override
  String get defaultAddress => 'पूर्वनिर्धारित पता';

  @override
  String get selectAddress => 'यहाँ डिलीवर करें';

  @override
  String get addressEmpty => 'आपके पास कोई सहेजा हुआ पता नहीं है।';

  @override
  String get postalCode => 'पिन कोड';

  @override
  String get postalInvalid => 'एक वैध छह अंकों का पिन कोड दर्ज करें।';

  @override
  String get checkArea => 'डिलीवरी क्षेत्र की जाँच करें';

  @override
  String get areaUnsupported => 'इस क्षेत्र में डिलीवरी उपलब्ध नहीं है।';

  @override
  String get areaSupported => 'इस क्षेत्र में डिलीवरी उपलब्ध है।';

  @override
  String get feeEstimate => 'अनुमानित वितरण शुल्क';

  @override
  String get deliveryWindow => 'डिलीवरी विंडो';

  @override
  String get chooseDelivery =>
      'उत्पादों को देखने के लिए एक वितरण क्षेत्र चुनें।';

  @override
  String get addressLabel => 'पते का लेबल';

  @override
  String get addressRecipient => 'प्राप्तकर्ता का नाम';

  @override
  String get addressBuilding => 'इमारत और संख्या';

  @override
  String get addressStreet => 'सड़क';

  @override
  String get addressLocality => 'स्थानीयता';

  @override
  String get addressCity => 'शहर';

  @override
  String get addressState => 'राज्य';

  @override
  String get addressLandmark => 'लैंडमार्क ( वैकल्पिक )';

  @override
  String get addressInstructions => 'वितरण निर्देश ( वैकल्पिक )';

  @override
  String get requiredField => 'एक मान दर्ज करें।';

  @override
  String get shopSave => 'बचाएँ';

  @override
  String get shopCancel => 'रद्द करें';

  @override
  String get shopArchive => 'अभिलेख';

  @override
  String get shopSignIn => 'साइन इन करें';

  @override
  String get shopBrowse => 'किराने का सामान देखें';

  @override
  String get catalogueHeading => 'किराने का सामान खरीदें';

  @override
  String get catalogueSearch => 'उत्पाद खोजें';

  @override
  String get catalogueEmpty => 'कोई मेल खाने वाला उत्पाद नहीं मिला।';

  @override
  String get catalogueMore => 'अधिक लोड करें';

  @override
  String catalogueCached(String checkedAt) {
    return 'ऑफ़लाइन। पिछली जाँच $checkedAt. कीमत और उपलब्धता बदल सकती हैं।';
  }

  @override
  String get catalogueBrands => 'श्रेणियाँ ब्राउज़ करें';

  @override
  String get catalogueAll => 'सभी उत्पाद';

  @override
  String get productAvailability => 'उपलब्ध है';

  @override
  String get productUnavailable => 'अनुपलब्ध';

  @override
  String get productAdd => 'कार्ट में जोड़ें';

  @override
  String get productAdded => 'कार्ट अद्यतन किया गया';

  @override
  String get productQuantity => 'मात्रा';

  @override
  String get productIncrease => 'मात्रा बढ़ाएँ';

  @override
  String get productDecrease => 'मात्रा कम करें';

  @override
  String get productDeclarations => 'उत्पाद की जानकारी';

  @override
  String get productUnknownAllergens => 'एलर्जी संबंधी जानकारी उपलब्ध नहीं है।';

  @override
  String get productMrp => 'एमआरपी';

  @override
  String get productIngredients => 'सामग्री';

  @override
  String get productNutrition => 'पोषण';

  @override
  String get productAllergens => 'एलर्जी पैदा करने वाले';

  @override
  String get productMayContain => 'शामिल हो सकता है';

  @override
  String get productStorage => 'भंडारण';

  @override
  String get productMaker => 'निर्माता';

  @override
  String get productOrigin => 'मूल देश';

  @override
  String get productNutritionBasis => 'पोषण का आधार';

  @override
  String get productServing => 'सेवा का आकार';

  @override
  String get productImporter => 'आयातक';

  @override
  String get productCare => 'उपभोक्ता देखभाल';

  @override
  String get productClassification => 'खाद्य वर्गीकरण';

  @override
  String get productFssai => 'एफएसएसएआई';

  @override
  String get productNotDeclared => 'अनुमोदित लेबल पर घोषित नहीं किया गया है';

  @override
  String get productNetQuantity => 'शुद्ध मात्रा';

  @override
  String get shopRemove => 'हटाएँ';

  @override
  String get cartMoveFavourite => 'पसंदीदा में भेजें';

  @override
  String get cartEmpty => 'आपका कार्ट खाली है।';

  @override
  String get cartEstSubtotal => 'अनुमानित उत्पाद उप-कुल';

  @override
  String get cartCurrentlyUnavailable => 'वर्तमान में अनुपलब्ध';

  @override
  String get cartSavedForLater =>
      'अनुपलब्ध वस्तुएँ आपके कार्ट में रहती हैं और आपके कुल से बाहर हो जाती हैं।';

  @override
  String get cartCheckoutAvailable => 'उपलब्ध वस्तुओं की जाँच करें';

  @override
  String get cartSimilar => 'इसी तरह के उत्पाद देखें';

  @override
  String cartUseStock(int count) {
    return 'उपलब्ध $count लें';
  }

  @override
  String get cartAvailability => 'कीमतें और उपलब्धता चेकआउट पर जांची जाती है।';

  @override
  String get cartUnknownProduct => 'उत्पाद';

  @override
  String get checkoutTitle => 'चेकआउट';

  @override
  String get checkoutReview => 'वर्तमान उद्धरण प्राप्त करें';

  @override
  String get checkoutPlace => 'पुष्टि करें और ऑर्डर दें';

  @override
  String get checkoutSubtotal => 'उत्पाद उप-कुल';

  @override
  String get checkoutDelivery => 'डिलीवरी शुल्क';

  @override
  String get checkoutTax => 'कुल कर';

  @override
  String get checkoutTaxAdded => 'सूचीबद्ध कीमतों में कर जोड़ा गया';

  @override
  String get checkoutPayable => 'कुल देय';

  @override
  String get checkoutExpires => 'उद्धरण तब तक वैध है';

  @override
  String get checkoutRetryOrder => 'ऑर्डर जमा करने की जाँच करें';

  @override
  String get checkoutUnknown =>
      'ऑर्डर जमा करना अनिश्चित है। इस अनुरोध को फिर से आज़माएँ या अपने ऑर्डर की जाँच करें।';

  @override
  String arrivalMinutes(int n) {
    return '$n मिनट में पहुँचा';
  }

  @override
  String get orderSummaryTitle => 'ऑर्डर का सारांश';

  @override
  String get orderDiscount => 'उत्पाद पर छूट';

  @override
  String get orderPlacedAt => 'ऑर्डर किया गया';

  @override
  String get orderHelp => 'ऑर्डर में मदद चाहिए?';

  @override
  String get orderRepeat => 'फिर से ऑर्डर करें';

  @override
  String get orderRepeatHint => 'सामान चुनें और कार्ट देखें';

  @override
  String get searchOrders => 'ऑर्डर या उत्पाद खोजें';

  @override
  String get removeOrderHistory => 'इतिहास से हटाएँ';

  @override
  String get clearOrderHistory => 'पूरे हो चुके ऑर्डर हटाएँ';

  @override
  String get removeHistoryPrompt =>
      'इस डिवाइस पर मेरे ऑर्डर से हटाएँ? स्टोर के रिकॉर्ड और बिल उपलब्ध रहेंगे।';

  @override
  String get noOrdersFound => 'कोई ऑर्डर नहीं मिला';

  @override
  String get orderHistoryEmpty => 'आपके ऑर्डर यहाँ दिखाई देंगे।';

  @override
  String get orderTitle => 'ऑर्डर का विवरण';

  @override
  String get orderTimeline => 'अनुरेखण इतिहास';

  @override
  String get orderConfirmed => 'ऑर्डर की पुष्टि हुई';

  @override
  String get trackingAwaitingPayment => 'भुगतान की प्रतीक्षा';

  @override
  String get trackingPaymentExpired => 'भुगतान विंडो समाप्त हो गई';

  @override
  String get trackingCancelled => 'ऑर्डर रद्द कर दिया गया';

  @override
  String get trackingPicking => 'अपनी वस्तुएँ चुनें';

  @override
  String get trackingPacked => 'डिलीवरी के लिए पैक किया गया';

  @override
  String get trackingCancelRequested => 'रद्द करने का अनुरोध';

  @override
  String get trackingOutForDelivery => 'डिलीवरी के लिए बाहर';

  @override
  String get trackingDelivered => 'वितरित किया गया';

  @override
  String get trackingDeliveryFailed => 'डिलीवरी का प्रयास असफल';

  @override
  String get trackingReturnReceived => 'वापसी प्राप्त हुई';

  @override
  String get trackingClosedFailed =>
      'डिलीवरी असफल होने के बाद ऑर्डर बंद कर दिया गया';

  @override
  String get orderRefresh => 'स्थिति ताज़ा करें';

  @override
  String get orderCancel => 'ऑर्डर रद्द करें';

  @override
  String get orderCancelPrompt =>
      'क्या आप इस ऑर्डर को रद्द करने का अनुरोध करना चाहते हैं?';

  @override
  String get orderInvoice => 'चालान और क्रेडिट नोट';

  @override
  String get orderInvoicePending => 'चालान अभी तक उपलब्ध नहीं है।';

  @override
  String get orderCredits => 'क्रेडिट नोट';

  @override
  String get creditOriginalInvoice => 'मूल चालान';

  @override
  String get creditTotal => 'कुल ऋण';

  @override
  String get orderCreditsEmpty => 'कोई क्रेडिट नोट जारी नहीं किया गया है।';

  @override
  String get paymentTitle => 'भुगतान';

  @override
  String get paymentOpen => 'सुरक्षित चेकआउट खोलें';

  @override
  String get paymentRetry => 'एक नया भुगतान प्रयास शुरू करें';

  @override
  String get paymentPending => 'सत्यापित भुगतान की प्रतीक्षा';

  @override
  String get paymentFailed =>
      'भुगतान करने का प्रयास विफल रहा। आरक्षण सक्रिय रहने के दौरान आप फिर से प्रयास कर सकते हैं।';

  @override
  String get paymentExpired =>
      'आरक्षण की अवधि समाप्त हो गई है। किसी भी देरी से भुगतान अद्यतन को देखने के लिए ताज़ा करें।';

  @override
  String get paymentLaunchFailed => 'होस्ट किए गए चेकआउट को खोल नहीं सका।';

  @override
  String get paymentHold => 'आरक्षण तब तक वैध रहता है जब तक कि';

  @override
  String get paymentRefunds => 'रिफंड';

  @override
  String get paymentTest =>
      'स्थानीय एडाप्टर एक नकली चेकआउट लिंक का उपयोग करता है. परीक्षण भुगतान कार्यप्रवाह और ताज़ा स्थिति का उपयोग करें।';

  @override
  String get accountTitle => 'आपका खाता';

  @override
  String get accountAbout => 'सफेद बादल के बारे में';

  @override
  String get accountSignOut => 'साइन आउट करें';

  @override
  String get accountNotifications => 'अधिसूचना वरीयताएँ';

  @override
  String get notificationInfo =>
      'वैकल्पिक संदेश चुनें। आवश्यक ऑर्डर अद्यतन अभी भी भेजे जा सकते हैं।';

  @override
  String get notificationEnable => 'वैकल्पिक संदेश सक्रिय करें';

  @override
  String get notificationDisable => 'वैकल्पिक संदेशों को निष्क्रिय करें';

  @override
  String get notificationSaved => 'वरीयता सहेजी गई';

  @override
  String get supportTitle => 'समर्थन मामले';

  @override
  String get supportCreate => 'ऑर्डर समर्थन से संपर्क करें';

  @override
  String get supportEmpty => 'आपके पास कोई समर्थन मामले नहीं हैं।';

  @override
  String get supportCategory => 'कारण';

  @override
  String get supportMessage => 'संदेश';

  @override
  String get supportInvalid => 'कम से कम तीन वर्ण दर्ज करें।';

  @override
  String get supportSend => 'संदेश भेजें';

  @override
  String get supportOpen => 'केस खोलें';

  @override
  String get supportConversation => 'बातचीत';

  @override
  String get supportNoMessages => 'अभी तक कोई संदेश नहीं आया है।';

  @override
  String get invoiceSeller => 'विक्रेता';

  @override
  String get invoiceDelivery => 'डिलीवरी का पता';

  @override
  String get invoiceSupply => 'आपूर्ति का स्थान';

  @override
  String get invoiceIssued => 'जारी किया गया';

  @override
  String get accountName => 'प्रदर्शित नाम';

  @override
  String get accountPhoneVerified => 'फोन सत्यापित किया गया';

  @override
  String get profileChanged =>
      'आपकी प्रोफ़ाइल बदल गई है। इस प्रपत्र को बंद करें और वर्तमान प्रोफ़ाइल की समीक्षा करने के लिए इसे फिर से खोलें।';

  @override
  String get notificationInbox => 'इनबॉक्स';

  @override
  String get notificationEmpty => 'अभी तक कोई ऑर्डर अपडेट नहीं आया है।';

  @override
  String get preferenceEnabled => 'वैकल्पिक संदेश सक्षम किए गए';

  @override
  String get preferenceDisabled => 'वैकल्पिक संदेश अक्षम किए गए';

  @override
  String get noticeOrderConfirmed => 'ऑर्डर की पुष्टि हुई';

  @override
  String get noticeDispatched => 'ऑर्डर भेजा गया';

  @override
  String get noticeDeliveryFailed => 'डिलीवरी असफल';

  @override
  String get noticeCancelled => 'ऑर्डर रद्द कर दिया गया';

  @override
  String get noticePaid => 'भुगतान की पुष्टि हुई';

  @override
  String get noticeRefundStarted => 'धन वापसी का अनुरोध';

  @override
  String get noticeRefundSettled => 'रिफंड का निपटारा किया गया';

  @override
  String get documentPrint => 'प्रिंट करें';

  @override
  String get documentSaveShare => 'पीडीएफ सहेजें या साझा करें';

  @override
  String get documentUnavailable => 'दस्तावेज़ कार्रवाई को खोलने में असमर्थ।';

  @override
  String get redesignSplash => 'रोजमर्रा की आवश्यक वस्तुओं की आपूर्ति।';

  @override
  String get redesignWelcome => 'रोजमर्रा की आवश्यक वस्तुएँ।';

  @override
  String get redesignEffortless => 'आसानी से बनाया गया।';

  @override
  String get redesignDiscover => 'किराने का सामान खोजें';

  @override
  String get redesignDiscoverBody =>
      'अपने आस-पास के स्वीकृत उत्पादों को ब्राउज़ करें';

  @override
  String get redesignConfidence => 'आत्मविश्वास के साथ खरीदारी करें';

  @override
  String get redesignConfidenceBody => 'कीमतें और ऑर्डर अपडेट साफ़ करें';

  @override
  String get redesignGetStarted => 'शुरू करें';

  @override
  String get redesignBrowseGuest => 'गेस्ट के रूप में आगे बढ़ें';

  @override
  String get redesignWelcomeBack => 'फिर से स्वागत है!';

  @override
  String get redesignBack => '';

  @override
  String get redesignLoginPrompt =>
      'आगे बढ़ने के लिए अपना मोबाइल नंबर दर्ज करें।';

  @override
  String get redesignMobile => 'मोबाइल नंबर';

  @override
  String get redesignSendOtp => 'OTP भेजें';

  @override
  String get redesignVerifyNumber => 'नंबर की पुष्टि करें';

  @override
  String get redesignCheckPhone => 'अपना फ़ोन देखें';

  @override
  String get redesignVerify => 'पुष्टि करके आगे बढ़ें';

  @override
  String get redesignChangeNumber => 'मोबाइल नंबर बदलें';

  @override
  String get redesignContinueGuest => 'गेस्ट के रूप में आगे बढ़ें';

  @override
  String get redesignDeliveryLocation => 'डिलीवरी का स्थान';

  @override
  String get redesignDeliveringTo => 'पहुँचाते हैं';

  @override
  String get redesignWhereDelivery => 'हमें कहाँ पहुँचाना चाहिए';

  @override
  String get redesignPinHelp =>
      'यह जांचने के लिए कि आपका पता उपयोगी है या नहीं, अपना पिन कोड दर्ज करें।';

  @override
  String get redesignServiceable => 'अच्छी खबर हम यहाँ देते हैं।';

  @override
  String get redesignAddressHelp => 'जारी रखने के लिए अपना डिलीवरी पता जोड़ें।';

  @override
  String get redesignAddDeliveryAddress => 'डिलीवरी का पता जोड़ें';

  @override
  String get redesignEveryday => 'हर रोज';

  @override
  String get redesignEssentials => 'रोजमर्रा की जरूरी चीज़ें';

  @override
  String get redesignStockUp => 'आवश्यक वस्तुओं का भंडार करें।';

  @override
  String get redesignSearch => 'किराने का सामान और आवश्यक वस्तुओं की खोज करें';

  @override
  String get redesignExplore => 'गलियारों की खोज करें';

  @override
  String get redesignExploreBody =>
      'सभी आवश्यक वस्तुएँ सुव्यवस्थित रूप से व्यवस्थित हैं।';

  @override
  String get redesignCategorySearch => 'एक श्रेणी खोजें';

  @override
  String get redesignBrowse => 'ब्राउज़ करें';

  @override
  String get redesignCurrentStore => 'वर्तमान दुकान';

  @override
  String redesignSave(String amount) {
    return 'बचत $amount';
  }

  @override
  String get redesignMyCart => 'मेरा कार्ट';

  @override
  String get redesignBill => 'बिल का सारांश';

  @override
  String get redesignCheckout => 'चेकआउट के लिए आगे बढ़ें';

  @override
  String redesignCheckoutStep(int step) {
    return 'चरण $step/3';
  }

  @override
  String get redesignReviewOrder => 'ऑर्डर की समीक्षा करें';

  @override
  String get redesignEstimate => 'वितरण का अनुमान';

  @override
  String get redesignEstimateBody =>
      'सबसे शुरुआती खिड़की की गणना दुकान द्वारा की जाती है। यह एक अनुमान है न कि एक बुक किया हुआ स्थान।';

  @override
  String get redesignPaySecurely => 'सुरक्षित भुगतान करें';

  @override
  String get redesignPaymentPartner =>
      'हमारे भुगतान भागीदार का उपयोग करके भुगतान पूरा करें।';

  @override
  String get redesignAmountToPay => 'भुगतान करने की राशि';

  @override
  String get redesignOnlinePayment => 'ऑनलाइन भुगतान';

  @override
  String get redesignPaymentOptions =>
      'प्रदाता पर यू. पी. आई. कार्ड या अन्य विकल्प।';

  @override
  String get redesignPaymentVerification =>
      'भुगतान की पुष्टि व्हाइट क्लाउड द्वारा सत्यापन के बाद ही की जाती है।';

  @override
  String get redesignSecurePage => 'सुरक्षित भुगतान पृष्ठ खोलें';

  @override
  String get redesignAllSet => 'आप सभी तैयार हैं';

  @override
  String get redesignConfirmedBody =>
      'आपके ऑर्डर की पुष्टि हो गई है। जैसे-जैसे यह दुकान से गुजरेगा, हम आपको अपडेट करते रहेंगे।';

  @override
  String get redesignOrderReference => 'ऑर्डर संदर्भ';

  @override
  String get redesignTrackOrder => 'ट्रैक ऑर्डर';

  @override
  String get redesignContinueShopping => 'खरीदारी जारी रखें';

  @override
  String get redesignMyOrders => 'मेरे ऑर्डर';

  @override
  String get redesignAll => 'सब कुछ';

  @override
  String get redesignActive => 'सक्रिय';

  @override
  String get redesignCompleted => 'पूरा किया';

  @override
  String get redesignViewInvoice => 'चालान देखें';

  @override
  String get redesignOnItsWay => 'अपने रास्ते पर';

  @override
  String get redesignEditProfile => 'प्रोफ़ाइल संपादित करें';

  @override
  String get redesignVerifiedMobile => 'सत्यापित मोबाइल';

  @override
  String get redesignLogOut => 'लॉग आउट करें';

  @override
  String get redesignIngredients => 'सामग्री और एलर्जी कारक';

  @override
  String get redesignIngredientsBody => 'स्वीकृत लेबल घोषणाएँ देखें';

  @override
  String get redesignNutrition => 'पोषण संबंधी जानकारी';

  @override
  String get redesignStorage => 'भंडारण और निर्माता';

  @override
  String get redesignStorageBody => 'उत्पाद और पैकेज का विवरण';

  @override
  String redesignItems(int count) {
    return '$count वस्तुएँ';
  }

  @override
  String redesignProductCount(int count) {
    return '$count उत्पाद';
  }

  @override
  String get redesignEstimatedTotal => 'अनुमानित कुल';

  @override
  String get redesignPaid => 'भुगतान किया';

  @override
  String get redesignOrderHold =>
      'आपका ऑर्डर स्थगित है। ऑर्डर विवरण या संपर्क समर्थन की जाँच करें।';

  @override
  String get redesignCloudSupermarket => 'क्लाउड सुपरमार्केट';

  @override
  String get redesignBrowsingLabel => 'ब्राउज़िंग';

  @override
  String get redesignAllStores => 'सभी दुकानें · पिन कोड दर्ज करें';

  @override
  String get redesignAllStoresShort => 'सभी दुकानें';

  @override
  String get redesignAllStoresNote =>
      'सभी दुकानों में उत्पाद दिखा रहे हैं। दुकान की सूची के लिए अपना पिन कोड दर्ज करें।';

  @override
  String get redesignBrowseAllStores => 'सभी दुकानों को देखें';

  @override
  String get auroraBrand => 'White Cloud';

  @override
  String get auroraSupermarket => 'सुपरमार्केट';

  @override
  String get auroraGreeting => 'White Cloud में आपका स्वागत है';

  @override
  String auroraGreetingName(String name) {
    return 'नमस्ते, $name!';
  }

  @override
  String get auroraGreetingBody => 'आइए ताजगी पर स्टॉक करें।';

  @override
  String get auroraHeroTitle => 'ताजगी में एक नया है';

  @override
  String get auroraHeroAccent => 'पता।';

  @override
  String get auroraHeroBody =>
      'थोड़े से सफेद बादल के जादू के साथ रोजमर्रा की आवश्यक वस्तुएँ।';

  @override
  String get auroraExplore => 'अभी खोजें';

  @override
  String get auroraFarmTitle => 'खेती के नए विकल्प';

  @override
  String get auroraFarmBody => 'फलों और सब्जियों की खोज करें।';

  @override
  String get auroraPicked => 'आपके लिए चुना गया';

  @override
  String get auroraBreakfastTitle => 'नाश्ते की आवश्यक चीजें';

  @override
  String get auroraBreakfastBody => 'अपने दिन की शुरुआत नए तरीके से करें।';

  @override
  String get auroraQuickActions => 'त्वरित कार्रवाई';

  @override
  String get auroraStockTitle => 'स्टॉक करें और बचत करें';

  @override
  String get auroraStockBody => 'रोजमर्रा की आवश्यक सामानों की खोज करें।';

  @override
  String get cartPendingTitle => 'आपके सामान सहेजे गए हैं';

  @override
  String get cartPendingBody =>
      'एक ऑनलाइन ऑर्डर भुगतान या अंतिम पुष्टि की प्रतीक्षा कर रहा है। इसे ऑर्डर पृष्ठ से फिर से शुरू करें या रद्द करें। न खरीदी गई वस्तुएं आपके कार्ट में रहती हैं।';

  @override
  String get cartResumeOrder => 'लंबित ऑर्डर देखें';

  @override
  String get checkoutPaymentMethod => 'भुगतान विधि';

  @override
  String get checkoutCashOnDelivery => 'कैश ऑन डिलीवरी ( सीओडी )';

  @override
  String get checkoutCashOnDeliveryBody =>
      'आपका ऑर्डर आने पर डिलीवरी पार्टनर को भुगतान करें।';

  @override
  String get checkoutPlaceCod => 'ऑर्डर दें? कैश ऑन डिलीवरी';

  @override
  String get checkoutCodUnavailable =>
      'इस दुकान या कुल ऑर्डर के लिए कैश ऑन डिलीवरी उपलब्ध नहीं है। अपने ऑर्डर की फिर से समीक्षा करें।';

  @override
  String get noticeDeliveryRescheduled =>
      'आपकी डिलीवरी को पुनर्निर्धारित कर दिया गया है। नई डिलीवरी विंडो देखने के लिए अपना ऑर्डर खोलें।';

  @override
  String get supportChatYou => 'आप';

  @override
  String get supportChatTeam => 'सफेद बादल समर्थन';

  @override
  String get cloudNameHint => 'यह नाम आपके खाते में दिखाई देता है।';

  @override
  String get cloudPin => '6 अंकों का पिन कोड';

  @override
  String get cloudRecipient => 'प्राप्तकर्ता विवरण';

  @override
  String get cloudRecipientHint => 'पता लेबल नाम और फ़ोन';

  @override
  String get cloudNotes => 'डिलीवरी नोट्स';

  @override
  String get cloudNotesHint => 'स्थलचिह्न और निर्देश ( वैकल्पिक )';

  @override
  String get cloudSaveAddress => 'पता सहेजें';

  @override
  String get cloudNotifications => 'अधिसूचनाएँ';

  @override
  String get cloudAlerts => 'फोन अलर्ट';

  @override
  String get cloudRequested => 'इस उपकरण पर फोन चेतावनी का अनुरोध किया गया है';

  @override
  String get cloudPush => 'इस उपकरण पर पुश अधिसूचनाएँ प्राप्त करें।';

  @override
  String get cloudUnavailable =>
      'इस बिल्ड में फोन अलर्ट उपलब्ध नहीं हैं। आपका इनबॉक्स अभी भी काम करता है।';

  @override
  String get cloudDisable => 'निष्क्रिय करें';

  @override
  String get cloudEnable => 'सक्रिय करें';

  @override
  String get cloudNoAlerts => 'अभी तक कोई अधिसूचना नहीं आई है';

  @override
  String get cloudOrderUpdates => 'आपके ऑर्डर के अपडेट यहाँ दिखाई देंगे।';

  @override
  String get appearancePreferences => 'वरीयताएँ';

  @override
  String get appearanceTitle => 'उपस्थिति';

  @override
  String get appearanceBody => 'चुनें कि इस उपकरण पर सफेद बादल कैसा दिखता है।';

  @override
  String get appearanceLight => 'रोशनी';

  @override
  String get appearanceDark => 'अंधेरा';

  @override
  String get appearanceSystem => 'सिस्टम डिफ़ॉल्ट';

  @override
  String get appearanceSwitchLight => 'लाइट मोड में जाएँ';

  @override
  String get appearanceSwitchDark => 'डार्क मोड में जाएँ';

  @override
  String get appearanceSaveFailed =>
      'अपनी उपस्थिति वरीयता को सहेजा नहीं जा सका। फिर से प्रयास करें।';

  @override
  String get appearanceLightHint => 'चमकीली सतहें और गहरा पाठ';

  @override
  String get appearanceDarkHint => 'गहरे सतह और नरम विपरीत';

  @override
  String get appearanceSystemHint => 'अपने उपकरण की उपस्थिति का पालन करें';

  @override
  String get preferencesSummary => 'उपस्थिति और अधिसूचनाएँ';

  @override
  String get preferencesAppearanceSummary => 'लाइट डार्क सिस्टम डिफ़ॉल्ट';

  @override
  String get preferencesNotificationsSummary =>
      'अधिसूचना वरीयताओं को प्रबंधित करें';

  @override
  String get notificationStayConnected => 'जुड़े रहें';

  @override
  String get notificationOptionalIntro =>
      'चुनें कि आप व्हाइट क्लाउड से वैकल्पिक संदेश कैसे प्राप्त करते हैं।';

  @override
  String get notificationPushLabel => 'अधिसूचनाएँ दबाएँ';

  @override
  String get notificationPushHint => 'वैकल्पिक अद्यतन सीधे आपके उपकरण पर';

  @override
  String get notificationSmsLabel => 'एस. एम. एस';

  @override
  String get notificationSmsHint => 'पाठ संदेश द्वारा वैकल्पिक अद्यतन';

  @override
  String get notificationEmailLabel => 'ईमेल करें';

  @override
  String get notificationEmailHint => 'आपके ईमेल इनबॉक्स में वैकल्पिक अद्यतन';

  @override
  String get notificationDeviceSection => 'इस उपकरण पर';

  @override
  String get notificationDeviceHint =>
      'इस उपकरण पर फोन अलर्ट की अनुमति दें। वैकल्पिक संदेशों से अलग करें।';

  @override
  String get notificationAllUpdates => 'सभी अपडेट';

  @override
  String get notificationUnread => 'अपठित';

  @override
  String get notificationEarlier => 'पहले के अपडेट';

  @override
  String get notificationNoMatching =>
      'लोडेड अधिसूचनाओं में कोई मिलान अद्यतन नहीं है।';

  @override
  String get notificationRefresh => 'ताज़ा करें';

  @override
  String get notificationLoadMore => 'अधिक लोड करें';

  @override
  String get notificationMarkRead => 'पढ़ने के रूप में चिह्नित करें';

  @override
  String get notificationInvoiceHint => 'आपका ऑर्डर चालान उपलब्ध है।';

  @override
  String get notificationDeliveredHint => 'आपका किराने का सामान आ गया है।';

  @override
  String get notificationDispatchedHint => 'आपका ऑर्डर आने वाला है।';

  @override
  String get notificationConfirmedHint => 'हमें आपका ऑर्डर मिल गया है।';

  @override
  String get welcomeMascotBack => 'White Cloud में आपका स्वागत है';

  @override
  String get welcomeMascotPrompt => 'आज मैं आपके लिए क्या ताज़ा ला सकता हूँ';

  @override
  String get welcomeMascotShop => 'खरीदारी शुरू करें';

  @override
  String get similarProducts => 'समान उत्पाद';

  @override
  String get similarProductsBody =>
      'क्लोज मैच और अधिक अनुशंसाओं के लिए स्वाइप करें';

  @override
  String get pickTune => 'ट्यून चुनें';

  @override
  String get pickChoose => 'अपनी पसंद की श्रेणियाँ चुनें';

  @override
  String get pickIntro =>
      'आपको जो पसंद है उसे अधिक देखने के लिए श्रेणियाँ चुनें।';

  @override
  String get pickRestore => 'छिपे हुए सुझावों को पुनर्स्थापित करें';

  @override
  String get pickHide => 'इस सुझाव को छुपाएँ';

  @override
  String get pickFavourite => 'अपने पसंदीदा में';

  @override
  String get pickList => 'आपकी खरीदारी सूची में';

  @override
  String get pickPurchased => 'पहले से ख़रीदा गया';

  @override
  String get pickPreferred => 'आपके द्वारा चुनी गई श्रेणी';

  @override
  String get pickRecent => 'हाल ही में देखा गया';

  @override
  String get pickInterest => 'आपकी गतिविधि के आधार पर';

  @override
  String get pickCategory => 'एक श्रेणी जिसका आपने पता लगाया है';

  @override
  String get pickPreferences => 'व्यक्तिगतकरण प्रबंधित करें';

  @override
  String get feedForYou => 'आपके लिए अनुशंसित';

  @override
  String get feedEnd =>
      'आप अंत तक पहुँच गए हैं। और अधिक जानने के लिए ताज़ा करें।';

  @override
  String get feedPersonalization => 'व्यक्तिगत अनुशंसाएँ';

  @override
  String get feedPrivacyBody =>
      'उत्पादों का सुझाव देने के लिए ब्राउज़िंग गतिविधि-हाल की पसंदीदा खरीदारी-सूचियों और चुनी हुई श्रेणियों का उपयोग करें। इसे बंद करने से इस उपकरण पर ब्राउज़िंग गतिविधि और अनुशंसा वरीयताएँ साफ़ हो जाती हैं। आपकी सूचियाँ और पसंदीदा सुरक्षित रहती हैं।';

  @override
  String get feedClear => 'ब्राउज़िंग रुचियों को साफ़ करें';

  @override
  String get feedClearBody =>
      'हाल ही में देखे गए उत्पादों और ब्राउज़िंग संकेतों को साफ़ करें। आपकी चुनी हुई श्रेणियाँ-छिपे हुए सुझाव-खरीदारी और सहेजी गई वस्तुएँ अप्रभावित हैं।';

  @override
  String get comboManufacturer => 'मल्टीपैक';

  @override
  String get comboCustom => 'कॉम्बो';

  @override
  String get comboPromotion => 'स्पेशल ऑफर';

  @override
  String get comboPreassembled => 'गिफ्ट पैक';

  @override
  String get comboContents => 'इस संयोजन में शामिल';

  @override
  String get buyAgain => 'फिर से खरीदें';

  @override
  String get myFavourites => 'पसंदीदा';

  @override
  String get shoppingLists => 'खरीदारी की सूची';

  @override
  String get recentViews => 'हाल ही में देखा गया';

  @override
  String get myShopping => 'मेरी खरीदारी';

  @override
  String get newShoppingList => 'नई सूची';

  @override
  String get listName => 'सूची का नाम';

  @override
  String get listExists => 'एक अलग नाम चुनें';

  @override
  String get deleteListPrompt => 'इस सूची और इसके सहेजे गए आइटम को हटा दें';

  @override
  String get saveToList => 'सूची में सहेजें';

  @override
  String get addFavourite => 'पसंदीदा में जोड़ें';

  @override
  String get removeFavourite => 'पसंदीदा में से हटाएँ';

  @override
  String get emptyFavourites =>
      'किसी उत्पाद को यहाँ सहेजने के लिए उसके दिल पर टैप करें।';

  @override
  String get emptyList =>
      'एक उत्पाद खोलें और इसे यहाँ सहेजने के लिए सूची आइकन पर टैप करें।';

  @override
  String get emptyPurchases =>
      'आपके पिछले पाँच वितरित ऑर्डरों के उत्पाद यहाँ दिखाई देंगे।';

  @override
  String get emptyRecent => 'आपके द्वारा खोले गए उत्पाद यहाँ दिखाई देंगे।';

  @override
  String get disabledRecent =>
      'हाल ही में देखी गई आपकी व्यक्तिगतकरण सेटिंग्स में बंद है।';

  @override
  String get savedLocal => 'इस उपकरण पर सहेजा गया';

  @override
  String get saveItemsFailed =>
      'अपने परिवर्तनों को सहेजा नहीं जा सका। फिर से प्रयास करें।';

  @override
  String get zoomPhoto => 'उत्पाद की तस्वीर को बड़ा करें';

  @override
  String get giftPacks => 'उपहार बाधाएँ';

  @override
  String get comboOverlap =>
      'इस टोकरी में एक ही वस्तु अलग से और एक संयोजन में होती है। चेकआउट से पहले एक को हटा दें।';

  @override
  String get categoryDairyBakery => 'डेयरी और बेकरी';

  @override
  String get categoryStaplesPantry => 'राशन और किराना';

  @override
  String get categorySpreadsBeverages => 'स्प्रेड और पेय';

  @override
  String get categoryFreshProduce => 'ताज़े फल और सब्ज़ियाँ';

  @override
  String get categorySnacksDryFruits => 'स्नैक्स और मेवे';

  @override
  String get categoryHomeKitchen => 'घर और रसोई';

  @override
  String get categoryPersonalCare => 'व्यक्तिगत देखभाल';

  @override
  String get categoryStationeryOffice => 'स्टेशनरी और ऑफिस';

  @override
  String get categoryAdhesives => 'गोंद';

  @override
  String get stateMissingProduct => 'उत्पाद गायब है';

  @override
  String get stateWrongProduct => 'गलत उत्पाद';

  @override
  String get stateDamagedGoods => 'क्षतिग्रस्त माल';

  @override
  String get statePayment => 'भुगतान';

  @override
  String get stateDelivery => 'डिलीवरी';

  @override
  String get stateCancellation => 'रद्द करना';

  @override
  String get stateRefund => 'रिफंड';

  @override
  String get stateProductReturn => 'उत्पाद वापसी';

  @override
  String get stateOpen => 'खुला है';

  @override
  String get stateUnderReview => 'समीक्षा के तहत';

  @override
  String get stateAwaitingYourReply => 'आपके जवाब का इंतजार है';

  @override
  String get stateProposedSolution => 'प्रस्तावित समाधान';

  @override
  String get stateEscalated => 'वरिष्ठ टीम को भेजा गया';

  @override
  String get stateResolved => 'हल किया गया';

  @override
  String get stateClosed => 'बंद कर दिया';

  @override
  String get stateApproved => 'स्वीकृत किया गया';

  @override
  String get stateCollected => 'एकत्र किया गया';

  @override
  String get stateReceived => 'प्राप्त हुआ';

  @override
  String get stateReviewed => 'समीक्षा की गई';

  @override
  String get stateCancelled => 'रद्द किया गया';

  @override
  String get statePending => 'लंबित है';

  @override
  String get stateFailed => 'असफल रहा';

  @override
  String get statePaid => 'भुगतान किया';

  @override
  String get stateExpired => 'समाप्त हो गया';

  @override
  String get stateVoided => 'रद्द किया गया';

  @override
  String get stateRefundPending => 'बकाया धन वापसी';

  @override
  String get statePartiallyRefunded => 'आंशिक रूप से वापस किया गया';

  @override
  String get stateRefunded => 'रिफंड किया गया';

  @override
  String get stateRefundFailed => 'धनवापसी विफल';

  @override
  String get statePaymentDue => 'देय भुगतान';

  @override
  String get statePaymentCollectionFailed => 'भुगतान संग्रह विफल रहा';

  @override
  String get stateRequested => 'अनुरोध किया गया';

  @override
  String get stateProcessing => 'प्रक्रिया जारी है';

  @override
  String get stateSettled => 'रिफंड पूरा हुआ';

  @override
  String get stateCash => 'नकद';

  @override
  String get displayChooseProductsAndReturnQuantities =>
      'वापस करने वाले उत्पाद और उनकी मात्रा चुनें';

  @override
  String get displayReturnsAreAvailableAfterDelivery =>
      'डिलीवरी के बाद वापसी उपलब्ध है';

  @override
  String get displayLocalTest => 'स्थानीय परीक्षण';

  @override
  String get displayTestDataOnlyUnverified =>
      'सिर्फ़ परीक्षण के लिए, जानकारी अपुष्ट है';

  @override
  String get displayIndia => 'भारत';

  @override
  String get displayFront => 'सामने';

  @override
  String get displayBack => 'पीछे का भाग';

  @override
  String get displayPack => 'पैक';

  @override
  String get displayPieces => 'टुकड़ों';

  @override
  String get displayKilogram => 'किलोग्राम';

  @override
  String get displayGram => 'ग्राम';

  @override
  String get displayLitre => 'लीटर';

  @override
  String get displayMillilitre => 'मिलीलीटर';

  @override
  String get itemTomatoPickle => 'टमाटर का अचार';

  @override
  String get itemVathaKulambuRicePaste => 'वाथा कुलम्बू चावल का पेस्ट';

  @override
  String get itemChocolate => 'चॉकलेट';

  @override
  String get itemAntisepticLiquid => 'एंटीसेप्टिक तरल';

  @override
  String get itemWildForestHoney => 'जंगली जंगल का शहद';

  @override
  String get itemCowGhee => 'गाय का घी';

  @override
  String get itemMasalaWafers => 'मसाला वेफर्स';

  @override
  String get itemSaltedWafers => 'नमकीन वेफर्स';

  @override
  String get itemSaltedChips => 'नमकीन चिप्स';

  @override
  String get itemChilliAndLemon => 'मिर्च और निम्बू';

  @override
  String get itemMintChips => 'पुदीने के चिप्स';

  @override
  String get itemMasalaSnack => 'मसाला नाश्ता';

  @override
  String get itemKeralaBananaChipsWithSpices =>
      'मसालों के साथ केरल के केले के चिप्स';

  @override
  String get itemClassicBiscuits => 'क्लासिक बिस्कीट';

  @override
  String get itemChocolateCoatedBiscuits => 'चॉकलेट लेपित बिस्कुट';

  @override
  String get itemSandalwoodSoap => 'चंदन का साबुन';

  @override
  String get itemToothpaste => 'टूथपेस्ट';

  @override
  String get itemHerbalToothpaste => 'हर्बल टूथपेस्ट';

  @override
  String get itemToothpasteForChildren => 'बच्चों के लिए टूथपेस्ट';

  @override
  String get itemStrawberryToothpasteForChildren =>
      'बच्चों के लिए स्ट्रॉबेरी टूथपेस्ट';

  @override
  String get itemMouthwash => 'माउथवॉश';

  @override
  String get itemPeppermintMouthwash => 'पेपरमिंट माउथवॉश';

  @override
  String get itemToothPowder => 'टूथ पाउडर';

  @override
  String get itemCharcoalToothpaste => 'चारकोल टूथपेस्ट';

  @override
  String get itemSkinCareSoap => 'त्वचा की देखभाल के लिए साबुन';

  @override
  String get itemHandWashRefill => 'हाथ धोने का रिफिल';

  @override
  String get itemLiquidHandWash => 'तरल हाथ धोना';

  @override
  String get itemToiletCleaner => 'शौचालय क्लीनर';

  @override
  String get itemCreamSoap => 'क्रीम साबुन';

  @override
  String get itemSerumSoap => 'सीरम साबुन';

  @override
  String get itemDeodorantSpray => 'दुर्गन्धनाशक स्प्रे';

  @override
  String get itemChaatMasala => 'चाट मसाला';

  @override
  String get itemCholeMasala => 'चोले मसाला';

  @override
  String get itemDryMangoPowder => 'सूखे आम का पाउडर';

  @override
  String get itemGaramMasala => 'गरम मसाला';

  @override
  String get itemSaffron => 'केसर';

  @override
  String get itemSambarPowder => 'सांभर पाउडर';

  @override
  String get itemShahiBiryaniMasala => 'शाही बिरयानी मसाला';

  @override
  String get itemCheddarCheeseFlavouredFoxNuts =>
      'चेडर चीज़ के स्वाद वाले लोमड़ी के नट्स';

  @override
  String get itemBodySpray => 'बॉडी स्प्रे';

  @override
  String get itemSpecialBasmatiRiceForBiryani =>
      'बिरयानी के लिए खास बासमती चावल';

  @override
  String get itemDetergentPowder => 'डिटर्जेंट पाउडर';

  @override
  String get itemGheePouch => 'घी की थैली';

  @override
  String get itemCashewBiscuits => 'काजू के बिस्कीट';

  @override
  String get itemBhujiaSev => 'भुजिया सेव';

  @override
  String get itemTwinPack => 'ट्विन पैक';

  @override
  String get itemGelToothpaste => 'जेल टूथपेस्ट';

  @override
  String get itemAntiHairFallShampoo => 'बालों के झड़ने के खिलाफ शैम्पू';

  @override
  String get itemFootCareCream => 'पैर की देखभाल क्रीम';

  @override
  String get itemGentleBabyShampoo => 'कोमल बेबी शैम्पू';

  @override
  String get itemNeemFaceWash => 'नीम का फेस वॉश';

  @override
  String get itemAmlaJuice => 'आंवले का रस';

  @override
  String get itemStrawberryCornFlakes => 'स्ट्रॉबेरी मकई के गुच्छे';

  @override
  String get itemSoap => 'साबुन';

  @override
  String get itemSpecialMasalaNoodles => 'विशेष मसाला नूडल्स';

  @override
  String get itemCheesePasta => 'चीज़ पास्ता';

  @override
  String get itemCheeseAndTomatoPasta => 'पनीर और टमाटर पास्ता';

  @override
  String get itemVegetableWheatNoodles => 'सब्जी गेहूं नूडल्स';

  @override
  String get itemDarkSoySauce => 'डार्क सोया सॉस';

  @override
  String get itemCheeseWafer => 'चीज़ वेफर';

  @override
  String get itemAlmondAndAmlaHairOil => 'बादाम और आंवले का तेल';

  @override
  String get itemCoffeePouch => 'कॉफी की थैली';

  @override
  String get itemMosquitoRepellentGel => 'मच्छर विकर्षक जेल';

  @override
  String get itemJaggeryPowder => 'गुड़ का पाउडर';

  @override
  String get itemSeaMineralHandWash => 'समुद्री खनिज हाथ धोने';

  @override
  String get itemBasmatiRice => 'बासमती चावल';

  @override
  String get itemChocolateBiscuits => 'चॉकलेट बिस्कीट';

  @override
  String get itemGlucoseBiscuits => 'ग्लूकोज बिस्कुट';

  @override
  String get itemMarieBiscuits => 'मैरी बिस्कुट';

  @override
  String get itemSoapValuePack => 'साबुन मूल्य पैक';

  @override
  String get itemAppleDrink => 'सेब का पेय';

  @override
  String get itemPureCTCTea => 'शुद्ध सीटीसी चाय';

  @override
  String get itemMouthFreshener => 'मुँह ताज़ा करने वाला';

  @override
  String get itemLiquidDetergentForFrontLoadingMachines =>
      'सामने की लोडिंग मशीनों के लिए तरल डिटर्जेंट';

  @override
  String get itemLiquidDetergentForTopLoadingMachines =>
      'शीर्ष लोडिंग मशीनों के लिए तरल डिटर्जेंट';

  @override
  String get itemWater => 'पानी';

  @override
  String get itemMixOfSevenSeedsAndNuts => 'सात बीजों और मेवों का मिश्रण';

  @override
  String get itemCardamomTea => 'इलायची की चाय';

  @override
  String get itemSesameOil => 'तिल का तेल';

  @override
  String get itemMasalaNoodles => 'मसाला नूडल्स';

  @override
  String get itemPeppermintToothpaste => 'पेपरमिंट टूथपेस्ट';

  @override
  String get itemSachet => 'सचेत';

  @override
  String get itemStainRemovalPowder => 'दाग हटाने का पाउडर';

  @override
  String get itemDishwashingLiquidRefill => 'डिशवॉशिंग तरल रिफिल';

  @override
  String get itemLemonDishwashingLiquid => 'लेमन डिशवॉशिंग तरल';

  @override
  String get itemLavenderFloorCleaner => 'लैवेंडर फ्लोर क्लीनर';

  @override
  String get itemLemonFloorCleaner => 'लेमन फ्लोर क्लीनर';

  @override
  String get itemEnglishRoseBodyLotion => 'अंग्रेजी गुलाब शरीर लोशन';

  @override
  String get alertsPermissionDenied => 'सूचनाएँ उपकरण विन्यास में अक्षम हैं';

  @override
  String get alertsSignIn => 'चेतावनी बदलने के लिए साइन इन करें';

  @override
  String get alertsEnabled => 'फोन अलर्ट सक्षम किया गया है';

  @override
  String get alertsDisabled => 'फोन चेतावनी अक्षम कर दी गई';

  @override
  String get alertsUpdateFailed =>
      'फोन अलर्ट को अद्यतन नहीं कर सका । फिर से प्रयास करें';

  @override
  String get inboxReadFailed =>
      'पढ़ा के रूप में चिह्नित नहीं किया जा सका । फिर से प्रयास करें';
}
