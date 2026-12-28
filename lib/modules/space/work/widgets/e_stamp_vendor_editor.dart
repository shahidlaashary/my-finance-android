import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

const double _vendorFieldHeight = 48;
const double _vendorFieldGap = 10;
const double _vendorFieldRadius = 4;
const EdgeInsets _vendorFieldPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

OutlineInputBorder _vendorFieldBorder(Color color) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(_vendorFieldRadius),
  borderSide: BorderSide(color: color),
);

InputDecoration eStampVendorInputDecoration(BuildContext context, String label) {
  final outline = _vendorFieldBorder(Theme.of(context).colorScheme.outline);
  return InputDecoration(
    labelText: label,
    border: outline,
    enabledBorder: outline,
    focusedBorder: _vendorFieldBorder(Theme.of(context).colorScheme.primary),
    disabledBorder: outline,
    errorBorder: _vendorFieldBorder(Theme.of(context).colorScheme.error),
    focusedErrorBorder: _vendorFieldBorder(Theme.of(context).colorScheme.error),
    errorStyle: const TextStyle(height: 0, fontSize: 0),
    constraints: const BoxConstraints.tightFor(height: _vendorFieldHeight),
    isDense: true,
    contentPadding: _vendorFieldPadding,
  );
}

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
    text: existing?['serial']?.toString() ?? '',
  );
  if (existing == null) {
    serialController.text = '1000';
  }
  var province = existing?['province']?.toString() ?? 'Punjab';
  final formKey = GlobalKey<FormState>();

  try {
    return await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          contentPadding: const EdgeInsets.all(12),
          title: Text(existing == null ? appText(context, 'Add Vendor', 'Add Vendor') : appText(context, 'Edit Vendor', 'Edit Vendor')),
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
                          decoration: eStampVendorInputDecoration(dialogContext, 'Vendor Name'),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'Vendor name is required'
                                  : null,
                        ),
                      ),
                      const SizedBox(width: _vendorFieldGap),
                      Expanded(
                        child: TextFormField(
                          controller: serialController,
                          keyboardType: TextInputType.number,
                          decoration: eStampVendorInputDecoration(dialogContext, 'Serial'),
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
                  const SizedBox(height: _vendorFieldGap),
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
                          decoration: eStampVendorInputDecoration(dialogContext, 'City'),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'City is required'
                                  : null,
                        ),
                      ),
                      const SizedBox(width: _vendorFieldGap),
                      Expanded(
                        child: TextFormField(
                          controller: cityCodeController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: eStampVendorInputDecoration(dialogContext, 'City Code'),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'City code is required'
                                  : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: _vendorFieldGap),
                  TextFormField(
                    controller: CourtOfficeShopController,
                    decoration: eStampVendorInputDecoration(dialogContext, 'Court / Office / Shop'),
                          validator: (value) => value == null || value.trim().isEmpty
                        ? 'Court / Office text is required'
                        : null,
                  ),
                  const SizedBox(height: _vendorFieldGap),
                  SizedBox(
                    height: _vendorFieldHeight,
                    child: buildProvinceField(
                      provinceCodes.containsKey(province) ? province : 'Punjab',
                      (value) => setDialogState(
                        () => province = value ?? 'Punjab',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(appText(context, 'Cancel', 'Cancel')),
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
                    'serial': serialController.text.trim(),
                  };
                  if (existing == null) {
                    await MySpaceService.instance.addEStampVendorCity(
                      vendorName: values['vendorName']!,
                      city: values['city']!,
                      cityCode: values['cityCode']!,
                      province: values['province']!,
                      provinceCode: values['provinceCode']!,
                      CourtOfficeShop: values['CourtOfficeShop']!,
                      startingSerial: int.parse(values['serial']!),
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
                      serial: int.parse(values['serial']!),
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
                      title: Text(appText(context, 'Unable to save vendor', 'Unable to save vendor')),
                      content: Text(message),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(errorContext),
                          child: Text(appText(context, 'OK', 'OK')),
                        ),
                      ],
                    ),
                  );
                }
              },
              child: Text(appText(context, 'Save', 'Save')),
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
