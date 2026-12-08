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
  String get loginTitle => 'Secure Staff Access';

  @override
  String get loginSubtitle => 'Sign in to White Cloud Staff Operations.';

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

  @override
  String get staffOperations => 'Staff Operations';

  @override
  String workspaceWelcome(String name) {
    return 'Welcome, $name';
  }

  @override
  String get workspaceReceiving => 'Receive and verify incoming stock.';

  @override
  String get workspacePicking => 'Pick items and pack orders for delivery.';

  @override
  String get workspaceRider => 'Verify bags and complete deliveries.';

  @override
  String get workspaceCallDesk => 'Help customers place orders by phone.';

  @override
  String get workspaceManager => 'Review exceptions and inventory decisions.';

  @override
  String get workspaceAdmin => 'View your platform assignment.';

  @override
  String get staffLoginName => 'Staff username';

  @override
  String get staffLoginNameInvalid => 'Enter your staff username.';

  @override
  String get staffPasswordRequired => 'Enter your password.';

  @override
  String get staffMfaCode => 'Authenticator code';

  @override
  String get staffMfaHint =>
      'If your account uses MFA, enter the six-digit code from your authenticator app.';

  @override
  String get staffMfaInvalid => 'Enter the six-digit authenticator code.';

  @override
  String get staffUseAuthenticator => 'Use an authenticator code';

  @override
  String get staffCredentialsRejected =>
      'Sign-in failed. Check your credentials and enter an authenticator code if your role requires one.';

  @override
  String get staffThrottled =>
      'Too many sign-in attempts. Wait five minutes and try again.';

  @override
  String get staffApiRequired =>
      'Configure the White Cloud API address for this build.';

  @override
  String get staffMfaVerified => 'Authenticator verified';

  @override
  String get staffRestoring => 'Checking staff session';

  @override
  String get staffChooseWorkspace => 'Choose a workspace';

  @override
  String get staffAssignmentChanged =>
      'This assignment is no longer available.';

  @override
  String get staffNoAssignments =>
      'No Staff workspace is assigned to this account.';

  @override
  String get staffAssignedStore => 'Assigned store';

  @override
  String get staffStoreActive => 'Active';

  @override
  String get staffStoreInactive => 'Inactive';

  @override
  String get staffPickingSafetyHold =>
      'Stock safety hold. Picking and packing are paused.';

  @override
  String staffPickScanCustody(int held, int unpicked, int dispatched) {
    return 'In custody: $held · Unpicked: $unpicked · Dispatched: $dispatched';
  }

  @override
  String get staffExpires => 'Expires';

  @override
  String get staffSearchOptions => 'Search';

  @override
  String get staffVariant => 'Variant';

  @override
  String get staffNetQuantity => 'Net quantity';

  @override
  String get staffQuantityUnit => 'Net quantity unit';

  @override
  String get staffPackagedFood => 'Packaged food';

  @override
  String get staffManufacturer => 'Manufacturer';

  @override
  String get staffImporter => 'Importer';

  @override
  String get staffOrigin => 'Country of origin';

  @override
  String get staffStorageInstructions => 'Storage instructions';

  @override
  String get staffConsumerCare => 'Consumer care';

  @override
  String get staffIngredients => 'Ingredients';

  @override
  String get staffNutrition => 'Nutrition';

  @override
  String get staffNutritionBasis => 'Nutrition basis';

  @override
  String get staffServingSize => 'Serving size';

  @override
  String get staffAllergens => 'Allergens';

  @override
  String get staffMayContain => 'May contain';

  @override
  String get staffVegDeclaration => 'Vegetarian declaration';

  @override
  String get staffLabelDeclarations => 'Label declarations';

  @override
  String get staffProductImage => 'Product image';

  @override
  String get staffDraftClassification => 'Supplier and classification';

  @override
  String get staffProductCategory => 'Product category';

  @override
  String get staffTaxClassification => 'Tax classification';

  @override
  String get staffRequestDraftReview => 'Send draft to review';

  @override
  String get staffYes => 'Yes';

  @override
  String get staffNo => 'No';

  @override
  String get staffDeclared => 'Capture printed declaration';

  @override
  String get staffNotDeclared => 'Not declared';

  @override
  String get staffNotApplicable => 'Not applicable';

  @override
  String get staffUncaptured => 'Uncaptured';

  @override
  String get staffNutritionEntries =>
      'Name | value | unit | optional % RDA. Separate entries with a semicolon.';

  @override
  String get staffListEntries => 'Separate entries with a semicolon.';

  @override
  String get staffInventoryExceptions => 'Inventory exceptions';

  @override
  String get staffInventoryCounts => 'Count reviews';

  @override
  String get staffInventoryDecisions => 'Inventory decisions';

  @override
  String get staffAcknowledgeException => 'Acknowledge';

  @override
  String get staffRequestRecount => 'Request recount';

  @override
  String get staffApproveAction => 'Approve';

  @override
  String get staffRejectAction => 'Reject';

  @override
  String get staffCaptureOfflineLabel => 'Capture label for sync';

  @override
  String get staffExportBagLabel => 'Export label PDF';

  @override
  String staffPendingPhotos(int count) {
    return 'Label photos awaiting sync: $count';
  }

  @override
  String get staffAssistedMonitoring => 'Load assisted sessions and orders';

  @override
  String staffAssistedLimits(int minutes, Object amount, Object door) {
    return 'Sessions last $minutes minutes · Limit $amount · $door';
  }

  @override
  String get staffAtDoorEnabled => 'Pay at door available';

  @override
  String get staffAtDoorDisabled => 'Pay at door unavailable';

  @override
  String get staffActiveCall => 'Active assisted session';

  @override
  String get staffPaymentLink => 'Payment link';

  @override
  String get staffReturnHandoff => 'Receive a returned bag';

  @override
  String get staffReviewReturn => 'Review returned units for blocked custody';

  @override
  String get staffConfirmReturnReview =>
      'Confirm support review and close return';

  @override
  String get staffCallRecipient => 'Call recipient';

  @override
  String get staffAttempt => 'Delivery attempt';

  @override
  String get staffBagsReturned => 'Returned bags';

  @override
  String get staffAuthorizeReattempt => 'Authorize reattempt';

  @override
  String get staffReattemptAuthorized => 'Reattempt authorized by a manager';

  @override
  String get staffCashSettlements => 'Cash settlements';

  @override
  String get staffDraftHistory => 'Server draft history';

  @override
  String get staffReceiptHistory => 'Recent receipts';

  @override
  String staffReceiptCustody(int lots, int blocked) {
    return '$lots lots · $blocked units blocked';
  }

  @override
  String get staffGlobal => 'Global assignment';

  @override
  String get staffReceiver => 'Receiving';

  @override
  String get staffPicker => 'Picking and packing';

  @override
  String get staffRider => 'Delivery';

  @override
  String get staffCallDesk => 'Call desk';

  @override
  String get staffManager => 'Store operations';

  @override
  String get staffSuperAdmin => 'Super Admin';

  @override
  String get staffChangeWorkspace => 'Change workspace';

  @override
  String get staffWorkQueue => 'Work queue';

  @override
  String get staffNoWork => 'There is no work in this queue.';

  @override
  String get staffReload => 'Reload';

  @override
  String get staffTasks => 'Pick tasks';

  @override
  String get staffDeliveries => 'Delivery tasks';

  @override
  String get staffClaim => 'Claim task';

  @override
  String get staffAccept => 'Accept assignment';

  @override
  String get staffConfirm => 'Confirm';

  @override
  String get staffScanBag => 'Record bag scan';

  @override
  String get staffBagCode => 'Bag label code';

  @override
  String get staffDispatch => 'Confirm dispatch';

  @override
  String get staffCollectionDue => 'Collection due';

  @override
  String get staffCollectCash => 'Confirm exact cash collection';

  @override
  String get staffCashPrompt =>
      'Count the cash and confirm it exactly matches the displayed amount.';

  @override
  String get staffRequestProof => 'Send delivery code';

  @override
  String get staffVerifyProof => 'Verify delivery code';

  @override
  String get staffDeliveryCode => 'Recipient’s delivery code';

  @override
  String get staffReportFailure => 'Report failed delivery';

  @override
  String get staffFailures => 'Select a reason';

  @override
  String get staffEnterBarcode => 'Barcode';

  @override
  String get staffLookup => 'Look up barcode';

  @override
  String get staffInvalidBarcode => 'Enter a barcode in the format selected.';

  @override
  String get staffSaveDraft => 'Save offline draft';

  @override
  String get staffSync => 'Synchronize drafts';

  @override
  String get staffSavedDrafts => 'Saved drafts';

  @override
  String get staffLocalDraft => 'Local draft';

  @override
  String get staffPendingUpload => 'Pending upload';

  @override
  String get staffSyncing => 'Synchronizing';

  @override
  String get staffAccepted => 'Accepted';

  @override
  String get staffConflict => 'Conflict';

  @override
  String get staffSyncFailed => 'Sync failed';

  @override
  String get staffReviewRequired => 'Requires review';

  @override
  String get staffDraftReference => 'Draft reference';

  @override
  String get staffResumeDraft => 'Open draft';

  @override
  String get staffTrustTier => 'Trust tier';

  @override
  String get staffNoMatch =>
      'No candidate matched. You can save an unverified draft.';

  @override
  String get staffBarcodeScheme => 'Barcode type';

  @override
  String get staffPickScan => 'Confirm pick';

  @override
  String get staffSku => 'SKU reference';

  @override
  String get staffLot => 'Lot reference';

  @override
  String get staffBin => 'Bin reference';

  @override
  String get staffQuantity => 'Quantity';

  @override
  String get staffPickRemaining => 'Remaining to pick';

  @override
  String get staffPaymentCollection => 'Payment collection';

  @override
  String get staffDeliveryProof => 'Delivery confirmation';

  @override
  String get staffAssistedCart => 'Customer cart';

  @override
  String get staffAssistedReadBack => 'Quote and customer read-back';

  @override
  String get staffShortPick => 'Report short pick';

  @override
  String get staffScanRef => 'Confirmed scan reference';

  @override
  String get staffNewBag => 'Create bag';

  @override
  String get staffPack => 'Complete packing';

  @override
  String get staffAddToBag => 'Add pick to bag';

  @override
  String get staffSealBag => 'Seal bag';

  @override
  String get staffUnpick => 'Unpick work';

  @override
  String get staffAssignedStock => 'Assigned stock';

  @override
  String get staffOrderReference => 'Order reference';

  @override
  String get staffTaskReference => 'Task reference';

  @override
  String get staffUnknownWork =>
      'This operation is not available for the current task state.';

  @override
  String get staffPhone => 'Customer phone with country code';

  @override
  String get staffLookupCustomer => 'Find customer';

  @override
  String get staffConsent => 'Record identity and consent';

  @override
  String get staffConfirmIdentity => 'I confirmed the customer’s identity';

  @override
  String get staffConfirmConsent => 'The customer agreed to assisted ordering';

  @override
  String get staffCallReference => 'Call reference';

  @override
  String get staffChooseAddress => 'Choose a saved address';

  @override
  String get staffQuote => 'Get current quote';

  @override
  String get staffOrderPlace => 'Confirm and place order';

  @override
  String get staffHostedLink => 'Send secure payment link';

  @override
  String get staffPayDoor => 'Pay at the door';

  @override
  String get staffReadBack =>
      'I read back the items, total, and delivery estimate and the customer confirmed them';

  @override
  String get staffAddItem => 'Set item quantity';

  @override
  String get staffRemoveItem => 'Remove item';

  @override
  String get staffSessionExpired =>
      'The assisted session expired. Find the customer again.';

  @override
  String get staffGetCatalogue => 'Browse store catalogue';

  @override
  String get staffApprovedEvidenceId => 'Uploaded evidence reference';

  @override
  String get staffLots => 'Stock lots';

  @override
  String get staffReceipt => 'Post receipt';

  @override
  String get staffReceiptBlocked =>
      'New received stock is held for authorized verification.';

  @override
  String get staffSupplier => 'Supplier reference';

  @override
  String get staffVersion => 'Approved product version reference';

  @override
  String get staffBatch => 'Batch or lot number';

  @override
  String get staffPrintedMrp => 'Printed MRP in paise';

  @override
  String get staffExpiry => 'Expiry date (YYYY-MM-DD)';

  @override
  String get staffManufactured => 'Manufacture date (YYYY-MM-DD)';

  @override
  String get staffPurchase => 'Purchase reference';

  @override
  String get staffCount => 'Stock count';

  @override
  String get staffObserved => 'Observed units';

  @override
  String get staffRemarks => 'Remarks';

  @override
  String get staffDamage => 'Report damage';

  @override
  String get staffReason => 'Reason';

  @override
  String get staffRecount => 'Recount';

  @override
  String get staffCountReference => 'Count session reference';

  @override
  String get staffOperationalPending =>
      'This assignment has no operational actions in the Staff app.';

  @override
  String get staffConflictMessage =>
      'The server rejected a stale or conflicting change. Reload before trying again.';

  @override
  String get staffForbidden =>
      'This operation is unavailable for the current assignment.';

  @override
  String get staffInvalidInput => 'Check the value and try again.';

  @override
  String get staffRetryUncertain =>
      'The outcome could not be confirmed. Retrying the same action keeps its original request ID.';

  @override
  String get staffProductName => 'Product name';

  @override
  String get staffProductBrand => 'Product brand';

  @override
  String get staffConfirmField => 'Confirm observed field';

  @override
  String get staffAttachEvidence => 'Attach evidence';

  @override
  String get staffEditDraft => 'Edit draft';

  @override
  String get staffSubmitDraft => 'Submit for review';

  @override
  String get staffUseCamera => 'Use camera';

  @override
  String get staffCameraUnavailable =>
      'Camera unavailable. Enter the barcode manually.';

  @override
  String get staffManualEntry => 'Enter manually';

  @override
  String get staffChooseScan => 'Scan the label or enter its code manually.';

  @override
  String get staffStartUpi => 'Request UPI payment';

  @override
  String get staffVerifyUpi => 'Verify UPI payment';

  @override
  String get staffLinkQueued => 'Payment link queued';

  @override
  String get staffCatalogueSearch => 'Search loaded products';

  @override
  String get staffMore => 'Load more';

  @override
  String get staffDeliveryFee => 'Delivery fee';

  @override
  String get staffTax => 'Tax';

  @override
  String get staffPayable => 'Total payable';

  @override
  String get staffQuoteExpires => 'Quote expires';

  @override
  String get staffUploadLabel => 'Upload label photo';

  @override
  String get staffExtract => 'Request OCR suggestions';

  @override
  String get staffEvidenceTooLarge => 'Choose a JPEG or PNG up to 8 MB.';
}
