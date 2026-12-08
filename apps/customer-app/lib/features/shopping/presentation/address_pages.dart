import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:white_cloud_customer/core/theme/brand_tokens.dart';
import 'package:white_cloud_customer/core/widgets/empty_view.dart';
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
    final shop = ref.read(shopProvider);
    final keys = ref.read(commandKeysProvider);
    final postalCode = address?.fields.postalCode ?? _postal.text;
    setState(() {
      _busy = true;
      _error = null;
      _availability = null;
    });
    final estimate = address == null
        ? await shop.service(postalCode)
        : await shop.estimate(address.id);
    if (!mounted) return;
    final availability = estimate.valueOrNull;
    Object? error = estimate.failureOrNull;
    if (address != null && availability?.serviceable == true) {
      final response = await shop.cart();
      if (!mounted) return;
      final cart = response.valueOrNull;
      error = response.failureOrNull;
      if (cart != null && cart.addressId != address.id) {
        final saved = await keys.run((
          'address',
          cart.id,
          cart.revision,
          address.id,
        ), (key) => shop.changeAddress(cart, address.id, key));
        error = saved.failureOrNull;
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _availability = availability;
      _error = error;
    });
    if (availability == null || error != null || !availability.serviceable) {
      return;
    }
    ref.read(deliveryContextProvider.notifier).select((
      address: address,
      postalCode: postalCode,
      service: availability,
    ));
    ref.invalidate(cartProvider);
    if (address != null) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
    }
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
    return ShopPage(
      title: strings.shopAddress,
      child: ListView(
        padding: const EdgeInsets.all(BrandMetrics.spacingMd),
        children: [
          Form(
            key: _form,
            child: TextFormField(
              controller: _postal,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 6,
              decoration: InputDecoration(labelText: strings.postalCode),
              validator: (value) =>
                  validPostal(value ?? '') ? null : strings.postalInvalid,
            ),
          ),
          OutlinedButton(
            onPressed: _busy ? null : () => _check(null),
            child: Text(strings.checkArea),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: BrandMetrics.spacingSm,
              ),
              child: Text(
                failureText(context, _error),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (available != null) ...[
            DeliverySummary(available),
            if (available.serviceable)
              FilledButton(
                onPressed: () => context.go('/'),
                child: Text(strings.shopBrowse),
              ),
          ],
          const SizedBox(height: BrandMetrics.spacingLg),
          if (signedIn) ...[
            Text(
              strings.savedAddresses,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: BrandMetrics.spacingSm),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.add_location_alt_outlined),
              label: Text(strings.addAddress),
              onPressed: _busy ? null : () => context.push('/addresses/new'),
            ),
            ShopAsync(
              ref.watch(addressesProvider),
              retry: () => ref.invalidate(addressesProvider),
              builder: (addresses) => addresses.isEmpty
                  ? EmptyView(
                      message: strings.addressEmpty,
                      icon: Icons.location_on_outlined,
                    )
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
          ] else
            FilledButton(
              onPressed: () => context.push('/login'),
              child: Text(strings.shopSignIn),
            ),
        ],
      ),
    );
  }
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
              Text('${strings.deliveryWindow} · ${windowLabel(window)}'),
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
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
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
    return ListView(
      padding: const EdgeInsets.all(BrandMetrics.spacingMd),
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < labels.length; index++)
                Padding(
                  padding: const EdgeInsets.only(
                    bottom: BrandMetrics.spacingMd,
                  ),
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
                ),
              if (widget.address == null)
                SwitchListTile(
                  title: Text(strings.setDefault),
                  value: _default,
                  onChanged: _busy
                      ? null
                      : (enabled) => setState(() => _default = enabled),
                ),
              if (_failure != null) Text(failureText(context, _failure)),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? strings.shopWorking : strings.shopSave),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
