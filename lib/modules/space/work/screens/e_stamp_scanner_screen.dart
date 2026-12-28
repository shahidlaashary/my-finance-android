import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Result returned when the scanner reads a supported QR code or Code 128 barcode.
class EStampScanResult {
  const EStampScanResult({required this.value, required this.isQrCode});

  final String value;
  final bool isQrCode;
}

/// Camera screen for reading QR and Code 128 values from an E-Stamp document.
class EStampScannerScreen extends StatefulWidget {
  const EStampScannerScreen({super.key});

  @override
  State<EStampScannerScreen> createState() => _EStampScannerScreenState();
}

class _EStampScannerScreenState extends State<EStampScannerScreen> {
  late final MobileScannerController _controller;
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: const [BarcodeFormat.qrCode, BarcodeFormat.code128],
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || !mounted) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim() ?? '';
      if (value.isEmpty) continue;
      final isQrCode = barcode.format == BarcodeFormat.qrCode;
      final isCode128 = barcode.format == BarcodeFormat.code128;
      if (!isQrCode && !isCode128) continue;
      _handled = true;
      Navigator.of(context).pop(
        EStampScanResult(value: value, isQrCode: isQrCode),
      );
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SpaceAppBar(title: Text(appText(context, 'Scan E-Stamp', 'Scan E-Stamp'))),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(controller: _controller, onDetect: _onDetect),
                IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 280,
                      height: 190,
                      decoration: BoxDecoration(
                        border: Border.all(color: colors.primary, width: 3),
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
            child: Column(
              children: [
                Text(
                  'Align the E-Stamp barcode or QR code inside the frame.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Barcode opens Vendor Information. QR code opens the Agreement and PDF.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
