import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/services/receipt_service.dart';
import 'package:wm_app/services/sale_service.dart';

class ReceiptTestFixture {
  const ReceiptTestFixture({
    required this.database,
    required this.data,
  });

  final AppDatabase database;
  final ReceiptData data;

  String get receiptId => data.receipt.id;
}

bool _windowsSqliteConfigured = false;

Future<ReceiptTestFixture> createReceiptTestFixture() async {
  if (Platform.isWindows && !_windowsSqliteConfigured) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
    _windowsSqliteConfigured = true;
  }

  final database = AppDatabase(NativeDatabase.memory());
  final now = DateTime(2026, 10, 27, 15, 30);
  await database.into(database.businessEntries).insert(
        BusinessEntriesCompanion.insert(
          id: 'business-1',
          name: 'Wahab Mobiles',
          logoPath: const Value('fixture-logo.jpeg'),
          phone: const Value('0300-1234567'),
          email: const Value('hello@example.test'),
          address: const Value('Main Market'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  await database.into(database.receiptSettings).insert(
        ReceiptSettingsCompanion.insert(
          id: 'receipt-settings-1',
          header: const Value('Saved receipt header'),
          footer: const Value('Thank you for your business'),
          showLogo: const Value(true),
          showBusinessInfo: const Value(true),
        ),
      );
  await database.into(database.products).insert(
        ProductsCompanion.insert(
          id: 'phone-1',
          name: 'Galaxy A55',
          productType: const Value('mobile_phone'),
          purchasePrice: 100,
          sellingPrice: 150,
          quantity: const Value(2),
          createdAt: now,
          updatedAt: now,
        ),
      );
  await database.into(database.productVariants).insert(
        ProductVariantsCompanion.insert(
          id: 'phone-1-navy',
          productId: 'phone-1',
          ram: const Value('8 GB'),
          storage: const Value('256 GB'),
          color: const Value('Navy'),
          sku: const Value('A55-8-256-NAVY'),
          purchasePrice: 110,
          sellingPrice: 150,
          quantity: const Value(2),
          createdAt: now,
          updatedAt: now,
        ),
      );

  final saleId = await SaleService(database).createCashSale(
    const [
      LineItemInput(
        productId: 'phone-1',
        variantId: 'phone-1-navy',
        quantity: 1,
        unitPrice: 150,
      ),
    ],
    PaymentMethod.creditCard,
    discount: 10,
    notes: 'Saved sale note',
  );
  final receipt = await (database.select(database.receipts)
        ..where((row) => row.transactionId.equals(saleId)))
      .getSingle();
  final data = await ReceiptService(database).getReceiptData(receipt.id);

  if (data == null) {
    await database.close();
    throw StateError('Could not create receipt test data');
  }

  return ReceiptTestFixture(database: database, data: data);
}
