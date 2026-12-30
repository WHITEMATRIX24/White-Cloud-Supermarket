// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get gs1Missing =>
      'No matching details available. Continue with the package label.';

  @override
  String get gs1Front => 'Front';

  @override
  String get gs1Back => 'Back';

  @override
  String get gs1NoPhoto => 'No product photo available';

  @override
  String get gs1PhotoFailed => 'Photo could not load. Tap refresh to retry.';

  @override
  String get gs1PhotoDuplicate => 'Same image as the front';

  @override
  String get gs1Use => 'Review in draft';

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
      'Sign-in failed. Check your credentials or authenticator code.';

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
  String get staffRequestDraftReview => 'Prepare for submission';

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
  String get staffAssistedMonitoring => 'Recent sessions';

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
  String get staffCancelCall => 'Cancel session';

  @override
  String get staffCancelCallMessage =>
      'End this call and discard the unfinished cart? Placed orders are unaffected.';

  @override
  String get staffKeepCall => 'Keep session';

  @override
  String get staffCallEnded => 'Session cancelled';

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
  String get staffUnpick => 'Return to stock';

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
  String get staffSupplier => 'Supplier';

  @override
  String get staffVersion => 'Approved product version reference';

  @override
  String get staffBatch => 'Batch or lot number';

  @override
  String get staffPrintedMrp => 'Printed MRP (₹)';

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
  String get staffSubmitDraft => 'Send to manager';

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

  @override
  String get staffBadgeLabel => 'STAFF APP';

  @override
  String get staffAppTagline => 'Staff app';

  @override
  String get staffSignInHeadline => 'Staff';

  @override
  String get staffSignInHighlight => 'sign in';

  @override
  String get staffSignInBody => 'Use your assigned staff credentials.';

  @override
  String get staffCredentialLabel => 'Staff ID or work email';

  @override
  String get staffPasswordShow => 'Show';

  @override
  String get staffPasswordHide => 'Hide';

  @override
  String get staffSignInSecurely => 'Sign in securely';

  @override
  String get staffRoleAccessNote =>
      'Access follows your role and assigned store.';

  @override
  String get staffNeedHelpSignIn => 'Need help signing in?';

  @override
  String get staffHelpSignInBody =>
      'Contact your store manager or platform administrator to reset your password or authenticator.';

  @override
  String get staffVerificationTitle => 'Verification';

  @override
  String get staffAuthStepSubtitle =>
      'Your role requires a second step. Enter the six-digit code from your authenticator app.';

  @override
  String get staffCodesRefreshHint => 'Codes refresh every 30 seconds.';

  @override
  String get staffVerifyContinue => 'Verify & continue';

  @override
  String get staffBackToSignIn => 'Back to sign in';

  @override
  String get staffWorkspaceHeading => 'Where are you working today?';

  @override
  String get staffWorkspaceSubheading =>
      'Only assignments you are authorized for are shown.';

  @override
  String get staffContinueWorkspace => 'Continue to workspace';

  @override
  String get staffOnline => 'Online';

  @override
  String get staffOffline => 'Offline';

  @override
  String get staffSessionExpiredTitle => 'Session expired';

  @override
  String get staffSessionExpiredBody =>
      'For your security, please sign in again. Unsent work stays protected on this device.';

  @override
  String get staffSignInAgain => 'Sign in again';

  @override
  String get staffNavHome => 'Home';

  @override
  String get staffNavScan => 'Scan';

  @override
  String get staffNavActivity => 'Activity';

  @override
  String get staffNavTasks => 'Tasks';

  @override
  String get staffNavDeliveries => 'Deliveries';

  @override
  String get staffNavCash => 'Cash';

  @override
  String get staffNavSessions => 'Sessions';

  @override
  String get staffNavExceptions => 'Exceptions';

  @override
  String get staffNavReviews => 'Reviews';

  @override
  String get staffNavAccount => 'Account';

  @override
  String get staffProductIntake => 'PRODUCT INTAKE';

  @override
  String get staffScanToReceive => 'Scan to receive';

  @override
  String get staffReceiverHeroBody =>
      'Identify a product or start a new draft.';

  @override
  String get staffOpenScanner => 'Open scanner';

  @override
  String get staffPendingSync => 'Pending sync';

  @override
  String get staffYourOperations => 'Your operations';

  @override
  String get staffReceiveStock => 'Receive stock';

  @override
  String get staffApprovedVersions => 'Approved versions';

  @override
  String get staffCountByBin => 'Count by bin';

  @override
  String staffItemsAwaitingSync(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items awaiting sync',
      one: '1 item awaiting sync',
    );
    return '$_temp0';
  }

  @override
  String get staffReviewQueueHint =>
      'Review the protected queue before switching stores.';

  @override
  String get staffIdentifyProduct => 'Identify product';

  @override
  String get staffIdentifySubtitle => 'Scan a product or enter its barcode.';

  @override
  String get staffScanProductBarcode => 'Scan product barcode';

  @override
  String get staffCenterCodeHint => 'Center the code inside the frame';

  @override
  String get staffManualBarcode => 'Manual barcode';

  @override
  String get staffCameraFallbackTitle => 'Camera unavailable?';

  @override
  String get staffCameraFallbackBody => 'You can enter the barcode manually.';

  @override
  String get staffLookupResultTitle => 'Lookup result';

  @override
  String get staffBarcodeMatch => 'Barcode match';

  @override
  String get staffConfirmProductMatch =>
      'Confirm this is the product in front of you.';

  @override
  String get staffUseApprovedVersion => 'Use approved version';

  @override
  String get staffNewProductDraft => 'New product draft';

  @override
  String get staffOfflineQueue => 'Offline queue';

  @override
  String get staffWaitingToSync => 'Waiting to sync';

  @override
  String get staffSavedSecurelyHint =>
      'Your work is saved securely on this device.';

  @override
  String get staffProtectedQueueTitle => 'Protected queue';

  @override
  String get staffTrySyncNow => 'Try sync now';

  @override
  String get staffRecordObservation => 'Record an observation';

  @override
  String get staffCountBinSubtitle => 'Count what is physically in the bin.';

  @override
  String get staffUnitsCounted => 'Units counted';

  @override
  String get staffObservationNote => 'Observation note';

  @override
  String get staffObservationOnlyTitle => 'Observation only';

  @override
  String get staffObservationOnlyBody =>
      'Any adjustment needs an independent review.';

  @override
  String get staffSubmitObservation => 'Submit observation';

  @override
  String get staffFulfilment => 'FULFILMENT';

  @override
  String get staffReadyToPick => 'Ready to pick';

  @override
  String get staffPickerHeroBody =>
      'Claim a confirmed order from your store queue.';

  @override
  String get staffViewTasks => 'View tasks';

  @override
  String get staffAvailableTasks => 'Available tasks';

  @override
  String get staffActiveTask => 'Active task';

  @override
  String get staffContinueWorking => 'Continue working';

  @override
  String get staffPackBags => 'Pack bags';

  @override
  String get staffCurrentOrder => 'Current order';

  @override
  String get staffExceptionsTitle => 'Exceptions';

  @override
  String get staffShortageSafety => 'Shortage, safety';

  @override
  String get staffFilterAvailable => 'Available';

  @override
  String get staffFilterMyTasks => 'My tasks';

  @override
  String get staffFilterPacked => 'Packed';

  @override
  String get staffGoToBin => 'GO TO BIN';

  @override
  String get staffDeliveryWorkspace => 'DELIVERY WORKSPACE';

  @override
  String get staffNextDelivery => 'Your next delivery';

  @override
  String get staffRiderHeroBody =>
      'Accept assigned deliveries and complete proof.';

  @override
  String get staffViewDeliveries => 'View deliveries';

  @override
  String get staffAssignedCount => 'Assigned';

  @override
  String get staffInProgressCount => 'In progress';

  @override
  String get staffTodaysCollection => 'Today\'s collection';

  @override
  String get staffPhysicalCashLabel => 'PHYSICAL CASH';

  @override
  String get staffViewSettlement => 'View settlement';

  @override
  String get staffActiveAssignment => 'Active assignment';

  @override
  String get staffPhoneAssistedEyebrow => 'PHONE-ASSISTED ORDERING';

  @override
  String get staffTakeCallOrder => 'Take a call order';

  @override
  String get staffStartNewSession => 'Start new session';

  @override
  String get staffOrdersToday => 'Orders today';

  @override
  String get staffConsentFirst => 'Consent first';

  @override
  String get staffConsentFirstBody =>
      'Capture customer consent before placing an order.';

  @override
  String get staffExactNumbersOnly => 'Exact numbers only';

  @override
  String get staffExactNumbersBody =>
      'Searching by name or partial number is not available.';

  @override
  String get staffReadItBack => 'Read it back';

  @override
  String get staffStoreOpsEyebrow => 'STORE OPERATIONS';

  @override
  String get staffKeepOpsMoving => 'Keep operations moving';

  @override
  String get staffViewExceptions => 'View exceptions';

  @override
  String get staffPickExceptions => 'Pick exceptions';

  @override
  String get staffDeliveryFailures => 'Delivery failures';

  @override
  String get staffNeedsDecision => 'Needs a decision';

  @override
  String get staffIndependentDecisions => 'Independent decisions';

  @override
  String get staffIndependentDecisionsBody =>
      'You cannot review your own submitted request.';

  @override
  String get staffSafetyHoldTitle => 'Inventory safety hold';

  @override
  String get staffDispatchBlockedTitle => 'Dispatch blocked';

  @override
  String get staffDispatchBlockedBody =>
      'Affected picked units must be physically unpicked.';

  @override
  String get staffNoRepeatDeductionTitle => 'No repeated deduction';

  @override
  String get staffNoRepeatDeductionBody =>
      'A reattempt does not dispatch the same stock again.';

  @override
  String get staffPickTaskTitle => 'Pick';

  @override
  String get staffDeliveryTaskTitle => 'Delivery';

  @override
  String get staffResumePicking => 'Resume picking';

  @override
  String get staffDeliveryCashConfirmNote =>
      'After recording the cash, verify the customer\'s delivery code.';

  @override
  String get staffConsentedLabel => 'Consented';

  @override
  String get staffDecisionRequestsSubtitle => 'Adjustment requests';

  @override
  String get staffConnectionErrorTitle => 'Connection unavailable';

  @override
  String get staffChangedLabel => 'The package label changed';

  @override
  String get staffChooseReceiptOption => 'Tap to select';

  @override
  String staffLabelPhoto(int number) {
    return 'Label photo $number';
  }

  @override
  String get staffNoSupplierMatch =>
      'No supplier found. Check the name or ask the person who sets up suppliers.';

  @override
  String get staffPickAccepted => 'Pick recorded';

  @override
  String get staffNextPick => 'Next item to pick';

  @override
  String get staffReadyForRider => 'Packed and ready for rider assignment';

  @override
  String staffBagsLeft(int count) {
    return 'Bags left to scan: $count';
  }

  @override
  String get staffWaitingForReattempt =>
      'Waiting for the manager to review this delivery';

  @override
  String get staffReturnToReceiving => 'Bring the bags back to Receiving';

  @override
  String get staffDeliveryVerified => 'Delivery verified';

  @override
  String get staffOpenDelivery => 'Open delivery';

  @override
  String get staffAdminWeb => 'Platform work in Admin Web';

  @override
  String get staffAdminHandoff =>
      'Use Admin Web to manage stores, staff access and policies.';

  @override
  String get staffUpiPending =>
      'Payment is still pending. Check again after the customer pays.';

  @override
  String get staffRefreshExpiredQuote =>
      'The quote expired. Get a fresh quote and read it back to the customer.';

  @override
  String get staffScanPackage => 'Scan package';

  @override
  String get staffPackagePhotoHelp =>
      'Add clear photos of the packaging and printed label. Read the label with the available extraction service or enter details manually.';

  @override
  String get staffCheckProduct => 'Check product details';

  @override
  String get staffEnterStock => 'Enter stock quantity';

  @override
  String get staffSendToManager => 'Send to manager';

  @override
  String get staffLabelRead => 'Label scanned. Check the suggested details.';

  @override
  String get staffLabelReadUnavailable =>
      'The app could not read this label. Enter the details manually.';

  @override
  String get staffNeedsValue => 'Missing';

  @override
  String get staffMoreProductDetails => 'More product details';

  @override
  String get staffResolveProductConflicts =>
      'Some label values differ. Check the details against the package.';

  @override
  String get staffStockReviewHelp =>
      'Check the details against the package, then enter the stock quantity and send everything to the manager.';

  @override
  String get staffCheckedAgainstPackage =>
      'Receiver checked the details against the package before entering stock.';

  @override
  String get staffNeedPackagePhoto =>
      'Scan or upload a clear label photo first.';

  @override
  String get staffNeedProductBasics =>
      'Open Check product details and enter the product name and whether it is packaged food.';

  @override
  String get staffDraftStockInvalid =>
      'Check the supplier, storage bin, and purchase reference before sending.';

  @override
  String get staffFieldPhotoMismatch =>
      'Use a clear label or back-of-pack photo to confirm the product details.';

  @override
  String get staffDraftValuesInvalid =>
      'Check the product details. A pack size needs both an amount and a unit.';

  @override
  String get staffPurchaseDoesNotMatch =>
      'Check that the purchase reference matches the supplier and product.';

  @override
  String get receiverNavReceive => 'Receive';

  @override
  String get receiverReceiveProducts => 'Receive products';

  @override
  String get receiverReceiveHint =>
      'Scan incoming products and record each batch.';

  @override
  String get receiverStartDelivery => 'Start receiving';

  @override
  String get receiverContinueDelivery => 'Continue receiving';

  @override
  String get receiverFinishDelivery => 'Finish receiving';

  @override
  String get receiverReceiptsRecorded => 'Accepted receipts';

  @override
  String get receiverSavedWorkRemains =>
      'Saved registrations remain available in Activity.';

  @override
  String get receiverAddPhoto => 'Add photo';

  @override
  String get receiverCameraLabel => 'Camera — label photo (saved securely)';

  @override
  String get receiverGalleryOnline => 'Gallery — upload online';

  @override
  String get receiverSubmissionWarning =>
      'Confirm the printed product information and evidence before submitting. Submission is not approval or release for sale.';

  @override
  String get receiverInventory => 'Inventory';

  @override
  String get receiverInventoryHint => 'View batches and stock quantities';

  @override
  String get receiverMySubmissions => 'Product submissions';

  @override
  String get receiverSubmissionsHint => 'Resume work or check review results';

  @override
  String get receiverSync => 'Synchronization';

  @override
  String get receiverReceiptSuccess => 'Stock received';

  @override
  String get receiverBarcodeOptions => 'Barcode type / manual options';

  @override
  String get receiverManufacturerCode => 'Manufacturer barcode (GTIN)';

  @override
  String get receiverStoreCode => 'Store barcode';

  @override
  String get receiverFindProduct => 'Find a product manually';

  @override
  String get receiverMatchAndReceive => 'Product matches — receive stock';

  @override
  String get receiverRegisterProduct => 'Register product';

  @override
  String get receiverVerifyDetails => 'Verify printed details';

  @override
  String get receiverVerifyHint =>
      'Select each observed value and confirm it against the actual packaging.';

  @override
  String get receiverSubmitted => 'Submitted for approval';

  @override
  String get receiverSubmittedHint =>
      'The registration is submitted. If stock is received, it remains on hold until independent verification and release.';

  @override
  String get receiverReceiveOnHold => 'Receive stock on hold';

  @override
  String get receiverScanNext => 'Scan next product';

  @override
  String get receiverNoPendingUploads => 'No uploads waiting';

  @override
  String get receiverRecentUploads => 'Accepted uploads';

  @override
  String get receiverNeedsAttention => 'Needs attention';

  @override
  String get receiverUnfinished => 'Unfinished';

  @override
  String get receiverNeedsChanges => 'Needs changes';

  @override
  String get receiverReadyToSubmit => 'Ready for submission';

  @override
  String get receiverApproved => 'Approved';

  @override
  String get receiverRejected => 'Rejected';

  @override
  String get receiverClosedDraft => 'Closed registration';

  @override
  String get receiverInventoryLimited =>
      'Showing up to 200 matching batches. Refine your search to find a specific product or location.';

  @override
  String get receiverAvailable => 'Available';

  @override
  String get receiverOnHold => 'On hold';

  @override
  String get receiverExpiry => 'Expiry';

  @override
  String get receiverSynced => 'Synced';

  @override
  String get receiverConfirmBeforeReview =>
      'Confirm the product name and whether it is packaged food, and resolve any conflicting label values before continuing.';

  @override
  String get receiverMrpRupees => 'Printed MRP per pack (₹)';

  @override
  String get receiverSelectBatch => 'Find product or batch';

  @override
  String get receiverAdvanced => 'Advanced options';

  @override
  String get receiverUnknownLocation => 'Location unavailable';

  @override
  String get receiverDamageHint =>
      'Choose the affected batch and bin, enter the quantity and attach a photo.';

  @override
  String get receiverRetryDamage => 'Retry same damage report';

  @override
  String get receiverRetryDamageHint =>
      'The report is saved securely before submission. Retry the same report if the response is interrupted; do not create a duplicate.';

  @override
  String get receiverDamageRecorded => 'Damage report recorded';

  @override
  String get receiverDamageRecordedHint =>
      'The server accepted the report. Follow the stock safety and review instructions.';

  @override
  String get receiverStartCount => 'Start stock count';

  @override
  String get receiverResumeCount => 'View or resume last count';

  @override
  String get receiverPhysical => 'Physical';

  @override
  String get receiverSellable => 'Sellable';

  @override
  String get receiverReserved => 'Reserved';

  @override
  String get receiverPicked => 'Picked';

  @override
  String get receiverOriginalBin => 'Original receiving bin';

  @override
  String get receiverViewBins => 'View current bins';

  @override
  String get receiverSearchInventory => 'Search product, batch or bin';

  @override
  String get receiverAllBatches => 'All results';

  @override
  String get receiverHeldBatches => 'On hold';

  @override
  String get receiverExpiryBatches => 'With expiry date';

  @override
  String get receiverBack => 'Back';

  @override
  String get receiverContinue => 'Continue';

  @override
  String get receiverStepPhotos => 'Photos';

  @override
  String get receiverStepDetails => 'Details';

  @override
  String get receiverStepVerify => 'Verify';

  @override
  String get receiverStepSubmit => 'Submit';

  @override
  String get receiverSessionRestored => 'Continue the saved delivery';

  @override
  String get receiverCountQuantityRequired =>
      'Enter the physical quantity counted before submitting.';

  @override
  String get receiverCountNeedsReview =>
      'This saved count needs attention. Review the last count before starting another.';

  @override
  String get receiverBatchStatus => 'Batch status';

  @override
  String get receiverHeld => 'Safety hold';

  @override
  String get receiverLive => 'Released batch';

  @override
  String get receiverExpired => 'Expired';

  @override
  String get receiverPending => 'Awaiting verification';

  @override
  String get receiverRejectedLot => 'Rejected';

  @override
  String get receiverNewPhoto => 'Take a photo';

  @override
  String get receiverSyncCaution =>
      'Only saved drafts and evidence are retried automatically. Stock receipts and damage reports require confirmation.';

  @override
  String get receiverGalleryPhoto => 'Choose a photo';

  @override
  String get receiverReturnConfirm => 'Confirm physical return';

  @override
  String get receiverReviewedCount => 'Reviewed';

  @override
  String get receiverDiscardRejected => 'Clear rejected report';

  @override
  String get receiverDiscardRejectedHint =>
      'Clear this saved report only after checking the rejected result. This does not change any server inventory.';

  @override
  String get receiver3Review => 'Review product information';

  @override
  String get receiver3ReviewHint =>
      'Check each value against its packaging photo. Edit anything incorrect before confirming.';

  @override
  String get receiver3Food => 'Packaged food';

  @override
  String get receiver3NonFood => 'Non-food product';

  @override
  String get receiver3Classify => 'Choose the product type';

  @override
  String get receiver3FoodHint => 'Ingredients, nutrition and allergens';

  @override
  String get receiver3NonFoodHint =>
      'Personal care, cleaning and household products';

  @override
  String get receiver3SelectReviewed => 'Select all reviewable values';

  @override
  String get receiver3Attest =>
      'I checked the selected values against their indicated packaging photos.';

  @override
  String get receiver3ConfirmSelected => 'Confirm selected fields';

  @override
  String get receiver3Conflict => 'Conflicting values — choose the correct one';

  @override
  String get receiver3PickEvidence => 'Choose the photo that proves this value';

  @override
  String get receiver3EvidenceMissing =>
      'Add the appropriate packaging or batch photo before confirming.';

  @override
  String get receiver3Verified => 'Verified';

  @override
  String get receiver3Unverified => 'Needs verification';

  @override
  String get receiver3AuditReason => 'Verified against product packaging';

  @override
  String get receiver3ReviewReason =>
      'Receiver reviewed and confirmed the product label.';

  @override
  String get receiver3ReviewRequired =>
      'Review these fields before continuing:';

  @override
  String get receiver3Photos => 'Packaging photos';

  @override
  String get receiver3Front => 'Front packaging';

  @override
  String get receiver3Back => 'Back / product label';

  @override
  String get receiver3LotPhoto => 'Batch, dates and stamped MRP';

  @override
  String get receiver3OtherPhoto => 'Other label photo';

  @override
  String get receiver3PhotoAttached => 'Attached — not yet extracted';

  @override
  String get receiver3PhotoSuccess => 'Extraction completed';

  @override
  String get receiver3PhotoEmpty =>
      'No readable fields — use a clearer photo or enter manually.';

  @override
  String get receiver3PhotoTimeout => 'Extraction timed out — retry';

  @override
  String get receiver3PhotoDisabled => 'OCR service is not configured';

  @override
  String get receiver3PhotoFailed =>
      'Extraction failed — retry or check server logs';

  @override
  String get receiver3ExtractAll => 'Read all pending / failed photos';

  @override
  String get receiver3Processing => 'Reading label…';

  @override
  String get receiver3PhotoRetention =>
      'Attached evidence is retained for audit. Add a clearer photo to correct it.';

  @override
  String get receiver3Required => 'Required';

  @override
  String get receiver3Optional => 'Additional details';

  @override
  String get receiver3SupplierNeeded => 'Supplier not listed?';

  @override
  String get receiver3SupplierHandoff =>
      'Prepare supplier registration request';

  @override
  String get receiver3SupplierNote =>
      'New suppliers must be registered and approved by a Manager before stock can be received. This prepares a request to share with your Manager; it does not create a supplier record.';

  @override
  String get receiver3SupplierName => 'Supplier company name';

  @override
  String get receiver3SupplierPhone => 'Contact number';

  @override
  String get receiver3SupplierGst => 'GSTIN (if applicable)';

  @override
  String get receiver3SupplierAddress => 'Business address';

  @override
  String get receiver3SupplierCopy => 'Copy request for Manager';

  @override
  String get receiver3SupplierCopied =>
      'Request copied. Send it to your Manager with the supporting invoice.';

  @override
  String get receiver3Quantity => 'Received units';

  @override
  String get receiver3DamagePackaging => 'Packaging damaged';

  @override
  String get receiver3DamageLeak => 'Leakage';

  @override
  String get receiver3DamageExpired => 'Expired';

  @override
  String get receiver3DamageBroken => 'Broken product';

  @override
  String get receiver3DamageSeal => 'Seal broken';

  @override
  String get receiver3Other => 'Other';

  @override
  String get receiver3PrintedDate => 'Printed date (as shown on packaging)';

  @override
  String get receiver3Category => 'Category';

  @override
  String get receiver3Tax => 'Tax classification';

  @override
  String get receiver3Change => 'Change';

  @override
  String get receiver3PickSupplier => 'Choose supplier';

  @override
  String get receiver3Set => 'Assigned — tap to view or change';

  @override
  String get receiver3Source => 'Source';

  @override
  String get receiver3NoValue => 'Not captured';

  @override
  String get receiver3ContinueReview => 'Continue to submission';

  @override
  String get receiver3Submit => 'Send for manager approval';

  @override
  String get receiver3FinishReview =>
      'Confirm the required fields and resolve conflicts first.';

  @override
  String get receiver3Correction => 'Correct value';

  @override
  String get receiver3CorrectionReason =>
      'Reason for correction or conflict resolution';

  @override
  String get receiver3Manual => 'Enter or edit missing values';

  @override
  String get receiver3EvidenceType => 'Photo type';

  @override
  String get receiver3SelectBin => 'Select a storage bin';

  @override
  String get receiver3DamageReason => 'Select damage reason';

  @override
  String get receiver3FoodOnly => 'Food-specific declarations';

  @override
  String get receiver3NotApplicable => 'Not applicable';

  @override
  String get receiver3MissingEvidence => 'No matching evidence';

  @override
  String get receiver3ImageSource => 'Choose camera or gallery';

  @override
  String get receiver3PendingUpload =>
      'Photo queued for secure upload. Retry from Sync if offline.';

  @override
  String get receiver3ChooseUnit => 'Choose quantity unit';

  @override
  String get receiver3ManualConflict =>
      'A correction creates a new observation. Select it in the conflict section and record the reason.';

  @override
  String get receiver3ViewPhoto => 'View evidence photo';

  @override
  String get receiver3PackMrp => 'Lot-stamped MRP (₹)';

  @override
  String get receiverDeleteEntry => 'Delete entry';

  @override
  String receiverDeleteEntryConfirm(String product) {
    return 'Remove $product from your active submissions? Its audit history and photos will be retained. Entries with received stock or Manager decisions cannot be deleted.';
  }

  @override
  String get receiverEntryDeleted => 'Entry removed.';

  @override
  String get receiverDeleteSyncFirst =>
      'Sync pending photos before deleting an entry.';

  @override
  String get receiverDeleteManagerDecision =>
      'This product already has a Manager decision or listing. Ask your Manager to handle changes.';

  @override
  String get receiverDeleteStockReceived =>
      'Stock has already been received for this product. Ask your Manager to resolve it through inventory.';

  @override
  String get staffDeleteBag => 'Delete bag';

  @override
  String get staffDeleteBagConfirm =>
      'Remove this unsealed bag? Take any products out of it. They will remain picked and can be packed into another bag. The old label cannot be reused.';

  @override
  String get staffKeepBag => 'Keep bag';

  @override
  String get staffOrderProgress => 'Order progress';

  @override
  String get staffAwaitManager => 'Waiting for manager review';

  @override
  String get staffSealAllBags =>
      'Seal every active bag before completing packing.';

  @override
  String get staffBagContentsIncomplete =>
      'Pack all collected products before completing packing.';

  @override
  String get staffDeliveryDelayTitle => 'Delivery window unavailable';

  @override
  String get staffDeliveryDelayBody =>
      'Awaiting Manager resolution. Your Manager can reschedule or cancel this order. Refresh after the decision.';

  @override
  String get staffReturnCancellation => 'Cancellation requested';

  @override
  String get staffReturnCancellationBody =>
      'Return the listed products before the Manager finalizes cancellation.';

  @override
  String get staffReturnAwaitManager =>
      'Awaiting Manager review. Refresh to see the latest status.';

  @override
  String get staffReturnReasonSafety => 'Stock safety return';

  @override
  String get staffReturnReasonCancel => 'Order cancellation';

  @override
  String get staffReturnQuantity => 'Quantity to return';

  @override
  String get staffReturnShelf => 'Original inventory location';

  @override
  String get staffReturnBatch => 'Batch';

  @override
  String get staffReturnVerifyBag => '1. Verify bag labels';

  @override
  String get staffReturnNoBag => 'No bag label is required for this return.';

  @override
  String get staffReturnScanBag => 'Scan bag label';

  @override
  String get staffReturnWrongBag =>
      'This label does not belong to the required bags.';

  @override
  String get staffReturnAllBags => 'All required bag labels verified';

  @override
  String get staffReturnInspect => '2. Inspect the product';

  @override
  String get staffReturnIntact => 'Intact and undamaged';

  @override
  String get staffReturnDamaged => 'Damaged or unsafe';

  @override
  String get staffReturnIntactNote =>
      'Return to the indicated shelf only if eligible. The server checks eligibility again.';

  @override
  String get staffReturnDamagedNote =>
      'Keep damaged or unsafe items separate from sellable stock at the indicated inventory location. The system records blocked stock.';

  @override
  String get staffReturnPhysical => '3. Confirm physical return';

  @override
  String get staffReturnPhysicalCheck =>
      'I verified the product, batch and quantity and physically returned the items as instructed.';

  @override
  String get staffReturnSubmit => 'Confirm return';

  @override
  String get staffReturnBagMismatch =>
      'Bag verification failed. Refresh the return task and scan the required labels again.';

  @override
  String get staffReturnStockMismatch =>
      'Stock details changed. Refresh the return task before trying again.';

  @override
  String get receiverVerifyTitle => 'Check product details';

  @override
  String get receiverVerifyIntro =>
      'Review required issues first. Compare the suggested value with the actual packaging.';

  @override
  String get receiverVerifyProgress => 'Verification progress';

  @override
  String get receiverVerifyRequiredRemaining => 'required fields to resolve';

  @override
  String get receiverVerifyOptionalRemaining => 'additional fields to check';

  @override
  String get receiverVerifyPriority => 'Start with the required checks';

  @override
  String get receiverVerifyPriorityHint =>
      'Resolve conflicting values and missing required details. You can review additional fields before submitting.';

  @override
  String get receiverVerifyRequired => 'Required check';

  @override
  String get receiverVerifyAdditional => 'Additional check';

  @override
  String get receiverVerifyChooseField => 'Choose a field to review';

  @override
  String get receiverVerifyChooseValue =>
      'Choose the value printed on the package.';

  @override
  String get receiverVerifyCompareHint =>
      'Compare this value with the evidence photo.';

  @override
  String get receiverVerifyEnteredValue => 'Recorded value';

  @override
  String get receiverVerifyEditValue => 'Edit value';

  @override
  String get receiverVerifyProof => 'Packaging evidence';

  @override
  String get receiverVerifyConfirmHint =>
      'Confirm only after checking this value against the packaging photo.';

  @override
  String get receiverVerifyConfirmMatch => 'Confirm packaging match';

  @override
  String get receiverVerifyConflictReason =>
      'Receiver selected the matching value after comparing conflicting observations against packaging evidence.';

  @override
  String get receiverVerifyBatchTitle => 'Review other values on this photo';

  @override
  String get receiverVerifyBatchHint =>
      'Check every value listed below against this same photo. Edit any incorrect value before confirming the group.';

  @override
  String get receiverVerifyConfirmBatch => 'Confirm all listed values match';

  @override
  String get receiverVerifyFields => 'fields';

  @override
  String get receiverVerifyNextField => 'Next field';

  @override
  String get receiverVerifyCompleted => 'Verified fields';

  @override
  String get receiverVerifyReady => 'Required checks complete';

  @override
  String get receiverVerifyReadyHint =>
      'You can continue to submission. Manager approval is still required.';

  @override
  String get receiverVerifyMissingHint =>
      'Enter the value as printed on the product. Then verify it against evidence.';

  @override
  String get receiverVerifyPurchaseHint =>
      'Check the purchase reference and supplier against the receiving session.';

  @override
  String get receiverVerifyClassificationHint =>
      'Select a valid registered classification using Edit value.';

  @override
  String get receiverVerifyPhotoUnavailable =>
      'Photo unavailable. Retry or open the original photo.';

  @override
  String get receiverVerifyPhotoZoom => 'Open / zoom photo';

  @override
  String get receiverVerifyPhotoRetry => 'Retry photo';

  @override
  String get receiverVerifyDeclarationHint =>
      'Choose what the package actually declares. Do not guess missing information.';

  @override
  String get receiverVerifyNutrient => 'Nutrient name';

  @override
  String get receiverVerifyNutrientValue => 'Amount printed';

  @override
  String get receiverVerifyRda => '% RDA (optional)';

  @override
  String get receiverVerifyAddNutrient => 'Add nutrient';

  @override
  String get receiverVerifyRemoveNutrient => 'Remove nutrient';

  @override
  String get receiverVerifyListHint =>
      'Enter one item per line. You can paste the printed list.';

  @override
  String get supplierNew => 'Register new supplier';

  @override
  String get supplierHint =>
      'Enter the supplier information and attach the actual supporting invoice. Your Manager will review this request.';

  @override
  String get supplierInvoice => 'Supporting invoice photo (required)';

  @override
  String get supplierAttached => 'Photo selected';

  @override
  String get supplierCamera => 'Camera';

  @override
  String get supplierGallery => 'Gallery';

  @override
  String get supplierPhotoError =>
      'Unable to use this photo. Select a JPEG or PNG up to 8 MiB.';

  @override
  String get supplierSubmit => 'Submit for approval';

  @override
  String get supplierSending => 'Submitting…';

  @override
  String get supplierSent => 'Supplier request submitted to your Manager.';

  @override
  String get supplierHistory => 'My supplier requests';

  @override
  String get supplierRequests => 'Supplier requests';

  @override
  String get supplierPending => 'Pending';

  @override
  String get supplierApproved => 'Approved';

  @override
  String get supplierRejected => 'Rejected';

  @override
  String get supplierReview => 'Review supplier';

  @override
  String get supplierApprove => 'Approve supplier';

  @override
  String get supplierReject => 'Reject supplier';

  @override
  String get supplierReason => 'Review reason';

  @override
  String get supplierReviewHint =>
      'Check the supplier details and supporting invoice before approving.';

  @override
  String get supplierNoRequests => 'No requests in this category.';

  @override
  String get supplierRefresh => 'Refresh requests';

  @override
  String get supplierNext => 'Next page';

  @override
  String get supplierBack => 'Previous page';

  @override
  String get supplierInvoiceOpen => 'View supporting invoice';

  @override
  String get supplierInvoiceFailed => 'Invoice photo could not be loaded.';

  @override
  String get supplierDecisionSaved => 'Supplier decision saved.';

  @override
  String get supplierDuplicate =>
      'This supplier already exists or a request is pending. Search the supplier list or check request history.';

  @override
  String get staffPickPhysicalCheck =>
      'Check the physical product and batch at the assigned bin. Confirm only the quantity you actually picked. If anything is missing, damaged or different, use Report short pick.';

  @override
  String get staffPickConfirmQuantity => 'Confirm picked quantity';

  @override
  String get receiverReturnsSection => 'Returns';

  @override
  String get receiverFailedDeliveryReturns => 'Failed delivery returns';

  @override
  String get receiverFailedDeliveryReturnsHint => 'Receive undelivered bags';

  @override
  String get receiverCustomerProductReturns => 'Customer product returns';

  @override
  String get receiverCustomerProductReturnsHint =>
      'Receive products after delivery';

  @override
  String get receiverGridDamageHint => 'Report damaged stock';

  @override
  String get receiverGridSubmissionsHint => 'Resume or review submissions';

  @override
  String get receiverProductType => 'Product type';

  @override
  String get receiverStandardProduct => 'Standard product';

  @override
  String get receiverManufacturerPack => 'Manufacturer pack';

  @override
  String get receiverPackInstructions =>
      'Use the barcode and MRP on the sealed outer pack. Count each pack as one unit.';

  @override
  String get receiverPackHint =>
      'Choose Manufacturer pack for a sealed multipack sold as one product.';

  @override
  String get expiredStock => 'Expired Stock';

  @override
  String get expiredHint => 'Review expired batches and request disposal';

  @override
  String get expiredEmpty =>
      'No expired stock is waiting for a disposal request.';

  @override
  String get expiredRequest => 'Request disposal';

  @override
  String get expiredSubmit => 'Submit for approval';

  @override
  String get expiredSent =>
      'Sent for approval. Keep the stock separate until approved.';

  @override
  String get expiredChanged =>
      'Stock or request status changed. Refresh the list before continuing.';

  @override
  String get expiredPhoto => 'Photograph the batch and expiry label.';

  @override
  String get expiredBatch => 'Batch';

  @override
  String get expiredBin => 'Bin';

  @override
  String get expiredDate => 'Expired';

  @override
  String get expiredCount => 'Confirm the physical count';

  @override
  String get expiredInvalid =>
      'Enter a positive quantity up to the blocked amount.';

  @override
  String get expiredPhotoError =>
      'Use a clear JPEG or PNG photo and try again.';

  @override
  String get expiredRefresh => 'Refresh expired stock';

  @override
  String get packReview => 'Review pack';

  @override
  String get packDismantle => 'Dismantle and recover';

  @override
  String get packWhole => 'Dispose entire pack';

  @override
  String get packHint =>
      'Select intact items for inspection. Unchecked items will be discarded after approval. Keep recovered units separate until verified.';

  @override
  String get packWholeHint => 'All contents will be discarded after approval.';

  @override
  String get packRecover => 'Keep for inspection';

  @override
  String get packDiscard => 'Discard';

  @override
  String get packChoose => 'Select an item or choose whole pack disposal.';
}
