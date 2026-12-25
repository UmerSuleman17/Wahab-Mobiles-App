import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'manual_barcode_entry_sheet.dart';
import '../providers/scanner_providers.dart';

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key, this.forSale = false});

  final bool forSale;

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen>
    with WidgetsBindingObserver {
  final MobileScannerController _cameraController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _torchOn = false;
  bool _isHandlingScan = false;
  bool _navigationPending = false;
  bool _appResumed = true;
  String? _cameraError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appResumed = true;
      if (!_isHandlingScan) unawaited(_startCamera());
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _appResumed = false;
      unawaited(_stopCamera());
    }
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isHandlingScan) return;
    String? code;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (value != null && value.isNotEmpty) {
        code = value;
        break;
      }
    }
    if (code == null) return;

    _isHandlingScan = true;
    await _stopCamera();
    if (!mounted) return;
    await _presentLookupSheet(initialCode: code, searchImmediately: true);
  }

  Future<void> _openManualEntry() async {
    if (_isHandlingScan) return;
    _isHandlingScan = true;
    await _stopCamera();
    if (!mounted) return;
    await _presentLookupSheet();
  }

  Future<void> _presentLookupSheet({
    String? initialCode,
    bool searchImmediately = false,
  }) async {
    final selection = await showModalBottomSheet<ProductLookupResult>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ManualBarcodeEntrySheet(
        initialCode: initialCode,
        searchImmediately: searchImmediately,
        onViewProduct: (productId) =>
            _pushFromSheet(sheetContext, '/products/$productId'),
        onStockIn: (productId, variantId) => _pushFromSheet(
          sheetContext,
          Uri(
            path: '/stock-in',
            queryParameters: {
              'productId': productId,
              if (variantId != null) 'variantId': variantId,
            },
          ).toString(),
        ),
        onStockOut: (productId, variantId) => _pushFromSheet(
          sheetContext,
          Uri(
            path: '/stock-out',
            queryParameters: {
              'productId': productId,
              if (variantId != null) 'variantId': variantId,
            },
          ).toString(),
        ),
        onEditProduct: (productId) =>
            _pushFromSheet(sheetContext, '/products/$productId/edit'),
        onAddProduct: (barcode) => _pushFromSheet(
          sheetContext,
          Uri(
            path: '/products/add',
            queryParameters: {'barcode': barcode},
          ).toString(),
        ),
        onAddToSale: widget.forSale
            ? (selection) => Navigator.of(sheetContext).pop(selection)
            : null,
        onRetryScan: () => Navigator.of(sheetContext).pop(),
      ),
    );

    if (!mounted) return;
    if (selection != null && widget.forSale) {
      _navigationPending = true;
      context.pop<ProductLookupResult>(selection);
      return;
    }
    if (_navigationPending) return;
    _isHandlingScan = false;
    await _startCamera();
  }

  Future<void> _pushFromSheet(
    BuildContext sheetContext,
    String location,
  ) async {
    _navigationPending = true;
    Navigator.of(sheetContext).pop();
    try {
      await context.push<void>(location);
    } finally {
      _navigationPending = false;
      if (mounted) {
        _isHandlingScan = false;
        await _startCamera();
      }
    }
  }

  Future<void> _stopCamera() async {
    if (_cameraController.value.isRunning) {
      await _cameraController.stop();
    }
  }

  Future<void> _startCamera() async {
    if (!mounted || !_appResumed || _navigationPending) return;
    try {
      await _cameraController.start();
      if (mounted) setState(() => _cameraError = null);
    } catch (_) {
      if (mounted) {
        setState(() =>
            _cameraError = 'Camera access is unavailable. Use Manual Entry.');
      }
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _cameraController.toggleTorch();
      if (mounted) setState(() => _torchOn = !_torchOn);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The flashlight is unavailable.')),
        );
      }
    }
  }

  Widget _cameraFailure(BuildContext context, Object error, Widget? child) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, size: 40),
            const SizedBox(height: 12),
            const Text(
                'Camera access is unavailable. Check permissions or use Manual Entry.'),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _openManualEntry,
              icon: const Icon(Icons.edit),
              label: const Text('Manual Entry'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner'),
        actions: [
          IconButton(
            tooltip: _torchOn ? 'Turn flashlight off' : 'Turn flashlight on',
            icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off),
            onPressed: _toggleTorch,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _cameraController,
            onDetect: (capture) => unawaited(_onDetect(capture)),
            errorBuilder: _cameraFailure,
            placeholderBuilder: (context, child) => const ColoredBox(
              color: Colors.black,
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          if (_cameraError != null)
            Positioned(
              left: 16,
              right: 16,
              top: 16,
              child: Material(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_cameraError!),
                ),
              ),
            ),
          Positioned(
            bottom: 32,
            left: 16,
            right: 16,
            child: Center(
              child: FilledButton.icon(
                onPressed: _openManualEntry,
                icon: const Icon(Icons.edit),
                label: const Text('Manual Entry'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cameraController.dispose());
    super.dispose();
  }
}
