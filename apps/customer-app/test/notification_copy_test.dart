import 'package:flutter_test/flutter_test.dart';
import 'package:white_cloud_customer/features/notifications/notification_inbox_page.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

void main() {
  test('Support notices link to cases, including returns and refunds', () {
    for (final event in [
      'SUPPORT_REPLY',
      'SUPPORT_RETURN_APPROVED',
      'SUPPORT_REFUND_APPROVED',
    ]) {
      expect(
        notificationLocation({'event_type': event, 'resource_id': 'case1'}),
        '/account/support/case1',
      );
    }
    expect(
      notificationLocation({'event_type': 'SUPPORT_CASE_UPDATED'}),
      '/account/support',
    );
    expect(
      notificationLocation({
        'event_type': 'ORDER_CONFIRMED',
        'resource_id': 'order1',
      }),
      '/orders/order1',
    );
  });
  test(
    'Localized status labels distinguish replies, review and resolution',
    () async {
      for (final locale in AppLocalizations.supportedLocales) {
        final strings = await AppLocalizations.delegate.load(locale);
        final labels = {
          for (final code in [
            'SUPPORT_REPLY',
            'SUPPORT_REVIEW',
            'SUPPORT_REPLY_NEEDED',
            'SUPPORT_RESOLVED',
          ])
            strings.noticeLabel(code),
        };
        expect(labels, hasLength(4), reason: locale.toString());
      }
    },
  );
}
