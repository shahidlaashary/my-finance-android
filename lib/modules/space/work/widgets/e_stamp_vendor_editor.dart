import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Shared Add/Edit dialog used by Manage Vendors and Agreement creation.
/// Callers provide their existing dropdown implementation so its appearance
/// and popup behavior remain unchanged in each screen.
Future<bool?> showEStampVendorEditor({
  required BuildContext context,
  Map<String, Object?>? existing,
  required Map<String, String> provinceCodes,
  required String Function(String city) cityCodeFor,
  required Widget Function(
    String province,
    ValueChanged<String?> onChanged,
  ) buildProvinceField,
}) async {
  final cityController = TextEditingController(
    text: existing?['city']?.toString() ?? '',
  );
  final cityCodeController = TextEditingController(
    text: existing?['city_code']?.toString() ??
        cityCodeFor(existing?['city']?.toString() ?? ''),
  );
  final vendorController = TextEditingController(
    text: existing?['vendor_name']?.toString() ?? '',
  );
  final CourtOfficeShopController = TextEditingController(
    text: existing?['court_office_shop']?.toString() ?? '',
  );
  final serialController = TextEditingController(
    text: existing?['next_serial']?.toString() ?? '',
  );
  if (existing == null) {
    final vendors = await MySpaceService.instance.getEStampVendorCities();
    final maximum = vendors.fold<int>(1, (current, row) {
      final serial = (row['next_serial'] as num?)?.toInt() ?? 1;
      return serial > current ? serial : current;
    });
    serialController.text = (maximum + 1000).toString();
  }
  var province = existing?['province']?.toString() ?? 'Punjab';
  final formKey = GlobalKey<FormState>();

  try {
    return await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Vendor' : 'Edit Vendor'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: vendorController,
                          decoration: const InputDecoration(
                            labelText: 'Vendor Name',
                            border: OutlineInputBorder(),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            constraints: BoxConstraints.tightFor(height: 48),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'Vendor name is required'
                                  : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 132,
                        child: TextFormField(
                          controller: serialController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Next Serial',
                            border: OutlineInputBorder(),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            constraints: BoxConstraints.tightFor(height: 48),
                          ),
                          validator: (value) {
                            final serial = int.tryParse(value?.trim() ?? '');
                            return serial == null || serial < 1
                                ? 'Enter a serial greater than zero'
                                : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: cityController,
                          onChanged: (_) => setDialogState(
                            () => cityCodeController.text =
                                cityCodeFor(cityController.text),
                          ),
                          decoration: const InputDecoration(
                            labelText: 'City',
                            border: OutlineInputBorder(),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            constraints: BoxConstraints.tightFor(height: 48),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'City is required'
                                  : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 88,
                        child: TextFormField(
                          controller: cityCodeController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'City Code',
                            border: OutlineInputBorder(),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            constraints: BoxConstraints.tightFor(height: 48),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'City code is required'
                                  : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: CourtOfficeShopController,
                    decoration: const InputDecoration(
                      labelText: 'Court / Office / Shop',
                      border: OutlineInputBorder(),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      constraints: BoxConstraints.tightFor(height: 48),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Court / Office text is required'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  buildProvinceField(
                    provinceCodes.containsKey(province) ? province : 'Punjab',
                    (value) => setDialogState(
                      () => province = value ?? 'Punjab',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                try {
                  final values = {
                    'vendorName': vendorController.text.trim(),
                    'city': cityController.text.trim(),
                    'cityCode': cityCodeController.text.trim().toUpperCase(),
                    'province': province,
                    'provinceCode': provinceCodes[province]!,
                    'CourtOfficeShop': CourtOfficeShopController.text.trim(),
                    'nextSerial': serialController.text.trim(),
                  };
                  if (existing == null) {
                    await MySpaceService.instance.addEStampVendorCity(
                      vendorName: values['vendorName']!,
                      city: values['city']!,
                      cityCode: values['cityCode']!,
                      province: values['province']!,
                      provinceCode: values['provinceCode']!,
                      CourtOfficeShop: values['CourtOfficeShop']!,
                      startingSerial: int.parse(values['nextSerial']!),
                    );
                  } else {
                    await MySpaceService.instance.updateEStampVendorCity(
                      id: existing['id'] as int,
                      vendorName: values['vendorName']!,
                      city: values['city']!,
                      cityCode: values['cityCode']!,
                      province: values['province']!,
                      provinceCode: values['provinceCode']!,
                      CourtOfficeShop: values['CourtOfficeShop']!,
                      nextSerial: int.parse(values['nextSerial']!),
                    );
                  }
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  final message = error is FormatException
                      ? error.message.toString()
                      : error.toString();
                  await showDialog<void>(
                    context: dialogContext,
                    builder: (errorContext) => AlertDialog(
                      title: const Text('Unable to save vendor'),
                      content: Text(message),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(errorContext),
                          child: const Text('OK'),
                        ),
                      ],
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  } finally {
    cityController.dispose();
    cityCodeController.dispose();
    vendorController.dispose();
    CourtOfficeShopController.dispose();
    serialController.dispose();
  }
}
