import 'package:flutter/widgets.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/l10n/l10n.dart';

/// Bridges the pure-domain [Failure] hierarchy to localized, user-facing text.
///
/// The domain layer stays free of Flutter/l10n (its `Failure.message` is only
/// for logging). The presentation layer calls [localizedMessage] to render an
/// appropriate, translated message. The `switch` is exhaustive because
/// [Failure] is `sealed` â€” add a new failure type and the compiler forces you
/// to localize it here.
extension FailureL10n on Failure {
  String localizedMessage(BuildContext context) {
    final l10n = context.l10n;
    return switch (this) {
      NetworkFailure() => l10n.errorNetwork,
      ServerFailure(code: 'DELIVERY_UPI_PAYMENT_PENDING') =>
        l10n.staffUpiPending,
      ServerFailure(code: 'SUPPLIER_ALREADY_REGISTERED') ||
      ServerFailure(
        code: 'SUPPLIER_REQUEST_ALREADY_PENDING',
      ) => l10n.supplierDuplicate,
      ServerFailure(code: 'SUPPLIER_INVOICE_REQUIRED') => l10n.supplierInvoice,
      ServerFailure(code: 'QUOTE_EXPIRED') => l10n.staffRefreshExpiredQuote,
      ServerFailure(code: 'WITHDRAWAL_MANAGER_DECISION') =>
        l10n.receiverDeleteManagerDecision,
      ServerFailure(code: 'WITHDRAWAL_STOCK_RECEIVED') =>
        l10n.receiverDeleteStockReceived,
      ServerFailure(code: 'UNPICK_BAG_SCAN_MISMATCH') =>
        l10n.staffReturnBagMismatch,
      ServerFailure(code: 'UNPICK_SCAN_MISMATCH') =>
        l10n.staffReturnStockMismatch,
      ServerFailure(code: 'PICK_LINES_UNRESOLVED') => l10n.staffAwaitManager,
      ServerFailure(code: 'ORDER_BAGS_NOT_SEALED') => l10n.staffSealAllBags,
      ServerFailure(code: 'BAG_CONTENTS_INCOMPLETE') =>
        l10n.staffBagContentsIncomplete,
      ServerFailure(statusCode: 403) => l10n.staffForbidden,
      ServerFailure(statusCode: 409) => l10n.staffConflictMessage,
      ServerFailure(statusCode: 422) => l10n.staffInvalidInput,
      ServerFailure() => l10n.errorServer,
      DataFailure() => l10n.errorData,
      CacheFailure() => l10n.errorCache,
      UnknownFailure() => l10n.errorUnknown,
    };
  }
}
