import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/theme/app_theme.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/customer_design.dart';

import 'package:white_cloud_customer/features/shopping/domain/shop_models.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_providers.dart';
import 'package:white_cloud_customer/features/shopping/presentation/shop_widgets.dart';
import 'package:white_cloud_customer/l10n/l10n.dart';

class AddressSelectionPage extends ConsumerStatefulWidget {
  const AddressSelectionPage({super.key});

  @override
  ConsumerState<AddressSelectionPage> createState() =>
      _AddressSelectionPageState();
}

class _AddressSelectionPageState extends ConsumerState<AddressSelectionPage> {
  final _postal = TextEditingController();
  final _form = GlobalKey<FormState>();
  Service? _availability;
  Object? _error;
  bool _busy = false;

  @override
  void dispose() {
    _postal.dispose();
    super.dispose();
  }

  Future<void> _check(Address? address) async {
    if (_busy ||
        (address == null && !(_form.currentState?.validate() ?? false))) {
      return;
    }
    final postalCode = address?.fields.postalCode ?? _postal.text;
    setState(() {
      _busy = true;
      _availability = null;
      _error = null;
    });
    final (availability, error) = address == null
        ? await _checkPostal(postalCode)
        : await checkSavedDeliveryAddress(
            ref,
            address,
            isCurrent: () => mounted,
          );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _availability = availability;
      _error = error;
    });
    if (availability == null || error != null || !availability.serviceable) {
      return;
    }
    if (address == null) {
      ref.read(deliveryContextProvider.notifier).select((
        address: null,
        postalCode: postalCode,
        service: availability,
      ));
      ref.invalidate(cartProvider);
    } else {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
    }
  }

  Future<(Service?, Object?)> _checkPostal(String postalCode) async {
    final result = await ref.read(shopProvider).service(postalCode);
    return (result.valueOrNull, result.failureOrNull);
  }

  Future<void> _manage(Address address, {required bool archive}) async {
    if (_busy) return;
    if (archive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.archiveAddress),
          content: Text(context.l10n.archivePrompt),
          actions: [
            TextButton(
              onPressed: () => context.pop(false),
              child: Text(context.l10n.shopCancel),
            ),
            FilledButton(
              onPressed: () => context.pop(true),
              child: Text(context.l10n.shopArchive),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final shop = ref.read(shopProvider);
    final keys = ref.read(commandKeysProvider);
    final saved = await keys.run(
      ('address-manage', archive, address.id, address.revision),
      (key) => archive
          ? shop.archive(address, key)
          : shop.defaultAddress(address, key),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = saved.failureOrNull;
    });
    if (saved.isOk) {
      ref.read(deliveryContextProvider.notifier).clear();
    }
    ref.invalidate(addressesProvider);
    ref.invalidate(cartProvider);
    ref.invalidate(resolvedDeliveryProvider);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final signedIn = ref.watch(customerIdProvider) != null;
    final available = _availability;
    final serviceable = available?.serviceable == true;
    return ShopPage(
      title: strings.redesignDeliveryLocation,
      child: CustomerActionLayout(
        raised: false,
        body: [
          CloudBanner(
            CloudArt.scooter,
            Text(
              strings.redesignWhereDelivery,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: CustomerColors.ink),
            ),
          ),
          const SizedBox(height: 16),
          Text(strings.redesignPinHelp),
          const SizedBox(height: 14),
          Text(
            strings.postalCode,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          Form(
            key: _form,
            child: TextFormField(
              controller: _postal,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 6,
              onChanged: (_) {
                if (available != null || _error != null) {
                  setState(() {
                    _availability = null;
                    _error = null;
                  });
                }
              },
              onFieldSubmitted: (_) => _check(null),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.location_on_outlined),
                hintText: strings.cloudPin,
                counterText: '',
              ),
              validator: (value) =>
                  validPostal(value ?? '') ? null : strings.postalInvalid,
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                failureText(context, _error),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (available != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: serviceable && available.isOpen && available.hasCapacity
                  ? CustomerNote(
                      icon: Icons.check_circle,
                      title: strings.redesignServiceable,
                      body: strings.redesignAddressHelp,
                      mint: true,
                    )
                  : DeliverySummary(available),
            ),
          const SizedBox(height: BrandMetrics.spacingLg),
          if (signedIn) ...[
            Text(
              strings.savedAddresses,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: BrandMetrics.spacingSm),
            OutlinedButton.icon(
              icon: const Icon(Icons.add_circle_outline),
              label: Text(strings.addAddress),
              onPressed: _busy ? null : () => context.push('/addresses/new'),
            ),
            ShopAsync(
              ref.watch(addressesProvider),
              retry: () => ref.invalidate(addressesProvider),
              builder: (addresses) => addresses.isEmpty
                  ? CloudEmpty(CloudArt.house, strings.addressEmpty)
                  : Column(
                      children: [
                        for (final address in addresses)
                          Card(
                            child: ListTile(
                              leading: const Icon(Icons.location_on_outlined),
                              title: Wrap(
                                spacing: BrandMetrics.spacingSm,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(address.fields.label),
                                  if (address.isDefault)
                                    StatusPill(strings.defaultAddress),
                                ],
                              ),
                              subtitle: Text(
                                '${address.fields.building}, ${address.fields.locality}, '
                                '${address.fields.postalCode}',
                              ),
                              onTap: _busy ? null : () => _check(address),
                              trailing: PopupMenuButton<String>(
                                enabled: !_busy,
                                onSelected: (action) async {
                                  switch (action) {
                                    case 'edit':
                                      await context.push(
                                        '/addresses/${address.id}',
                                      );
                                    case 'default':
                                      await _manage(address, archive: false);
                                    case 'archive':
                                      await _manage(address, archive: true);
                                  }
                                },
                                itemBuilder: (context) => [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text(strings.editAddress),
                                  ),
                                  if (!address.isDefault)
                                    PopupMenuItem(
                                      value: 'default',
                                      child: Text(strings.setDefault),
                                    ),
                                  PopupMenuItem(
                                    value: 'archive',
                                    child: Text(strings.archiveAddress),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ],
        footer: [
          CustomerPrimaryButton(
            label: serviceable
                ? (!signedIn
                      ? strings.shopBrowse
                      : strings.redesignAddDeliveryAddress)
                : strings.checkArea,
            onPressed: _busy
                ? null
                : serviceable
                ? () => !signedIn
                      ? context.go('/')
                      : context.push('/addresses/new')
                : () => _check(null),
          ),
          if (serviceable)
            TextButton(
              onPressed: () =>
                  !signedIn ? context.push('/addresses/new') : context.go('/'),
              child: Text(
                !signedIn
                    ? strings.redesignAddDeliveryAddress
                    : strings.shopBrowse,
              ),
            ),
          if (!serviceable &&
              ref.watch(resolvedDeliveryProvider).asData?.value != null)
            TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      ref.read(deliveryContextProvider.notifier).clear();
                      ref
                          .read(browseAllStoresProvider.notifier)
                          .setEnabled(value: true);
                      context.go('/');
                    },
              child: Text(strings.redesignBrowseAllStores),
            ),
        ],
      ),
    );
  }
}

Future<(Service?, Object?)> checkSavedDeliveryAddress(
  WidgetRef ref,
  Address address, {
  required bool Function() isCurrent,
}) async {
  final shop = ref.read(shopProvider);
  final keys = ref.read(commandKeysProvider);
  final customer = ref.read(customerIdProvider);
  final estimate = await shop.estimate(address.id);
  final service = estimate.valueOrNull;
  if (!isCurrent() ||
      ref.read(customerIdProvider) != customer ||
      service?.serviceable != true) {
    return (service, estimate.failureOrNull);
  }
  final response = await shop.cart();
  if (!isCurrent() || ref.read(customerIdProvider) != customer) {
    return (null, null);
  }
  if (response.failureOrNull case final error?) return (service, error);
  final cart = response.valueOrNull;
  if (cart != null && cart.addressId != address.id) {
    final saved = await keys.run((
      'address',
      cart.id,
      cart.revision,
      address.id,
    ), (key) => shop.changeAddress(cart, address.id, key));
    if (!isCurrent() || ref.read(customerIdProvider) != customer) {
      return (null, null);
    }
    if (saved.failureOrNull case final error?) return (service, error);
  }
  ref.read(deliveryContextProvider.notifier).select((
    address: address,
    postalCode: address.fields.postalCode,
    service: service!,
  ));
  ref.invalidate(cartProvider);
  return (service, null);
}

bool validPostal(String value) => RegExp(r'^[1-9][0-9]{5}$').hasMatch(value);

class DeliverySummary extends StatelessWidget {
  const DeliverySummary(this.service, {super.key});
  final Service service;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final status = !service.serviceable
        ? strings.areaUnsupported
        : !service.isOpen
        ? strings.storeClosed
        : !service.hasCapacity
        ? strings.capacityUnavailable
        : strings.areaSupported;
    final fee = service.feePaise;
    final window = service.window;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(BrandMetrics.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusPill(
              status,
              warning:
                  !service.serviceable ||
                  !service.isOpen ||
                  !service.hasCapacity,
            ),
            if (fee != null) AmountRow(strings.feeEstimate, fee),
            if (window != null)
              Text('${strings.deliveryWindow} · ${windowLabel(context, window)}'),
          ],
        ),
      ),
    );
  }
}

final _addressProvider = FutureProvider.autoDispose.family<Address, String>((
  ref,
  id,
) async {
  ref.watch(customerIdProvider);
  return requireResult(await ref.watch(shopProvider).address(id));
});

class AddressEditorPage extends ConsumerWidget {
  const AddressEditorPage({this.id, super.key});
  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addressId = id;
    final strings = context.l10n;
    return ShopPage(
      title: addressId == null ? strings.addAddress : strings.editAddress,
      child: addressId == null
          ? const _AddressForm()
          : ShopAsync(
              ref.watch(_addressProvider(addressId)),
              retry: () => ref.invalidate(_addressProvider(addressId)),
              builder: (value) =>
                  _AddressForm(key: ValueKey(value.revision), address: value),
            ),
    );
  }
}

class _AddressForm extends ConsumerStatefulWidget {
  const _AddressForm({this.address, super.key});
  final Address? address;

  @override
  ConsumerState<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends ConsumerState<_AddressForm> {
  final _form = GlobalKey<FormState>();
  int _openSection = 0;
  final _anchor = GlobalKey();
  late final List<TextEditingController> _fields;

  bool _busy = false;
  bool _default = false;
  Object? _failure;

  @override
  void initState() {
    super.initState();
    final address = widget.address?.fields;
    _fields = [
      for (final value in [
        address?.label,
        address?.recipient,
        address?.phone,
        address?.building,
        address?.street,
        address?.locality,
        address?.city,
        address?.state,
        address?.postalCode,
        address?.landmark,
        address?.instructions,
      ])
        TextEditingController(text: value),
    ];
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!(_form.currentState?.validate() ?? false)) {
      final missingAddress =
          [8, 3, 4, 5, 6, 7].any((i) => _fields[i].text.trim().isEmpty) ||
          !validPostal(_fields[8].text.trim());
      setState(() => _openSection = missingAddress ? 0 : 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _anchor.currentContext;
        if (mounted && target != null) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 250),
          );
        }
      });
      return;
    }
    final values = _fields.map((field) => field.text.trim()).toList();
    final editing = widget.address;
    final phone = values[2];
    final fields = (
      label: values[0],
      recipient: values[1],
      phone: phone.startsWith('+') ? phone : '+91$phone',
      building: values[3],
      street: values[4],
      locality: values[5],
      city: values[6],
      state: values[7],
      postalCode: values[8],
      landmark: values[9].isEmpty ? null : values[9],
      instructions: values[10].isEmpty ? null : values[10],
      latitude: editing?.fields.latitude,
      longitude: editing?.fields.longitude,
    );
    setState(() {
      _busy = true;
      _failure = null;
    });
    final shop = ref.read(shopProvider);
    final saved = await ref.read(commandKeysProvider).run(
      ('save-address', editing?.id, editing?.revision, fields, _default),
      (key) => shop.saveAddress(
        fields,
        key,
        editing: editing,
        makeDefault: _default,
      ),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = saved.failureOrNull;
    });
    if (saved.isOk) {
      ref.read(deliveryContextProvider.notifier).clear();
      ref.invalidate(addressesProvider);
      ref.invalidate(resolvedDeliveryProvider);
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/delivery');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final labels = [
      strings.addressLabel,
      strings.addressRecipient,
      strings.mobileField,
      strings.addressBuilding,
      strings.addressStreet,
      strings.addressLocality,
      strings.addressCity,
      strings.addressState,
      strings.postalCode,
      strings.addressLandmark,
      strings.addressInstructions,
    ];
    const limits = [40, 120, 32, 160, 160, 120, 100, 100, 6, 160, 500];
    Widget field(int index) => Padding(
      padding: const EdgeInsets.only(bottom: BrandMetrics.spacingMd),
      child: TextFormField(
        controller: _fields[index],
        enabled: !_busy,
        maxLength: limits[index],
        keyboardType: index == 8
            ? TextInputType.number
            : index == 2
            ? TextInputType.phone
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: labels[index],
          counterText: '',
          fillColor: context.wcDark ? context.wcCanvas : null,
        ),
        validator: (value) {
          final text = value?.trim() ?? '';
          if (index == 8 && !validPostal(text)) {
            return strings.postalInvalid;
          }
          if (index == 2 &&
              !RegExp(r'^(?:\+91)?[6-9][0-9]{9}$').hasMatch(text)) {
            return strings.mobileValidation;
          }
          if (index < 9 && text.isEmpty) {
            return strings.requiredField;
          }
          return null;
        },
      ),
    );
    Widget section(
      int index,
      IconData icon,
      String title,
      String? hint,
      List<Widget> fields,
    ) {
      final expanded = _openSection == index;
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Card(
          child: Column(
            children: [
              Semantics(
                expanded: expanded,
                child: ListTile(
                  key: expanded ? _anchor : null,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 14,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: context.wcMint,
                    foregroundColor: context.wcMintInk,
                    child: Icon(icon),
                  ),
                  title: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: hint == null ? null : Text(hint),
                  trailing: Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                  ),
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    setState(() => _openSection = expanded ? -1 : index);
                  },
                ),
              ),
              Offstage(
                offstage: !expanded,
                child: ExcludeFocus(
                  excluding: !expanded,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Column(children: fields),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      color: context.wcDark ? context.wcCanvas : const Color(0xfff8f3ff),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    section(
                      0,
                      Icons.location_on_outlined,
                      strings.shopAddress,
                      null,
                      [
                        for (final i in [8, 3, 4, 5]) field(i),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: field(6)),
                            const SizedBox(width: 10),
                            Expanded(child: field(7)),
                          ],
                        ),
                      ],
                    ),
                    section(
                      1,
                      Icons.person_outline,
                      strings.cloudRecipient,
                      strings.cloudRecipientHint,
                      [field(0), field(1), field(2)],
                    ),
                    section(
                      2,
                      Icons.article_outlined,
                      strings.cloudNotes,
                      strings.cloudNotesHint,
                      [field(9), field(10)],
                    ),
                    if (widget.address == null)
                      SwitchListTile(
                        title: Text(strings.setDefault),
                        value: _default,
                        onChanged: _busy
                            ? null
                            : (enabled) => setState(() => _default = enabled),
                      ),
                  ],
                ),
              ),
            ),
            if (_failure != null) Text(failureText(context, _failure)),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(
                  _busy ? strings.shopWorking : strings.cloudSaveAddress,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
