import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/receipts/services/receipt_pdf_builder.dart';

import 'support/receipt_test_fixture.dart';

void main() {
  late ReceiptTestFixture fixture;

  setUpAll(() async {
    fixture = await createReceiptTestFixture();
  });

  tearDownAll(() => fixture.database.close());

  test('builds an itemized sale PDF from saved receipt values', () async {
    final base = fixture.data;
    final data = _copyReceiptData(
      base,
      partyLabel: 'Customer',
      partyName: 'Aisha Khan',
      partyPhone: '0312-5550101',
      dueDate: DateTime(2026, 11, 3),
    );
    final bytes = await const ReceiptPdfBuilder().build(data);
    final text = _extractPdfText(bytes);

    expect(latin1.decode(bytes).startsWith('%PDF-'), isTrue);
    expect(text, contains('SALE RECEIPT'));
    expect(text, contains(data.receipt.receiptNumber));
    expect(text, contains('Wahab Mobiles'));
    expect(text, contains('Main Market'));
    expect(text, contains('hello@example.test'));
    expect(text, contains('Aisha Khan'));
    expect(text, contains('0312-5550101'));
    expect(text, contains('03 Nov 2026'));
    expect(text, contains('Galaxy A55'));
    expect(text, contains('8 GB · 256 GB · Navy · SKU A55-8-256-NAVY'));
    expect(text, contains('PKR 150.00'));
    expect(text, contains('PKR 10.00'));
    expect(text, contains('PKR 140.00'));
    expect(text, contains('Credit Card'));
    expect(text, contains('Saved sale note'));
    expect(text, contains('Saved receipt header'));
    expect(text, contains('Thank you for your business'));
    expect(text, isNot(contains('Tax')));
  });

  test('uses purchase labeling and honors hidden business info and void state',
      () async {
    final base = fixture.data;
    final data = _copyReceiptData(
      base,
      type: ReceiptType.purchase,
      receipt: base.receipt.copyWith(type: ReceiptType.purchase.index),
      settings: base.settings!.copyWith(
        showBusinessInfo: false,
        showLogo: false,
      ),
      isVoided: true,
    );
    var logoLoadAttempted = false;
    final bytes = await ReceiptPdfBuilder(
      logoLoader: (_) async {
        logoLoadAttempted = true;
        return null;
      },
    ).build(data);
    final text = _extractPdfText(bytes);

    expect(text, contains('PURCHASE RECEIPT'));
    expect(text, contains('VOIDED'));
    expect(text, contains('Saved receipt header'));
    expect(text, contains('Thank you for your business'));
    expect(text, isNot(contains('Wahab Mobiles')));
    expect(text, isNot(contains('Main Market')));
    expect(logoLoadAttempted, isFalse);
  });

  test('renders supplier payments as vouchers without an item subtotal',
      () async {
    final base = fixture.data;
    final data = _copyReceiptData(
      base,
      type: ReceiptType.supplierPayment,
      receipt: base.receipt.copyWith(type: ReceiptType.supplierPayment.index),
      items: const [],
      subtotal: 999,
      discount: 12,
      total: 999,
      amountPaid: 35.5,
      balanceDue: 0,
      paymentMethod: PaymentMethod.bank,
      partyLabel: 'Supplier',
      partyName: 'Mobile Parts Supplier',
      partyPhone: '0300-7654321',
      notes: 'Payment reference 781',
    );
    final text = _extractPdfText(await const ReceiptPdfBuilder().build(data));

    expect(text, contains('SUPPLIER PAYMENT VOUCHER'));
    expect(text, contains('PAID TO'));
    expect(text, contains('Mobile Parts Supplier'));
    expect(text, contains('0300-7654321'));
    expect(text, contains('PKR 35.50'));
    expect(text, contains('Bank Transfer'));
    expect(text, contains('Payment reference 781'));
    expect(text, isNot(contains('Subtotal')));
    expect(text, isNot(contains('Discount')));
    expect(text, isNot(contains('Galaxy A55')));
    expect(text, isNot(contains('PKR 999.00')));
  });

  test('renders customer payments as received vouchers', () async {
    final base = fixture.data;
    final data = _copyReceiptData(
      base,
      type: ReceiptType.customerPayment,
      receipt: base.receipt.copyWith(type: ReceiptType.customerPayment.index),
      items: const [],
      amountPaid: 22,
      balanceDue: 0,
      paymentMethod: PaymentMethod.cash,
      partyLabel: 'Customer',
      partyName: 'Aisha Khan',
      notes: 'Collection for invoice 42',
    );
    final text = _extractPdfText(await const ReceiptPdfBuilder().build(data));

    expect(text, contains('CUSTOMER PAYMENT VOUCHER'));
    expect(text, contains('RECEIVED FROM'));
    expect(text, contains('Aisha Khan'));
    expect(text, contains('PKR 22.00'));
    expect(text, contains('Cash'));
    expect(text, contains('Collection for invoice 42'));
    expect(text, isNot(contains('Subtotal')));
    expect(text, isNot(contains('Discount')));
  });

  test('loads an enabled saved logo and omits unreadable logos safely',
      () async {
    final base = fixture.data;
    final paths = <String>[];
    final builder = ReceiptPdfBuilder(
      logoLoader: (path) async {
        paths.add(path);
        return File('assets/LOGO-1.jpeg').readAsBytes();
      },
    );

    final enabledBytes = await builder.build(base);
    expect(paths, ['fixture-logo.jpeg']);
    expect(latin1.decode(enabledBytes).startsWith('%PDF-'), isTrue);

    final unavailableBytes = await ReceiptPdfBuilder(
      logoLoader: (_) async => throw StateError('logo file is unreadable'),
    ).build(base);
    expect(latin1.decode(unavailableBytes).startsWith('%PDF-'), isTrue);
  });

  test('paginates long item lists and keeps the receipt number on each page',
      () async {
    final base = fixture.data;
    final savedItem = base.items.single;
    final items = List<LineItemView>.generate(
      85,
      (index) => LineItemView(
        productId: savedItem.productId,
        productName: 'Galaxy A55 unit ${index + 1}',
        variant: savedItem.variant,
        quantity: 1,
        unitPrice: 10,
        total: 10,
      ),
    );
    const number = 'RCP-PAGE-TEST-01';
    final data = _copyReceiptData(
      base,
      receipt: base.receipt.copyWith(
        receiptNumber: number,
        total: 850,
      ),
      items: items,
      subtotal: 850,
      discount: 0,
      total: 850,
      amountPaid: 850,
    );
    const builder = ReceiptPdfBuilder();
    final bytes = await builder.build(data);
    final source = latin1.decode(bytes);
    final text = _extractPdfText(bytes);
    final pageCount = RegExp(r'/Type\s*/Page\b').allMatches(source).length;

    expect(pageCount, greaterThan(1));
    expect(text, contains('Page 1'));
    expect(RegExp(number).allMatches(text).length, greaterThan(1));
    expect(builder.documentTitleFor(data), 'Receipt $number');
    expect(builder.fileNameFor(data), 'receipt_RCP-PAGE-TEST-01.pdf');
  });

  test('sanitizes receipt numbers for portable PDF filenames', () {
    final data = _copyReceiptData(
      fixture.data,
      receipt: fixture.data.receipt.copyWith(
        receiptNumber: 'RCP/2026 001',
      ),
    );

    expect(
      const ReceiptPdfBuilder().fileNameFor(data),
      'receipt_RCP_2026_001.pdf',
    );
  });
}

ReceiptData _copyReceiptData(
  ReceiptData source, {
  Receipt? receipt,
  ReceiptType? type,
  BusinessEntry? business,
  ReceiptSetting? settings,
  List<LineItemView>? items,
  double? subtotal,
  double? discount,
  double? total,
  PaymentMethod? paymentMethod,
  double? amountPaid,
  double? balanceDue,
  String? partyLabel,
  String? partyName,
  String? partyPhone,
  DateTime? dueDate,
  String? notes,
  bool? isVoided,
}) {
  return ReceiptData(
    receipt: receipt ?? source.receipt,
    type: type ?? source.type,
    business: business ?? source.business,
    settings: settings ?? source.settings,
    items: items ?? source.items,
    subtotal: subtotal ?? source.subtotal,
    discount: discount ?? source.discount,
    total: total ?? source.total,
    paymentMethod: paymentMethod ?? source.paymentMethod,
    amountPaid: amountPaid ?? source.amountPaid,
    balanceDue: balanceDue ?? source.balanceDue,
    partyLabel: partyLabel ?? source.partyLabel,
    partyName: partyName ?? source.partyName,
    partyPhone: partyPhone ?? source.partyPhone,
    dueDate: dueDate ?? source.dueDate,
    notes: notes ?? source.notes,
    isVoided: isVoided ?? source.isVoided,
  );
}

String _extractPdfText(Uint8List bytes) {
  final document = latin1.decode(bytes);
  final fragments = <String>[];
  var offset = 0;
  while (true) {
    final stream = document.indexOf('stream', offset);
    if (stream < 0) break;

    var dataStart = stream + 'stream'.length;
    if (document.startsWith('\r\n', dataStart)) {
      dataStart += 2;
    } else if (document.startsWith('\n', dataStart) ||
        document.startsWith('\r', dataStart)) {
      dataStart++;
    }

    final end = document.indexOf('endstream', dataStart);
    if (end < 0) break;
    var dataEnd = end;
    while (dataEnd > dataStart &&
        (document.codeUnitAt(dataEnd - 1) == 10 ||
            document.codeUnitAt(dataEnd - 1) == 13)) {
      dataEnd--;
    }
    final dictionaryStart = document.lastIndexOf('<<', stream);
    final dictionary =
        dictionaryStart < 0 ? '' : document.substring(dictionaryStart, stream);
    final raw = Uint8List.fromList(
      latin1.encode(document.substring(dataStart, dataEnd)),
    );
    final decoded = dictionary.contains('/FlateDecode')
        ? Uint8List.fromList(zlib.decode(raw))
        : raw;
    fragments.addAll(_literalPdfStrings(latin1.decode(decoded)));
    offset = end + 'endstream'.length;
  }
  return fragments.join(' ');
}

List<String> _literalPdfStrings(String stream) {
  final strings = <String>[];
  var index = 0;
  while (index < stream.length) {
    if (stream.codeUnitAt(index) != 40) {
      index++;
      continue;
    }

    final content = <int>[];
    var depth = 1;
    index++;
    while (index < stream.length && depth > 0) {
      final code = stream.codeUnitAt(index++);
      if (code == 92 && index < stream.length) {
        final escaped = stream.codeUnitAt(index++);
        switch (escaped) {
          case 110:
            content.add(10);
          case 114:
            content.add(13);
          case 116:
            content.add(9);
          case 98:
            content.add(8);
          case 102:
            content.add(12);
          case 10:
            break;
          case 13:
            if (index < stream.length && stream.codeUnitAt(index) == 10) {
              index++;
            }
          default:
            if (escaped >= 48 && escaped <= 55) {
              var octal = escaped - 48;
              var digits = 1;
              while (digits < 3 &&
                  index < stream.length &&
                  stream.codeUnitAt(index) >= 48 &&
                  stream.codeUnitAt(index) <= 55) {
                octal = octal * 8 + stream.codeUnitAt(index++) - 48;
                digits++;
              }
              content.add(octal & 0xff);
            } else {
              content.add(escaped);
            }
        }
        continue;
      }
      if (code == 40) {
        depth++;
        content.add(code);
      } else if (code == 41) {
        depth--;
        if (depth > 0) content.add(code);
      } else {
        content.add(code);
      }
    }
    strings.add(latin1.decode(content));
  }
  return strings;
}
